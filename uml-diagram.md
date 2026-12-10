# Diagram klas UML: model danych w warstwie gold

Gwiazda Kimballa na kluczach naturalnych ze źródła. Krotność `*` do `1`: wiele wierszy faktu wskazuje jeden wiersz wymiaru.

```mermaid
classDiagram
    direction LR

    class fct_order_items {
        <<fakt>>
        order_item_id PK
        order_id FK
        user_id FK
        product_id FK
        order_date FK
        order_status
        item_sale_price
        product_cost
        item_profit
        item_discount
    }
    class fct_orders {
        <<fakt>>
        order_id PK
        user_id FK
        order_date FK
        order_status
        num_items_ordered
        days_since_first_order
        total_sale_price
        total_profit
    }
    class dim_customers {
        <<wymiar>>
        user_id PK
        gender
        country
        city
        traffic_source
        first_order_created_at
    }
    class dim_products {
        <<wymiar>>
        product_id PK
        product_name
        category
        brand
        department
        cost
        retail_price
    }
    class dim_date {
        <<wymiar>>
        date_day PK
        year
        month
        iso_week
        iso_year
        is_weekend
    }

    fct_order_items "*" --> "1" fct_orders : order_id
    fct_order_items "*" --> "1" dim_customers : user_id
    fct_order_items "*" --> "1" dim_products : product_id
    fct_order_items "*" --> "1" dim_date : order_date
    fct_orders "*" --> "1" dim_customers : user_id
    fct_orders "*" --> "1" dim_date : order_date
```

Tabele pokazują wybrane kolumny; pełna lista z typami jest w kontraktach w `models/marts/_marts__models.yml`.

# Diagram przepływu: targety dbt (dev, ci, prod)

> **Częściowo planowane.** Targety `dev`, `ci` i `prod` są w `profiles.yml`, a `ci.yml` działa; `.github/workflows/pipeline.yml` jeszcze nie istnieje.

Target wybiera zmienna `DBT_TARGET` (domyślnie `dev`). Ten sam kod buduje się w trzech datasetach, a różni je to, kto uruchamia i po co.

```mermaid
flowchart LR
    subgraph DEV["dev: ty, lokalnie"]
        direction TB
        d1["uv run dbt build -s model"] --> d2[("dw_dev: tabele z danymi")]
    end
    subgraph CI["ci: Pull Request i push do main"]
        direction TB
        c1["dbt build --empty<br/>mf validate-configs"] --> c2[("dw_ci: puste tabele")]
    end
    subgraph PROD["prod: po zmianie na main"]
        direction TB
        p1["dbt source freshness<br/>dbt build --target prod"] --> p2[("dw_prod: tabele z danymi")]
    end
    DEV -->|"commit i push"| CI
    CI -->|"zielony status i merge"| PROD
```

| Target | Kiedy | Po co | Dane |
|---|---|---|---|
| `dev` | piszesz albo poprawiasz model | szybko zobaczyć prawdziwy wynik i sprawdzić kontrakt | prawdziwe, tylko Twoje |
| `ci` | każdy Pull Request i push do `main` | sprawdzić, czy kod się buduje i testy jednostkowe przechodzą, zanim zmiana dotrze do `main` | zero wierszy (`--empty`) |
| `prod` | zmiana trafia na `main` | tabele, z których czytają analitycy i `mf` | prawdziwe, po przejściu testów |

| Scenariusz | `dev` | `ci` | `prod` |
|---|---|---|---|
| Dodajesz `iso_year` do `dim_date` | `dbt build -s dim_date`: kontrakt i testy na prawdziwych danych | `--empty` sprawdza, że SQL i kontrakt się budują | tabela z nową kolumną |
| Ktoś zmienia filtr `NOT IN ('Cancelled', 'Returned')` w metryce `revenue` | `mf query --metrics revenue` pokazuje nową liczbę | `mf validate-configs` łapie błędną definicję | analitycy dostają nową definicję przychodu |
| Źródło nie odświeżyło się od dni | nie dotyczy | nie dotyczy | `source freshness` zatrzymuje przebieg, zostaje poprzednia tabela |
| Dwa Pull Requesty naraz | każdy ma swój lokalny `dw_dev` | oba piszą do jednego `dw_ci`, więc `concurrency` w `ci.yml` ustawia je w kolejce, jeden naraz | nie dotyczy |

# Diagram sekwencji UML: przebieg produkcyjny (źródło → gold)

> **Planowane.** `.github/workflows/pipeline.yml` jeszcze nie istnieje; diagram opisuje, jak ma działać.

```mermaid
sequenceDiagram
    autonumber
    participant GH as GitHub Actions (pipeline.yml)
    participant IAM as Google IAM
    participant D as dbt
    box transparent Bronze
        participant SRC as thelook_ecommerce (publiczny)
    end
    box transparent Silver (dw_prod, widoki)
        participant S as stg_*, int_*
    end
    box transparent Gold (dw_prod, tabele)
        participant G as dim_*, fct_*
    end
    actor A as Analityk (mf)

    GH->>IAM: token OIDC (Workload Identity Federation)
    IAM-->>GH: krótkotrwały token konta dbt-runner
    GH->>D: uv sync --frozen, dbt deps
    D->>SRC: dbt source freshness
    Note over D,SRC: dane za stare, kod wyjścia 1, koniec przebiegu
    D->>S: dbt build --target prod: widoki i testy
    D->>G: tabele z kontraktami i testami
    Note over S,G: błąd testu, modele niżej SKIP, zostaje poprzednia tabela
    A->>G: mf query (metryki)
```

| Krok | Po co |
|---|---|
| 1–2 | bez klucza JSON w sekretach repozytorium |
| 4 | nie budujemy na starych danych |
| 5–6 | testy po każdym modelu zatrzymują złe dane przed gold |

Snapshot jest poza tym przebiegiem: kolejne uruchomienia zapisują przez DML, którego sandbox nie obsługuje.

# Diagram sekwencji UML: zmiana w kodzie (CI i ochrona `main`)

> **Częściowo planowane.** Ruleset, `CODEOWNERS`, target `ci` i `ci.yml` działają; wymóg zielonego statusu `dbt` jest w `.github/ruleset-main.json`, ale zaczyna blokować merge dopiero po wysłaniu pliku do GitHuba (`gh api … PUT`).

```mermaid
sequenceDiagram
    autonumber
    actor C as Collaborator
    participant REPO as GitHub (main, ruleset)
    participant CI as GitHub Actions (ci.yml)
    participant IAM as Google IAM
    participant BQ as BigQuery (dataset dw_ci, puste tabele)
    actor O as Właściciel

    C->>REPO: push gałęzi i Pull Request
    REPO->>CI: start na pull_request
    CI->>IAM: token OIDC (Workload Identity Federation)
    IAM-->>CI: krótkotrwały token konta dbt-runner
    CI->>BQ: dbt build --empty (modele i testy danych)
    CI->>CI: testy jednostkowe, dbt parse, mf validate-configs
    CI-->>REPO: zielony albo czerwony status
    REPO->>O: prośba o review (ścieżki z CODEOWNERS)
    O->>REPO: zatwierdzenie
    C->>REPO: merge do main (tylko przy zielonym statusie dbt)
    O->>REPO: git push origin main (bypass)
    REPO->>CI: start na push do main
```

| Krok | Po co |
|---|---|
| 3–4 | bez klucza JSON w sekretach repozytorium; warunek providera wpuszcza tylko to repo |
| 5 | `--empty` buduje relacje bez wierszy, więc CI nie zużywa limitu storage sandboxa; snapshot odpada, bo wymaga DML |
| 6 | testy jednostkowe idą bez `--empty`, bo ta flaga opróżnia ich dane wejściowe; `dbt parse` nie wyłapuje błędnego wymiaru, `mf validate-configs` tak |
| 7 | reguła `required_status_checks` w rulesecie: merge możliwy tylko przy zielonym statusie `dbt`; bypass właściciela ją omija |
| 11–12 | właściciel omija PR, więc CI sprawdza jego zmianę już po wypchnięciu |
