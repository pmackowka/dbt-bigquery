{# Silver: jeden wiersz = jeden produkt w zamówieniu (zamówienie ma ich kilka), z danymi produktu, marżą (item_profit) i rabatem (item_discount). Czyta go dim_orders. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s int_ecommerce__order_items_products --indirect-selection cautious #}
{# Nie ephemeral: dim_orders pyta bazę o listę działów z tego modelu (dbt_utils.get_column_values), więc musi istnieć w BigQuery jako widok. #}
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