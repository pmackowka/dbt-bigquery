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
