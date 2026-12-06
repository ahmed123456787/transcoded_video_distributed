FROM python:3.11-alpine

WORKDIR /app

COPY requirements.txt .

RUN apk add --no-cache --virtual .build-deps build-base python3-dev linux-headers zlib-dev && \
    apk add --no-cache ffmpeg libsm libxext && \
    pip install --upgrade pip && \
    pip install --no-cache-dir -r requirements.txt && \
    apk del .build-deps


# same layout compose mounts: code in /app/src
COPY src/backend_services /app/src
WORKDIR /app/src
EXPOSE 8000
CMD ["uvicorn", "api_transcoder.main:app", "--host", "0.0.0.0", "--port", "8000"]
