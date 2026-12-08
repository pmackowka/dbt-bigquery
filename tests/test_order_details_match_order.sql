{# Singular: liczba produktów w order_items ma się zgadzać z num_items_ordered w orders. Zwraca wiersze z rozjazdem, więc test przechodzi, gdy nic nie zwróci. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt test -s test_order_details_match_order #}
{{
	config(severity='error')
}}

WITH order_details AS (
	SELECT
		order_id,  -- identyfikator zamówienia (np. 56685)
		COUNT(*) AS num_of_items_in_order

	FROM {{ ref('stg_ecommerce__order_items') }}
	GROUP BY 1
)

SELECT
	order_id,  -- z USING: wypełniony także, gdy brakuje jednej ze stron
	o.num_items_ordered,
	od.num_of_items_in_order

FROM {{ ref('stg_ecommerce__orders') }} AS o
FULL OUTER JOIN order_details AS od USING (order_id)
WHERE
	-- Zamówienie bez produktów albo produkty bez zamówienia
	o.order_id IS NULL
	OR od.order_id IS NULL
	-- Inna liczba produktów
	OR o.num_items_ordered IS DISTINCT FROM od.num_of_items_in_order
