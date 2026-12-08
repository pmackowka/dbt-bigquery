{# Singular: kwoty zamówienia w fct_orders mają się równać sumie jego pozycji w fct_order_items. Zwraca zamówienia z rozjazdem. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s fct_orders fct_order_items test_order_facts_reconcile #}
{{
	config(severity='error')
}}

WITH items AS (
	SELECT
		order_id,
		SUM(item_sale_price) AS total_sale_price,
		SUM(product_cost) AS total_product_cost,
		SUM(item_profit) AS total_profit,
		SUM(item_discount) AS total_discount

	FROM {{ ref('fct_order_items') }}
	GROUP BY 1
)

SELECT
	orders.order_id

FROM {{ ref('fct_orders') }} AS orders
FULL OUTER JOIN items USING (order_id)
WHERE
	orders.total_sale_price IS DISTINCT FROM items.total_sale_price
	OR orders.total_product_cost IS DISTINCT FROM items.total_product_cost
	OR orders.total_profit IS DISTINCT FROM items.total_profit
	OR orders.total_discount IS DISTINCT FROM items.total_discount
