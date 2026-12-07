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

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 7 kolumn, trzy pierwsze wiersze wg product_id. Czasy bez Z.
| kolumna      | typ     | wiersz 1                                 | wiersz 2                                 | wiersz 3                                 |
|--------------|---------|------------------------------------------|------------------------------------------|------------------------------------------|
| product_id   | INT64   | 1                                        | 2                                        | 3                                        |
| product_name | STRING  | Seven7 Women's Long Sleeve Stripe Belte… | Calvin Klein Women's MSY Crew Neck Roll… | Calvin Klein Jeans Women's Solid Flyawa… |
| category     | STRING  | Tops & Tees                              | Tops & Tees                              | Tops & Tees                              |
| brand        | STRING  | Seven7                                   | Calvin Klein                             | Calvin Klein Jeans                       |
| department   | STRING  | Women                                    | Women                                    | Women                                    |
| cost         | FLOAT64 | 27.04799991566688                        | 36.626499919220805                       | 41.004999860189855                       |
| retail_price | FLOAT64 | 49.0                                     | 69.5                                     | 69.5                                     |
#}
