{# Silver: jeden wiersz = zdarzenie w serwisie. Widok, bo w sandboxie nie ma DML (MERGE z incremental) i liczy się limit 10 GiB storage. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt build -s +stg_ecommerce__events --indirect-selection cautious #}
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
	-- Maskowanie: ostatni oktet IPv4 zerowany (/24), pełny adres nie wychodzi poza źródło
	NET.IP_TO_STRING(NET.IP_TRUNC(NET.SAFE_IP_FROM_STRING(ip_address), 24)) AS ip_network,
	city,
	state,
	postal_code,
	uri AS web_link,
	{{ function('get_brand_name') }}(uri) AS brand_name

FROM source

{#
Przykładowy wynik w BigQuery (zdjęcie z dnia generowania, nie kontrakt): 14 kolumn, trzy pierwsze wiersze wg event_id. Czasy bez Z.
| kolumna         | typ       | wiersz 1                             | wiersz 2                                 | wiersz 3                             |
|-----------------|-----------|--------------------------------------|------------------------------------------|--------------------------------------|
| event_id        | INT64     | 1                                    | 2                                        | 3                                    |
| user_id         | INT64     | 1                                    | 1                                        | 1                                    |
| session_id      | STRING    | a42643da-9eaf-4279-a486-ddb044fa220e | a42643da-9eaf-4279-a486-ddb044fa220e     | a42643da-9eaf-4279-a486-ddb044fa220e |
| created_at      | TIMESTAMP | 2021-02-14 08:04:58                  | 2021-02-14 08:07:11                      | 2021-02-14 08:09:23                  |
| sequence_number | INT64     | 1                                    | 2                                        | 3                                    |
| event_type      | STRING    | home                                 | department                               | product                              |
| traffic_source  | STRING    | YouTube                              | YouTube                                  | YouTube                              |
| browser         | STRING    | Chrome                               | Chrome                                   | Chrome                               |
| ip_network      | STRING    | x.x.x.0                              | x.x.x.0                                  | x.x.x.0                              |
| city            | STRING    | Los Angeles                          | Los Angeles                              | Los Angeles                          |
| state           | STRING    | California                           | California                               | California                           |
| postal_code     | STRING    | 91352                                | 91352                                    | 91352                                |
| web_link        | STRING    | /home                                | /department/men/category/fashionhoodies… | /product/17714                       |
| brand_name      | STRING    | NULL                                 | jordan                                   | NULL                                 |
#}
