# Downloader einrichten

## Zwei Provider, eine Oberfläche

| Provider | Läuft auf | Kann | Kann nicht |
| --- | --- | --- | --- |
| **A – Native iOS-Engine** | iPhone | Direkte Mediendateien per http(s) (`.mp4`, `.mov`, `.m4v`, `.m4a`, `.mp3`, `.wav`, Bilder). Prüft vorab per HEAD Inhaltstyp und Größe, lädt per Background-URLSession, verifiziert die Datei. | Plattformseiten auflösen (TikTok/Instagram/YouTube), HLS-Streams, Webseiten auslesen |
| **B – Mac-Media-Service** | dein Mac | Einzelne TikTok-Videos, Instagram-Reels/-Beiträge, YouTube-Videos/Shorts via yt-dlp + FFmpeg; reale Qualitätsstufen; MP4/MOV/M4A/MP3 | Private/anmeldepflichtige Inhalte, DRM, Playlists, Profile, Stories, Livestreams |

Die App wählt automatisch: Plattformlink → Mac-Service, direkte Datei → native Engine. Der verwendete Provider wird in
Analyse, Warteschlange und Verlauf angezeigt. Ist der Mac aus oder nicht erreichbar, zeigt die App
„Mac nicht erreichbar“ samt Ursache; direkte Dateien funktionieren weiter.

**Rechtliches:** Lade nur Inhalte, die du herunterladen darfst (eigene Inhalte, Lizenz/Erlaubnis, Creative Commons, gemeinfrei).
Die App verlangt dafür je Plattform-Download eine Rechtegrundlage und speichert sie am Medium. Es werden keine Zugangsbeschränkungen,
DRM oder deaktivierte Download-Freigaben umgangen; der Service nutzt keine Cookies oder Logins.

## Seit 0.3: Cloud zuerst, Mac als Ausweichweg

Plattformlinks (TikTok, Instagram, YouTube) laufen bevorzugt über den **Cloud-Media-Service** (gleicher Code als
Container, siehe [CLOUD_DEPLOYMENT.md](CLOUD_DEPLOYMENT.md)) – dann muss der Mac nicht eingeschaltet sein. Ist kein
Cloud-Dienst eingerichtet oder nicht erreichbar, nutzt die App den Mac-Media-Service. Eine Ablehnung durch die
Plattform (Login-Pflicht, Bot-Prüfung, DRM) wird nicht „weitergereicht“ – sie gilt überall gleich und wird angezeigt.
Link-Vorschauen (Titel, Autor, Vorschaubild) kommen für TikTok und YouTube über die offiziellen oEmbed-Schnittstellen.

## Mac-Media-Service in 5 Minuten

Voraussetzungen: macOS auf Apple Silicon (z. B. MacBook Pro M1), Homebrew, optional Tailscale.

```bash
git clone https://github.com/Boketta-ki-Dashboards/boketta-creator-studio.git
cd boketta-creator-studio
Scripts/setup_media_service_mac.sh            # installiert python@3.12, ffmpeg, deno, venv, erzeugt Backend/.env mit Token
```

`Backend/.env` anpassen:

```ini
MEDIA_SERVICE_HOST=100.x.y.z        # Tailscale-IP des Macs (tailscale ip -4) – oder LAN-IP 192.168.x.y
MEDIA_SERVICE_ALLOW_LAN=1
MEDIA_SERVICE_PORT=8787
```

Starten (Vordergrund):

```bash
cd Backend && .venv/bin/python -m media_service
```

Autostart beim Anmelden:

```bash
Scripts/setup_media_service_mac.sh --launchd
```

In der App: **Einstellungen → Mac-Media-Service**

1. Adresse: `http://100.x.y.z:8787` (bzw. LAN-IP).
2. Zugriffstoken: Wert von `MEDIA_SERVICE_TOKEN` aus `Backend/.env` einfügen (wird im iOS-Schlüsselbund gespeichert).
3. „Verbindung testen“ → Status „Verbunden“ mit yt-dlp-Version, FFmpeg und JavaScript-Runtime.
4. Beim ersten Zugriff fragt iOS nach „Lokales Netzwerk“ → erlauben.

## Bedienung

1. Link kopieren (z. B. „Link kopieren“ in TikTok).
2. Tools → Downloader → Einfügen-Button (oder Link eintippen) → Plattform wird sofort erkannt.
3. „Medieninformationen abrufen“ → Titel, Thumbnail, Dauer, **real verfügbare** Qualitätsstufen mit Codec und Größe
   (exakt oder „≈“ wenn die Plattform nur Schätzwerte meldet). Höhere Auflösungen als die Quelle werden nie angeboten.
4. Qualität, Dateiformat (MP4/MOV bzw. M4A/MP3), Rechtegrundlage, optional Account/Beitrag und „Nach Abschluss in Fotos speichern“.
5. „Download starten“ → Warteschlange mit Fortschritt, Geschwindigkeit, Restzeit, Abbrechen.
6. Fertig erst, wenn die Datei geprüft ist: nicht leer, Video-/Tonspur lesbar, Dauer > 0, Größe = vom Mac gemeldete Größe (SHA-256 auf dem Mac).
7. Ergebnis in der Medienbibliothek: In Fotos, In Dateien, Teilen, Bearbeiten (Video-Tools), Account/Beitrag zuordnen.

Mehrere Links: Umschalter „Mehrere Links“, ein Link pro Zeile → beste verfügbare Qualität bzw. Original.

## Hintergrund & Grenzen von iOS

- Übertragungen laufen über eine Background-URLSession weiter, wenn die App in den Hintergrund geht.
- Die Verarbeitung auf dem Mac (yt-dlp/FFmpeg) läuft unabhängig; die App fragt den Status ab, sobald sie wieder aktiv ist.
- Wird die App beendet, während eine Übertragung lief, setzt iOS sie fort oder die App markiert sie beim nächsten Start als
  unterbrochen („Erneut versuchen“).
- Es gibt keinen dauerhaft laufenden Hintergrundprozess auf dem iPhone.

## Fehlerbilder

| Meldung | Ursache / Lösung |
| --- | --- |
| „… benötigen den optionalen Mac-Media-Service“ | Service nicht eingerichtet → Einstellungen |
| „Mac-Media-Service nicht erreichbar“ | Mac aus/Schlaf, anderes Netz, Tailscale aus, Service nicht gestartet, falsche IP |
| „Zugriff verweigert: Das Service-Token ist falsch“ | Token in der App ≠ `MEDIA_SERVICE_TOKEN` |
| „YouTube verlangt … Bot-Bestätigung“ | Typisch für Server-IPs; auf dem Heim-Mac selten. Cookies werden bewusst nicht genutzt. |
| „Der Inhalt erfordert eine Anmeldung oder ist privat“ | Private/gesperrte Inhalte werden nicht umgangen |
| „Der Link liefert keine Mediendatei“ | Webseite statt Datei – native Engine liest keine Webseiten aus |
| „Prüfung fehlgeschlagen: …“ | Datei leer/beschädigt oder Größe stimmt nicht → erneut versuchen |
| „Keine Netzwerkverbindung“ | iPhone offline |

## yt-dlp aktuell halten

Plattformen ändern sich häufig. Regelmäßig aktualisieren:

```bash
cd Backend && .venv/bin/pip install -U "yt-dlp[default]"
```

Seit yt-dlp 2025.11 wird für YouTube eine JavaScript-Runtime benötigt (Deno, über das Setup-Skript installiert;
`yt-dlp-ejs` ist in `yt-dlp[default]` enthalten).
