{# Gold: jeden wiersz = dzień kalendarzowy w Europe/Warsaw (fakty wyliczają datę z DATE(created_at, 'Europe/Warsaw')). Koniec o 7 dni po dziś, bo order_items ma daty do 3 dni w przód. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s dim_date --indirect-selection cautious #}
WITH days AS (
	SELECT date_day
	FROM UNNEST(GENERATE_DATE_ARRAY(DATE '2019-01-01', DATE_ADD(CURRENT_DATE('Europe/Warsaw'), INTERVAL 7 DAY))) AS date_day
)

SELECT
	-- Klucz
	date_day,  -- dzień kalendarzowy (np. 2024-03-15)

	-- Atrybuty
	EXTRACT(YEAR FROM date_day) AS year,  -- rok (np. 2024)
	EXTRACT(MONTH FROM date_day) AS month,  -- miesiąc 1-12 (np. 3)
	EXTRACT(ISOWEEK FROM date_day) AS iso_week,  -- tydzień ISO od poniedziałku (np. 11)
	EXTRACT(ISOYEAR FROM date_day) AS iso_year,  -- rok ISO, do pary z iso_week (np. 2024; 2024-12-30 to już 2025)
	CAST(FORMAT_DATE('%u', date_day) AS INT64) AS iso_day_of_week,  -- 1 = poniedziałek, 7 = niedziela (np. 5)
	{{ is_weekend('date_day') }} AS is_weekend  -- sobota lub niedziela (np. FALSE)

FROM days

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 7 kolumn, trzy pierwsze wiersze wg date_day. Czasy bez Z.
| kolumna         | typ   | wiersz 1   | wiersz 2   | wiersz 3   |
|-----------------|-------|------------|------------|------------|
| date_day        | DATE  | 2019-01-01 | 2019-01-02 | 2019-01-03 |
| year            | INT64 | 2019       | 2019       | 2019       |
| month           | INT64 | 1          | 1          | 1          |
| iso_week        | INT64 | 1          | 1          | 1          |
| iso_year        | INT64 | 2019       | 2019       | 2019       |
| iso_day_of_week | INT64 | 2          | 3          | 4          |
| is_weekend      | BOOL  | FALSE      | FALSE      | FALSE      |
#}
