{# Silver: jeden wiersz = pozycja zamówienia. id ze źródła dostaje nazwę order_item_id - jak klucz obcy w innych modelach. #}
WITH source AS (
	SELECT *
	FROM {{ source('thelook_ecommerce', 'order_items') }}
)

SELECT
	-- Klucze
	id AS order_item_id,
	order_id,
	user_id,
	product_id,

	-- Kwoty
	sale_price AS item_sale_price

FROM source
