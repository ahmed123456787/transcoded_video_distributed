from pydantic_settings import BaseSettings
from pydantic import Field

class settings(BaseSettings):

    MINIO_ENDPOINT: str = Field(..., env="MINIO_ENDPOINT")
    MINIO_EXTERNAL_ENDPOINT : str = Field(..., env="MINIO_EXTERNAL_ENDPOINT")
    # empty keys = use AWS credentials (env vars or the EC2/EKS node's LabRole)
    MINIO_ACCESS_KEY: str = ""
    MINIO_SECRET_KEY: str = ""
    MINIO_BUCKET: str = Field(..., env="MINIO_BUCKET")
    AWS_REGION: str = "us-east-1"
    KAFKA_BROKER: str = Field(..., env="KAFKA_BROKER")
    REDIS_HOST: str = "redis_video"
    DATABASE_URL: str = Field(..., env="DATABASE_URL")

    class Config:
        env_file = "../.env"
        env_file_encoding = "utf-8"


settings = settings()