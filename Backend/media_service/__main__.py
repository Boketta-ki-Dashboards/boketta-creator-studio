"""Start: python -m media_service  (from the Backend directory, inside the virtualenv)."""
from __future__ import annotations

import sys

from .config import ConfigError, load_settings


def main() -> int:
    try:
        settings = load_settings()
    except ConfigError as error:
        print(f"Konfigurationsfehler: {error}", file=sys.stderr)
        return 2
    import uvicorn

    from .app import create_app

    settings.work_dir.mkdir(parents=True, exist_ok=True)
    app = create_app(settings)
    print(f"Creator Studio Media Service ({settings.mode}) auf http://{settings.host}:{settings.port} (Arbeitsordner: {settings.work_dir})")
    # Behind a hosting proxy the client address comes from X-Forwarded-For.
    uvicorn.run(app, host=settings.host, port=settings.port, log_level="info", access_log=False, server_header=False,
                proxy_headers=settings.is_cloud, forwarded_allow_ips="*" if settings.is_cloud else None)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
