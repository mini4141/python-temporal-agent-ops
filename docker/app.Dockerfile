# Django API, Celery worker, CDC consumer and FastAPI tool service
FROM python:3.12-slim
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 PYTHONPATH=/app:/app/api
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt
COPY jsonlog.py ./
COPY tools ./tools
COPY cdc ./cdc
COPY api ./api
WORKDIR /app/api
EXPOSE 8000 8001
CMD ["gunicorn", "agentops.wsgi", "-b", "0.0.0.0:8000", "-w", "2", "--timeout", "60"]
