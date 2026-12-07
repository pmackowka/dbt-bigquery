{# Gold: jeden wiersz = produkt z katalogu. Koszt i cena są bieżące (źródło nie trzyma historii), a kwoty to NUMERIC zaokrąglony do groszy, bo FLOAT64 daje szum (13.440000116...). #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s dim_products --indirect-selection cautious #}
SELECT
	-- Klucz
	product_id,  -- identyfikator produktu (np. 18733)

	-- Atrybuty
	product_name,  -- nazwa produktu (np. Low Profile Dyed Cotton Twill Cap - Navy W39S55D)
	category,  -- kategoria (np. Accessories)
	brand,  -- marka (np. Russell Athletic)
	department,  -- dział: Men albo Women

	-- Kwoty (waluta źródła, bieżące)
	ROUND(CAST(cost AS NUMERIC), 2) AS cost,  -- koszt zakupu (np. 13.44)
	ROUND(CAST(retail_price AS NUMERIC), 2) AS retail_price  -- cena katalogowa (np. 35.00)

FROM {{ ref('stg_ecommerce__products') }}
