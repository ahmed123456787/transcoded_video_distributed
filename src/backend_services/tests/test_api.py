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
