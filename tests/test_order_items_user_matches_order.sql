{# Singular: klient przypisany do pozycji zamówienia ma być tym samym, który złożył zamówienie. Zwraca pozycje z rozjazdem, więc test przechodzi, gdy nic nie zwróci. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt test -s test_order_items_user_matches_order #}
{{
	config(severity='error')
}}

SELECT
	items.order_item_id,
	items.order_id,
	items.user_id AS item_user_id,
	orders.user_id AS order_user_id

FROM {{ ref('stg_ecommerce__order_items') }} AS items
LEFT JOIN {{ ref('stg_ecommerce__orders') }} AS orders USING (order_id)
WHERE items.user_id IS DISTINCT FROM orders.user_id -- to operator „różne od”, który działa poprawnie także dla NULL
