{#
	Zwraca wyrażenie SQL: TRUE, gdy data z podanej kolumny wypada w sobotę lub niedzielę. Wkładasz je do SELECT-a modelu.
	Użycie: {{ is_weekend('date_day') }} - patrz models/marts/dim_date.sql.
	DAYOFWEEK w BigQuery: 1 = niedziela, 7 = sobota.
#}
{%- macro is_weekend(date_column) -%}
	EXTRACT(DAYOFWEEK FROM DATE({{ date_column }})) IN (1, 7)
{%- endmacro -%}