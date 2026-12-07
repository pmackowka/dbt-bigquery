{# Silver: jeden wiersz = produkt z katalogu. Koszt i cena są bieżące - źródło nie trzyma historii cen. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s stg_ecommerce__products --indirect-selection cautious #}
WITH source AS (
	SELECT *
	FROM {{ source('thelook_ecommerce', 'products') }}
)

SELECT
	-- Klucze
	id AS product_id,  -- identyfikator produktu (np. 18733)

	-- Atrybuty
	name AS product_name,  -- nazwa produktu (np. Low Profile Dyed Cotton Twill Cap - Navy W39S55D)
	category,  -- kategoria produktu (np. Accessories)
	brand,
	department,

	-- Kwoty
	cost,
	retail_price

FROM source
