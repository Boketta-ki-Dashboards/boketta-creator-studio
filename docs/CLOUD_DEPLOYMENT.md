# Cloud-Media-Service – Downloads ohne eingeschalteten Mac

Der bisherige Mac-Media-Service (FastAPI + yt-dlp + FFmpeg) läuft jetzt auch als **Container in der Cloud**.
Creator Studio fragt zuerst den Cloud-Dienst, den Mac nur noch als Ausweichweg. Für die TikTok-Anmeldung wird
dieser Dienst **nicht** gebraucht (dafür gibt es den Cloudflare-Worker, siehe `TIKTOK_QUICKSTART.md`).

## Was realistisch funktioniert (ehrlich)

| Plattform | Aus der Cloud | Grund |
| --- | --- | --- |
| TikTok (eigene/erlaubte öffentliche Videos) | meist ja | yt-dlp-Extraktor, H.264 meist direkt verfügbar |
| YouTube / Shorts | **unzuverlässig** | YouTube blockiert Rechenzentrums-IP-Adressen häufig mit Bot-Prüfung („Sign in to confirm you're not a bot“). Der Dienst meldet das und umgeht es nicht. |
| Instagram Reels / Videos | **unzuverlässig** | Instagram verlangt von Rechenzentren oft eine Anmeldung. Ohne Login wird nichts umgangen. |
| Direkte Mediendateien (.mp4/.mov …) | ja – ohne Dienst | lädt die App selbst |

Eine **dauerhaft kostenlose, unabhängige und für alle Plattformen zuverlässige** Lösung gibt es nicht: Die
Plattformen sperren gezielt Server-Adressen. Für YouTube und Instagram bleibt der Mac (private Internetadresse)
der zuverlässigste Weg. Nichts davon wird umgangen – keine Cookies, keine Logins, kein DRM.

## Hosting-Optionen (Stand 29.11.2026, bitte bei Anmeldung prüfen)

| Anbieter | Kostenlos | Ressourcen | Verhalten | Karte nötig? |
| --- | --- | --- | --- | --- |
| **Koyeb** (empfohlen) | 1 Free-Instanz | 512 MB RAM, 0,1 vCPU, 2 GB SSD, Region **Frankfurt** | schläft nach 1 h ohne Anfragen, Start in Sekunden | laut Doku nicht angegeben |
| **Render** | 750 Instanzstunden/Monat | 512 MB RAM, 0,1 CPU | schläft nach 15 min, Start ~1 min | ohne Karte möglich, Traffic-Grenzen |
| **Google Cloud Run** | großes Gratis-Kontingent | frei wählbar, Anfrage-Timeout bis 60 min | skaliert auf 0 | Abrechnungskonto erforderlich |
| Fly.io | kleines Monatsguthaben | – | – | Karte erforderlich |

Hinweise: 0,1 vCPU ist für Neukodierung (VP9→H.264) langsam; der Dienst wählt daher bevorzugt Formate, die
nicht umgewandelt werden müssen. Standardgrenzen im Cloud-Modus: 500 MB pro Datei, 1 gleichzeitiger Auftrag.
GitHub Actions wird **nicht** als Download-Hosting verwendet (nur für Tests).

## Variante A – Koyeb (Frankfurt)

1. Konto auf <https://www.koyeb.com> anlegen.
2. **Create Service → GitHub** → dieses Repository wählen (oder einen eigenen Fork).
3. Builder: **Dockerfile**, Arbeitsverzeichnis/Build-Kontext: `Backend`, Dockerfile: `Backend/Dockerfile`.
4. Instanz: **Free**, Region **Frankfurt**, Port **8080**, Health-Check-Pfad `/healthz`.
5. Umgebungsvariable **`MEDIA_SERVICE_TOKEN`** als Secret anlegen: mindestens 40 zufällige Zeichen
   (z. B. `python3 -c "import secrets; print(secrets.token_urlsafe(48))"`). `MEDIA_SERVICE_MODE=cloud` ist im Image gesetzt.
6. Deploy → Adresse kopieren (z. B. `https://creatorstudio-media-DEINNAME.koyeb.app`).

## Variante B – Render (Blueprint)

1. <https://render.com> → **New → Blueprint** → Repository → Blueprint-Pfad `Cloud/media-service/render.yaml`.
2. Render erzeugt `MEDIA_SERVICE_TOKEN` automatisch (Service → Environment → Wert kopieren).
3. Adresse z. B. `https://creatorstudio-media.onrender.com`.

## Variante C – Google Cloud Run (zuverlässigste, Abrechnungskonto nötig)

```bash
gcloud run deploy creatorstudio-media --source Backend --region europe-west3 --allow-unauthenticated --max-instances 1 --memory 1Gi --timeout 3600 --set-env-vars MEDIA_SERVICE_TOKEN=DEIN_LANGES_TOKEN
```

`--allow-unauthenticated` bedeutet nur, dass Google selbst nicht prüft – der Dienst verlangt weiterhin das Token.
`--max-instances 1` hält Aufträge auf einer Instanz.

## In Creator Studio eintragen

Mehr → Einstellungen → **Verbindungen → „2 · Cloud-Media-Service“**: Adresse + Token speichern →
**Verbindung testen**. Danach erscheint im Downloader nur noch eine kurze Statuszeile („Cloud-Dienst bereit“).

## Sicherheit

- Jede Anfrage braucht das Token (≥ 40 Zeichen im Cloud-Modus), `/healthz` verrät nichts.
- Keine freie Proxy-Funktion: nur TikTok-, Instagram- und YouTube-Einzellinks sowie direkte Dateien, SSRF-Schutz
  (keine internen Adressen), keine Playlists, keine Cookies.
- Dateien liegen nur temporär im Container und werden nach dem Abruf bzw. nach 1 Stunde gelöscht.
- Getestet in CI: Image-Build, Start im Cloud-Modus, `/healthz`, Token-Pflicht (401), FFmpeg/yt-dlp/Deno vorhanden,
  Abbruch bei zu kurzem Token.
