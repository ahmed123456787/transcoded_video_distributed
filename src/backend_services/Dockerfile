# Debian slim: every dependency (aiokafka included) has a prebuilt wheel, no compiler needed
FROM python:3.11-slim

WORKDIR /app

# own layer: stays cached when requirements change
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg \
 && rm -rf /var/lib/apt/lists/*

COPY requirements.txt .
RUN pip install --no-cache-dir --timeout 120 --retries 10 -r requirements.txt

# same layout compose mounts: code in /app/src
COPY src/backend_services /app/src
WORKDIR /app/src
EXPOSE 8000
CMD ["uvicorn", "api_transcoder.main:app", "--host", "0.0.0.0", "--port", "8000"]
