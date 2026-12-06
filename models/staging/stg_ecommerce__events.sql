{# Silver: jeden wiersz = zdarzenie w serwisie. Widok, bo w sandboxie nie ma DML (MERGE z incremental) i liczy się limit 10 GiB storage. #}
WITH source AS (
	SELECT *
	FROM {{ source('thelook_ecommerce', 'events') }}
)

SELECT
	-- Klucze
	id AS event_id,  -- identyfikator zdarzenia (np. 930448)
	user_id,  -- identyfikator klienta (np. 71681)
	session_id,  -- identyfikator sesji (np. 62fb30b8-427f-4d49-8fff-e9a0082e58bf)

	-- Czas (TIMESTAMP w UTC)
	created_at,

	-- Atrybuty
	sequence_number,
	event_type,
	traffic_source,
	browser,
	ip_address,
	city,
	state,
	postal_code,
	uri AS web_link,
	{{ function('get_brand_name') }}(uri) AS brand_name

FROM source
