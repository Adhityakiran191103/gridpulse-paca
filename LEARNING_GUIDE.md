# Learning GridPulse

For the conversational upgrade, follow the [AI engineering study order and ten interview questions](docs/learning_guide.md).

Start with one question. When the dashboard shows a mean of 4,931.56 MW for 24 December 2025, where did that number come from? Follow it from a publisher's half-hour reading to a UTC hourly mean, a parameterized query and a displayed answer. Then follow a prediction in the other direction, from the dashboard back to its saved training run.

## Suggested reading order

| Order | Files | What to look for |
| ---: | --- | --- |
| 1 | [README](README.md), [architecture](docs/architecture.md) | Identify the target, units, region, timestamps and which processes own state. The diagram distinguishes the numerical and language paths. |
| 2 | [pyproject.toml](pyproject.toml), [.env.example](.env.example), [init_env.py](scripts/init_env.py), [config.py](src/gridpulse/config.py) | Trace a setting from a local environment variable into Pydantic. The initializer creates a private database password once. The lockfile fixes the dependency resolution. |
| 3 | [cli.py](src/gridpulse/cli.py), [ingestion/pipeline.py](src/gridpulse/ingestion/pipeline.py) | Start at the shell entry point. Follow the range, source and refresh flag into the monthly loop. The CLI imports heavier components only for commands that use them. |
| 4 | [sources.py](src/gridpulse/ingestion/sources.py), [validate.py](src/gridpulse/ingestion/validate.py) | Inspect a request specification. Follow bytes through retries, checksum, schema and unit checks. Compare identical and conflicting duplicate handling. |
| 5 | [storage.py](src/gridpulse/storage.py) | Read the compound keys and transaction boundaries. A complete window becomes visible together. An older monthly replay cannot reverse a later single-day correction. |
| 6 | [electricity_hourly.sql](dbt/models/electricity_hourly.sql), [weather_hourly.sql](dbt/models/weather_hourly.sql), [calendar_hourly.sql](dbt/models/calendar_hourly.sql), [forecast_inputs.sql](dbt/models/forecast_inputs.sql) | Trace the expected UTC grid into a left join with actual readings. Follow the separate city temperatures and inspect the French clock change. |
| 7 | [source declarations](dbt/models/sources.yml), [SQL tests](dbt/tests/), [transform.py](src/gridpulse/transform.py) | See how a dbt test returns offending rows. The transform command requires a successful build before publishing the Parquet extract. |
| 8 | [eda.py](src/gridpulse/eda.py), [exploration notebook](notebooks/paca_demand.ipynb), [notebook runner](scripts/run_notebook.py) | Compare paired observations and temperatures, profiles and flagged outliers. The notebook calls the same statistics function as the CLI. |
| 9 | [features.py](src/gridpulse/forecasting/features.py), [modeling notes](docs/modeling.md) | Work one target timestamp through its publication cutoff, 104-week analogue, rolling means and local calendar. Check which input timestamps could exist at issuance. |
| 10 | [train.py](src/gridpulse/forecasting/train.py), [recorded folds](docs/results/forecast.json) | Follow eligible training rows, daily origin blocks, model selection, MLflow runs, artifact reload and transactional publication. Find where the weather oracle is excluded. |
| 11 | [orchestration.py](src/gridpulse/orchestration.py), [Makefile](Makefile) | Compare a direct CLI call with the Dagster job graph. Dagster passes completion dependencies while the database and filesystem carry the data. |
| 12 | [schemas.py](src/gridpulse/api/schemas.py), [repository.py](src/gridpulse/api/repository.py), [app.py](src/gridpulse/api/app.py) | Start at an endpoint, validate its parameters, follow its SQL and inspect the typed result. Dependency injection lets tests swap the repository. |
| 13 | [corpus.json](src/gridpulse/rag/corpus.json), [retrieval.py](src/gridpulse/rag/retrieval.py) | Inspect a passage's ID, source, timestamp and text. The encoder converts text into a vector. Cosine similarity ranks the versioned local index. |
| 14 | [assistant.py](src/gridpulse/rag/assistant.py), [evaluate.py](src/gridpulse/rag/evaluate.py) | Follow an average-demand question and a cold-weather question. Only the latter reaches retrieval and optional Ollama. Examine independent SQL checks for the numerical cases. |
| 15 | [dashboard/app.py](dashboard/app.py), [Streamlit settings](.streamlit/config.toml) | Trace a date widget through an HTTP GET into a Plotly chart. The four-week backtest and the sample-end outlook have explicit labels. |
| 16 | [unit tests](tests/unit/), [integration tests](tests/integration/), [CI](.github/workflows/ci.yml), [Dockerfile](Dockerfile), [Compose](docker-compose.yml) | Work outward from deterministic fixtures to the running database and browser client. Check the exact software and data prerequisites for each test. |

## Following one hourly measurement

In an ODRÉ response, `date_heure` includes an offset. Python converts it to UTC before using it as a key. The database enforces one row per region and half-hour. dbt generates the expected hourly grid even where measurements are absent. An hour with two valid half-hours gets their mean. The API can then aggregate hourly MW across a selected period and report how many hours were included. Source-attributed evidence accompanies the assistant's answer.

This split makes two different mistakes visible. An ingestion failure can result in missing raw keys. A mistaken aggregation can produce an incorrect hourly value even when every key arrived. The raw-response digest, two sample counters and SQL contract provide separate places to investigate.

## Following one forecast

For the outlook starting 1 January 2026 at 00:00 UTC, the pipeline builds 24 target rows. Consider its first target. The weekday, public-holiday flag and cyclical hour encoding come from the target calendar. Its demand analogue comes from 104 weeks earlier. The 168-hour mean ends at that analogue. A zero value and an absent value have different physical meanings, so a missing analogue causes the affected full-day block to be excluded.

The Ridge pipeline fits scaler parameters and categorical encodings using its training rows. The test never participates in fitting or model selection. Each published run ties the selected model to a data fingerprint, feature order, artifact checksum and MLflow IDs. Restoring those inputs lets the integration suite reproduce the 24 stored predictions.

## Following a document question

For a question about cold weather, MiniLM encodes the question in the same vector space as the reviewed passages. Their normalized dot products give cosine similarities. Exact scoring over ten chunks costs little and makes every candidate inspectable. Ollama receives only the retrieved options and returns answer text and its passage ID through a constrained JSON response. The application verifies that every sentence is present in the cited passage before displaying the answer.

For numerical requests, the assistant validates dates and calls a known query. A mean, peak or difference comes from PostgreSQL with a unit and a period. If a date range has no observations, or the evidence does not cover the question, the response records insufficiency. This division makes it possible to measure numerical correctness independently of language fluency.

## How tests protect the system

- Ingestion tests exercise rate-limit backoff, permanent HTTP errors, bulk-window boundaries, schema changes, coordinate/unit checks, checksum failures and both kinds of duplicates.
- SQL tests check grain, allowed values and completeness. The opt-in database test recomputes hourly means directly from raw rows and checks the repeated autumn civil hour.
- Forecasting tests alter recent and future demand and temperature, then verify production features stay identical. Other tests cover missing analogue slots, the July release boundary, selection embargo, artifact loading and a 24-hour horizon.
- HTTP tests replace the repository to make database and model outages reproducible. Live tests separately call the actual API, reload its model and inspect finished MLflow runs.
- Assistant tests reject unknown citations, enforce the output schema and check that numerical requests bypass the LLM. The evaluation runner uses raw half-hour data as an independent reference. Browser and widget journeys verify the displayed data path.

## Five interview questions

**1. Why store grid power as an average?** MW measures an instantaneous rate. With two equally long slots, the arithmetic mean is the time-weighted average across an hour. Summing the readings doubles the reported mean. Converting to energy would require multiplying each slot's MW by its duration in hours.

**2. How can an old observation leak into a backtest?** A December measurement might receive its definitive revision the following year. Filtering only by observation timestamp can train on the revision before its historical release. GridPulse filters by a conservative final-publication boundary and keeps selection labels behind that boundary as well. Exact point-in-time revision archives would strengthen this guarantee.

**3. Why could a simpler model win?** A tree can fit nonlinear relationships, but a small eligible training history and season changes can hurt its generalization. Ridge shrinks coefficients, and its calendar features encode useful structure. Three earlier validation windows chose Ridge. The test then independently measured its error.

**4. How would you measure the incremental value of weather?** Fit comparable trees over the same dates with and without temperature. The experiment here uses realized reanalysis, which indicates potential explanatory value. A deployable comparison would repeat the experiment using archived weather runs issued before each demand-forecast origin.

**5. Why combine RAG with database queries?** Retrieval can support a sourced explanation of temperature sensitivity. It cannot reliably calculate a mean over thousands of observations. Parameterized queries compute the requested statistic, while Pydantic exposes the distinction between observations, forecasts, documentation and insufficient evidence.
