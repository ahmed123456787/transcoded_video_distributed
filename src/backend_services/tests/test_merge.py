import asyncio
import shutil
import subprocess

import pytest

from worker import wrok

pytestmark = pytest.mark.skipif(not shutil.which("ffmpeg"), reason="ffmpeg not installed")


def make_ts_chunk(seconds):
    return subprocess.run(
        ["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i", f"testsrc=duration={seconds}:size=160x120:rate=10",
         "-c:v", "libx264", "-f", "mpegts", "pipe:1"],
        capture_output=True, check=True,
    ).stdout


def test_merge_joins_chunks_in_order_into_mp4(monkeypatch):
    chunks = {f"transcoded/job1/chunk_{i:03}.ts": make_ts_chunk(1) for i in range(3)}
    requested = []

    async def fake_download(_client, _bucket, key):
        requested.append(key)
        return chunks[key]

    monkeypatch.setattr(wrok, "download_from_minio", fake_download)
    mp4 = asyncio.run(wrok.merge_chunks(None, "job1", 3))

    assert requested == sorted(chunks)
    probe = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries", "format=duration,format_name", "-of", "csv=p=0", "pipe:0"],
        input=mp4, capture_output=True, check=True,
    ).stdout.decode()
    assert "mp4" in probe and float(probe.strip().split(",")[-1]) == pytest.approx(3, abs=0.5)


def test_transcode_accepts_444_input():
    # testsrc encodes as yuv444p, which the baseline profile can't take without -pix_fmt yuv420p
    out = asyncio.run(wrok.transcode_chunk(make_ts_chunk(1)))
    assert out
