# Diagram sekwencji UML: od zmiany w kodzie do metryk

Przykład: zmiana modelu w `models/` przechodzi przez `dw_dev`, Pull Request i `dw_prod`, a na końcu ktoś pyta o metrykę. Opis projektu: [README](README.md).

```mermaid
sequenceDiagram
    autonumber
    actor K as Collaborator
    actor W as Właściciel
    actor A as Analityk
    participant L as :TerminalLokalny
    participant GH as :GitHub
    participant CI as :WorkflowCI
    participant P as :WorkflowPipeline
    participant D as :WorkflowDbtDocs
    participant PG as :GitHubPages
    participant AF as :AirflowDAG
    participant IAM as :GoogleIAM
    participant BQ as :BigQuery
    participant SRC as :ThelookEcommerce

    Note over K,SRC: Etap 1: praca lokalna w dw_dev

    W->>L: uv run --env-file .env dbt build -s model+
    L->>IAM: ADC, podszycie pod konto dbt-runner
    IAM--)L: krótkotrwały token
    L->>BQ: modele i testy w dw_dev
    BQ->>SRC: odczyt danych
    SRC--)BQ: wiersze
    BQ--)L: wynik modeli i testów
    L--)W: wynik builda

    Note over K,SRC: Etap 2: zmiana trafia na main

    alt zmianę robi collaborator
        K->>GH: push gałęzi i Pull Request
        GH-)CI: pull_request
        CI->>IAM: token OIDC (Workload Identity Federation)
        IAM--)CI: krótkotrwały token konta dbt-runner
        Note over CI,IAM: bez klucza JSON w sekretach, a warunek providera wpuszcza tylko to repo
        CI->>CI: uv sync --frozen, dbt deps
        CI->>BQ: dbt build --empty w dw_ci, bez snapshotu i testów jednostkowych
        BQ--)CI: wynik modeli i testów danych
        CI->>BQ: dbt test, tylko testy jednostkowe
        BQ--)CI: wynik testów
        Note over CI,BQ: puste tabele nie zużywają limitu sandboxa, snapshot wymaga DML, a flaga --empty opróżniłaby dane testów jednostkowych
        CI->>CI: dbt parse, import DAG-a Airflow
        CI->>BQ: mf validate-configs
        BQ--)CI: wynik walidacji
        Note over CI: mf łapie błędny wymiar, którego dbt parse nie widzi
        CI-)GH: status dbt
        GH-)W: prośba o review (CODEOWNERS)
        alt status dbt zielony i review zatwierdzone
            W->>GH: zatwierdzenie
            K->>GH: merge do main
        else czerwony status albo brak zatwierdzenia
            GH-)K: merge zablokowany
        end
    else zmianę robi właściciel
        W->>GH: git push origin main (bypass rulesetu)
    end

    opt zmiana jest na main
        par CI na main
            GH-)CI: push
            CI->>IAM: token OIDC
            IAM--)CI: krótkotrwały token
            CI->>BQ: te same kroki co dla Pull Request, w dw_ci
            BQ--)CI: wynik
            CI-)GH: status dbt
        and przebieg produkcyjny, nie czeka na CI
            GH-)P: push
            P->>IAM: token OIDC
            IAM--)P: krótkotrwały token
            P->>P: uv sync --frozen, dbt deps
            P->>BQ: dbt source freshness
            BQ->>SRC: odczyt wieku danych
            SRC--)BQ: wiek danych
            BQ--)P: wynik freshness
            alt dane nie starsze niż 48 h
                P->>BQ: dbt build w dw_prod, bez snapshotu
                BQ--)P: wynik modeli i testów
                Note over P,BQ: test severity error, który padł, pomija modele zależne. Model z tym testem jest już zapisany
                P-)GH: wynik przebiegu
            else dane starsze niż 48 h
                P-)GH: błąd, dw_prod bez zmian
            end
        and dokumentacja
            opt zmiana w models, dbt_project.yml albo dbt-docs.yml
                GH-)D: push
                D->>D: uv sync --frozen, dbt deps, dbt docs generate --target prod
                Note over D: ten workflow nie loguje się do GCP
                D->>PG: publikacja katalogu site
                PG--)D: adres strony
            end
        end
    end

    opt właściciel uruchamia ręcznie
        alt przebieg produkcyjny
            W-)P: workflow_dispatch
        else dokumentacja
            W-)D: workflow_dispatch
        end
        Note over W,D: dalej te same kroki co po pushu
    end

    Note over K,SRC: Etap 3: codzienny przebieg lokalnie w Airflow

    W->>AF: docker compose up, odpauzowanie DAG-a pipeline
    AF--)W: DAG aktywny
    Note over AF: cron 01:41 Europe/Warsaw, czyta lokalny katalog repo
    AF->>AF: uv sync --frozen, dbt deps
    AF->>IAM: ADC z zamontowanego pliku
    IAM--)AF: krótkotrwały token
    loop sensor dbt_source_freshness co 30 min, limit 6 h
        AF->>BQ: dbt source freshness --target prod
        BQ->>SRC: odczyt wieku danych
        SRC--)BQ: wiek danych
        BQ--)AF: wynik freshness
    end
    alt źródło świeże przed upływem limitu
        AF->>BQ: dbt build --target prod, bez snapshotu
        BQ--)AF: wynik modeli i testów
    else minęło 6 h
        AF->>AF: sensor pada, dbt_build się nie wykonuje
    end

    Note over K,SRC: Etap 4: metryki

    A->>L: dbt parse i mf query przez uvx
    alt DBT_TARGET = prod
        L->>BQ: zapytanie o metrykę w dw_prod
        BQ--)L: wynik
    else domyślny target dev
        L->>BQ: zapytanie o metrykę w dw_dev
        BQ--)L: wynik
    end
    L--)A: tabela z metryką
```
