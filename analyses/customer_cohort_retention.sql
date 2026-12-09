{# Analiza: ilu klientów z danej kohorty (miesiąc pierwszego zamówienia) składa zamówienie w kolejnych miesiącach. #}
{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt compile -s customer_cohort_retention -q && cat target/compiled/dbt_bigquery_bq/analyses/customer_cohort_retention.sql #}
WITH customer_months AS (
	SELECT
		user_id,
		DATE_TRUNC(order_date, MONTH) AS order_month

	FROM {{ ref('fct_orders') }}
	WHERE order_status NOT IN ('Cancelled', 'Returned')  -- jak w metrykach warstwy semantycznej
	GROUP BY 1, 2
),

cohorts AS (
	SELECT
		user_id,
		MIN(order_month) AS cohort_month  -- miesiąc pierwszego zamówienia, które się liczy

	FROM customer_months
	GROUP BY 1
)

SELECT
	cohorts.cohort_month,
	DATE_DIFF(customer_months.order_month, cohorts.cohort_month, MONTH) AS months_since_first_order,
	COUNT(DISTINCT customer_months.user_id) AS active_customers

FROM customer_months
INNER JOIN cohorts USING (user_id)
GROUP BY 1, 2
ORDER BY 1, 2
