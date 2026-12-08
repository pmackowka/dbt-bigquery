{# Silver: jeden wiersz = jeden produkt w zamówieniu (zamówienie ma ich kilka), z danymi produktu, marżą (item_profit) i rabatem (item_discount). Czytają go fct_order_items i fct_orders. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s int_ecommerce__order_items_products --indirect-selection cautious #}
{# Widok, nie ephemeral: czytają go dwa fakty, a widok można odpytać w konsoli. Liczy się przy każdym zapytaniu, więc nie oszczędza obliczeń. #}
{# Kwoty: FLOAT64 ze źródła zamieniany tu na NUMERIC i zaokrąglany raz, żeby oba fakty sumowały te same grosze. #}
WITH products AS (
	SELECT
		product_id,
		department AS product_department,
		ROUND(CAST(cost AS NUMERIC), 2) AS product_cost,
		ROUND(CAST(retail_price AS NUMERIC), 2) AS product_retail_price

	FROM {{ ref('stg_ecommerce__products') }}

),

order_items AS (
	SELECT
		order_item_id,
		order_id,
		user_id,
		product_id,
		ROUND(CAST(item_sale_price AS NUMERIC), 2) AS item_sale_price

	FROM {{ ref('stg_ecommerce__order_items') }}

)

SELECT

	-- Klucze
	order_items.order_item_id,  -- jeden unikalny produkt w zamówieniu (np. 82198)
	order_items.order_id,  -- identyfikator zamówienia (np. 56685)
	order_items.user_id,  -- identyfikator klienta (np. 45647)
	order_items.product_id,  -- identyfikator produktu (np. 18733)

	-- Z order_items
	order_items.item_sale_price,

	-- Z products (bieżący koszt i cena)
	products.product_department,
	products.product_cost,
	products.product_retail_price,

	-- Wyliczenia na jednej pozycji
	order_items.item_sale_price - products.product_cost AS item_profit,
	products.product_retail_price - order_items.item_sale_price AS item_discount

FROM order_items
LEFT JOIN products ON order_items.product_id = products.product_id

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 10 kolumn, trzy pierwsze wiersze wg order_item_id. Czasy bez Z.
| kolumna              | typ     | wiersz 1 | wiersz 2 | wiersz 3 |
|----------------------|---------|----------|----------|----------|
| order_item_id        | INT64   | 1        | 2        | 3        |
| order_id             | INT64   | 1        | 1        | 2        |
| user_id              | INT64   | 2        | 2        | 2        |
| product_id           | INT64   | 24521    | 17910    | 17985    |
| item_sale_price      | NUMERIC | 21.00    | 45.00    | 40.52    |
| product_department   | STRING  | Men      | Men      | Men      |
| product_cost         | NUMERIC | 13.31    | 26.55    | 21.52    |
| product_retail_price | NUMERIC | 21.00    | 45.00    | 40.52    |
| item_profit          | NUMERIC | 7.69     | 18.45    | 19.00    |
| item_discount        | NUMERIC | 0.00     | 0.00     | 0.00     |
#}
