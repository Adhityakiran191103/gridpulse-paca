FROM python:3.11-slim
WORKDIR /work
ENV VIRTUAL_ENV=/opt/venv UV_PROJECT_ENVIRONMENT=/opt/venv PATH="/opt/venv/bin:$PATH" \
    PYTHONUNBUFFERED=1 STREAMLIT_BROWSER_GATHER_USAGE_STATS=false DBT_SEND_ANONYMOUS_USAGE_STATS=false
RUN pip install --no-cache-dir uv==0.9.18
COPY pyproject.toml uv.lock ./
ARG SEMANTIC="--extra semantic"
RUN --mount=type=cache,target=/root/.cache/uv uv sync --frozen --no-dev --no-install-project ${SEMANTIC}
COPY README.md ./
COPY src ./src
COPY dbt ./dbt
COPY dashboard ./dashboard
COPY .streamlit ./.streamlit
RUN --mount=type=cache,target=/root/.cache/uv uv sync --frozen --no-dev --no-editable ${SEMANTIC}
CMD ["uvicorn", "gridpulse.api.app:app", "--host", "0.0.0.0", "--port", "8000"]
