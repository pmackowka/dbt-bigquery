{# Silver: jeden wiersz = jeden klient z datą jego pierwszego zamówienia. Czyta go dim_orders (days_since_first_order). #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s int_ecommerce__first_order_created --indirect-selection cautious #}
{# Ephemeral: używany w jednym miejscu, więc dbt wkleja go jako CTE do dim_orders. Nie ma go w BigQuery, więc nie odpytasz go w konsoli. #}
{{
	config(materialized='ephemeral')
}}

SELECT
	user_id,  -- identyfikator klienta (np. 45647)
	MIN(created_at) AS first_order_created_at

FROM {{ ref('stg_ecommerce__orders') }}
GROUP BY 1
