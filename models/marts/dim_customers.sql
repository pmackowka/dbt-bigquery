{# Gold: jeden wiersz = klient, z datą jego pierwszego zamówienia (NULL, gdy nic nie kupił). Bez danych osobowych. Czasy: UTC oraz Europe/Warsaw. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s dim_customers --indirect-selection cautious #}
SELECT
	-- Klucz
	us.user_id,  -- identyfikator klienta (np. 45647)

	-- Czas (UTC oraz Europe/Warsaw)
	us.created_at,  -- założenie konta, UTC (np. 2026-04-06 10:28:00)
	DATETIME(us.created_at, 'Europe/Warsaw') AS created_at_local,  -- to samo w Warszawie (np. 2026-04-06 12:28:00)
	fo.first_order_created_at,  -- pierwsze zamówienie, UTC (np. 2026-08-31 23:08:04)
	DATETIME(fo.first_order_created_at, 'Europe/Warsaw') AS first_order_created_at_local,  -- to samo w Warszawie (np. 2026-09-01 01:08:04)

	-- Atrybuty
	us.age,  -- wiek (np. 22)
	us.gender,  -- F albo M
	us.country,  -- kraj (np. United States)
	us.state,  -- stan lub region (np. California)
	NULLIF(us.city, 'null') AS city,  -- miasto (np. Pleasant Hill); źródło ma tekst 'null' zamiast pustej wartości
	us.traffic_source  -- kanał pozyskania (np. Search)

FROM {{ ref('stg_ecommerce__users') }} AS us
LEFT JOIN {{ ref('int_ecommerce__first_order_created') }} AS fo
	ON us.user_id = fo.user_id
