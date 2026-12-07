{# Gold: jeden wiersz = zamówienie, z sumami po jego produktach i dniami od pierwszego zamówienia klienta. Czasy: UTC oraz Europe/Warsaw. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s fct_orders --indirect-selection cautious #}
WITH order_item_measures AS (
	SELECT
		order_id,
		SUM(item_sale_price) AS total_sale_price,
		SUM(product_cost) AS total_product_cost,
		SUM(item_profit) AS total_profit,
		SUM(item_discount) AS total_discount,
		SUM(IF(product_department = 'Men', item_sale_price, 0)) AS total_sold_men,
		SUM(IF(product_department = 'Women', item_sale_price, 0)) AS total_sold_women

	FROM {{ ref('int_ecommerce__order_items_products') }}
	GROUP BY 1
)

SELECT
	-- Klucze (do dim_customers i dim_date)
	orders.order_id,  -- identyfikator zamówienia (np. 56989)
	orders.user_id,  -- identyfikator klienta (np. 45695)
	DATE(orders.created_at, 'Europe/Warsaw') AS order_date,  -- dzień zamówienia w Warszawie (np. 2026-10-17)

	-- Czas (UTC oraz Europe/Warsaw)
	orders.created_at AS order_created_at,  -- złożenie, UTC
	DATETIME(orders.created_at, 'Europe/Warsaw') AS order_created_at_local,  -- złożenie, Warszawa
	orders.shipped_at AS order_shipped_at,  -- wysyłka, UTC; NULL do wysłania
	DATETIME(orders.shipped_at, 'Europe/Warsaw') AS order_shipped_at_local,  -- wysyłka, Warszawa
	orders.delivered_at AS order_delivered_at,  -- doręczenie, UTC; NULL do doręczenia
	DATETIME(orders.delivered_at, 'Europe/Warsaw') AS order_delivered_at_local,  -- doręczenie, Warszawa
	orders.returned_at AS order_returned_at,  -- zwrot, UTC; tylko dla Returned
	DATETIME(orders.returned_at, 'Europe/Warsaw') AS order_returned_at_local,  -- zwrot, Warszawa

	-- Atrybuty
	orders.status AS order_status,  -- status zamówienia (np. Returned)
	orders.num_items_ordered,  -- liczba pozycji deklarowana przez źródło
	DATE_DIFF(DATE(orders.created_at, 'Europe/Warsaw'), DATE(first_order.first_order_created_at, 'Europe/Warsaw'), DAY) AS days_since_first_order,  -- dni od pierwszego zamówienia klienta (0 = pierwsze)

	-- Kwoty (suma po produktach zamówienia)
	ROUND(CAST(measures.total_sale_price AS NUMERIC), 2) AS total_sale_price,  -- sprzedaż
	ROUND(CAST(measures.total_product_cost AS NUMERIC), 2) AS total_product_cost,  -- bieżący koszt produktów
	ROUND(CAST(measures.total_profit AS NUMERIC), 2) AS total_profit,  -- sprzedaż minus koszt
	ROUND(CAST(measures.total_discount AS NUMERIC), 2) AS total_discount,  -- cena katalogowa minus sprzedaż
	ROUND(CAST(measures.total_sold_men AS NUMERIC), 2) AS total_sold_men,  -- sprzedaż produktów z działu Men
	ROUND(CAST(measures.total_sold_women AS NUMERIC), 2) AS total_sold_women  -- sprzedaż produktów z działu Women

FROM {{ ref('stg_ecommerce__orders') }} AS orders
LEFT JOIN order_item_measures AS measures
	ON orders.order_id = measures.order_id
LEFT JOIN {{ ref('int_ecommerce__first_order_created') }} AS first_order
	ON orders.user_id = first_order.user_id

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 20 kolumn, trzy pierwsze wiersze wg order_id. Czasy bez Z.
| kolumna                  | typ       | wiersz 1            | wiersz 2            | wiersz 3            |
|--------------------------|-----------|---------------------|---------------------|---------------------|
| order_id                 | INT64     | 1                   | 2                   | 3                   |
| user_id                  | INT64     | 1                   | 2                   | 3                   |
| order_date               | DATE      | 2021-02-14          | 2025-10-18          | 2024-10-27          |
| order_created_at         | TIMESTAMP | 2021-02-14 11:58:54 | 2025-10-18 15:28:40 | 2024-10-27 18:08:09 |
| order_created_at_local   | DATETIME  | 2021-02-14 12:58:54 | 2025-10-18 17:28:40 | 2024-10-27 19:08:09 |
| order_shipped_at         | TIMESTAMP | 2021-02-17 10:00:54 | NULL                | 2024-10-28 02:58:09 |
| order_shipped_at_local   | DATETIME  | 2021-02-17 11:00:54 | NULL                | 2024-10-28 03:58:09 |
| order_delivered_at       | TIMESTAMP | NULL                | NULL                | 2024-10-29 23:59:09 |
| order_delivered_at_local | DATETIME  | NULL                | NULL                | 2024-10-30 00:59:09 |
| order_returned_at        | TIMESTAMP | NULL                | NULL                | NULL                |
| order_returned_at_local  | DATETIME  | NULL                | NULL                | NULL                |
| order_status             | STRING    | Shipped             | Cancelled           | Complete            |
| num_items_ordered        | INT64     | 1                   | 1                   | 2                   |
| days_since_first_order   | INT64     | 0                   | 0                   | 0                   |
| total_sale_price         | NUMERIC   | 80.26               | 45.08               | 598.00              |
| total_product_cost       | NUMERIC   | 47.59               | 21.10               | 307.28              |
| total_profit             | NUMERIC   | 32.67               | 23.98               | 290.72              |
| total_discount           | NUMERIC   | 0.00                | 0.00                | 0.00                |
| total_sold_men           | NUMERIC   | 80.26               | 0.00                | 598.00              |
| total_sold_women         | NUMERIC   | 0.00                | 45.08               | 0.00                |
#}
