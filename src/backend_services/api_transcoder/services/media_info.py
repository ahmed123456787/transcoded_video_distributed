import json
import subprocess


def probe(source: str) -> dict:
    """Key facts about a video (a local path or a presigned HTTPS URL), read with ffprobe."""
    out = subprocess.run(
        ["ffprobe", "-v", "error", "-show_entries",
         "format=format_name,duration,size,bit_rate:stream=codec_type,codec_name,profile,width,height,pix_fmt",
         "-of", "json", source],
        capture_output=True, text=True, timeout=60, check=True,
    ).stdout
    data = json.loads(out)
    fmt = data.get("format", {})
    video = next((s for s in data.get("streams", []) if s.get("codec_type") == "video"), {})
    audio = next((s for s in data.get("streams", []) if s.get("codec_type") == "audio"), {})
    return {
        "container": fmt.get("format_name"),
        "video_codec": video.get("codec_name"),
        "profile": video.get("profile"),
        "audio_codec": audio.get("codec_name"),
        "width": video.get("width"),
        "height": video.get("height"),
        "pix_fmt": video.get("pix_fmt"),
        "duration": float(fmt["duration"]) if fmt.get("duration") else None,
        "size": int(fmt["size"]) if fmt.get("size") else None,
        "bit_rate": int(fmt["bit_rate"]) if fmt.get("bit_rate") else None,
    }
