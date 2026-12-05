BIN := .venv/bin
.PHONY: init install db ingest transform train pipeline orchestrate eda api dashboard index eval-ai test integration lint build
init:
	python3 scripts/init_env.py
install: init
	uv sync --frozen --python 3.11 --extra semantic --extra notebook
db: init
	docker compose up -d --wait db
ingest transform train pipeline orchestrate eda index eval-ai:
	$(BIN)/gridpulse $@
api:
	$(BIN)/uvicorn gridpulse.api.app:app --host 127.0.0.1 --port 8000
dashboard:
	$(BIN)/streamlit run dashboard/app.py --server.address=127.0.0.1 --server.port=8501 --browser.gatherUsageStats=false
test:
	$(BIN)/pytest -m 'not integration'
integration:
	GRIDPULSE_LIVE=1 $(BIN)/pytest -m integration
lint:
	$(BIN)/ruff check .
	$(BIN)/ruff format --check .
build:
	uv build
.PHONY: notebook
notebook:
	$(BIN)/python scripts/run_notebook.py
.PHONY: benchmark-ai
benchmark-ai:
	$(BIN)/python scripts/benchmark_assistant.py --cold

.PHONY: eval-chat
eval-chat:
	$(BIN)/python scripts/evaluate_chat.py
