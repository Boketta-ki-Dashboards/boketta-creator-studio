#!/usr/bin/env bash
# Reproducible setup of the optional Creator Studio media service on macOS (Apple Silicon).
# Usage: Scripts/setup_media_service_mac.sh [--launchd]
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
BACKEND="$ROOT/Backend"

if [[ "$(uname)" != "Darwin" ]]; then
  echo "Dieses Skript ist für macOS gedacht." >&2
  exit 1
fi
if ! command -v brew >/dev/null 2>&1; then
  echo "Homebrew fehlt: https://brew.sh" >&2
  exit 1
fi

echo "==> System-Abhängigkeiten (python@3.12, ffmpeg, deno)"
brew install python@3.12 ffmpeg deno

PYTHON="$(brew --prefix python@3.12)/bin/python3.12"
echo "==> Virtuelle Umgebung in Backend/.venv"
"$PYTHON" -m venv "$BACKEND/.venv"
"$BACKEND/.venv/bin/pip" install --upgrade pip
"$BACKEND/.venv/bin/pip" install -r "$BACKEND/requirements.txt"

if [[ ! -f "$BACKEND/.env" ]]; then
  echo "==> Erzeuge Backend/.env mit neuem Zugriffstoken"
  TOKEN="$("$BACKEND/.venv/bin/python" -c 'import secrets; print(secrets.token_urlsafe(48))')"
  sed "s|^MEDIA_SERVICE_TOKEN=.*|MEDIA_SERVICE_TOKEN=$TOKEN|" "$BACKEND/.env.example" > "$BACKEND/.env"
  chmod 600 "$BACKEND/.env"
fi

echo "==> Selbsttest"
(cd "$BACKEND" && .venv/bin/python -c "from media_service.config import load_settings; s=load_settings(); print('Konfiguration OK, Host', s.host, 'Port', s.port)")
"$BACKEND/.venv/bin/python" -m yt_dlp --version
ffmpeg -hide_banner -version | head -1
deno --version | head -1

if [[ "${1:-}" == "--launchd" ]]; then
  PLIST="$HOME/Library/LaunchAgents/de.boketta.creatorstudio.mediaservice.plist"
  echo "==> Autostart via launchd: $PLIST"
  mkdir -p "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"
  sed -e "s|__BACKEND__|$BACKEND|g" -e "s|__HOME__|$HOME|g" "$ROOT/Scripts/de.boketta.creatorstudio.mediaservice.plist" > "$PLIST"
  launchctl unload "$PLIST" 2>/dev/null || true
  launchctl load "$PLIST"
  echo "Gestartet. Logs: ~/Library/Logs/CreatorStudioMediaService.log"
fi

cat <<INFO

Fertig. Nächste Schritte:
  1. Backend/.env öffnen: MEDIA_SERVICE_HOST auf die Tailscale- oder LAN-IP des Macs setzen
     und MEDIA_SERVICE_ALLOW_LAN=1 (nur in privaten Netzen!).
  2. Starten:  cd Backend && .venv/bin/python -m media_service
     (oder Autostart: Scripts/setup_media_service_mac.sh --launchd)
  3. In der App: Einstellungen → Mac-Media-Service → Adresse + Token (aus Backend/.env) eintragen → „Verbindung testen“.
Details: docs/DOWNLOADER_SETUP.md
INFO
