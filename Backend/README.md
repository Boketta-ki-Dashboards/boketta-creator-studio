# Creator Studio Media Service (optional, Mac)

Privater Hilfsdienst für den Downloader von Boketta Creator Studio. Er läuft **auf deinem eigenen Mac** (z. B. MacBook Pro M1)
und verarbeitet Plattformlinks (TikTok, Instagram, YouTube), die eine iOS-App nicht selbst auflösen kann. Die App funktioniert
auch ohne diesen Dienst – dann sind nur direkte Mediendateien (`.mp4`, `.mov`, `.m4a`, …) über die native iOS-Engine möglich.

## Was der Dienst tut

| Funktion | Umsetzung |
| --- | --- |
| URL prüfen & Plattform erkennen | Strikte Allowlist (`media_service/urls.py`): nur einzelne Videos/Reels/Shorts von TikTok, Instagram, YouTube. Keine IPs, Ports, Zugangsdaten, Playlists, Profile, Stories. |
| Verfügbare Formate analysieren | `yt-dlp` (`extract_info(download=False)`), Ausgabe nur real vorhandener Auflösungen, H.264 bevorzugt, Größen als exakt/≈ gekennzeichnet (`formats.py`). |
| Downloadaufträge | Begrenzte Parallelität (`MEDIA_SERVICE_MAX_CONCURRENT_JOBS`), Fortschritt, Geschwindigkeit, Restzeit, Abbruch (`jobs.py`). |
| Ausgabe prüfen | `ffprobe` (Video-/Tonspur, Dauer > 0) + SHA-256; VP9/AV1 werden für iOS nach H.264 umgewandelt (`engine.py`). |
| Übertragung ans iPhone | `GET /v1/jobs/{id}/file` (authentifiziert), die App prüft Größe/Datei erneut und löscht den Auftrag danach. |
| Aufräumen | Abgeschlossene Aufträge + Dateien nach `MEDIA_SERVICE_JOB_TTL_SECONDS`, verwaiste Ordner beim nächsten Auftrag. |
| TikTok Login Kit (optional) | Token-Tausch mit PKCE; das Client-Secret bleibt in `Backend/.env` (`tiktok_oauth.py`). |

## Sicherheit

- **Authentifizierung:** jedes Endpoint (außer dem OAuth-Browser-Callback) verlangt `Authorization: Bearer <MEDIA_SERVICE_TOKEN>` (mind. 32 Zeichen, konstanter Zeitvergleich).
- **Kein öffentlicher Server:** Start verweigert `0.0.0.0` und öffentliche IPs. LAN-/Tailscale-Adressen nur mit `MEDIA_SERVICE_ALLOW_LAN=1`.
- **Kein Proxy / SSRF-Schutz:** nur Allowlist-Hosts, yt-dlp mit `allowed_extractors` (kein generischer Extraktor), zusätzliche Prüfung des Extraktors nach der Analyse.
- **Keine Shell:** FFmpeg/ffprobe werden mit festen Argumentlisten ohne Shell aufgerufen; Dateinamen erzeugt der Dienst selbst (`output.mp4`), Job-IDs sind 32 Hex-Zeichen.
- **Keine Zugangsumgehung:** keine Cookies, keine Logins, kein `allow_unplayable_formats` (DRM), private/kostenpflichtige Inhalte werden abgelehnt. Jeder Auftrag verlangt eine Rechtegrundlage (eigener Inhalt, Lizenz, CC, gemeinfrei).
- **Rate-Limit:** 120 Anfragen/Minute pro Client.
- OpenAPI-Dokumentation ist deaktiviert.

## Installation (macOS, Apple Silicon)

```bash
Scripts/setup_media_service_mac.sh
```

Das Skript installiert `python@3.12`, `ffmpeg` und `deno` (JavaScript-Runtime, seit yt-dlp 2025.11 für YouTube nötig) über Homebrew,
legt `Backend/.venv` an, installiert `requirements.txt` (`yt-dlp[default]` bringt `yt-dlp-ejs` mit) und erzeugt `Backend/.env`
mit einem zufälligen Token. Mit `--launchd` wird zusätzlich ein Autostart eingerichtet.

Manuell:

```bash
cd Backend
python3.12 -m venv .venv
.venv/bin/pip install -r requirements.txt
cp .env.example .env   # Token eintragen
.venv/bin/python -m media_service
```

## Erreichbarkeit vom iPhone

1. **Empfohlen: Tailscale** auf Mac und iPhone. `MEDIA_SERVICE_HOST=100.x.y.z` (Tailscale-IP des Macs), `MEDIA_SERVICE_ALLOW_LAN=1`.
   In der App: `http://100.x.y.z:8787`.
2. **Heimnetz (WLAN):** `MEDIA_SERVICE_HOST=192.168.x.y`, `MEDIA_SERVICE_ALLOW_LAN=1`. In der App `http://192.168.x.y:8787`.
   iOS fragt beim ersten Zugriff nach „Lokales Netzwerk“ – erlauben.
3. Für die TikTok-Anmeldung braucht TikTok eine **https**-Redirect-URI. Mit `tailscale serve --https=443 http://127.0.0.1:8787`
   erhältst du `https://<mac>.<tailnet>.ts.net`; trage `https://<mac>.<tailnet>.ts.net/v1/oauth/tiktok/callback` als
   `TIKTOK_REDIRECT_URI` und im TikTok-Developer-Portal ein.

## Tests

```bash
cd Backend
.venv/bin/pip install -r requirements-dev.txt
.venv/bin/python -m pytest -q
```

Die Tests prüfen URL-Validierung/SSRF, Formatauswahl, Authentifizierung, Job-Lebenszyklus inkl. Abbruch, OAuth-Ablauf (gemockt)
und – falls FFmpeg installiert ist – echte FFmpeg/ffprobe-Verifikation und VP9→H.264-Umwandlung.
Echte Plattform-Downloads werden in CI **nicht** ausgeführt (Plattformen blockieren Rechenzentrums-IPs, z. B. YouTube-Bot-Prüfung);
siehe `docs/TEST_REPORT.md` für das Testprotokoll auf dem eigenen Mac.

## API (v1)

| Methode | Pfad | Zweck |
| --- | --- | --- |
| GET | `/v1/health` | Version, yt-dlp-Version, FFmpeg/ffprobe, JS-Runtime, aktive Jobs |
| POST | `/v1/analyze` | `{url}` → Titel, Dauer, Thumbnail, reale Formate |
| POST | `/v1/jobs` | `{url, format_id, container, rights_basis}` → Job |
| GET | `/v1/jobs/{id}` | Status, Fortschritt, Fehler, Dateimetadaten |
| POST | `/v1/jobs/{id}/cancel` | Abbrechen |
| GET | `/v1/jobs/{id}/file` | Fertige Datei |
| DELETE | `/v1/jobs/{id}` | Auftrag + Dateien löschen |
| POST | `/v1/oauth/tiktok/start` | Autorisierungs-URL (PKCE) |
| GET | `/v1/oauth/tiktok/callback` | Browser-Callback von TikTok → `creatorstudio://oauth/tiktok?handoff=…` |
| POST | `/v1/oauth/tiktok/handoff` | Einmalige Token-Übergabe an die App |
| POST | `/v1/oauth/tiktok/refresh` | Token erneuern |
