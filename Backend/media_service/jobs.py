"""In-memory job queue with bounded concurrency, progress, cancellation and cleanup."""
from __future__ import annotations

import re
import shutil
import threading
import time
import uuid
from concurrent.futures import ThreadPoolExecutor
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable, Protocol

from .engine import Cancelled, EngineError

JOB_ID = re.compile(r"^[a-f0-9]{32}$")


class Downloader(Protocol):
    def __call__(self, url: str, option_id: str, container: str, job_dir: Path,
                 on_progress: Callable[[dict[str, Any]], None], is_cancelled: Callable[[], bool]) -> Path: ...


@dataclass
class Job:
    id: str
    url: str
    option_id: str
    container: str
    rights_basis: str
    title: str | None = None
    state: str = "queued"
    progress: float = 0.0
    downloaded_bytes: int | None = None
    total_bytes: int | None = None
    speed_bps: float | None = None
    eta_seconds: float | None = None
    error: str | None = None
    file: dict[str, Any] | None = None
    output_path: Path | None = None
    created_at: float = field(default_factory=time.time)
    finished_at: float | None = None
    cancel_event: threading.Event = field(default_factory=threading.Event)

    def public(self) -> dict[str, Any]:
        return {
            "id": self.id, "state": self.state, "progress": round(self.progress, 4), "downloaded_bytes": self.downloaded_bytes,
            "total_bytes": self.total_bytes, "speed_bps": self.speed_bps, "eta_seconds": self.eta_seconds, "error": self.error,
            "title": self.title, "file": self.file,
        }


class JobManager:
    def __init__(self, work_dir: Path, downloader: Downloader, verifier: Callable[[Path], dict[str, Any]],
                 max_workers: int = 2, ttl_seconds: int = 3600, max_jobs: int = 50):
        self.work_dir = work_dir
        self.downloader = downloader
        self.verifier = verifier
        self.ttl_seconds = ttl_seconds
        self.max_jobs = max_jobs
        self.jobs: dict[str, Job] = {}
        self.lock = threading.Lock()
        self.executor = ThreadPoolExecutor(max_workers=max_workers, thread_name_prefix="media-job")
        work_dir.mkdir(parents=True, exist_ok=True)

    def active_count(self) -> int:
        with self.lock:
            return sum(1 for j in self.jobs.values() if j.state in ("queued", "downloading", "processing", "verifying"))

    def create(self, url: str, option_id: str, container: str, rights_basis: str, title: str | None = None) -> Job:
        self.cleanup()
        with self.lock:
            if len(self.jobs) >= self.max_jobs:
                raise EngineError("Zu viele Aufträge – bitte abgeschlossene Downloads zuerst abrufen.")
            job = Job(id=uuid.uuid4().hex, url=url, option_id=option_id, container=container, rights_basis=rights_basis, title=title)
            self.jobs[job.id] = job
        self.executor.submit(self._run, job)
        return job

    def get(self, job_id: str) -> Job | None:
        if not JOB_ID.match(job_id or ""):
            return None
        with self.lock:
            return self.jobs.get(job_id)

    def job_dir(self, job: Job) -> Path:
        return self.work_dir / job.id

    def _run(self, job: Job) -> None:
        if job.cancel_event.is_set():
            job.state = "cancelled"
            return
        job.state = "downloading"

        def on_progress(status: dict[str, Any]) -> None:
            if status.get("status") == "downloading":
                total = status.get("total_bytes") or status.get("total_bytes_estimate")
                done = status.get("downloaded_bytes")
                job.downloaded_bytes = done
                job.total_bytes = int(total) if total else None
                job.speed_bps = status.get("speed")
                job.eta_seconds = status.get("eta")
                if total and done is not None:
                    job.progress = min(0.95, float(done) / float(total) * 0.9)
            elif status.get("status") == "finished":
                job.state = "processing"
                job.progress = 0.92

        try:
            output = self.downloader(job.url, job.option_id, job.container, self.job_dir(job), on_progress, job.cancel_event.is_set)
            if job.cancel_event.is_set():
                raise Cancelled()
            job.state = "verifying"
            job.file = self.verifier(output)
            job.output_path = output
            job.progress = 1.0
            job.state = "completed"
        except Cancelled:
            job.state = "cancelled"
            self._remove_files(job)
        except EngineError as error:
            job.state = "failed"
            job.error = str(error)
            self._remove_files(job)
        except Exception as error:  # noqa: BLE001 - report any unexpected failure to the client
            job.state = "failed"
            job.error = f"Unerwarteter Fehler: {type(error).__name__}"
            self._remove_files(job)
        finally:
            job.finished_at = time.time()

    def cancel(self, job: Job) -> Job:
        job.cancel_event.set()
        if job.state == "queued":
            job.state = "cancelled"
        return job

    def delete(self, job: Job) -> None:
        job.cancel_event.set()
        self._remove_files(job)
        with self.lock:
            self.jobs.pop(job.id, None)

    def _remove_files(self, job: Job) -> None:
        directory = self.job_dir(job)
        if directory.exists() and directory.resolve().parent == self.work_dir.resolve():
            shutil.rmtree(directory, ignore_errors=True)
        job.output_path = None

    def cleanup(self) -> int:
        """Removes finished jobs older than the TTL including their files."""
        now = time.time()
        removed = 0
        with self.lock:
            stale = [j for j in self.jobs.values() if j.finished_at and now - j.finished_at > self.ttl_seconds]
        for job in stale:
            self.delete(job)
            removed += 1
        # Orphaned directories from a previous run.
        known = {j.id for j in self.jobs.values()}
        for child in self.work_dir.iterdir():
            if child.is_dir() and JOB_ID.match(child.name) and child.name not in known and now - child.stat().st_mtime > self.ttl_seconds:
                shutil.rmtree(child, ignore_errors=True)
                removed += 1
        return removed
