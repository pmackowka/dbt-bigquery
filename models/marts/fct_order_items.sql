{# Gold: jeden wiersz = jeden produkt w zamówieniu. Klucze do wymiarów, data i czas zamówienia (UTC oraz Europe/Warsaw) i kwoty. Koszt jest bieżący z katalogu, nie z dnia sprzedaży. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s fct_order_items --indirect-selection cautious #}
SELECT
	-- Klucze (do dim_date, dim_customers, dim_products)
	items.order_item_id,  -- jeden unikalny produkt w zamówieniu (np. 82198)
	items.order_id,  -- identyfikator zamówienia (np. 56989)
	items.user_id,  -- identyfikator klienta (np. 45695)
	items.product_id,  -- identyfikator produktu (np. 14030)
	DATE(orders.created_at, 'Europe/Warsaw') AS order_date,  -- dzień zamówienia w Warszawie (np. 2026-10-17)

	-- Zamówienie
	orders.created_at AS order_created_at,  -- moment zamówienia, UTC (np. 2026-10-17 21:07:56)
	DATETIME(orders.created_at, 'Europe/Warsaw') AS order_created_at_local,  -- to samo w Warszawie (np. 2026-10-17 23:07:56)
	orders.status AS order_status,  -- status zamówienia (np. Returned)

	-- Kwoty
	ROUND(CAST(items.item_sale_price AS NUMERIC), 2) AS item_sale_price,  -- cena sprzedaży (np. 39.95)
	ROUND(CAST(items.product_cost AS NUMERIC), 2) AS product_cost,  -- bieżący koszt produktu (np. 17.26)
	ROUND(CAST(items.item_profit AS NUMERIC), 2) AS item_profit,  -- sprzedaż minus koszt (np. 22.69)
	ROUND(CAST(items.item_discount AS NUMERIC), 2) AS item_discount  -- cena katalogowa minus sprzedaż (np. 0.00)

FROM {{ ref('int_ecommerce__order_items_products') }} AS items
LEFT JOIN {{ ref('stg_ecommerce__orders') }} AS orders
	ON items.order_id = orders.order_id
