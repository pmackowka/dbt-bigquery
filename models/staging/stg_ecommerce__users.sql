{# Silver: jeden wiersz = klient. Bez danych osobowych (imię, nazwisko, e-mail, adres, współrzędne) - gold ich nie potrzebuje. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s stg_ecommerce__users --indirect-selection cautious #}
WITH source AS (
	SELECT *
	FROM {{ source('thelook_ecommerce', 'users') }}
)

SELECT
	-- Klucze
	id AS user_id,  -- identyfikator klienta (np. 45647)

	-- Czas (TIMESTAMP w UTC)
	created_at,

	-- Atrybuty
	age,
	gender,
	country,
	state,
	city,
	traffic_source

FROM source

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 8 kolumn, trzy pierwsze wiersze wg user_id. Czasy bez Z.
| kolumna        | typ       | wiersz 1            | wiersz 2            | wiersz 3            |
|----------------|-----------|---------------------|---------------------|---------------------|
| user_id        | INT64     | 1                   | 2                   | 3                   |
| created_at     | TIMESTAMP | 2019-04-07 06:23:00 | 2019-06-30 10:30:00 | 2022-04-17 15:06:00 |
| age            | INT64     | 12                  | 15                  | 25                  |
| gender         | STRING    | M                   | F                   | M                   |
| country        | STRING    | United States       | China               | Brasil              |
| state          | STRING    | California          | Hubei               | Alagoas             |
| city           | STRING    | Los Angeles         | Chengdu             | Maceió              |
| traffic_source | STRING    | Search              | Search              | Email               |
#}
