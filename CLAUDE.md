# CLAUDE.md — dbt-bigquery

## Plan rozbudowy (kolejność ustalona 2026-11-30)

Projekt przechodzimy od zera, w kolejności zależności, tak jakby powstawał dziś. Poprawki z code review (Claude + Codex, 2026-11-30) wchodzą przy pliku, którego dotyczą.

1. [ ] Środowisko: projekt sandbox, ADC z podszywaniem się pod konto usługi, `profiles.yml`, `dbt_project.yml`.
2. [ ] Bronze: `sources` dla `thelook_ecommerce`.
3. [ ] Silver: staging (jeden model na tabelę źródłową + YAML z testami), potem intermediate.
4. [ ] Gold: gwiazda Kimballa (`fct_orders`, `fct_order_items`, wspólne wymiary) zamiast `dim_orders` — README, sekcja „Planowane rozszerzenie: model Kimballa”.
5. [ ] Seed i snapshot (snapshot w sandboxie tylko pierwszy przebieg).
6. [ ] Warstwa semantyczna (MetricFlow) w YAML, odpytywana lokalnie przez CLI `mf` (bez płatnego dbt platform) — README, sekcja „Planowane rozszerzenie: Semantic Layer”.
7. [ ] GitHub Actions: `ci.yml` (PR) i `pipeline.yml` (main) z Workload Identity Federation.
8. [ ] Ten sam przebieg w Airflow lokalnie w Dockerze (do nauki).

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

`dbt compile`/`dbt build` wymagają żywej bazy — `dim_orders.sql` używa `dbt_utils.get_column_values()`, które odpytuje BigQuery o listę działów w czasie kompilacji. `dbt parse` tego nie złapie.

## Struktura

```
models/staging/       stg_ecommerce__*     — jeden model na tabelę źródłową
models/intermediate/  int_ecommerce__*     — joiny i agregacje pośrednie
models/marts/         dim_orders           — finalna tabela biznesowa
seeds/                                     — dane z CSV
snapshots/             scd2                — SCD2 dla distribution_centers
tests/                                     — singular + generic (własny test primary_key)
macros/                                    — Jinja, w tym UDF-y z hooka on-run-start
analyses/                                  — SQL eksploracyjny, tylko dbt compile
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

- Kod i nazwy po angielsku, komentarze po polsku. Komentarz zostaje tylko wtedy, gdy tłumaczy nieoczywistą decyzję (dlaczego tak, a nie inaczej); opis tego, co robi funkcja dbt albo BigQuery, wycinać — to jest w dokumentacji.
- `profiles.yml` jest w repo, bo nie ma sekretów (ADC). `.env` i `.user.yml` nigdy nie trafiają do repo.
- Repo jest (lub docelowo będzie) publiczne jako portfolio reskillingu — przy każdej zmianie sprawdzać, czy nie wchodzą dane wrażliwe (klucze, nazwy klientów, ID projektów GCP).
- Nazwa kursu i platformy szkoleniowej tylko w sekcji README „Pochodzenie projektu i licencja” (atrybucja). W kodzie i pozostałej dokumentacji neutralnie: „projekt szkoleniowy”, „materiał źródłowy”, „projekt referencyjny”. Bez udawania wdrożenia produkcyjnego czy pracy dla klienta.
- Commity: prefiks Conventional Commits (`feat:`, `fix:`, `docs:`, `refactor:`, `test:`, `ci:`, `build:`, `chore:`, `perf:`, `revert:`) + opis po polsku w trybie rozkazującym, ≤ 72 znaki, bezpośrednio na `main`, bez stopek Claude'a.

## Tryb pracy krok po kroku

1. Jeden krok = jeden plik. Wyjątek: zmiana, która nie działa bez drugiego pliku (np. kolumna w modelu i jej opis w YAML) — wtedy nazwij oba pliki w podsumowaniu. Proponuj tylko jeden następny krok.
2. Zmianę zapisuj od razu w plikach i zostaw niezacommitowaną — Piotr przegląda ją w Cursorze jako „Modified”.
3. W terminalu podsumowanie w krótkich punktach: **co, po co, dlaczego** (do powtórki przed rozmową), wynik `dbt build` i weryfikacja „na czerwono” (na chwilę psujesz model albo dane testu, pokazujesz padający test, przywracasz). Bez wklejania kodu.
4. Przy każdym kroku podaj komendy, które Piotr wpisałby sam w terminalu bez Claude Code (np. `uv run --env-file .env dbt build -s stg_ecommerce__orders`, `dbt test -s ...`, `dbt show -s ... --limit 10`) — z jednym zdaniem, co sprawdza każda. Piotr uczy się przez samodzielne wykonanie, więc komendy są częścią kroku, nie dodatkiem. Podgląd danych: `dbt show ... --output json` (tabela tekstowa obcina kolumny do szerokości terminala). Krok z modelem kończy się czystym SQL-em BigQuery (wynik `dbt compile`) na samym dole, pod linią z „Dalej” — do wklejenia w konsolę BigQuery.
5. „Dalej” = Piotr przejrzał zmianę. Najpierw commit + push tej jednej zmiany, potem następny krok. Nie zbieraj kilku zmian w jeden push.
6. Przed commitem: grep staged diffu po `~/.config/git/forbidden-patterns.txt`; autor `git -c user.name=Piotr -c user.email=pmackowka@gmail.com`.
