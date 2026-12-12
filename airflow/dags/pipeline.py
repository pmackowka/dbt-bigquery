"""Codzienny build dw_prod — odpowiednik .github/workflows/pipeline.yml."""

import pendulum
from airflow.providers.standard.operators.bash import BashOperator
from airflow.sdk import DAG, CronTriggerTimetable

REPO = "/opt/dbt-bigquery"
DBT = "uv run --frozen dbt"
# target/ i logs/ poza zamontowanym repo, żeby kontener nie zapisywał ich na Macu
DBT_PATHS = "--target-path /tmp/dbt/target --log-path /tmp/dbt/logs"
# snapshot odpada, bo drugi przebieg wymaga DML, którego sandbox nie obsługuje
SNAPSHOT_EXCLUDE = '--exclude "snapshot__distribution_centers+"'

with DAG(
    dag_id="pipeline",
    schedule=CronTriggerTimetable("41 1 * * *", timezone="Europe/Warsaw"),
    start_date=pendulum.datetime(2026, 12, 1, tz="Europe/Warsaw"),
    catchup=False,
    max_active_runs=1,  # jeden przebieg naraz do dw_prod, jak concurrency w pipeline.yml
    tags=["dbt"],
):
    uv_sync = BashOperator(
        task_id="uv_sync",
        bash_command="uv sync --frozen",
        cwd=REPO,
    )

    dbt_deps = BashOperator(
        task_id="dbt_deps",
        bash_command=f"{DBT} deps {DBT_PATHS}",
        cwd=REPO,
    )

    # źródło za stare = błąd, a zadanie niżej się nie wykona (dw_prod bez zmian)
    dbt_source_freshness = BashOperator(
        task_id="dbt_source_freshness",
        bash_command=f"{DBT} source freshness --target prod {DBT_PATHS}",
        cwd=REPO,
    )

    dbt_build = BashOperator(
        task_id="dbt_build",
        bash_command=f"{DBT} build --target prod {SNAPSHOT_EXCLUDE} {DBT_PATHS}",
        cwd=REPO,
    )

    uv_sync >> dbt_deps >> dbt_source_freshness >> dbt_build
