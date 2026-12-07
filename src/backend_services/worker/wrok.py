import asyncio
import json
import io
import tempfile
from pathlib import Path
from logging import getLogger

from worker.consumer import ChunkTranscodingConsumer
from common.message_types import ChunkTranscodingMessage
from api_transcoder.storage.minio_client import MinioClient
from common.redis_client import redis_client
from api_transcoder.config.base_config import settings


logger = getLogger(__name__)

KAFKA_BOOTSTRAP_SERVERS = settings.KAFKA_BROKER
KAFKA_TOPIC = "video-chunks"
KAFKA_GROUP_ID = "chunk-transcoding-group"

# FFmpeg configuration
FFMPEG_ARGS = [
    "ffmpeg",
    "-i", "pipe:0",
    "-c:v", "libx264",
    "-preset", "superfast",
    "-tune", "fastdecode",
    "-b:v", "3000k",
    "-maxrate", "3000k",
    "-bufsize", "6000k",
    "-profile:v", "baseline",
    "-pix_fmt", "yuv420p",  # baseline only supports 4:2:0; 4:4:4 inputs (screen recordings) would fail
    "-level", "3.1",
    "-c:a", "copy",
    "-f", "mpegts",
    "pipe:1",
]

BUCKET_NAME = settings.MINIO_BUCKET


async def download_from_minio(minio_client, bucket, key):
    """Download file from MinIO to memory."""
    loop = asyncio.get_event_loop()
    return await loop.run_in_executor(
        None,
        lambda: minio_client.internal_client.get_object(bucket, key).read()
    )


async def upload_to_minio(minio_client, bucket, key, data, content_type="application/octet-stream"):
    """Upload bytes to MinIO."""
    loop = asyncio.get_event_loop()
    await loop.run_in_executor(
        None,
        lambda: minio_client.internal_client.put_object(
            bucket, key, io.BytesIO(data), length=len(data), content_type=content_type
        )
    )


async def transcode_chunk(input_data):
    """Transcode chunk using ffmpeg."""
    ffmpeg = await asyncio.create_subprocess_exec(
        *FFMPEG_ARGS,
        stdin=asyncio.subprocess.PIPE,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )

    try:
        # Write input and collect output concurrently
        stdout_task = asyncio.create_task(ffmpeg.stdout.read())
        stderr_task = asyncio.create_task(ffmpeg.stderr.read())

        ffmpeg.stdin.write(input_data)
        await ffmpeg.stdin.drain()
        ffmpeg.stdin.close()

        output_data, stderr_data = await asyncio.gather(stdout_task, stderr_task)
        returncode = await ffmpeg.wait()

        if returncode != 0:
            stderr_text = stderr_data.decode('utf-8', errors='replace')
            logger.error(f"FFmpeg failed (code {returncode}):\n{stderr_text}")
            return None

        return output_data

    except Exception:
        if ffmpeg.returncode is None:
            ffmpeg.kill()
            await ffmpeg.wait()
        raise


async def merge_chunks(minio_client, job_id, total_chunks):
    """Download the transcoded chunks in order, join them and remux to mp4 bytes."""
    with tempfile.TemporaryDirectory() as tmp:
        joined = Path(tmp) / "joined.ts"
        with open(joined, "wb") as f:
            for i in range(total_chunks):
                # MPEG-TS segments can be concatenated byte for byte
                f.write(await download_from_minio(minio_client, BUCKET_NAME, f"transcoded/{job_id}/chunk_{i:03}.ts"))

        output = Path(tmp) / "final.mp4"
        ffmpeg = await asyncio.create_subprocess_exec(
            "ffmpeg", "-y", "-i", str(joined), "-c", "copy", "-movflags", "+faststart", str(output),
            stdout=asyncio.subprocess.DEVNULL, stderr=asyncio.subprocess.PIPE,
        )
        _, stderr = await ffmpeg.communicate()
        if ffmpeg.returncode != 0:
            raise RuntimeError(f"Merge failed for job {job_id}: {stderr.decode(errors='replace')[-2000:]}")
        return output.read_bytes()


async def process_message(msg: dict):
    """Process a single chunk transcoding message."""
    logger.info(f"Processing chunk transcoding message")

    msg_data = json.loads(msg.value.decode('utf-8'))
    chunk_msg = ChunkTranscodingMessage(**msg_data)
    
    minio = MinioClient()
    
    try:
        source_key = chunk_msg.chunk_s3_key
        logger.info(f"Downloading {source_key}")
        input_data = await download_from_minio(minio, BUCKET_NAME, source_key)
        logger.info(f"Downloaded {len(input_data)} bytes")

        # Transcode
        output_data = await transcode_chunk(input_data)
        if not output_data:
            return

        # Upload result
        output_key = f"transcoded/{chunk_msg.job_id}/chunk_{chunk_msg.chunk_index:03}.ts"
        await upload_to_minio(minio, BUCKET_NAME, output_key, output_data)
        
        logger.info(f"✓ Successfully transcoded {output_key} ({len(output_data)} bytes)")
        
        # Update progress
        completed = await redis_client.increment_completed_chunks(chunk_msg.job_id)
        total = int(redis_client.client.hget(f"job:{chunk_msg.job_id}", "total_chunks") or 0)

        # only the worker that finishes the last chunk merges, so a job is merged once
        if total and completed == total:
            final_data = await merge_chunks(minio, chunk_msg.job_id, total)
            await upload_to_minio(minio, BUCKET_NAME, f"transcoded/{chunk_msg.job_id}/final_output.mp4", final_data, "video/mp4")
            await redis_client.mark_job_complete(chunk_msg.job_id)
            logger.info(f"✓ Final output uploaded for job {chunk_msg.job_id}")
    except Exception as e:
        logger.error(f"Error processing chunk {chunk_msg.chunk_index}: {e}", exc_info=True)



async def main():
    consumer = ChunkTranscodingConsumer(
        bootstrap_servers=KAFKA_BOOTSTRAP_SERVERS,
        topic=KAFKA_TOPIC,
        group_id=KAFKA_GROUP_ID
    )
    
    try:
        await consumer.start()
        await consumer.consume(process_message)
    except KeyboardInterrupt:
        logger.info("Shutting down consumer...")
    finally:
        await consumer.stop()


if __name__ == "__main__":
    asyncio.run(main())