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

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 7 kolumn, trzy pierwsze wiersze wg product_id. Czasy bez Z.
| kolumna      | typ     | wiersz 1                                 | wiersz 2                                 | wiersz 3                                 |
|--------------|---------|------------------------------------------|------------------------------------------|------------------------------------------|
| product_id   | INT64   | 1                                        | 2                                        | 3                                        |
| product_name | STRING  | Seven7 Women's Long Sleeve Stripe Belte… | Calvin Klein Women's MSY Crew Neck Roll… | Calvin Klein Jeans Women's Solid Flyawa… |
| category     | STRING  | Tops & Tees                              | Tops & Tees                              | Tops & Tees                              |
| brand        | STRING  | Seven7                                   | Calvin Klein                             | Calvin Klein Jeans                       |
| department   | STRING  | Women                                    | Women                                    | Women                                    |
| cost         | NUMERIC | 27.05                                    | 36.63                                    | 41.00                                    |
| retail_price | NUMERIC | 49.00                                    | 69.50                                    | 69.50                                    |
#}
