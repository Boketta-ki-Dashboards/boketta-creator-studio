import time
from pathlib import Path

import httpx
import pytest
from fastapi.testclient import TestClient

from media_service.app import create_app
from media_service.config import Settings
from media_service.engine import EngineError
from media_service.tiktok_oauth import TikTokOAuth

TOKEN = "t" * 48
AUTH = {"Authorization": f"Bearer {TOKEN}"}
INFO = {"extractor_key": "Youtube", "title": "Test", "duration": 10, "uploader": "Kanal",
        "formats": [{"format_id": "22", "vcodec": "avc1.4d", "acodec": "mp4a.40.2", "height": 720, "width": 1280, "filesize": 1000, "ext": "mp4"}]}


def fake_downloader(url, option_id, container, job_dir, on_progress, is_cancelled):
    job_dir.mkdir(parents=True, exist_ok=True)
    on_progress({"status": "downloading", "downloaded_bytes": 5, "total_bytes": 10, "speed": 100.0, "eta": 1})
    if "slow" in url:
        for _ in range(100):
            if is_cancelled():
                from media_service.engine import Cancelled
                raise Cancelled()
            time.sleep(0.02)
    path = job_dir / f"output.{container}"
    path.write_bytes(b"real-bytes")
    return path


def fake_verifier(path: Path):
    if path.stat().st_size == 0:
        raise EngineError("leer")
    return {"name": path.name, "size_bytes": path.stat().st_size, "sha256": "abc", "mime_type": "video/mp4", "duration_seconds": 10.0,
            "width": 1280, "height": 720, "video_codec": "h264", "audio_codec": "aac"}


@pytest.fixture()
def client(tmp_path):
    calls = []

    def extractor(url):
        calls.append(url)
        if "fail" in url:
            raise EngineError("Der Inhalt erfordert eine Anmeldung oder ist privat – das wird nicht umgangen.")
        return INFO

    settings = Settings(token=TOKEN, work_dir=tmp_path)
    app = create_app(settings, extractor=extractor, downloader=fake_downloader, verifier=fake_verifier)
    test_client = TestClient(app)
    test_client.extractor_calls = calls
    return test_client


def wait_for(client, job_id, states):
    for _ in range(200):
        body = client.get(f"/v1/jobs/{job_id}", headers=AUTH).json()
        if body["state"] in states:
            return body
        time.sleep(0.02)
    raise AssertionError(body)


def test_requires_token(client):
    assert client.get("/v1/health").status_code == 401
    assert client.get("/v1/health", headers={"Authorization": "Bearer wrong"}).status_code == 401
    response = client.get("/v1/health", headers=AUTH)
    assert response.status_code == 200
    assert response.json()["status"] == "ok"
    assert "tiktok" in response.json()["supported_platforms"]
    assert response.json()["mode"] == "local"


def test_public_liveness_probe_reveals_nothing(client):
    response = client.get("/healthz")
    assert response.status_code == 200
    assert response.json() == {"ok": True}


def test_analyze_rejects_disallowed_urls_without_fetching(client):
    response = client.post("/v1/analyze", json={"url": "http://169.254.169.254/latest/meta-data"}, headers=AUTH)
    assert response.status_code == 422
    assert client.extractor_calls == []


def test_analyze_returns_real_formats(client):
    response = client.post("/v1/analyze", json={"url": "https://youtu.be/dQw4w9WgXcQ"}, headers=AUTH)
    assert response.status_code == 200
    body = response.json()
    assert body["platform"] == "youtube"
    assert [f["id"] for f in body["formats"]][:2] == ["best", "h720"]
    assert client.extractor_calls == ["https://www.youtube.com/watch?v=dQw4w9WgXcQ"]


def test_analyze_reports_access_restrictions(client):
    response = client.post("/v1/analyze", json={"url": "https://youtu.be/failfailfai"}, headers=AUTH)
    assert response.status_code == 422
    assert "Anmeldung" in response.json()["detail"]


def test_job_lifecycle_with_verified_file(client, tmp_path):
    payload = {"url": "https://youtu.be/dQw4w9WgXcQ", "format_id": "h720", "container": "mp4", "rights_basis": "own_content"}
    job = client.post("/v1/jobs", json=payload, headers=AUTH).json()
    done = wait_for(client, job["id"], {"completed", "failed"})
    assert done["state"] == "completed", done
    assert done["file"]["size_bytes"] == len(b"real-bytes")
    file_response = client.get(f"/v1/jobs/{job['id']}/file", headers=AUTH)
    assert file_response.status_code == 200
    assert file_response.content == b"real-bytes"
    assert client.delete(f"/v1/jobs/{job['id']}", headers=AUTH).status_code == 200
    assert client.get(f"/v1/jobs/{job['id']}", headers=AUTH).status_code == 404
    assert not (tmp_path / "jobs" / job["id"]).exists()


def test_job_validation(client):
    base = {"url": "https://youtu.be/dQw4w9WgXcQ", "format_id": "h720", "container": "mp4", "rights_basis": "own_content"}
    assert client.post("/v1/jobs", json={**base, "container": "mp3"}, headers=AUTH).status_code == 422
    assert client.post("/v1/jobs", json={**base, "rights_basis": ""}, headers=AUTH).status_code == 422
    assert client.post("/v1/jobs", json={**base, "format_id": "bestvideo+bestaudio"}, headers=AUTH).status_code == 422
    assert client.post("/v1/jobs", json={**base, "url": "https://example.com/a.mp4"}, headers=AUTH).status_code == 422
    assert client.get("/v1/jobs/../../etc/passwd", headers=AUTH).status_code == 404
    assert client.get("/v1/jobs/" + "a" * 32, headers=AUTH).status_code == 404


def test_cancel_running_job(client):
    payload = {"url": "https://www.tiktok.com/@slow/video/123", "format_id": "best", "container": "mp4", "rights_basis": "licensed"}
    job = client.post("/v1/jobs", json=payload, headers=AUTH).json()
    time.sleep(0.05)
    client.post(f"/v1/jobs/{job['id']}/cancel", headers=AUTH)
    done = wait_for(client, job["id"], {"cancelled", "completed", "failed"})
    assert done["state"] == "cancelled"
    assert client.get(f"/v1/jobs/{job['id']}/file", headers=AUTH).status_code == 409


def test_tiktok_oauth_flow(tmp_path):
    def handler(request: httpx.Request) -> httpx.Response:
        body = dict(x.split("=") for x in request.content.decode().split("&"))
        assert body["client_secret"] == "secret"
        assert body["code_verifier"]
        return httpx.Response(200, json={"access_token": "act", "refresh_token": "rft", "expires_in": 86400,
                                         "scope": "user.info.basic,user.info.stats", "open_id": "oid"})

    oauth = TikTokOAuth("key", "secret", "https://mac.example.ts.net/v1/oauth/tiktok/callback",
                        http=httpx.Client(transport=httpx.MockTransport(handler)))
    app = create_app(Settings(token=TOKEN, work_dir=tmp_path), extractor=lambda u: INFO, downloader=fake_downloader,
                     verifier=fake_verifier, tiktok=oauth)
    c = TestClient(app)
    start = c.post("/v1/oauth/tiktok/start", headers=AUTH).json()["authorize_url"]
    assert "code_challenge_method=S256" in start
    state = start.split("state=")[1].split("&")[0]
    bad = c.get("/v1/oauth/tiktok/callback", params={"code": "c", "state": "wrong"}, follow_redirects=False)
    assert bad.status_code == 400
    redirect = c.get("/v1/oauth/tiktok/callback", params={"code": "c", "state": state}, follow_redirects=False)
    assert redirect.status_code == 302
    location = redirect.headers["location"]
    assert location.startswith("creatorstudio://oauth/tiktok?handoff=")
    handoff = location.split("handoff=")[1]
    tokens = c.post("/v1/oauth/tiktok/handoff", json={"handoff": handoff}, headers=AUTH).json()
    assert tokens["access_token"] == "act"
    assert c.post("/v1/oauth/tiktok/handoff", json={"handoff": handoff}, headers=AUTH).status_code == 400
    assert "client_secret" not in str(tokens)


def test_oauth_disabled_without_configuration(client):
    assert client.post("/v1/oauth/tiktok/start", headers=AUTH).status_code == 404
