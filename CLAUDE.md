# CLAUDE.md — dbt-bigquery

## Plan rozbudowy (kolejność ustalona 2026-11-30)

Projekt przechodzimy od zera, w kolejności zależności, tak jakby powstawał dziś. Poprawki z code review (Claude + Codex, 2026-11-30) wchodzą przy pliku, którego dotyczą.

1. [x] Środowisko: projekt sandbox, ADC z podszywaniem się pod konto usługi, `profiles.yml`, `dbt_project.yml`.
2. [x] Bronze: `sources` dla `thelook_ecommerce`.
3. [x] Silver: staging (jeden model na tabelę źródłową + YAML z testami), potem intermediate.
4. [x] Gold: gwiazda Kimballa (`fct_orders`, `fct_order_items`, wspólne wymiary) zamiast `dim_orders`, z kontraktami na modelach gold — README, sekcja „Warstwa gold”.
5. [x] Seed i snapshot (snapshot w sandboxie tylko pierwszy przebieg).
6. [x] Warstwa semantyczna (MetricFlow) w YAML, odpytywana lokalnie przez CLI `mf` (bez płatnego dbt platform) — README, sekcja „Warstwa semantyczna”. Wzorzec jak w `api-ingestion-lab` (`_marts__models.yml`: `time_spine` na `dim_date`, `semantic_model` i `metrics` pod modelem, osobno `_marts__saved_queries.yml`); blok semantyczny dodajemy zaraz po YAML każdego modelu gold, nie na końcu.
7. [x] GitHub Actions: `ci.yml` (PR) i `pipeline.yml` (main) z Workload Identity Federation.
8. [x] Ten sam przebieg w Airflow lokalnie w Dockerze (do nauki).
   - Przy punktach 7–8, razem z Piotrem: wzorce z materiału referencyjnego z poprzedniego projektu (poza repo) napisać od zera na publicznych danych — sensory gotowości danych z retry, TaskGroupy i zależności jako graf, anonimizacja jako zadanie w grafie, ponawialne przeliczenie jednego dnia (idempotencja), analiza przeżycia kohort z cenzurowaniem. Wymagania: sensor zamiast czekania na sztywno, wspólny kod DAG-ów, środowisko i daty z konfiguracji, testy danych i CI. Sandbox nie obsługuje DML, więc idempotencja nie może opierać się na DELETE.
9. [x] Dokumentacja dbt na GitHub Pages: `.github/workflows/dbt-docs.yml` (`dbt docs generate --target prod --output-dir site`, bez dostępu do GCP) → https://pmackowka.github.io/dbt-bigquery/. W dbt 2.0 wynik to katalog (`index.html`, `assets/`, `info_schema/`), nie `static_index.html`; wzorzec z `api-ingestion-lab`.

## Warstwy danych (architektura medalionowa)

| Warstwa | Gdzie | Prefiks | Materializacja | Co robi |
|---|---|---|---|---|
| Bronze | `sources` w YAML → `bigquery-public-data.thelook_ecommerce` | — | brak (nie kopiujemy) | surowe dane źródła; publiczny dataset pełni rolę bronze |
| Silver | `models/staging/` | `stg_` | widok | jeden model na tabelę źródłową: nazwy, typy, bez złączeń |
| Silver | `models/intermediate/` | `int_` | widok / ephemeral | złączenia i przeliczenia, których nie czyta raport |
| Gold | `models/marts/` | `dim_`, `fct_` | tabela | gwiazda Kimballa: wspólne wymiary i fakty |

Silver jako widok, bo w sandboxie widok nie zużywa limitu 10 GiB storage.

Wzorzec do przeniesienia: `~/Documents/dev/api-ingestion-lab` (dbt w `model/`, `ci.yml`, `pipeline.yml`, `airflow/`, `docs/orkiestracja.md`) — tylko do odczytu, nic tam nie zmieniać.

Projekt dbt Core (BigQuery) zbudowany na bazie projektu szkoleniowego, rozszerzony o własne dodatki. Dataset źródłowy: `bigquery-public-data.thelook_ecommerce`. Pełny opis i lista własnych rozszerzeń ponad materiał źródłowy → [README.md](README.md).

## Setup i komendy

```bash
uv sync && source .venv/bin/activate     # środowisko 1:1 z uv.lock; alternatywa bez aktywacji: uv run dbt ...

# profiles.yml w repo (method: oauth, bez sekretów); ADC tego repo w ~/.config/gcloud-dbt-bigquery, wskazane w .env
uv run --env-file .env dbt deps
uv run --env-file .env dbt parse         # weryfikacja bez połączenia z BigQuery
uv run --env-file .env dbt build         # seed + snapshot + run + test, wymaga żywego połączenia
```

Python przez uv: zależności bezpośrednie w `pyproject.toml`, pełny lock z hashami w `uv.lock`, interpreter w `.python-version`. Nowy pakiet → `uv add <pakiet>` (nie `pip install` — `uv sync` usuwa wszystko spoza locka). `uv.lock` nie edytować ręcznie.

## Struktura

```
models/staging/       stg_ecommerce__*     — jeden model na tabelę źródłową
models/intermediate/  int_ecommerce__*     — joiny i agregacje pośrednie
models/marts/         dim_*, fct_*         — gwiazda Kimballa
seeds/                                     — dane z CSV
snapshots/             scd2                — SCD2 dla distribution_centers
tests/                                     — testy singular
functions/                                 — UDF-y BigQuery budowane przez dbt
macros/                                    — makra Jinja
analyses/                                  — SQL eksploracyjny, tylko dbt compile
airflow/                                   — docker-compose Airflow 3.4.0 i DAG pipeline (lokalnie)
.github/                                   — workflow ci, pipeline, dbt-docs; ruleset i CODEOWNERS
```

Nazwa projektu i profilu dbt: `dbt_bigquery_bq` — jak projekt GCP `dbt-bigquery-bq`, z podkreślnikami, bo dbt nie dopuszcza myślników. Samo `dbt_bigquery` odpada: koliduje z wewnętrznym pakietem makr adaptera dbt-bigquery, dbt parse rzuca wtedy hard error.

## Historia repo — ważne dla kontekstu

To repo powstało 2026-09 z podziału większego monorepo `pmackowka/dbt` (dwa projekty szkoleniowe dbt + kilka projektów firmowych). Siostrzane repo z drugiego projektu szkoleniowego (Snowflake, dataset Airbnb): [pmackowka/dbt-snowflake](https://github.com/pmackowka/dbt-snowflake), lokalnie `~/Documents/dev/dbt-snowflake`.

Historia gita jest **czysta od 2026-09-14** — stare monorepo z hasłami/danymi klientów w historii zostało usunięte z GitHuba, nie tylko z HEAD. Nie próbować "odzyskać" starszej historii tego repo, ona celowo nie istnieje na zdalnym.

Ten projekt istniał w dwóch równoległych wersjach (`project/` — praca własna, `answers/` — projekt referencyjny autora materiału). Obecna wersja to `project/` z 4 błędami naprawionymi na podstawie `answers/` (m.in. pętla Jinja po niezdefiniowanej zmiennej w `dim_orders.sql`, która po cichu gubiła kolumny). Szczegóły w commicie `c93a740`.

Notatki merytoryczne z pracy nad projektem (setup, warstwy modeli, governance, Jinja) są w osobnym repo wiedzy, nie tutaj — `knowledge-base/wiki/Software/dbt/dbt-Kompletny-Przewodnik-BigQuery.md`.

## Środowisko GCP

- Projekt `dbt-bigquery-bq` (konto usługi `dbt-runner`, role `bigquery.dataEditor` + `bigquery.jobUser`) tylko dla tego repo, **sandbox BigQuery bez billingu** (nie `api-ingestion-lab-bq` — limit 10 GiB i pula WIF byłyby wspólne). Konsekwencje:
  - brak DML (`MERGE`, `INSERT`, `UPDATE`, `DELETE`) — modele jako `table`/`view`, bez `incremental`; snapshot przeżywa tylko pierwszy przebieg;
  - tabele i partycje wygasają po 60 dniach — partycja z datą starszą niż 60 dni prawdopodobnie wygasa od razu (do sprawdzenia przy pierwszym buildzie);
  - 10 GiB storage na całe życie projektu (usunięcie danych nie zwraca limitu) — CI ma budować z `--empty`.
- Lokalizacja datasetów: **US**, bo tam leży `bigquery-public-data.thelook_ecommerce`.

## Konwencje

- **Nic z pamięci:** zdanie o działaniu dbt, BigQuery, MetricFlow, GitHuba czy Airflow (w czacie, komentarzu SQL, YAML, README) najpierw potwierdź przez Context7 (`resolve-library-id` → `query-docs`) albo uruchomieniem, potem napisz je z linkiem albo wynikiem. Powód: fałszywy komentarz „widok liczy się raz” trafił do commita (2026-12-08).
- Kod i nazwy po angielsku, komentarze po polsku. Komentarz zostaje tylko wtedy, gdy tłumaczy nieoczywistą decyzję (dlaczego tak, a nie inaczej); opis tego, co robi funkcja dbt albo BigQuery, wycinać — to jest w dokumentacji.
- YAML (`sources`, modele, seedy) jak w `api-ingestion-lab`: bez nagłówków i komentarzy opisowych; jedyne komentarze to pierwsza linia z komendą uruchomieniową (`# Uruchomienie: …`, w `.md` jako `{# … #}`), krótka notatka po prawej stronie trudnych parametrów (`access`, `contract`, `time_spine`) oraz linia nad każdym testem z jego typem (`# generic wbudowany`, `# generic z paczki`, `# generic własny`, później `# warstwa semantyczna`), bez powodu po dwukropku; nad blokiem kontraktu `# kontrakt`. Wiedza z dłuższych komentarzy idzie do README.
- `profiles.yml` jest w repo, bo nie ma sekretów (ADC). `.env` i `.user.yml` nigdy nie trafiają do repo.
- Repo jest (lub docelowo będzie) publiczne jako portfolio reskillingu — przy każdej zmianie sprawdzać, czy nie wchodzą dane wrażliwe (klucze, nazwy klientów, ID projektów GCP).
- Nazwa kursu i platformy szkoleniowej tylko w sekcji README „Pochodzenie projektu i licencja” (atrybucja). W kodzie i pozostałej dokumentacji neutralnie: „projekt szkoleniowy”, „materiał źródłowy”, „projekt referencyjny”. Bez udawania wdrożenia produkcyjnego czy pracy dla klienta.
- Commity: prefiks Conventional Commits (`feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `ci:`, `build:`, `chore:`, `perf:`, `revert:`) + opis po polsku w trybie rozkazującym, ≤ 72 znaki, bezpośrednio na `main`, bez stopek Claude'a.
- `main` chroni ruleset `.github/ruleset-main.json` (PR + zatwierdzenie); właściciel ma bypass, więc „Bypassed rule violations” przy `git push` jest oczekiwane. Po zmianie pliku trzeba go wysłać do GitHuba (`gh api … rulesets/<id> --method PUT --input`).

## Tryb pracy krok po kroku

1. Jeden krok = jeden plik. Wyjątek: zmiana, która nie działa bez drugiego pliku (np. kolumna w modelu i jej opis w YAML) — wtedy nazwij oba pliki w podsumowaniu. Proponuj tylko jeden następny krok.
2. Zmianę zapisuj od razu w plikach i zostaw niezacommitowaną — Piotr przegląda ją w Cursorze jako „Modified”.
3. Weryfikacja „na czerwono” przy każdym kroku: na chwilę psujesz model albo dane testu, pokazujesz padający test, przywracasz. Bez wklejania kodu.
4. Komendy w odpowiedzi: dbt zawsze przez `uv run --env-file .env dbt ...`; podgląd danych `dbt show ... --output json` (tabela tekstowa obcina kolumny do szerokości terminala). Bez bloku SQL w odpowiedzi: w krokach z modelem albo testem pierwsza komenda drukuje SQL dla BigQuery (`dbt compile -s <węzeł> --indirect-selection empty -q && cat target/compiled/dbt_bigquery_bq/<ścieżka modelu>` — w dbt 2.0 `-q` wycisza też SQL). Ostatnia komenda na liście to zawsze `cd /Users/p/Documents/dev/dbt-bigquery && git diff <pliki kroku>` do skopiowania. Odpowiedź w kroku maks. ~200 słów (decyzja Piotra 2026-12-01).
5. „Dalej” = Piotr przejrzał zmianę. Najpierw commit + push tej jednej zmiany, potem następny krok. Nie zbieraj kilku zmian w jeden push.
6. Przed commitem: grep staged diffu po `~/.config/git/forbidden-patterns.txt`; autor `git -c user.name=Piotr -c user.email=pmackowka@gmail.com`.

### Format odpowiedzi w kroku pracy

Wspólny dla `api-ingestion-lab` i `dbt-bigquery` (uzgodniony 2026-11-30) — zmiana tylko w obu repo naraz.

```
<Wynik kroku w jednym zdaniu, z liczbami>. Commit `<hash>` (`<plik>`) jest wypchnięty.

**Krok: <etap> — `<ścieżka/pliku>`** (niezacommitowany[; drugi plik, jeśli jeden bez drugiego nie działa])
- **Co:** <jedno zdanie: co powstało albo się zmieniło>
- **Po co:** <jedno zdanie: jaki problem rozwiązuje>
- **Dlaczego <decyzja>:** <po jednym punkcie na każdą nieoczywistą decyzję albo poprawkę>
- **Weryfikacja:** <wynik z liczbami>. Na czerwono: <co zepsułem → co padło>, potem przywróciłem.

**Komendy do tego kroku:**
- `cd /Users/p/Documents/dev/<repo>[/<podfolder>] && <komenda>`: <co sprawdza, jedno zdanie>.

Sprawdź: diff w Cursorze; po „Dalej” commit `<prefiks>: <opis po polsku>`, potem `<następny krok>`.
```

- Kolejność sekcji stała: wynik + commit → krok (co / po co / dlaczego / weryfikacja) → komendy → „Sprawdź: …”. Blok specyficzny dla repo (np. SQL z `dbt compile` w `dbt-bigquery`) — tylko pod linią „Sprawdź”.
- Punkty: pogrubiona etykieta + dwukropek + jedno zdanie (~20 słów); bez nagłówków `#` i akapitów spinających.
- Komendy: 2–4, takie, które Piotr wpisze sam bez Claude Code; każda zaczyna się od `cd` z pełną ścieżką, bo Piotr bywa w różnych katalogach.
- Gdy nie ma commita (pierwszy krok, odpowiedź bez zmiany w repo) — pierwsza linia to sam wynik.
- Długość: zwykle 150–250 słów. Pytanie zamknięte → pierwsze słowo „Tak”/„Nie”, maks. 3 punkty, bez szablonu kroku.
- Pytania do Piotra w sprawach wspólnych dla obu repo zadaje sesja `api-ingestion-lab` (tryb pytań); odpowiedzi przekazuje do `dbt-bigquery` przez Herdr.
