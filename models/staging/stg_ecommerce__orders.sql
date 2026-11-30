{# Silver: jeden wiersz = zamówienie. Tylko nazwy i wybór kolumn - bez złączeń i logiki biznesowej. #}
WITH source AS (
	SELECT *
	FROM {{ source('thelook_ecommerce', 'orders') }}
)

SELECT
	-- Klucze
	order_id,
	user_id,

	-- Czas (TIMESTAMP w UTC)
	created_at,
	shipped_at,
	delivered_at,
	returned_at,

	-- Atrybuty
	status,
	num_of_item AS num_items_ordered

FROM source
