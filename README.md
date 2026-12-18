# dbt-bigquery

Projekt dbt (dbt 2.0, BigQuery) zbudowany na bazie projektu szkoleniowego i rozszerzony o własne dodatki.
Źródło danych: `bigquery-public-data.thelook_ecommerce` (publiczny dataset BigQuery).

Opisy kolumn, testy i lineage: [dbt Docs](https://pmackowka.github.io/dbt-bigquery/) (odświeżają się po zmianie w `models/`, [`dbt-docs.yml`](.github/workflows/dbt-docs.yml)).

Diagramy: [`uml-diagram.md`](uml-diagram.md) (sekwencja UML), [`bpmn-diagram.svg`](bpmn-diagram.svg) (proces, BPMN 2.0; źródło do otwarcia w [demo.bpmn.io](https://demo.bpmn.io): [`bpmn-diagram.bpmn`](bpmn-diagram.bpmn)), schematy poglądowe na dole: [lineage](#lineage-dag) i [targety dev, ci, prod](#schemat-poglądowy-targety-dbt-dev-ci-prod).

## Struktura

✍️ = plik piszesz ręcznie · ⚙️ = powstaje sam po komendzie (w nawiasie której) · numer = kolejność tworzenia

```
 1. pyproject.toml        ✍️ zależności Pythona (dbt-oss z adapterem BigQuery)
 2. .python-version       ✍️ wersja interpretera
 3. uv.lock               ⚙️ (uv lock / uv add) pełne drzewo zależności z hashami
 4. .venv/                ⚙️ (uv sync) środowisko Pythona, poza repo
 5. profiles.yml          ✍️ połączenie z BigQuery (bez sekretów)
 6. .env                  ✍️ ścieżka do ADC tego repo, poza repo
 7. dbt_project.yml       ✍️ konfiguracja projektu dbt
 8. packages.yml          ✍️ pakiety dbt
 9. package-lock.yml      ⚙️ (dbt deps) dokładne wersje pakietów
10. dbt_packages/         ⚙️ (dbt deps) zainstalowane pakiety, poza repo
11. logs/                 ⚙️ (każda komenda dbt) log przebiegu, poza repo
12. target/               ⚙️ (dbt parse / compile / build) skompilowany SQL i manifest, poza repo
13. models/staging/       ✍️ _thelook_ecommerce__sources.yml, stg_ecommerce__* (SQL) + _thelook_ecommerce__models.yml
14. models/staging/_thelook_ecommerce__docs.md ✍️ bloki opisów doc() używane w YAML
15. macros/, functions/   ✍️ makra Jinja i UDF-y BigQuery
16. models/intermediate/  ✍️ int_ecommerce__* — złączenia i agregacje pośrednie
17. tests/                ✍️ testy singular
18. models/marts/         ✍️ dim_* i fct_* (SQL) + _marts__models.yml, _marts__unit_tests.yml, _marts__saved_queries.yml
19. seeds/                ✍️ dane z CSV
20. snapshots/            ✍️ SCD2 dla distribution_centers
21. analyses/             ✍️ zapytania eksploracyjne (tylko dbt compile)
22. docs/                 ✍️ opisy dla ludzi (warstwa semantyczna)
23. .github/              ✍️ CODEOWNERS, ruleset gałęzi main i workflow ci.yml, pipeline.yml, dbt-docs.yml
24. airflow/              ✍️ docker-compose.yaml (Airflow 3.4.0) i dags/pipeline.py; .env, logs/, config/ poza repo
```

## Warstwa gold (model Kimballa)

| Model | Jeden wiersz | Klucz |
|---|---|---|
| `fct_order_items` | pozycja zamówienia | `order_item_id` |
| `fct_orders` | zamówienie | `order_id` |
| `dim_customers` | klient | `user_id` |
| `dim_products` | produkt | `product_id` |
| `dim_date` | dzień | `date_day` |

- **Klucze naturalne** ze źródła: jedno źródło i brak historii w wymiarach. Klucz zastępczy byłby potrzebny przy SCD2.
- **Kontrakty** na wszystkich modelach, `access: public`, grupa `sales`.
- **Kwoty** to `NUMERIC` zaokrąglony raz, w intermediate; test `test_order_facts_reconcile` pilnuje, żeby oba fakty sumowały się do tego samego.
- **Czas:** UTC oraz kolumny `_local` i `order_date` w `Europe/Warsaw`.

### Diagram klas UML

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

## Warstwa semantyczna (MetricFlow)

4 modele semantyczne, 10 metryk i 2 zapisane zapytania w `models/marts/`. Co gdzie siedzi → [docs/warstwa-semantyczna.md](docs/warstwa-semantyczna.md).

CLI `mf` nie jest w `pyproject.toml`: dbt-metricflow ciągnie dbt-core, który w tym samym środowisku podmienia komendę `dbt` na wersję 1.12.8 zamiast 2.0. Dlatego `mf` działa przez `uvx` w osobnym środowisku, z przypiętą wersją. `dbt parse` przepuszcza błędny wymiar w zapisanym zapytaniu, więc osobno działa `validate-configs`:

```bash
uv run --env-file .env dbt parse
uvx --env-file .env --from "dbt-metricflow[dbt-bigquery]==0.16.0" mf validate-configs
uvx --env-file .env --from "dbt-metricflow[dbt-bigquery]==0.16.0" mf query --metrics revenue,margin_rate --group-by metric_time__month
uvx --env-file .env --from "dbt-metricflow[dbt-bigquery]==0.16.0" mf query --saved-query category_performance
```

**Co działa lokalnie, a co wymaga dbt platform:**

| Funkcja | dbt + MetricFlow lokalnie | dbt platform (Starter, Enterprise) |
|---|---|---|
| Definicje w YAML, walidacja, `mf query`, saved queries | ✅ | ✅ |
| Semantic Layer API dla narzędzi BI | ❌ | ✅ |
| Exports (zapis wyników saved queries do tabel) | ❌ | ✅ |

Bez dbt platform metryki istnieją tylko w repo i w terminalu, narzędzie BI ich stamtąd nie odczyta. Lista narzędzi z natywną integracją: [dokumentacja dbt](https://docs.getdbt.com/docs/platform-integrations/avail-sl-integrations).

**LLM a warstwa semantyczna.** Semantic Layer przyjmuje ustrukturyzowane zapytanie (`metrics`, `group_by`, `where`), a tekst na takie zapytanie tłumaczy LLM, np. przez [dbt MCP server](https://docs.getdbt.com/docs/dbt-ai/about-mcp).

- **Ogranicza błędy definicji:** LLM wybiera metrykę z katalogu zamiast pisać SQL od zera ([benchmark dbt Labs 2026](https://docs.getdbt.com/blog/semantic-layer-vs-text-to-sql-2026)).
- **Nie chroni przed złym zrozumieniem pytania:** LLM nadal może wybrać niewłaściwą metrykę albo filtr.
- **Nie jest granicą bezpieczeństwa:** z równoległym połączeniem do BigQuery LLM ominie metryki; granicą są uprawnienia (IAM).

## Targety: dev, ci i prod

Target to zestaw ustawień połączenia z `profiles.yml`. Domyślny jest `dev`; zmienia go `--target` albo zmienna `DBT_TARGET` (tak robi CI).

```bash
dbt build                              # dev - domyślny target
dbt build --target prod                # prod - jawnie, dla jednej komendy
DBT_TARGET=prod dbt build              # prod - przez zmienną środowiskową (CI)
```

| | dev | ci | prod |
|---|---|---|---|
| Dataset modeli | `dw_dev` | `dw_ci` | `dw_prod` |
| Dane | prawdziwe | puste tabele (`--empty`) | prawdziwe |
| Wygasanie tabel gold | po 1 h | domyślne sandboxa (60 dni) | domyślne sandboxa (60 dni) |

Wszystkie targety są w tym samym projekcie `dbt-bigquery-bq` i działają jako to samo konto `dbt-runner`, więc target rozdziela tylko dataset, nie uprawnienia. Realną granicą byłby osobny projekt GCP dla prod z osobnym kontem usługi - w projekcie do nauki świadomie pominięte.

## Kolejność pracy

**Dlaczego `build`, a nie `run` + `test`:** `dbt run` buduje wszystko, a `dbt test` sprawdza dane dopiero potem. `dbt build` testuje każdy model zaraz po zbudowaniu i zatrzymuje modele zależne, zanim złe dane trafią do gold.

**Zmiana modelu w dev** (np. `int_ecommerce__order_items_products`):
1. `dbt parse`: czy YAML i graf są poprawne.
2. `dbt compile -s int_ecommerce__order_items_products`: czy SQL wygląda tak, jak zakładasz.
3. `dbt show -s int_ecommerce__order_items_products --limit 10`: czy wynik ma sens.
4. `dbt build -s int_ecommerce__order_items_products+`: model i fakty z testami.

Tabele gold w dev wygasają po 1 h, więc testy `relationships` wymagają świeżo zbudowanych wymiarów: `dbt build -s path:models/marts`.

**Przed commitem:** `dbt build -s <zmieniony_model>+`, a po zmianie w warstwie semantycznej także `mf validate-configs`.

**Przebieg produkcyjny** (`--target prod`): `dbt deps`, `dbt source freshness`, `dbt build`; po awarii `dbt retry`. Te same kroki wykonuje `pipeline.yml` na GitHubie i DAG `pipeline` w Airflow lokalnie.

## Airflow lokalnie

DAG `airflow/dags/pipeline.py` robi to samo co `pipeline.yml`: `uv sync`, `dbt deps`, `dbt source freshness`, `dbt build` na `dw_prod`, codziennie o 01:41 (Europe/Warsaw). Freshness jest tam sensorem: gdy źródło jest za stare, sprawdza ponownie co 30 min, do 6 h, i dopiero wtedy pada. `pipeline.yml` nie ma harmonogramu (tylko push na `main` i ręczne uruchomienie), bo Docker z Airflow nie będzie stale włączony. Repo jest zamontowane do kontenerów (nic nie jest kopiowane), a poświadczenia to ADC z `~/.config/gcloud-dbt-bigquery`, zamontowane tylko do odczytu.

```bash
cd airflow
printf 'AIRFLOW_UID=%s\nFERNET_KEY=%s\n' "$(id -u)" "$(python3 -c 'import base64,os;print(base64.urlsafe_b64encode(os.urandom(32)).decode())')" > .env
mkdir -p dags logs plugins config
docker compose up airflow-init          # migracja bazy i użytkownik airflow/airflow
docker compose up -d                    # UI: http://localhost:8081
docker compose exec airflow-worker airflow dags test pipeline 2026-12-12   # cały DAG, build prawdziwy
```

Kontenery nie wstają same po restarcie Dockera (`restart: "no"`).

## Setup

Wymagane narzędzia: [gcloud CLI](https://cloud.google.com/sdk/docs/install) (krok 1) i [uv](https://docs.astral.sh/uv/) (`brew install uv`, krok 2). Pythona nie trzeba instalować osobno - uv pobierze wersję z `.python-version`.

Autoryzacja przez **podszywanie się pod konto usługi** (impersonation): logujesz się swoim kontem Google, a dbt działa z uprawnieniami konta usługi `dbt-runner`. Bez pliku z kluczem JSON, który mógłby wyciec; w IAM widać, kto i jako kto działał. To samo konto usługi przejmie później GitHub Actions przez Workload Identity Federation.

Projekt działa w **sandboxie BigQuery** (bez billingu, bez karty). Ograniczenia: brak DML (`MERGE`, `INSERT`, `UPDATE`, `DELETE`), tabele i partycje wygasają po 60 dniach, 10 GiB storage na całe życie projektu (usunięcie danych nie zwraca limitu). Źródło: [BigQuery sandbox](https://docs.cloud.google.com/bigquery/docs/sandbox#limitations).

### 1. GCP — projekt i konto usługi

```bash
# ID projektu jest globalnie unikalne - wymyśl własne. ME = Twoje konto Google.
PROJECT=TWOJ_PROJECT_ID
ME=twoj-email@gmail.com
SA=dbt-runner@$PROJECT.iam.gserviceaccount.com

gcloud auth login
gcloud projects create $PROJECT       # billing niepotrzebny - sandbox BigQuery
gcloud config set project $PROJECT
gcloud services enable bigquery.googleapis.com --project=$PROJECT

gcloud iam service-accounts create dbt-runner --project=$PROJECT --display-name="dbt runner"

# dataEditor: tworzenie i nadpisywanie tabel; jobUser: uruchamianie zapytań. Osobne role - jedna bez drugiej nie wystarczy.
gcloud projects add-iam-policy-binding $PROJECT --member=serviceAccount:$SA --role=roles/bigquery.dataEditor --condition=None
gcloud projects add-iam-policy-binding $PROJECT --member=serviceAccount:$SA --role=roles/bigquery.jobUser --condition=None

# Twoje konto może wystawiać krótkotrwałe tokeny konta usługi - zamiast klucza JSON.
gcloud iam service-accounts add-iam-policy-binding $SA --project=$PROJECT --member=user:$ME --role=roles/iam.serviceAccountTokenCreator

# ADC (Application Default Credentials) jako konto usługi - z nich korzysta dbt (method: oauth).
gcloud auth application-default login --impersonate-service-account=$SA
gcloud auth application-default print-access-token > /dev/null && echo "ADC OK"
```

Dataset źródłowy `bigquery-public-data.thelook_ecommerce` jest publiczny — Google nadaje odczyt każdej uwierzytelnionej tożsamości GCP, więc powyższe role nic tam nie zmieniają i nic dodatkowego nie trzeba nadawać. Zapytania są tanie (mały dataset, w granicach darmowego 1 TB/miesiąc), ale rozliczane na `TWOJ_PROJECT_ID`, nie na `bigquery-public-data`.

### 2. Repo i środowisko Python

```bash
git clone https://github.com/pmackowka/dbt-bigquery.git
cd dbt-bigquery

uv sync                       # tworzy .venv DOKŁADNIE według uv.lock (w razie potrzeby pobiera też Pythona 3.11)
source .venv/bin/activate     # Windows: .venv\Scripts\activate - albo bez aktywacji: uv run dbt ...
```

Za odtwarzalność środowiska odpowiadają trzy pliki:

| Plik | Kto go pisze | Co zawiera |
|---|---|---|
| `pyproject.toml` | ręcznie | zależności bezpośrednie (tylko `dbt-oss`, dbt 2.0 z adapterem BigQuery w paczce) |
| `uv.lock` | `uv lock` / `uv add` | całe drzewo zależności: dokładne wersje + hashe plików |
| `.python-version` | ręcznie | wersja interpretera (3.11) |

Wersja dbt jest przypięta (`==`), żeby podbicie było świadomą zmianą. Nową zależność dodaje się przez `uv add <pakiet>`, nie `pip install`: `uv sync` usuwa wszystko, czego nie ma w locku.

### 3. Konfiguracja połączenia

`profiles.yml` jest w repo - nie ma w nim sekretów (`method: oauth`, czyli ADC). Przed uruchomieniem podmień w nim `project` na swoje ID. Lokalnie ADC dla tego repo leży w osobnym katalogu konfiguracji gcloud, żeby nie nadpisać ADC innych projektów na tym samym komputerze; wskazuje go `GOOGLE_APPLICATION_CREDENTIALS` w `.env` (w `.gitignore`).

```bash
CLOUDSDK_CONFIG=~/.config/gcloud-dbt-bigquery gcloud auth application-default login --impersonate-service-account=$SA
echo "GOOGLE_APPLICATION_CREDENTIALS=$HOME/.config/gcloud-dbt-bigquery/application_default_credentials.json" > .env

uv run --env-file .env dbt deps
uv run --env-file .env dbt debug   # "All checks passed!" = połączenie jako dbt-runner działa
```

Bez `--env-file .env` dbt weźmie domyślne ADC komputera, czyli zadziała jako inna tożsamość albo nie połączy się wcale.

### 4. Pierwszy build

```bash
uv run --env-file .env dbt build                   # seed + snapshot + modele + testy w kolejności DAG-a
uv run --env-file .env dbt build -s +fct_orders    # albo tylko fakt i wszystko, od czego zależy
```

Kolejne przebiegi snapshotu aktualizują i dopisują wiersze przez DML, którego sandbox nie obsługuje; wtedy buduj z `--exclude resource_type:snapshot`.

Świeżości źródeł `dbt build` nie sprawdza: najpierw `dbt source freshness`, a przy kodzie wyjścia 1 nie buduj.

## Notatki (prywatne, tylko dla mnie)

Pełne notatki merytoryczne z pracy nad tym projektem (setup, warstwy modeli, testy, kontrakty, snapshoty, Jinja/makra) są w moim prywatnym repo wiedzy: [dbt-Kompletny-Przewodnik-BigQuery.md](https://github.com/pmackowka/knowledge-base/blob/main/wiki/Software/dbt/dbt-Kompletny-Przewodnik-BigQuery.md).

Ten link **działa tylko na moim koncie GitHub** — repo jest prywatne i takie zostanie. Dla każdego innego zwraca 404, to celowe, nie błąd.

## Pochodzenie projektu i licencja

Projekt powstał na kursie Udemy [2025 Mastering dbt (Data Build Tool) - From Beginner to Pro](https://www.udemy.com/course/mastering-dbt-data-build-tool-bootcamp/) (Jack Colsey) i jest jego mocno przerobioną wersją. Zmiany względem projektu kursu widać w historii commitów.

Własny kod i dokumentacja — [MIT](LICENSE). Fragmenty pochodzące z projektu kursu pozostają własnością autora kursu i podlegają warunkom Udemy; licencja MIT ich nie obejmuje.

Makro `macros/macro_generate_base_model.sql` to zmodyfikowana kopia `generate_base_model` z [dbt-labs/dbt-codegen](https://github.com/dbt-labs/dbt-codegen) na licencji Apache-2.0; jej treść jest w [licenses/dbt-codegen-LICENSE.txt](licenses/dbt-codegen-LICENSE.txt), a zmiany opisuje nagłówek makra.

Plik `airflow/docker-compose.yaml` to zmodyfikowana kopia [oficjalnego pliku Apache Airflow 3.4.0](https://airflow.apache.org/docs/apache-airflow/3.4.0/docker-compose.yaml) na licencji Apache-2.0 (nagłówek z licencją zostaje w pliku); zmiany: nazwa projektu, port 8081, brak przykładów, montowanie repo i ADC, `restart: "no"`.

## Lineage (DAG)

Co z czym łączy się przez `source()` i `ref()`, wg `target/manifest.json`. W nawiasie materializacja.

```mermaid
%%{init: {"flowchart": {"htmlLabels": false, "padding": 16}}}%%
flowchart LR
    subgraph src["Źródła: bigquery-public-data.thelook_ecommerce"]
        s_orders[(orders)]
        s_items[(order_items)]
        s_products[(products)]
        s_users[(users)]
        s_events[(events)]
        s_dc[(distribution_centers)]
    end

    subgraph stg["Staging (widoki)"]
        orders[stg_ecommerce__orders]
        items[stg_ecommerce__order_items]
        products[stg_ecommerce__products]
        users[stg_ecommerce__users]
        events[stg_ecommerce__events]
    end

    subgraph int["Intermediate"]
        first_order["int_ecommerce__first_order_created<br/>(ephemeral)"]
        oip["int_ecommerce__order_items_products<br/>(view)"]
    end

    subgraph mart["Marts (tabele z kontraktem)"]
        fct_orders[fct_orders]
        fct_items[fct_order_items]
        dim_customers[dim_customers]
        dim_products[dim_products]
        dim_date[dim_date]
    end

    udf{{"UDF get_brand_name"}}
    snapshot["snapshot__distribution_centers<br/>(SCD2)"]
    seed[seed_distribution_centers_new]

    s_orders --> orders
    s_items --> items
    s_products --> products
    s_users --> users
    s_events --> events
    s_dc --> snapshot
    udf -.-> events

    orders --> first_order
    items --> oip
    products --> oip

    oip --> fct_items
    oip --> fct_orders
    orders --> fct_items
    orders --> fct_orders
    first_order --> fct_orders
    first_order --> dim_customers
    users --> dim_customers
    products --> dim_products

    classDef deadEnd stroke-dasharray: 5 5
    class events,snapshot,seed deadEnd
```

Przerywana ramka: obiekt się buduje, ale żaden model go nie czyta. `dim_date` nie ma przodków, bo generuje kalendarz w SQL; fakty łączą się z nim po `order_date`.

Podgląd gałęzi z terminala: `uv run --env-file .env dbt ls -s +fct_orders` (przodkowie) albo `-s stg_ecommerce__orders+` (wszystko, co zależy od modelu).

## Schemat poglądowy: targety dbt (dev, ci, prod)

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
