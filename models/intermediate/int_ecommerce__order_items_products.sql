{# Silver: jeden wiersz = jeden produkt w zamówieniu (zamówienie ma ich kilka), z danymi produktu, marżą (item_profit) i rabatem (item_discount). Czytają go fct_order_items i fct_orders. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s int_ecommerce__order_items_products --indirect-selection cautious #}
{# Widok, nie ephemeral: czytają go dwa fakty, a widok można odpytać w konsoli. Liczy się przy każdym zapytaniu, więc nie oszczędza obliczeń. #}
WITH products AS (
	SELECT
		product_id,
		department AS product_department,
		cost AS product_cost,
		retail_price AS product_retail_price

	FROM {{ ref('stg_ecommerce__products') }}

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

FROM {{ ref('stg_ecommerce__order_items') }} AS order_items
LEFT JOIN products ON order_items.product_id = products.product_id

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 10 kolumn, trzy pierwsze wiersze wg order_item_id. Czasy bez Z.
| kolumna              | typ     | wiersz 1           | wiersz 2           | wiersz 3          |
|----------------------|---------|--------------------|--------------------|-------------------|
| order_item_id        | INT64   | 1                  | 2                  | 3                 |
| order_id             | INT64   | 1                  | 2                  | 3                 |
| user_id              | INT64   | 1                  | 2                  | 3                 |
| product_id           | INT64   | 17714              | 945                | 19911             |
| item_sale_price      | FLOAT64 | 80.26000213623048  | 45.08000183105469  | 264.0             |
| product_department   | STRING  | Men                | Women              | Men               |
| product_cost         | FLOAT64 | 47.59418144378782  | 21.097440788415668 | 115.8959998190403 |
| product_retail_price | FLOAT64 | 80.26000213623048  | 45.08000183105469  | 264.0             |
| item_profit          | FLOAT64 | 32.665820692442665 | 23.98256104263902  | 148.1040001809597 |
| item_discount        | FLOAT64 | 0.0                | 0.0                | 0.0               |
#}
