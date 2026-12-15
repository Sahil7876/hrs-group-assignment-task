# Stage 1: Build virtual environment
FROM python:3.13-alpine AS builder
WORKDIR /app
RUN apk upgrade --no-cache && python -m venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt && \
    rm -rf /opt/venv/lib/python*/site-packages/pip* /opt/venv/lib/python*/site-packages/setuptools*

# Stage 2: Minimal non-root Alpine runtime image (patched OS, no pip/setuptools CVEs)
FROM python:3.13-alpine AS runner
WORKDIR /app
RUN apk upgrade --no-cache && \
    rm -rf /usr/local/lib/python*/ensurepip /usr/local/lib/python*/site-packages/pip* && \
    addgroup -g 10001 -S appgroup && adduser -u 10001 -S appuser -G appgroup
COPY --from=builder /opt/venv /opt/venv
ENV PATH="/opt/venv/bin:$PATH"
COPY app.py .
USER 10001:10001
EXPOSE 8082
CMD ["opentelemetry-instrument", "uvicorn", "app:app", "--host", "0.0.0.0", "--port", "8082"]
