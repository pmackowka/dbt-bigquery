"""Codzienny build dw_prod — odpowiednik .github/workflows/pipeline.yml."""

import subprocess

import pendulum
from airflow.providers.standard.operators.bash import BashOperator
from airflow.sdk import DAG, CronTriggerTimetable, PokeReturnValue, task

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

    # sensor zamiast padania od razu: źródło za stare to "jeszcze nie gotowe", więc sprawdzamy co 30 min,
    # do 6 h; dopiero po przekroczeniu limitu czasu zadanie pada i dbt_build się nie wykonuje (dw_prod bez zmian)
    @task.sensor(poke_interval=30 * 60, timeout=6 * 60 * 60, mode="reschedule")
    def dbt_source_freshness() -> PokeReturnValue:
        result = subprocess.run(
            f"{DBT} source freshness --target prod {DBT_PATHS}",
            shell=True,
            cwd=REPO,
            capture_output=True,
            text=True,
        )
        print(result.stdout, result.stderr)
        return PokeReturnValue(is_done=result.returncode == 0)

    dbt_build = BashOperator(
        task_id="dbt_build",
        bash_command=f"{DBT} build --target prod {SNAPSHOT_EXCLUDE} {DBT_PATHS}",
        cwd=REPO,
    )

    uv_sync >> dbt_deps >> dbt_source_freshness() >> dbt_build
