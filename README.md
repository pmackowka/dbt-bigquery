# dbt-bigquery

## TODO

- [ ] **Model Kimballa w warstwie Gold** — fakty z jawnym ziarnem i wspólne wymiary zamiast jednego `dim_orders`. Zakres i uzasadnienie → [Planowane rozszerzenie: model Kimballa](#planowane-rozszerzenie-model-kimballa-warstwa-gold).
- [ ] **Warstwa semantyczna (MetricFlow)** — wdrożyć metryki (przychód, konwersja, AOV) jako jeden standard dla BI. Zakres i ograniczenia → [Planowane rozszerzenie: Semantic Layer](#planowane-rozszerzenie-semantic-layer-metricflow).

Projekt dbt Core zbudowany na bazie projektu szkoleniowego i rozszerzony o własne dodatki.
Źródło danych: `bigquery-public-data.thelook_ecommerce` (publiczny dataset BigQuery).

## Struktura

✍️ = plik piszesz ręcznie · ⚙️ = powstaje sam po komendzie (w nawiasie której) · numer = kolejność tworzenia

```
 1. pyproject.toml        ✍️ zależności Pythona (adapter dbt-bigquery)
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
15. macros/               ✍️ makra Jinja
16. models/intermediate/  ✍️ int_ecommerce__* — złączenia i agregacje pośrednie
17. tests/                ✍️ testy singular
18. models/marts/         ✍️ dim_orders — finalna tabela biznesowa
19. seeds/                ✍️ dane z CSV
20. snapshots/            ✍️ SCD2 dla distribution_centers
21. analyses/             ✍️ zapytania eksploracyjne (tylko dbt compile)
```

## Lineage (DAG)

Co z czym łączy się przez `source()` i `ref()`. Krawędzie wygenerowane z `target/manifest.json`. W nawiasie materializacja.

```mermaid
%%{init: {"flowchart": {"htmlLabels": false, "padding": 16}}}%%
flowchart LR
    subgraph src["Źródła: bigquery-public-data.thelook_ecommerce"]
        s_events[(events)]
        s_orders[(orders)]
        s_items[(order_items)]
        s_products[(products)]
        s_dc[(distribution_centers)]
        s_unused[("users, inventory_items<br/>zadeklarowane, nieużywane")]
    end

    subgraph stg["Staging"]
        events["stg_ecommerce__events<br/>(incremental)"]
        orders["stg_ecommerce__orders<br/>(table)"]
        items["stg_ecommerce__order_items<br/>(table, kontrakt)"]
        prod_v1["stg_ecommerce__products v1<br/>(table, deprecation 2026-12-31)"]
        prod_v2["stg_ecommerce__products v2<br/>(table, latest, pin: ref version=2)"]
    end

    subgraph int["Intermediate"]
        first_order["int_ecommerce__first_order_created<br/>(ephemeral: wklejany jako CTE)"]
        oip["int_ecommerce__order_items_products<br/>(table, skanowany przez get_column_values)"]
    end

    subgraph mart["Marts"]
        dim_orders["dim_orders<br/>(table, kontrakt, access: public)"]
    end

    snapshot["snapshot__distribution_centers<br/>(snapshot SCD2)"]
    seed["seed_distribution_centers_new<br/>(seed, brak konsumenta)"]
    udf{{"UDF get_brand_name<br/>(hook on-run-start,<br/>wołany w SELECT)"}}

    s_events --> events
    s_orders --> orders
    s_items --> items
    s_products --> prod_v1
    s_products --> prod_v2
    s_dc --> snapshot
    udf -.-> events

    orders --> first_order
    prod_v2 --> oip
    items --> oip

    orders --> dim_orders
    oip --> dim_orders
    first_order --> dim_orders

    classDef deadEnd stroke-dasharray: 5 5
    class events,prod_v1,seed,s_unused deadEnd
```

Linia przerywana w ramce oznacza ślepą uliczkę: obiekt się buduje, ale nic go nie czyta. `stg_ecommerce__events` i UDF działają obok gałęzi `dim_orders`, bez wpływu na mart. Seed i snapshot są niezależne od modeli.

Podgląd gałęzi z terminala: `uv run --env-file .env dbt ls -s +dim_orders` (przodkowie martu) albo `-s stg_ecommerce__orders+` (wszystko, co zależy od modelu).

## Komendy dbt

Komendy odpalane z katalogu repo, z prefiksem `uv run --env-file .env` (poświadczenia, patrz Setup → 3). dbt sam znajduje `profiles.yml` w bieżącym katalogu.

### Podstawowe komendy

| Komenda | Co robi | Na tabelach tego projektu | Baza? |
|---|---|---|---|
| `dbt debug` | Sprawdza profil, zmienne i połączenie | czy ADC z `.env` łączy się jako `dbt-runner` | tak |
| `dbt deps` | Instaluje pakiety z `packages.yml` do `dbt_packages/` | `dbt_utils` | nie |
| `dbt parse` | Buduje graf i waliduje YAML, bez SQL-a | szybka kontrola składni; **nie** sprawdza kolumn `total_sold_*` w `dim_orders` | nie |
| `dbt ls -s +dim_orders` | Wypisuje węzły pasujące do selektora | `dim_orders` i 5 modeli, od których zależy (3 staging, 2 intermediate) | nie |
| `dbt compile -s dim_orders` | Renderuje Jinja do czystego SQL w `target/compiled/` | widać wygenerowane kolumny per dział i wklejone CTE `first_order_created` | tak |
| `dbt show -s dim_orders --limit 10` | Wykonuje SELECT modelu i pokazuje wynik, bez zapisu tabeli | podgląd martu przed buildem | tak |
| `dbt seed` | Ładuje CSV z `seeds/` do tabel | `seed_distribution_centers_new` (2 wiersze) | tak |
| `dbt snapshot` | Porównuje źródło z historią i dopisuje zmiany (SCD2). Bez `-s` uruchamia **każdy** blok `{% snapshot %}` z `snapshots/` (liczy się nazwa bloku, nie pliku) | `snapshot__distribution_centers` w `snapshots_project` - jedyny snapshot w projekcie; czyta źródło `distribution_centers`, nie seed | tak |
| `dbt run -s stg_ecommerce__orders` | Buduje modele (tabele, widoki, incremental), **bez testów** | jedna tabela staging | tak |
| `dbt run -s stg_ecommerce__events --full-refresh` | Buduje incremental od zera, ignorując istniejący stan | po zmianie logiki filtra albo kolumn eventów | tak |
| `dbt test -s stg_ecommerce__orders` | Uruchamia testy na zbudowanych tabelach | 17 testów, w tym `relationships` z innych modeli wskazujące na zamówienia | tak |
| `dbt build -s +dim_orders` | run + test w kolejności DAG-a, testy **zaraz po** każdym modelu. Seed i snapshot tylko wtedy, gdy są przodkami wybranego węzła - tu nie są | cała gałąź martu (bez seeda i snapshotu); nieudany test `error` zatrzymuje modele zależne | tak |
| `dbt source freshness` | Sprawdza świeżość źródeł (`error_after`) | tylko `events` ma zdefiniowaną świeżość; kod wyjścia 1 = dane za stare | tak |
| `dbt retry` | Powtarza tylko węzły, które padły w ostatnim przebiegu | po awarii nie trzeba budować wszystkiego od nowa | tak |
| `dbt docs generate` + `dbt docs serve` | Buduje i serwuje dokumentację z lineage i opisami | opisy z `.yml` i `doc('status')` w przeglądarce | tak (katalog) |
| `dbt run-operation generate_base_model --args '{...}'` | Wywołuje makro ręcznie | szkielet nowego modelu staging dla tabeli źródłowej | tak |
| `dbt clean` | Usuwa `target/` i `dbt_packages/` | reset artefaktów po dziwnych błędach kompilacji | nie |

### Selektory (`-s`)

| Zapis | Znaczenie | Przykład z tego projektu |
|---|---|---|
| `model` | tylko ten węzeł | `-s dim_orders` |
| `+model` | węzeł i wszystko, od czego zależy | `-s +dim_orders` - staging, intermediate, mart |
| `model+` | węzeł i wszystko, co od niego zależy | `-s stg_ecommerce__orders+` - zamówienia, `first_order_created`, `dim_orders` |
| `path:...` | wszystko w folderze | `-s path:models/staging` |
| `--exclude` | wyklucza węzły | `-s path:models/staging --exclude stg_ecommerce__events` |

### Targety: dev i prod

Target to zestaw ustawień połączenia z `profiles.yml`. Domyślny jest `dev`; zmienia go `--target` albo zmienna `DBT_TARGET` (tak robi CI).

```bash
dbt build                              # dev - domyślny target
dbt build --target prod                # prod - jawnie, dla jednej komendy
DBT_TARGET=prod dbt build              # prod - przez zmienną środowiskową (CI)
```

| | dev | prod |
|---|---|---|
| Dataset modeli | `dw_dev` | `dw_prod` |
| Wygasanie tabel | po 1h (poza `stg_ecommerce__events`) | domyślne sandboxa (60 dni) |

Oba targety są w tym samym projekcie `dbt-bigquery-bq` i działają jako to samo konto `dbt-runner`, więc target rozdziela tylko dataset, nie uprawnienia. Realną granicą byłby osobny projekt GCP dla prod z osobnym kontem usługi - w projekcie do nauki świadomie pominięte.

### Kolejność pracy

**Dlaczego `build`, a nie `run` + `test`:** `dbt run` buduje wszystko, a dopiero potem `dbt test` sprawdza dane. Zły klucz w `stg_ecommerce__orders` trafia wtedy do `dim_orders`, zanim ktokolwiek to zauważy. `dbt build` testuje każdy model zaraz po zbudowaniu, a test na `error` zatrzymuje modele zależne.

**Zmiana modelu w dev** (np. edycja `int_ecommerce__order_items_products`):
1. `dbt parse` - czy YAML i graf są poprawne (sekundy, bez bazy).
2. `dbt compile -s int_ecommerce__order_items_products` - czy SQL wygląda tak, jak zakładasz.
3. `dbt show -s int_ecommerce__order_items_products --limit 10` - czy wynik ma sens.
4. `dbt build -s int_ecommerce__order_items_products+` - buduje model **i** `dim_orders` z testami. Model zależny też, bo kontrakt `dim_orders` wykryje zmianę kolumn dopiero przy jego budowie.

**Zmiana w `stg_ecommerce__events`** (model incremental):
1. `dbt build -s stg_ecommerce__events` - ścieżka incremental (MERGE ostatnich dni).
2. Zmiana logiki filtra albo usunięcie kolumny wymaga `--full-refresh`: `append_new_columns` nie usunie starej kolumny, a nowa logika nie przeliczy się na historii.

**Przed commitem / PR:**
1. `dbt build` na dev (całość albo `-s <zmieniony_model>+`). Zielony `dbt parse` nie wystarcza, bo nie widzi kolumn generowanych z danych.

**Przebieg produkcyjny** (orkiestracja, `--target prod`):
1. `dbt deps`
2. `dbt source freshness --target prod` - kod wyjścia 1 = stop, nie budujemy na starych danych.
3. `dbt build --target prod` - seed, snapshot, modele i testy w jednym przebiegu.
4. Po awarii: `dbt retry --target prod`.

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
| `pyproject.toml` | ręcznie | zależności bezpośrednie (tylko adapter `dbt-bigquery`) |
| `uv.lock` | `uv lock` / `uv add` | całe drzewo zależności: dokładne wersje + hashe plików |
| `.python-version` | ręcznie | wersja interpretera (3.11) |

Samo przypięcie adaptera nie wystarcza: dbt-core i kilkadziesiąt pakietów pod nim idą zakresami, więc dwie instalacje w odstępie miesięcy dają różne środowiska (w tym repo: dbt-core 1.12.4 → 1.12.5 bez żadnej zmiany w kodzie). Pakiety dbt mają swój lock (`package-lock.yml`), a `uv.lock` domyka tę samą lukę warstwę niżej. Nową zależność dodaje się przez `uv add <pakiet>`, a nie `pip install`: `uv sync` usuwa wszystko, czego nie ma w locku.

### 3. Konfiguracja połączenia

`profiles.yml` jest w repo - nie ma w nim sekretów (`method: oauth`, czyli ADC). Lokalnie ADC dla tego repo leży w osobnym katalogu konfiguracji gcloud, żeby nie nadpisać ADC innych projektów na tym samym komputerze; wskazuje go `GOOGLE_APPLICATION_CREDENTIALS` w `.env` (w `.gitignore`).

```bash
CLOUDSDK_CONFIG=~/.config/gcloud-dbt-bigquery gcloud auth application-default login --impersonate-service-account=$SA
echo "GOOGLE_APPLICATION_CREDENTIALS=$HOME/.config/gcloud-dbt-bigquery/application_default_credentials.json" > .env

uv run --env-file .env dbt deps
uv run --env-file .env dbt debug   # "All checks passed!" = połączenie jako dbt-runner działa
```

Bez `--env-file .env` dbt weźmie domyślne ADC komputera, czyli zadziała jako inna tożsamość albo nie połączy się wcale.

### 4. Pierwszy build

```bash
uv run --env-file .env dbt build                  # seed + snapshot + run + test w kolejności DAG-a
uv run --env-file .env dbt build -s +dim_orders   # albo tylko mart i wszystko, od czego zależy
```

`dbt build` sam ładuje seed i robi snapshot - osobne `dbt seed` / `dbt snapshot` nie są potrzebne. Pomija je tylko `dbt run`. Datasety (`dw_dev`, `snapshots_project`) dbt zakłada sam przed hookiem `on-run-start`, więc UDF `get_brand_name` powstaje już przy pierwszym przebiegu.

Świeżości źródeł `dbt build` nie sprawdza. Żeby nie budować na starych danych, odpal najpierw `dbt source freshness` - kod wyjścia 1 (przekroczone `error_after`) oznacza: nie odpalaj builda.

## Planowane rozszerzenie: model Kimballa (warstwa Gold)

**Status: do zrobienia w przyszłości** (patrz [TODO](#todo)). Dziś warstwa `marts` ma jeden model, `dim_orders`, który mimo przedrostka `dim_` jest faktem na ziarnie zamówienia (sumy sprzedaży, kosztu i zysku na zamówienie).

**Dlaczego Kimball, a nie jedna szeroka tabela (One Big Table).** Źródło jest relacyjne (zamówienia, pozycje zamówień, użytkownicy, produkty, centra dystrybucji), a te same wymiary obsługują kilka faktów — `dim_users` i `dim_date` łączą się z pozycjami zamówień, zamówieniami i zdarzeniami. Jedna szeroka tabela lepiej pasuje do strumienia zdarzeń, takiego jak eksport GA4, gdzie atrybuty i tak są zapisane w każdym zdarzeniu.

**Zakres:**
- fakty z jawnym, przetestowanym ziarnem: `fct_order_items` (wiersz = pozycja zamówienia), `fct_orders` (wiersz = zamówienie); test `unique` albo `dbt_utils.unique_combination_of_columns`;
- wymiary: `dim_users`, `dim_products`, `dim_date`, `dim_distribution_centers` (SCD2 z `snapshot__distribution_centers`), klucze zastępcze `dbt_utils.generate_surrogate_key`;
- `dim_orders` ma kontrakt, więc `fct_orders` wchodzi jako nowa wersja modelu, a stara zostaje do czasu migracji; kolumny `total_sold_*` przechodzą do atrybutu działu w `dim_products`;
- warstwy w osobnych datasetach (`+schema`), źródła `thelook_ecommerce` pełnią rolę Bronze bez kopiowania;
- model semantyczny z sekcji niżej opiera się po tej zmianie na `fct_orders`, nie na `dim_orders`.

## Planowane rozszerzenie: Semantic Layer (MetricFlow)

**Status: do zrobienia w przyszłości** (patrz [TODO](#todo)). W repo nie ma jeszcze modeli semantycznych ani metryk. Zakres: model semantyczny na `dim_orders` (time spine, encja zamówienia, wymiary czasu i statusu) i metryki: przychód, liczba zamówień, AOV, marża; konwersja wymaga drugiego modelu semantycznego na `stg_ecommerce__events`. Zgodność wersji sprawdzona 2026-10-24: `dbt-metricflow` 0.15.0 instaluje się bez zmiany wersji dbt-core 1.12 / dbt-bigquery 1.12.

**Czym jest model semantyczny.** Definicja metryk jako kod: YAML nad istniejącym modelem dbt (encje, wymiary, miary, metryki). SQL metryki pisze MetricFlow w chwili zapytania, nie człowiek. Przykład: `aov` = `revenue / orders` liczone na poziomie każdej grupy (`SUM / COUNT DISTINCT`), a nie jako średnia z dziennych średnich. Jedna definicja w repo, przegląd w PR, historia w gicie — zamiast osobnego calculated field w każdym dashboardzie.

**Co działa w dbt Core, a co wymaga dbt platform (dawniej dbt Cloud):**

| Funkcja | dbt Core + MetricFlow | dbt platform (Starter, Enterprise) |
|---|---|---|
| Definicje w YAML, walidacja, `mf query` w terminalu | ✅ (MetricFlow ≥ 0.209 na licencji Apache 2.0) | ✅ |
| Semantic Layer API (JDBC, GraphQL) dla narzędzi BI | ❌ | ✅ |
| Saved queries + exports (zapis metryk do tabel w BigQuery) | ❌ | ✅ |
| Narzędzia Semantic Layer w serwerze MCP dla LLM | ❌ | ✅ |

Bez dbt platform metryki istnieją tylko w repo i w terminalu — żadne BI ani LLM ich stamtąd nie odczyta.

**Które BI czytają metryki natywnie** (wg [listy integracji dbt](https://docs.getdbt.com/docs/cloud-integrations/avail-sl-integrations)): Tableau, Power BI, Google Sheets, Excel, Hex, Mode, Omni, Sigma (preview), Klipfolio PowerMetrics, Push.ai, Steep, Dot. Na liście **nie ma** Looker Studio ani Lookera (Looker ma własną warstwę semantyczną — LookML). Potrzebne: konto dbt platform Starter lub wyżej, skonfigurowany Semantic Layer i service token z uprawnieniem *Semantic Layer Only*. Konfiguracja w BI jest jednorazowa (połączenie), potem każda nowa metryka z repo pojawia się w BI po deployu. BI widzi przez to połączenie metryki i wymiary, nie surowe tabele.

**LLM a warstwa semantyczna.** Semantic Layer nie rozumie języka naturalnego — przyjmuje ustrukturyzowane zapytanie (`metrics`, `group_by`, `where`). Tekst na takie zapytanie tłumaczy LLM. Rekomendowana przez dbt ścieżka: LLM → [dbt MCP server](https://docs.getdbt.com/docs/dbt-ai/about-mcp) (narzędzia Semantic Layer) → MetricFlow → BigQuery. Nie sprawdzałem, czy funkcje AI wbudowane w BI (np. w Tableau) korzystają z metryk dbt, czy z własnego modelu danych BI.

**Co warstwa semantyczna daje przy LLM, a czego nie:**
- **Ogranicza halucynacje definicji.** LLM wybiera metrykę z katalogu zamiast pisać SQL od zera, więc nie wymyśli własnego „AOV” ani złego joina. Benchmark dbt Labs ([2026](https://docs.getdbt.com/blog/semantic-layer-vs-text-to-sql-2026), 11 pytań × 20 przebiegów): 98–100% poprawnych odpowiedzi przez Semantic Layer vs 84–90% przez text-to-SQL. Pytanie spoza modelu kończy się odmową, a nie błędną liczbą.
- **Nie chroni przed złą interpretacją pytania.** LLM nadal może wybrać niewłaściwą metrykę, wymiar albo filtr — deterministyczny jest SQL, nie rozumienie intencji.
- **To nie jest granica bezpieczeństwa.** Jeśli LLM lub BI ma równolegle zwykłe połączenie z BigQuery, może ominąć metryki i pisać SQL po tabelach. Granicą jest zakres tokenu (*Semantic Layer Only*) i IAM — ta sama zasada co przy [targetach dev/prod](#targety-dev-i-prod).

## Notatki (prywatne, tylko dla mnie)

Pełne notatki merytoryczne z pracy nad tym projektem (setup, warstwy modeli, testy, kontrakty, snapshoty, Jinja/makra) są w moim prywatnym repo wiedzy: [dbt-Kompletny-Przewodnik-BigQuery.md](https://github.com/pmackowka/knowledge-base/blob/main/wiki/Software/dbt/dbt-Kompletny-Przewodnik-BigQuery.md).

Ten link **działa tylko na moim koncie GitHub** — repo jest prywatne i takie zostanie. Dla każdego innego zwraca 404, to celowe, nie błąd.

## Pochodzenie projektu i licencja

Projekt powstał na kursie Udemy [2025 Mastering dbt (Data Build Tool) - From Beginner to Pro](https://www.udemy.com/course/mastering-dbt-data-build-tool-bootcamp/) (Jack Colsey) i jest jego mocno przerobioną wersją. Zmiany względem projektu kursu widać w historii commitów.

Własny kod i dokumentacja — [MIT](LICENSE). Fragmenty pochodzące z projektu kursu pozostają własnością autora kursu i podlegają warunkom Udemy; licencja MIT ich nie obejmuje.
