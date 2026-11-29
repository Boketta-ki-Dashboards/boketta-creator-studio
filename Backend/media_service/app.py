"""FastAPI application of the private Creator Studio media service."""
from __future__ import annotations

import hmac
import time
from collections import defaultdict, deque
from pathlib import Path
from typing import Any, Callable

from fastapi import Depends, FastAPI, HTTPException, Request
from fastapi.responses import FileResponse, HTMLResponse, RedirectResponse
from pydantic import BaseModel, Field

from . import engine, formats, urls
from .config import VERSION, Settings
from .jobs import JobManager
from .tiktok_oauth import OAuthError, TikTokOAuth

RIGHTS_BASES = {"own_content", "licensed", "creative_commons", "public_domain"}


class AnalyzeRequest(BaseModel):
    url: str = Field(max_length=urls.MAX_URL_LENGTH)


class JobRequest(BaseModel):
    url: str = Field(max_length=urls.MAX_URL_LENGTH)
    format_id: str = Field(max_length=16)
    container: str = Field(max_length=8)
    rights_basis: str = Field(max_length=32)


class HandoffRequest(BaseModel):
    handoff: str = Field(max_length=128)


class RefreshRequest(BaseModel):
    refresh_token: str = Field(max_length=4096)


class RateLimiter:
    """Simple sliding window per client address."""

    def __init__(self, limit: int = 120, window: float = 60.0):
        self.limit = limit
        self.window = window
        self.hits: dict[str, deque[float]] = defaultdict(deque)

    def check(self, key: str) -> None:
        now = time.monotonic()
        bucket = self.hits[key]
        while bucket and now - bucket[0] > self.window:
            bucket.popleft()
        if len(bucket) >= self.limit:
            raise HTTPException(status_code=429, detail="Zu viele Anfragen – bitte kurz warten.")
        bucket.append(now)


def create_app(settings: Settings, extractor: Callable[[str], dict[str, Any]] | None = None,
               downloader: Callable[..., Path] | None = None, verifier: Callable[[Path], dict[str, Any]] | None = None,
               tiktok: TikTokOAuth | None = None) -> FastAPI:
    app = FastAPI(title="Creator Studio Media Service", version=VERSION, docs_url=None, redoc_url=None, openapi_url=None)
    limiter = RateLimiter()

    extract = extractor or (lambda url: engine.extract_info(url, settings.max_filesize_bytes, settings.max_duration_seconds))

    def default_downloader(url, option_id, container, job_dir, on_progress, is_cancelled):
        return engine.download(url, option_id, container, job_dir, settings.max_filesize_bytes, settings.max_duration_seconds,
                               on_progress, is_cancelled)

    manager = JobManager(settings.work_dir / "jobs", downloader or default_downloader, verifier or engine.verify,
                         max_workers=settings.max_concurrent_jobs, ttl_seconds=settings.job_ttl_seconds)
    oauth = tiktok or (TikTokOAuth(settings.tiktok_client_key, settings.tiktok_client_secret, settings.tiktok_redirect_uri)
                       if settings.tiktok_enabled else None)
    app.state.manager = manager

    def authenticate(request: Request) -> None:
        limiter.check(request.client.host if request.client else "unknown")
        header = request.headers.get("authorization", "")
        scheme, _, token = header.partition(" ")
        if scheme.lower() != "bearer" or not hmac.compare_digest(token.encode(), settings.token.encode()):
            raise HTTPException(status_code=401, detail="Nicht autorisiert.")

    def load_job(job_id: str):
        job = manager.get(job_id)
        if job is None:
            raise HTTPException(status_code=404, detail="Auftrag nicht gefunden.")
        return job

    @app.get("/healthz")
    def healthz() -> dict[str, Any]:
        # Unauthenticated liveness probe for hosting platforms – reveals no details.
        return {"ok": True}

    @app.get("/v1/health", dependencies=[Depends(authenticate)])
    def health() -> dict[str, Any]:
        versions = engine.tool_versions()
        return {"status": "ok", "version": VERSION, "mode": settings.mode, **versions,
                "supported_platforms": sorted(urls.PLATFORM_HOSTS), "active_jobs": manager.active_count(),
                "max_filesize_mb": settings.max_filesize_bytes // (1024 * 1024)}

    @app.post("/v1/analyze", dependencies=[Depends(authenticate)])
    def analyze(body: AnalyzeRequest) -> dict[str, Any]:
        try:
            validated = urls.validate(body.url)
        except urls.URLRejected as error:
            raise HTTPException(status_code=422, detail=str(error)) from None
        try:
            info = extract(validated.url)
        except engine.EngineError as error:
            raise HTTPException(status_code=422, detail=str(error)) from None
        options = formats.build_options(info)
        return {
            "url": validated.url, "platform": validated.platform, "extractor": info.get("extractor_key", ""),
            "title": info.get("title") or "Unbenannt", "uploader": info.get("uploader") or info.get("channel"),
            "duration_seconds": info.get("duration"), "thumbnail_url": info.get("thumbnail"),
            "webpage_url": info.get("webpage_url") or validated.url, "formats": options,
        }

    @app.post("/v1/jobs", dependencies=[Depends(authenticate)])
    def create_job(body: JobRequest) -> dict[str, Any]:
        try:
            validated = urls.validate(body.url)
            formats.ytdlp_format_selector(body.format_id)
        except (urls.URLRejected, ValueError) as error:
            raise HTTPException(status_code=422, detail=str(error)) from None
        if body.container not in formats.allowed_containers(body.format_id):
            raise HTTPException(status_code=422, detail="Dateiformat passt nicht zur Qualität.")
        if body.rights_basis not in RIGHTS_BASES:
            raise HTTPException(status_code=422, detail="Eine gültige Rechtegrundlage ist erforderlich.")
        try:
            job = manager.create(validated.url, body.format_id, body.container, body.rights_basis)
        except engine.EngineError as error:
            raise HTTPException(status_code=429, detail=str(error)) from None
        return job.public()

    @app.get("/v1/jobs/{job_id}", dependencies=[Depends(authenticate)])
    def get_job(job_id: str) -> dict[str, Any]:
        return load_job(job_id).public()

    @app.post("/v1/jobs/{job_id}/cancel", dependencies=[Depends(authenticate)])
    def cancel_job(job_id: str) -> dict[str, Any]:
        return manager.cancel(load_job(job_id)).public()

    @app.get("/v1/jobs/{job_id}/file", dependencies=[Depends(authenticate)])
    def job_file(job_id: str):
        job = load_job(job_id)
        if job.state != "completed" or job.output_path is None or not job.output_path.exists():
            raise HTTPException(status_code=409, detail="Datei noch nicht bereit.")
        path = job.output_path.resolve()
        if path.parent != manager.job_dir(job).resolve():
            raise HTTPException(status_code=404, detail="Datei nicht gefunden.")
        return FileResponse(path, media_type=job.file["mime_type"], filename=path.name)

    @app.delete("/v1/jobs/{job_id}", dependencies=[Depends(authenticate)])
    def delete_job(job_id: str) -> dict[str, str]:
        manager.delete(load_job(job_id))
        return {"status": "deleted"}

    # --- TikTok Login Kit (optional) ---

    def require_oauth() -> TikTokOAuth:
        if oauth is None:
            raise HTTPException(status_code=404, detail="TikTok-Anmeldung ist auf dem Mac nicht eingerichtet (TIKTOK_* in .env).")
        return oauth

    @app.post("/v1/oauth/tiktok/start", dependencies=[Depends(authenticate)])
    def tiktok_start() -> dict[str, str]:
        return {"authorize_url": require_oauth().start()}

    @app.get("/v1/oauth/tiktok/callback")
    def tiktok_callback(request: Request, code: str | None = None, state: str | None = None, error: str | None = None):
        limiter.check(request.client.host if request.client else "unknown")
        try:
            return RedirectResponse(require_oauth().callback(code, state, error), status_code=302)
        except OAuthError as failure:
            return HTMLResponse(f"<h1>Anmeldung fehlgeschlagen</h1><p>{_escape(str(failure))}</p>", status_code=400)

    @app.post("/v1/oauth/tiktok/handoff", dependencies=[Depends(authenticate)])
    def tiktok_handoff(body: HandoffRequest) -> dict[str, Any]:
        try:
            return require_oauth().redeem(body.handoff)
        except OAuthError as failure:
            raise HTTPException(status_code=400, detail=str(failure)) from None

    @app.post("/v1/oauth/tiktok/refresh", dependencies=[Depends(authenticate)])
    def tiktok_refresh(body: RefreshRequest) -> dict[str, Any]:
        try:
            return require_oauth().refresh(body.refresh_token)
        except OAuthError as failure:
            raise HTTPException(status_code=400, detail=str(failure)) from None

    return app


def _escape(text: str) -> str:
    return text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
