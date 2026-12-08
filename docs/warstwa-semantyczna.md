# Warstwa semantyczna: co gdzie siedzi

Definicje leżą w `models/marts/`. Kolumna „co określa” opisuje, co dany element daje użytkownikowi narzędzia BI.

| element | plik | co określa | przykład z projektu |
|---|---|---|---|
| `semantic_model` | `_marts__models.yml` | Włącza tabelę do warstwy semantycznej. Dzięki temu jej metryki i wymiary pojawiają się w narzędziu BI na liście do wyboru. | `fct_orders` |
| `agg_time_dimension` | `_marts__models.yml` | Wskazuje datę, według której liczą się metryki z tej tabeli. Użytkownik wybiera wspólną oś `metric_time` i zestawia na niej metryki z różnych tabel. | `order_date` |
| `entity` | `_marts__models.yml` | Klucze, po których łączą się tabele. Użytkownik dzieli przychód po kraju klienta bez pisania joinów. | `sales_order`, `customer` |
| `dimension` | `_marts__models.yml` | Cechy, po których można grupować i filtrować. Użytkownik wybiera je z listy zamiast szukać kolumn w tabelach. | `category`, `order_status` |
| `metrics` | `_marts__models.yml` | Definicja liczby: sposób agregacji, kolumna i filtr. Przychód znaczy to samo w każdym raporcie, bo filtr anulowanych i zwróconych jest częścią definicji. | `revenue`, `return_rate` |
| `time_spine` | `_marts__models.yml` (`dim_date`) | Kalendarz, do którego MetricFlow dołącza wyniki, m.in. w metrykach narastających i przesuniętych w czasie. Umożliwia pytania typu „przychód od początku miesiąca”; w projekcie nie ma jeszcze takiej metryki. | `date_day` |
| `saved_queries` | `_marts__saved_queries.yml` | Nazwany zestaw metryk i podziałów, bez nowych definicji liczb. Użytkownik otwiera gotowy zestaw danych zamiast składać go od zera, a wykresy buduje sam. | `category_performance` |

Narzędzia BI łączą się z warstwą semantyczną przez dbt Semantic Layer w płatnym dbt platform. W tym projekcie metryki odpytuje się lokalnie CLI `mf`.

Źródła: [integracje](https://docs.getdbt.com/docs/platform-integrations/avail-sl-integrations), [zapisane zapytania](https://docs.getdbt.com/docs/build/saved-queries), [time spine](https://docs.getdbt.com/docs/build/metricflow-time-spine).
