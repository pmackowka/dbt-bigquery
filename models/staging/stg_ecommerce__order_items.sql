{# Silver: jeden wiersz = jeden produkt w zamówieniu. id ze źródła dostaje nazwę order_item_id - jak klucz obcy w innych modelach. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s stg_ecommerce__order_items --indirect-selection cautious #}
WITH source AS (
	SELECT *
	FROM {{ source('thelook_ecommerce', 'order_items') }}
)

SELECT
	-- Klucze
	id AS order_item_id,  -- jeden unikalny produkt w zamówieniu (np. 82198)
	order_id,  -- identyfikator zamówienia (np. 56685)
	user_id,  -- identyfikator klienta (np. 45647)
	product_id,  -- identyfikator produktu (np. 18733)

	-- Kwoty
	sale_price AS item_sale_price

FROM source

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 5 kolumn, trzy pierwsze wiersze wg order_item_id. Czasy bez Z.
| kolumna         | typ     | wiersz 1          | wiersz 2          | wiersz 3 |
|-----------------|---------|-------------------|-------------------|----------|
| order_item_id   | INT64   | 1                 | 2                 | 3        |
| order_id        | INT64   | 1                 | 2                 | 3        |
| user_id         | INT64   | 1                 | 2                 | 3        |
| product_id      | INT64   | 17714             | 945               | 19911    |
| item_sale_price | FLOAT64 | 80.26000213623048 | 45.08000183105469 | 264.0    |
#}
