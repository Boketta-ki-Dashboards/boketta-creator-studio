# Projektumfang: Version 0.1 + 0.2

Persönliches, natives Creator-Dashboard für iPhone (primär iPhone 17 Pro) und iPad. SwiftUI + SwiftData, lokal und offline nutzbar,
ohne kostenpflichtige Dienste. Die Web-App unter `Reference/` ist die visuelle und funktionale Referenz (siehe `REFERENCE_ANALYSIS.md`).

## Version 0.1 – Creator Workspace

Dashboard (konfigurierbar) · Accountverwaltung (beliebig viele Accounts/Plattformen, lokal vs. offiziell verbunden) · Live-Statistiken über
offizielle APIs soweit ohne Freigabe möglich, sonst manuell/CSV, jede Zahl mit Quelle und Zeitpunkt · Content-Kalender (Tag/Woche/Monat/Agenda,
Filter Accounts → Formate → optional) · Uploadplanung mit Zeitfenstern je Account/Wochentag · Kanban-Produktionsplaner mit frei definierbaren
Status · Beitrags-Detailansicht mit Caption-Zählung · Content-Serien · Ideen · Prompt Manager (A Bibliothek, B Account, C Serie, D Beitrag-Snapshot)
mit Builder · Analytics · Upload-Assistent mit Erinnerungen · Backup/Restore.

## Version 0.2 – Download & Media Center

Universeller Downloader (native Engine für direkte Dateien + optionaler privater Mac-Media-Service mit yt-dlp/FFmpeg für TikTok, Instagram,
YouTube) · reale Qualitätsstufen · Warteschlange/Verlauf · Export in Fotos und Dateien · Medienbibliothek · Video-Tools (Zielgrößen-Komprimierung,
Konvertierung, Auflösung, Schnitt, Zusammenfügen, Ton, Seitenverhältnis, Thumbnail, Safe-Area-Vorschau).

## Leitplanken

- Keine WebView-Verpackung, keine Fake-Funktionen, keine erfundenen Statistiken, keine funktionslosen Buttons.
- Demo-Daten nur in DEBUG-Builds mit Startargument `-CreatorStudioDemoData` (In-Memory) für Screenshots.
- Keine Secrets im Bundle/Repo; Tokens nur im iOS-Schlüsselbund, TikTok-Secret nur in `Backend/.env`.
- Kein automatisches Posting ohne offizielle, genehmigte Schnittstelle; keine Browserautomatisierung.
- Downloads nur für rechtmäßig herunterladbare Inhalte; keine Umgehung von Login, DRM oder deaktivierten Downloads; kein offener Proxy.
- Builds und Tests werden nur als erfolgreich bezeichnet, wenn sie tatsächlich gelaufen sind (CI-Protokolle, `TEST_REPORT.md`).

## Abweichungen von der Vorgabe (begründet)

| Vorgabe | Umsetzung | Grund |
| --- | --- | --- |
| Teilen-Erweiterung für Links | URL-Schema `creatorstudio://idea?text=…` / `download?url=…` (für Kurzbefehle) | Eine Share-Extension braucht App-Group-Entitlement + gemeinsamen Store; für kostenlose Signierung unpraktisch → 0.3 |
| Automatische Aktualisierung von Statistiken | Manuelle „Live aktualisieren“-Aktion + Freshness-Anzeige | Background-Refresh ist unzuverlässig und braucht zusätzliche Infrastruktur → 0.3 |
| Gesichtsverpixelung, Stabilisierung (Prio B) | Zurückgestellt | Aufwand/Nutzen in dieser Runde; andere B-Tools umgesetzt |
| MP3-Export auf dem iPhone | M4A nativ; MP3 über den Mac-Service | iOS hat keinen MP3-Encoder |
| Mehrsprachigkeit der Referenz | Deutsch, Strings lokalisierbar | Persönliche App |
| Eigene Modelle `UploadSchedule`, `ExportJob`, `DashboardConfiguration`, `CalendarFilterConfiguration`, `UserSettings`, `PromptVariable` | In `ContentPost`, `MediaOperationRecord`, `AppSettings`, `SavedFilter`, JSON-Variablen am Template zusammengeführt | Keine doppelte Speicherung (siehe `ARCHITECTURE.md`) |
