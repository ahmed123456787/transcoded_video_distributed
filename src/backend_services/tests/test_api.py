from fastapi.testclient import TestClient

from api_transcoder.main import app


def test_health():
    with TestClient(app) as c:
        assert c.get("/health").json() == {"status": "ok"}


def test_signed_url_is_presigned_put_to_bucket():
    with TestClient(app) as c:
        r = c.post("/api/video-signedUrl", json={"filename": "clip.mp4"})
    assert r.status_code == 201
    url = r.json()["data"]["upload_url"]
    assert "/videos-test/raw/" in url and "X-Amz-Signature" in url


def test_rejects_unsupported_file_type():
    with TestClient(app) as c:
        r = c.post("/api/video-signedUrl", json={"filename": "notes.txt"})
    assert r.status_code == 400


def test_job_output_processing_then_completed(monkeypatch):
    from api_transcoder.services.minio_service import minio_service

    job = "6758cf01-6b32-4aed-a2c9-3e62581db274"
    with TestClient(app) as c:
        monkeypatch.setattr(minio_service, "file_exists", lambda key: False)
        assert c.get(f"/api/jobs/{job}/output").json()["data"]["status"] == "processing"

        monkeypatch.setattr(minio_service, "file_exists", lambda key: key == f"transcoded/{job}/final_output.mp4")
        data = c.get(f"/api/jobs/{job}/output").json()["data"]
    assert data["status"] == "completed"
    assert "X-Amz-Signature" in data["url"] and "content-disposition" not in data["url"]
    assert "response-content-disposition=attachment" in data["download_url"]


def test_job_output_includes_before_after(monkeypatch):
    from types import SimpleNamespace
    from api_transcoder.services.minio_service import minio_service
    from api_transcoder.services import media_info
    from api_transcoder.controllers import upload_controller

    job = "6758cf01-6b32-4aed-a2c9-3e62581db274"
    video = SimpleNamespace(presigned_url="raw/abc.mov", original_filename="phone.mov")
    monkeypatch.setattr(minio_service, "file_exists", lambda key: True)
    monkeypatch.setattr(upload_controller.job_service, "get", lambda db, id: SimpleNamespace(video=video))
    # the raw upload's URL contains its key, the result's contains final_output.mp4
    monkeypatch.setattr(media_info, "probe", lambda url: {"size": 100 if "raw/abc.mov" in url else 40})
    with TestClient(app) as c:
        data = c.get(f"/api/jobs/{job}/output").json()["data"]
    assert data["original"] == {"size": 100, "name": "phone.mov"}
    assert data["result"] == {"size": 40}


def test_job_output_still_works_when_probe_fails(monkeypatch):
    from api_transcoder.services.minio_service import minio_service
    from api_transcoder.services import media_info

    def boom(url): raise RuntimeError("ffprobe missing")
    monkeypatch.setattr(minio_service, "file_exists", lambda key: True)
    monkeypatch.setattr(media_info, "probe", boom)
    with TestClient(app) as c:
        data = c.get("/api/jobs/6758cf01-6b32-4aed-a2c9-3e62581db274/output").json()["data"]
    assert data["status"] == "completed" and data["original"] is None and data["result"] is None
