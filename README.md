# GridPulse AI

GridPulse AI is a local electricity-demand analyst for Provence-Alpes-Côte d’Azur. Ask which hour was unusually high, follow up with “Was it colder on that day?”, and plot the comparison. Native Qwen tool calls connect the conversation to PostgreSQL, a reviewed document index and saved forecasts. Every analytical reply exposes its dates, measurements, sources and tool activity.

**Measured on the PACA archive.** The pipeline produced **43,817 complete hourly observations** from 1 January 2021 through 31 December 2025. Ridge regression achieved **339.51 MW MAE** over 28 held-out daily forecasts, against **354.94 MW** for the seasonal baseline. The latest complete actual is **31 December 2025, 22:00 UTC**. The forecast for 1 January 2026 is the outlook at the end of this sample. [Forecast evidence](docs/results/forecast.json) · [Coverage evidence](docs/results/coverage.json)

![GridPulse dashboard showing observed PACA demand and the selected forecast model](docs/screenshots/overview.png)

## The business question

How much power will a region require during each of the next 24 hours, and what evidence can an analyst use to interpret the estimate? Calendar patterns, weather and past load all matter. RTE’s consolidated archive arrives with a delay, so an impressive score from yesterday's finalized readings or tomorrow's realized temperatures would answer a different question. GridPulse makes the publication assumption explicit and evaluates the weather experiment separately.

## Architecture

```mermaid
flowchart LR
  rte["RTE / ODRÉ · half-hourly MW"] --> raw["Validated, hashed raw snapshots"]
  weather["Open-Meteo / ERA5 · three cities"] --> raw
  raw --> pg[("PostgreSQL staging")]
  pg --> dbt["dbt · hourly means, calendar, quality tests"]
  dbt --> marts[("Hourly analytical tables")]
  marts --> parquet["Parquet → EDA and notebook"]
  marts --> fit["Rolling-origin model comparison"]
  fit --> mlflow["MLflow and saved estimator"]
  fit --> results[("Metrics and 24-hour predictions")]
  marts --> api["FastAPI · validated queries"]
  results --> api
  docs["Reviewed public and project sources"] --> index["MiniLM + local cosine index"]
  api <--> analyst["Session, date scope and nine checked tools"]
  index --> analyst
  analyst <--> qwen["Native Ollama · Qwen 3.5 9B"]
  analyst --> marts
  analyst --> results
  api --> ui["Streamlit + Plotly"]
  runner["Dagster or CLI"] -. runs .-> raw
  runner -. runs .-> dbt
  runner -. runs .-> fit
```

| Layer | Implementation |
| --- | --- |
| Data engineering | Python 3.11, HTTPX, pandas, psycopg, PostgreSQL 16, dbt Core, Dagster and Parquet |
| Data science | NumPy, scikit-learn, French holiday calendar, MLflow SQLite tracking, Plotly and a matplotlib notebook |
| Backend and UI | FastAPI, Pydantic, Streamlit and Plotly |
| Local AI | Sentence Transformers MiniLM, exact cosine search with NumPy, Ollama and Qwen 3.5 9B Q4_K_M |
| Delivery | uv lockfile, pytest, Ruff, GitHub Actions, Docker and Compose |

PostgreSQL supplies hourly values and saved model runs. MiniLM retrieves background from ten reviewed passages. The analyst validates Qwen’s proposed functions and composes cited replies from checked measurements. [Architecture](docs/architecture.md) · [AI engineering](docs/ai_engineering.md) · [File-by-file AI learning guide](docs/learning_guide.md)

## Try the AI Analyst

Open the AI Analyst and ask “Why did electricity demand spike over the last three available days?” In the archived 29–31 December 2025 window, **five of 71 eligible hours** met the statistical threshold. The largest deviation occurred at **01:00 UTC on 31 December**, about **1,007 MW** above the matched local-hour median. The absolute peak occurred the evening before. Ask “What was the weather like that day?” to follow the selected event into the temperature records. [Open the local AI Analyst](http://127.0.0.1:8501/?view=analyst) · [Recorded conversations](docs/results/conversational.json)

“Yesterday” uses the current calendar date. When the archive ends earlier, the analyst offers a dated alternative. Forecast answers identify the model, generation time and saved targets. Source citations report the local ingestion receipts and their coverage. Historical source authenticity was outside the scope of the conversational upgrade. [Methods and limitations](docs/ai_engineering.md)

In the M1 Max evaluation, 33 turns passed the end-to-end checks, including 91 numerical comparisons. Qwen selected the primary tool on 22 of 25 first rounds and 23 of 25 after a second opportunity. Median Qwen response time was 9.08 seconds, and the seven-tool spike investigation took 65.02 seconds. [Evaluation, traces and limitations](docs/upgrade_report.md)

![A real local Qwen spike investigation showing the question, recorded temperatures, evidence limitations and a Plotly chart of measured demand and matched-week baseline](docs/screenshots/ai-analyst.png)

## Official sources

- **Electricity** comes from RTE's consolidated and definitive regional éCO2mix dataset, distributed by ODRÉ under the Etalab Open Licence 2.0. PACA has INSEE code 93. Two equally spaced power readings produce one hourly mean in MW. [Dataset](https://odre.opendatasoft.com/explore/dataset/eco2mix-regional-cons-def/) · [Licence](https://www.etalab.gouv.fr/wp-content/uploads/2017/04/ETALAB-Licence-Ouverte-v2.0.pdf)
- **Weather** comes from Open-Meteo’s historical API using ECMWF ERA5. The pipeline retrieves 2 m temperatures for Marseille, Nice and Avignon and keeps each city separate. The free endpoint is for non-commercial use and the data are provided under CC BY 4.0 with attribution. [Historical API](https://open-meteo.com/en/docs/historical-weather-api) · [Terms](https://open-meteo.com/en/terms)
- **Explanations** use attributed paraphrases of RTE's demand methodology and glossary, ODRÉ, Open-Meteo and this project's own methodology. Each passage carries a stable ID, source and curation time. [RTE consumption methodology](https://www.rte-france.com/donnees-publications/eco2mix-donnees-temps-reel/consommation-france) · [RTE glossary](https://analysesetdonnees.rte-france.com/glossaire) · [Passage collection](src/gridpulse/rag/corpus.json)

## Run locally

Use a checkout of this repository, Python 3.11, uv, Make and Docker Desktop or Docker Engine with Compose. Run the following in the repository root. The verified development machine was an Apple M1 Max with 32 GB of unified memory. Only the initial dependency installation, data backfill and explicit model downloads need external services.

```bash
make install                  # creates .env once and installs the locked Python environment
make db                       # starts PostgreSQL on 127.0.0.1:55432
make orchestrate              # both sources → dbt → Parquet, EDA, models and MLflow
make index                    # explicit one-time local MiniLM download and index build
```

For installation without the optional encoder and notebook, use `make init && uv sync --frozen --python 3.11`. The basic API and dashboard run with PostgreSQL alone. `make init` generates a private, ignored password. Keep the environment file associated with the database volume.

### Run the stages individually

```bash
.venv/bin/gridpulse ingest --start 2021-01-01 --end 2025-12-31
.venv/bin/gridpulse transform
.venv/bin/gridpulse train
.venv/bin/gridpulse eda
```

`make pipeline` runs the same data, training and EDA stages without Dagster. The default sample requires two bounded bulk requests per month. To refresh one source, pass `--source rte` or `--source weather` and `--refresh` to ingestion, then rerun the dependent stages. A short date range is sufficient to inspect ingestion and SQL. Training needs several years of released history.

Parquet extracts, raw receipts, charts, model artifacts and the MLflow database live under `.gridpulse/`. The EDA command writes four offline HTML charts to `.gridpulse/eda/`. Run `make notebook` to execute all cells and save the rendered copy alongside those charts, or select the project environment in the [exploration notebook](notebooks/paca_demand.ipynb).

### Start the API and dashboard

```bash
make api                      # terminal 1
make dashboard                # terminal 2
```

Open the dashboard to inspect freshness, history, weather relationships, the sample outlook, held-out forecasts or the AI analyst. The transparency view exposes the latest successful pipeline execution. [Dashboard](http://127.0.0.1:8501) · [Interactive API documentation](http://127.0.0.1:8000/docs)

### Query the API

```bash
curl -s http://127.0.0.1:8000/health
curl -s http://127.0.0.1:8000/data/status
curl -s 'http://127.0.0.1:8000/observations?start=2025-12-24&end=2025-12-24'
curl -s 'http://127.0.0.1:8000/forecasts?kind=sample_outlook'
curl -s 'http://127.0.0.1:8000/forecasts?kind=backtest&model=seasonal_naive'
curl -s http://127.0.0.1:8000/models/metrics
curl -s http://127.0.0.1:8000/assistant/query -H 'Content-Type: application/json' \
  -d '{"question":"What was the average recorded demand?","period":{"start":"2025-12-24","end":"2025-12-24"}}'
```

The final query returned **4,931.56 MW** for PACA on that UTC day. The response includes the unrounded measurement, unit, region, period and RTE evidence. Periods accept up to 366 inclusive UTC dates. A comparison takes a second `comparison` period in the same format.

### Start local inference

Use a native Ollama version that supports the exact tag. Run the server in one terminal and the pull in another. If a compatible server is already running, use that server.

```bash
OLLAMA_NUM_PARALLEL=1 OLLAMA_HOST=127.0.0.1:11434 ollama serve
# another terminal
ollama pull qwen3.5:9b-q4_K_M
make index
make eval-ai
```

The conversational model uses 8,192 context tokens, temperature 0.2 and a configurable 1,024-token output limit. The older single-question assistant retains its 512-token default. One inference slot, two planning rounds and ten total tool attempts bound each conversation turn. Ollama requests default to 90 seconds and chat has a 100-second request budget. When inference is unavailable the UI labels the deterministic warehouse summary. [Model tag](https://ollama.com/library/qwen3.5:9b-q4_K_M) · [Conversational evaluation](docs/upgrade_report.md) · [Legacy evaluation](docs/ai_evaluation.md)

### Conversational API

Omit the session ID on the first request. Reuse the returned ID for follow-ups. The following example uses the project’s installed HTTP client.

```bash
.venv/bin/python - <<'PYCHAT'
import httpx
with httpx.Client(base_url="http://127.0.0.1:8000", timeout=120) as api:
    session = None
    for question in ("Analyze the last three available days.", "Which day had the highest peak?",
                     "Was it colder on that day?", "Show a graph comparing those days."):
        response = api.post("/assistant/chat", json={"message": question, "session_id": session})
        response.raise_for_status()
        turn = response.json()
        session = turn["session_id"]
        print(turn["mode"], turn["answer"], [chart["kind"] for chart in turn["chart_specs"]])
    api.delete(f"/assistant/chat/{session}").raise_for_status()
PYCHAT
```

The optional request fields are `selected_region` (PACA is `93`), `selected_date_range` and `comparison_period`. Each range takes inclusive ISO `start` and `end` dates. The local API documents the full request and response schemas. [Interactive API](http://127.0.0.1:8000/docs)

### Compose application services

```bash
make init
docker compose up -d --wait db
docker compose build api
docker compose run --rm api gridpulse orchestrate
docker compose run --rm api gridpulse index
docker compose up -d --wait api dashboard
docker compose ps
```

PostgreSQL uses a named volume. The application shares the host's `.gridpulse/` directory. The standard image includes CPU-only PyTorch for semantic retrieval. Building it downloads libraries, while the explicit index command fetches the encoder weights. For a smaller image with lexical retrieval, run `docker compose build --build-arg 'SEMANTIC=' api` and omit the index command. Ollama runs natively on the host. Published ports bind to loopback. Use `docker compose stop` to stop the stack while preserving the database.

## Observed demand and weather

Across the five-year sample, mean hourly demand was 4,552 MW on weekdays and 4,328 MW on weekends. Both average daily profiles peaked at 19:00 Europe/Paris. January had the highest monthly mean (5,695 MW) and October the lowest (3,745 MW). The full-sample hourly temperature correlations ranged from −0.34 in Avignon to −0.39 in Nice. Calendar and season also vary with temperature, which limits causal interpretation.

Five gaps fell at the autumn clock change in the source exports. A conflicting half-hour in March 2025 and a null reading at the end of December 2025 account for the other two incomplete hours. The interquartile-range screen flagged 269 hourly values for review. These values remain in the observations. [EDA notebook](notebooks/paca_demand.ipynb) · [Coverage and quality measurements](docs/results/coverage.json)

## Actual forecast results

**Held-out targets are 3–30 December 2025 inclusive, UTC.** All four candidates were evaluated on the same 672 hourly targets. The latency column comes from the archived evaluation run `bacb9c5e` and measures median estimator prediction time for a 24-hour batch. The conversational benchmark read the later published run `fe1d13af`, which reproduced these held-out errors.

| Candidate | MAE (MW) | RMSE (MW) | WAPE | Latency (ms) |
| --- | ---: | ---: | ---: | ---: |
| 104-week seasonal naïve | 354.94 | 437.15 | 7.19% | 0.03 |
| **Ridge regression, selected** | **339.51** | **392.88** | **6.88%** | **1.87** |
| Histogram gradient boosting | 359.06 | 419.39 | 7.27% | 1.04 |
| Weather oracle, research only | 223.39 | 274.48 | 4.52% | 1.06 |

The matched tree experiment improved when given the realized temperatures of the target day. That result cannot establish an operational improvement from weather forecasts. Ridge was selected from the three eligible candidates by mean MAE across three earlier validation windows. [Feature availability and evaluation design](docs/modeling.md) · [All measured folds](docs/results/forecast.json)

![Held-out forecast against actual hourly demand, captured from the working dashboard](docs/screenshots/backtest.png)

## Validation and tests

```bash
make lint
make test
make integration                     # populated warehouse, built index, running API
GRIDPULSE_LLM_LIVE=1 make integration # also requires the exact native model
make build
make eval-ai                        # legacy question benchmark
make eval-chat                      # live, multi-turn Qwen and SQL evaluation
make benchmark-ai                     # measures cold native inference and resident memory
```

The deterministic suite uses labeled fixtures. The live suite separately calls the publishers, checks PostgreSQL/dbt output against raw data, reproduces predictions from the artifact, reads MLflow, exercises Streamlit, and queries the real API. CI installs the locked environment, runs lint, units, imports, PostgreSQL/dbt checks and packaging. [Recorded commands and acceptance results](docs/verification.md)

## Limitations and future work

- The sample covers one region and the primary test covers one winter month. Additional regions require their own weather-location mappings. Additional seasons would give a better estimate of generalization.
- Definitive releases follow an annual timetable. Current snapshots cannot reconstruct every historical correction. A point-in-time store of RTE vintages would support tighter publication-time checks and more recent operational lag features.
- Seven requested hours lack complete demand. Rolling features propagate missingness where history is unavailable. The project keeps gaps visible. Interval forecasts and measured coverage would add information beyond point estimates.
- Archived forecast runs with documented issuance times would allow a fair test of deployable weather features. The three historical ERA5 series already support retrospective analysis.
- The local analyst supports English questions, one PACA region and a single API worker. Session memory expires after 30 idle minutes. French-language evaluation, calibrated anomaly thresholds, longer multi-season forecast tests and interval forecasts are future work.
- RTE heating documentation and city temperatures provide context for a peak. Causal attribution requires additional evidence. The deployed ridge model has no target-hour weather input for temperature scenarios.

[File-by-file learning guide and interview questions](LEARNING_GUIDE.md) · [Data dictionary](docs/data_dictionary.md) · [Troubleshooting](docs/troubleshooting.md) · [Verification and CV bullets](docs/verification.md)

The project code uses the [MIT License](LICENSE). Data and model publishers retain their respective licenses.
