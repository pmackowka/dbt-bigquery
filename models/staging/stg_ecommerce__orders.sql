{# Silver: jeden wiersz = zamówienie. Tylko nazwy i wybór kolumn - bez złączeń i logiki biznesowej. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s stg_ecommerce__orders --indirect-selection cautious #}
WITH source AS (
	SELECT *
	FROM {{ source('thelook_ecommerce', 'orders') }}
)

SELECT
	-- Klucze
	order_id,  -- identyfikator zamówienia (np. 56685)
	user_id,  -- identyfikator klienta (np. 45647)

	-- Czas (TIMESTAMP w UTC)
	created_at,
	shipped_at,
	delivered_at,
	returned_at,

	-- Atrybuty
	status,
	num_of_item AS num_items_ordered

FROM source

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 8 kolumn, trzy pierwsze wiersze wg order_id. Czasy bez Z.
| kolumna           | typ       | wiersz 1            | wiersz 2            | wiersz 3            |
|-------------------|-----------|---------------------|---------------------|---------------------|
| order_id          | INT64     | 1                   | 2                   | 3                   |
| user_id           | INT64     | 1                   | 2                   | 3                   |
| created_at        | TIMESTAMP | 2021-02-14 11:58:54 | 2025-10-18 15:28:40 | 2024-10-27 18:08:09 |
| shipped_at        | TIMESTAMP | 2021-02-17 10:00:54 | NULL                | 2024-10-28 02:58:09 |
| delivered_at      | TIMESTAMP | NULL                | NULL                | 2024-10-29 23:59:09 |
| returned_at       | TIMESTAMP | NULL                | NULL                | NULL                |
| status            | STRING    | Shipped             | Cancelled           | Complete            |
| num_items_ordered | INT64     | 1                   | 1                   | 2                   |
#}
