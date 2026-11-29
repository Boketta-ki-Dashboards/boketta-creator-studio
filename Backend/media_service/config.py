"""Configuration from environment variables / Backend/.env."""
from __future__ import annotations

import ipaddress
import os
from dataclasses import dataclass, field
from pathlib import Path

try:  # optional at runtime, present via requirements.txt
    from dotenv import load_dotenv
except ImportError:  # pragma: no cover
    load_dotenv = None

VERSION = "0.2.0"
MIN_TOKEN_LENGTH = 32


class ConfigError(RuntimeError):
    pass


def _default_work_dir() -> Path:
    home = Path.home()
    mac = home / "Library" / "Application Support" / "CreatorStudioMediaService"
    return mac if (home / "Library").exists() else home / ".creatorstudio-media-service"


@dataclass
class Settings:
    token: str
    host: str = "127.0.0.1"
    port: int = 8787
    allow_lan: bool = False
    work_dir: Path = field(default_factory=_default_work_dir)
    max_duration_seconds: int = 3 * 3600
    max_filesize_bytes: int = 2048 * 1024 * 1024
    job_ttl_seconds: int = 3600
    max_concurrent_jobs: int = 2
    tiktok_client_key: str = ""
    tiktok_client_secret: str = ""
    tiktok_redirect_uri: str = ""

    def validate(self) -> None:
        if len(self.token) < MIN_TOKEN_LENGTH:
            raise ConfigError(
                f"MEDIA_SERVICE_TOKEN fehlt oder ist kürzer als {MIN_TOKEN_LENGTH} Zeichen. "
                "Erzeuge eines mit: python3 -c \"import secrets; print(secrets.token_urlsafe(48))\""
            )
        if self.host in ("0.0.0.0", "::"):
            raise ConfigError("Binden an alle Interfaces ist nicht erlaubt. Nutze 127.0.0.1, die Tailscale- oder die LAN-IP.")
        try:
            address = ipaddress.ip_address(self.host)
        except ValueError:
            address = None
        if address is not None and not address.is_loopback:
            if not (address.is_private or address in ipaddress.ip_network("100.64.0.0/10")):
                raise ConfigError("Öffentliche IP-Adressen sind nicht erlaubt. Der Dienst darf nur privat erreichbar sein.")
            if not self.allow_lan:
                raise ConfigError("Für LAN/Tailscale-Adressen MEDIA_SERVICE_ALLOW_LAN=1 setzen (bewusste Entscheidung).")
        if self.max_concurrent_jobs < 1:
            raise ConfigError("MEDIA_SERVICE_MAX_CONCURRENT_JOBS muss mindestens 1 sein.")

    @property
    def tiktok_enabled(self) -> bool:
        return bool(self.tiktok_client_key and self.tiktok_client_secret and self.tiktok_redirect_uri.startswith("https://"))


def load_settings(env_file: Path | None = None) -> Settings:
    if load_dotenv is not None:
        load_dotenv(env_file or Path(__file__).resolve().parent.parent / ".env", override=False)
    env = os.environ
    settings = Settings(
        token=env.get("MEDIA_SERVICE_TOKEN", "").strip(),
        host=env.get("MEDIA_SERVICE_HOST", "127.0.0.1").strip(),
        port=int(env.get("MEDIA_SERVICE_PORT", "8787")),
        allow_lan=env.get("MEDIA_SERVICE_ALLOW_LAN", "0") == "1",
        work_dir=Path(env["MEDIA_SERVICE_WORK_DIR"]) if env.get("MEDIA_SERVICE_WORK_DIR") else _default_work_dir(),
        max_duration_seconds=int(env.get("MEDIA_SERVICE_MAX_DURATION_SECONDS", str(3 * 3600))),
        max_filesize_bytes=int(env.get("MEDIA_SERVICE_MAX_FILESIZE_MB", "2048")) * 1024 * 1024,
        job_ttl_seconds=int(env.get("MEDIA_SERVICE_JOB_TTL_SECONDS", "3600")),
        max_concurrent_jobs=int(env.get("MEDIA_SERVICE_MAX_CONCURRENT_JOBS", "2")),
        tiktok_client_key=env.get("TIKTOK_CLIENT_KEY", "").strip(),
        tiktok_client_secret=env.get("TIKTOK_CLIENT_SECRET", "").strip(),
        tiktok_redirect_uri=env.get("TIKTOK_REDIRECT_URI", "").strip(),
    )
    settings.validate()
    return settings
