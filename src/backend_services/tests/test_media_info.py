import subprocess

from api_transcoder.services.media_info import probe


def test_probe_reads_codec_resolution_and_size(tmp_path):
    f = tmp_path / "clip.mp4"
    subprocess.run(["ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i", "testsrc=duration=2:size=320x240:rate=10",
                    "-c:v", "libx264", "-pix_fmt", "yuv444p", str(f)], check=True)
    info = probe(str(f))
    assert info["video_codec"] == "h264" and "4:4:4" in info["profile"] and (info["width"], info["height"]) == (320, 240)
    assert info["pix_fmt"] == "yuv444p" and info["size"] == f.stat().st_size
    assert 1.5 < info["duration"] < 2.5 and info["audio_codec"] is None
