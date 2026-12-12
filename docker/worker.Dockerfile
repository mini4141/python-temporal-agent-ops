# Temporal worker with Chromium (official Playwright Python image, Python 3.12 on Ubuntu Noble)
FROM mcr.microsoft.com/playwright/python:v1.66.0-noble
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 PYTHONPATH=/app
WORKDIR /app
COPY requirements-worker.txt .
RUN pip install --no-cache-dir --break-system-packages -r requirements-worker.txt
COPY jsonlog.py ./
COPY tools ./tools
COPY workflows ./workflows
COPY scripts/capture.py ./scripts/capture.py
CMD ["python", "-m", "workflows.worker"]
