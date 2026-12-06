{# Silver: jeden wiersz = produkt z katalogu. Koszt i cena są bieżące - źródło nie trzyma historii cen. #}
WITH source AS (
	SELECT *
	FROM {{ source('thelook_ecommerce', 'products') }}
)

SELECT
	-- Klucze
	id AS product_id,  -- identyfikator produktu (np. 18733)

	-- Atrybuty
	brand,
	department,

	-- Kwoty
	cost,
	retail_price

FROM source
