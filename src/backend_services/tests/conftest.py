import os
import tempfile

# settings are read at import time, so set them before the app is imported
os.environ.update(
    MINIO_ENDPOINT="minio:9000",
    MINIO_EXTERNAL_ENDPOINT="localhost:9000",
    MINIO_ACCESS_KEY="test",
    MINIO_SECRET_KEY="testtesttest",
    MINIO_BUCKET="videos-test",
    KAFKA_BROKER="localhost:9092",
    DATABASE_URL=f"sqlite:///{tempfile.mkdtemp()}/test.db",
)
