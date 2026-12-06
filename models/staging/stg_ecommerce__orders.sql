{# Silver: jeden wiersz = zamówienie. Tylko nazwy i wybór kolumn - bez złączeń i logiki biznesowej. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s stg_ecommerce__orders --indirect-selection cautious #}
WITH source AS (
	SELECT *
	FROM {{ source('thelook_ecommerce', 'orders') }}
)

SELECT
	-- Klucze
	order_id,  -- identyfikator zamówienia (np. 56685)
	user_id,  -- identyfikator klienta (np. 45647)

	-- Czas (TIMESTAMP w UTC)
	created_at,
	shipped_at,
	delivered_at,
	returned_at,

	-- Atrybuty
	status,
	num_of_item AS num_items_ordered

FROM source
