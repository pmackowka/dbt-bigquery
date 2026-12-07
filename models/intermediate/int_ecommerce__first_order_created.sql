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

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 2 kolumny, trzy pierwsze wiersze wg user_id. Czasy bez Z.
| kolumna                | typ       | wiersz 1            | wiersz 2            | wiersz 3            |
|------------------------|-----------|---------------------|---------------------|---------------------|
| user_id                | INT64     | 1                   | 2                   | 3                   |
| first_order_created_at | TIMESTAMP | 2021-02-14 11:58:54 | 2025-10-18 15:28:40 | 2024-10-27 18:08:09 |
#}
