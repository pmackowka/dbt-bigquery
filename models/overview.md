{# Uruchomienie: cd /Users/p/Documents/dev/dbt-bigquery && uv run --env-file .env dbt parse #}
{% docs __overview__ %}
# dbt-bigquery — sklep internetowy thelook_ecommerce

Model dbt 2.0 w BigQuery nad publicznym datasetem `bigquery-public-data.thelook_ecommerce`: użytkownicy, zamówienia, pozycje zamówień i produkty zamienione w gwiazdę Kimballa z kontraktami, testami i metrykami MetricFlow. CI/CD, Airflow i sposób uruchomienia opisuje [README w repozytorium](https://github.com/pmackowka/dbt-bigquery). Ta strona mówi, jak czytać dane.

## Od czego zacząć

Tabela dla pytań o sprzedaż to `fct_order_items`: wiersz = jeden produkt w zamówieniu, z kwotą, kosztem i zyskiem. Zamówienia na poziomie całości (liczba pozycji, suma, dni od pierwszego zamówienia klienta) są w `fct_orders`. Do faktów dołączasz wymiary `dim_customers`, `dim_products` i `dim_date`. Metryki (`revenue`, `gross_profit`, `margin_rate`, `orders_count`, `average_order_value`) są w **Metrics**, a gotowe zapytania `monthly_performance` i `category_performance` w **Saved queries**. Skąd model bierze dane, pokazuje sekcja **Lineage** na stronie modelu.

## Warstwy

| Prefiks | Materializacja | Co robi |
|---|---|---|
| `stg_*` | widok | nazwy i typy dla jednej tabeli źródłowej, bez złączeń |
| `int_*` | widok | złączenia i przeliczenia, których nie czyta raport |
| `dim_*`, `fct_*` | tabela w `dw_prod` | wymiary i fakty z kontraktem (`access: public`), z których liczą się metryki |

Dane źródłowe są publiczne i niezmienne, więc dokumentacja pokazuje strukturę i opisy, a nie liczby z konkretnego dnia. Czas zamówień jest w UTC i w `Europe/Warsaw`.

---

Autor: Piotr Maćkówka · [pmdata.pl](https://pmdata.pl/?utm_source=dbt_docs&utm_medium=referral) · [licencja MIT](https://github.com/pmackowka/dbt-bigquery/blob/main/LICENSE)
{% enddocs %}
