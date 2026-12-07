{# Gold: jeden wiersz = klient, z datą jego pierwszego zamówienia (NULL, gdy nic nie kupił). Bez danych osobowych. Czasy: UTC oraz Europe/Warsaw. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s dim_customers --indirect-selection cautious #}
SELECT
	-- Klucz
	us.user_id,  -- identyfikator klienta (np. 45647)

	-- Czas (UTC oraz Europe/Warsaw)
	us.created_at,  -- założenie konta, UTC (np. 2026-04-06 10:28:00)
	DATETIME(us.created_at, 'Europe/Warsaw') AS created_at_local,  -- to samo w Warszawie (np. 2026-04-06 12:28:00)
	fo.first_order_created_at,  -- pierwsze zamówienie, UTC (np. 2026-08-31 23:08:04)
	DATETIME(fo.first_order_created_at, 'Europe/Warsaw') AS first_order_created_at_local,  -- to samo w Warszawie (np. 2026-09-01 01:08:04)

	-- Atrybuty
	us.age,  -- wiek (np. 22)
	us.gender,  -- F albo M
	us.country,  -- kraj (np. United States)
	us.state,  -- stan lub region (np. California)
	NULLIF(us.city, 'null') AS city,  -- miasto (np. Pleasant Hill); źródło ma tekst 'null' zamiast pustej wartości
	us.traffic_source  -- kanał pozyskania (np. Search)

FROM {{ ref('stg_ecommerce__users') }} AS us
LEFT JOIN {{ ref('int_ecommerce__first_order_created') }} AS fo
	ON us.user_id = fo.user_id

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 11 kolumn, trzy pierwsze wiersze wg user_id. Czasy bez Z.
| kolumna                      | typ       | wiersz 1            | wiersz 2            | wiersz 3            |
|------------------------------|-----------|---------------------|---------------------|---------------------|
| user_id                      | INT64     | 1                   | 2                   | 3                   |
| created_at                   | TIMESTAMP | 2019-04-07 06:23:00 | 2019-06-30 10:30:00 | 2022-04-17 15:06:00 |
| created_at_local             | DATETIME  | 2019-04-07 08:23:00 | 2019-06-30 12:30:00 | 2022-04-17 17:06:00 |
| first_order_created_at       | TIMESTAMP | 2021-02-14 11:58:54 | 2025-10-18 15:28:40 | 2024-10-27 18:08:09 |
| first_order_created_at_local | DATETIME  | 2021-02-14 12:58:54 | 2025-10-18 17:28:40 | 2024-10-27 19:08:09 |
| age                          | INT64     | 12                  | 15                  | 25                  |
| gender                       | STRING    | M                   | F                   | M                   |
| country                      | STRING    | United States       | China               | Brasil              |
| state                        | STRING    | California          | Hubei               | Alagoas             |
| city                         | STRING    | Los Angeles         | Chengdu             | Maceió              |
| traffic_source               | STRING    | Search              | Search              | Email               |
#}
