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

> **Częściowo planowane.** Ruleset i `CODEOWNERS` działają; `.github/workflows/ci.yml` i target `ci` jeszcze nie istnieją.

```mermaid
sequenceDiagram
    autonumber
    actor C as Collaborator
    participant REPO as GitHub (main, ruleset)
    participant CI as GitHub Actions (ci.yml)
    participant BQ as BigQuery (dataset ci, puste tabele)
    actor O as Właściciel

    C->>REPO: push gałęzi i Pull Request
    REPO->>CI: start na pull_request
    CI->>BQ: dbt run --select "+test_type:unit" --empty
    CI->>BQ: dbt test --select "test_type:unit"
    CI->>CI: dbt parse, mf validate-configs
    CI-->>REPO: zielony albo czerwony status
    REPO->>O: prośba o review (ścieżki z CODEOWNERS)
    O->>REPO: zatwierdzenie
    C->>REPO: merge do main
    O->>REPO: git push origin main (bypass)
    REPO->>CI: start na push do main
```

| Krok | Po co |
|---|---|
| 3–4 | `--empty` buduje relacje bez wierszy, więc CI nie zużywa limitu storage sandboxa |
| 5 | `dbt parse` nie wyłapuje błędnego wymiaru, `mf validate-configs` tak |
| 6 | status CI zablokuje merge dopiero po dodaniu go do rulesetu |
| 10–11 | właściciel omija PR, więc CI sprawdza jego zmianę już po wypchnięciu |
