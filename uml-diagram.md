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

> **Działa.** Targety `dev`, `ci` i `prod` są w `profiles.yml`, a `ci.yml` i `pipeline.yml` uruchamiają się na GitHubie. DAG `pipeline` w Airflow jest w testach: zadanie `uv_sync` przeszło.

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
    GATE{"Bramka rulesetu main:<br/>status dbt zielony<br/>i review właściciela"}
    subgraph PROD["prod: pipeline.yml albo DAG pipeline, te same 4 kroki"]
        direction TB
        p0["uv sync --frozen<br/>dbt deps"] --> p1["dbt source freshness"] --> p2["dbt build"] --> p3[("dw_prod: tabele z danymi")]
    end
    CRON["Airflow lokalnie: cron 01:41<br/>(ADC zamiast WIF)"]
    STOP1["STOP: merge zablokowany"]
    STOP2["STOP: kolejne kroki i modele niżej się nie wykonują"]
    DEV -->|"push gałęzi i Pull Request"| CI
    CI --> GATE
    GATE -->|"spełniona: merge, push na main"| PROD
    CRON -->|"DAG pipeline"| PROD
    GATE -.->|"czerwony status albo brak review"| STOP1
    p1 -.->|"źródło za stare"| STOP2
    p2 -.->|"test pada"| STOP2
    DEV -.->|"właściciel: push prosto na main, bypass bramki"| PROD
    classDef stop fill:#fdd,stroke:#c00,color:#600
    class STOP1,STOP2 stop
```

Bramka to ruleset `main`: zatrzymuje PR-y collaboratora, a Twój push prosto na `main` ją omija (CI sprawdza go po wypchnięciu). Cztery kroki `prod` to zadania DAG-a (`uv_sync`, `dbt_deps`, `dbt_source_freshness`, `dbt_build`) i kroki jobu; różnią się wyzwalacz, uwierzytelnianie (WIF vs ADC) i kolejka (`concurrency` vs `max_active_runs`).

| Target | Kiedy | Dane |
|---|---|---|
| `dev` | piszesz model | prawdziwe, Twoje |
| `ci` | PR i push do `main` | zero wierszy (`--empty`) |
| `prod` | zmiana na `main` albo cron w Airflow | prawdziwe, po testach |

| Scenariusz | `dev` | `ci` | `prod` |
|---|---|---|---|
| Nowa kolumna `iso_year` | `dbt build -s dim_date` | `--empty`: SQL i kontrakt się budują | tabela z kolumną |
| Zmiana filtra w metryce `revenue` | `mf query --metrics revenue` | `mf validate-configs` | nowa definicja przychodu |

# Diagram sekwencji UML: od zmiany w kodzie do prod

> **Działa.** `ci.yml`, `pipeline.yml`, ruleset (ze statusem `dbt`) i `CODEOWNERS` są aktywne na GitHubie.

```mermaid
sequenceDiagram
    autonumber
    actor C as Collaborator
    actor O as Właściciel
    participant REPO as GitHub (main, ruleset)
    participant GH as GitHub Actions
    participant IAM as Google IAM
    participant BQ as BigQuery (dw_ci, dw_prod)
    participant SRC as thelook_ecommerce (publiczny)
    actor A as Analityk (mf)

    C->>REPO: push gałęzi i Pull Request
    REPO->>GH: ci.yml (pull_request)
    GH->>IAM: token OIDC (Workload Identity Federation)
    IAM-->>GH: krótkotrwały token konta dbt-runner
    Note over GH,IAM: bez klucza JSON w sekretach, a warunek providera wpuszcza tylko to repo
    GH->>BQ: dbt build --empty (modele i testy danych) w dw_ci
    Note over GH,BQ: puste tabele nie zużywają limitu sandboxa, snapshot odpada, bo wymaga DML
    GH->>GH: testy jednostkowe, dbt parse, mf validate-configs
    Note over GH: testy jednostkowe idą bez --empty, bo ta flaga opróżnia ich dane. mf łapie błędny wymiar, którego dbt parse nie widzi
    GH-->>REPO: status dbt zielony albo czerwony
    REPO->>O: prośba o review (CODEOWNERS)
    O->>REPO: zatwierdzenie
    Note over REPO: bramka rulesetu, merge tylko przy zielonym statusie dbt i review
    C->>REPO: merge do main
    O->>REPO: git push origin main (bypass bramki)
    REPO->>GH: ci.yml i pipeline.yml (push na main)
    GH->>GH: uv sync --frozen, dbt deps
    Note over GH: wersje z uv.lock i dbt_utils z packages.yml. DAG pipeline w Airflow robi te same 4 kroki z crona 01:41, jako zadania z kolejnością po sukcesie, a freshness jest tam sensorem (ponawia co 30 min do 6 h)
    GH->>SRC: dbt source freshness
    Note over GH,SRC: źródło za stare to błąd, koniec przebiegu, dw_prod bez zmian
    GH->>BQ: dbt build (DBT_TARGET=prod) w dw_prod
    Note over GH,BQ: błąd testu, modele niżej SKIP, ale model z błędem jest już zapisany
    A->>BQ: mf query (metryki)
```
