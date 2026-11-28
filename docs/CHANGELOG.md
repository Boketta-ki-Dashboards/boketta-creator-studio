# Changelog

## Unveröffentlicht – Feinschliff nach CI-Sichtprüfung (2026-11-28)

### Behoben
- Accountübersicht im Dashboard: Kennzahlen rutschen auf schmalen Displays unter den Namen statt mitten im Wort umzubrechen.
- iPad-Dashboard: zwei unabhängige Spalten – Karten werden nicht mehr auf die Höhe der Nachbarkarte gestreckt.
- Beitragskarte: Account-Farbbalken passt sich immer der Inhaltshöhe an.
- Plattform-Symbol am Account-Avatar ist im Dunkelmodus sichtbar.
- CI-Screenshots öffnen die Module per DEBUG-Startargument (statt `simctl openurl`, das einen Systemdialog zeigte).

## 0.2.0 – Download & Media Center (2026-11-27)

### Neu
- Universeller Downloader mit zwei Providern: native iOS-Engine (direkte Mediendateien, Background-URLSession) und optionaler privater Mac-Media-Service (TikTok, Instagram, YouTube via yt-dlp + FFmpeg).
- Automatische Plattformerkennung, Analyse realer Qualitätsstufen (keine Hochskalierung), MP4/MOV/M4A/MP3, Rechtegrundlage je Download.
- Warteschlange (max. 2 parallel), Fortschritt, Geschwindigkeit, Restzeit, Abbrechen, Erneut versuchen, Verlauf, Fehlerdetails, Mehrfach-Links.
- Verifikation: Download gilt erst als erfolgreich bei realer, nicht leerer, lesbarer Datei (App) + ffprobe/SHA-256 (Mac).
- Medienbibliothek: Import aus Fotos und Dateien, SHA-256-Duplikaterkennung, Suche/Filter/Sortierung, Mehrfachauswahl, Vorschau (AVKit/Quick Look), Speicherübersicht, fehlende/verwaiste Dateien, Account-/Beitragszuordnung, Tags, Favoriten.
- Export in Fotos (nur „Hinzufügen“-Berechtigung, ohne Neukodierung), in Dateien (Dokumentenauswahl), Share Sheet.
- Video-Tools (AVFoundation): Komprimierung auf Zielgröße (25/28/30 MB/eigener Wert, gemessene Abweichung, bis zu 3 Korrekturdurchgänge – bei starker Überschreitung zusätzlich mit reduzierter Auflösung), Konvertieren (MP4/MOV, H.264/HEVC), Auflösung, Zuschneiden, Zusammenfügen, Ton entfernen/extrahieren, Lautstärke, Seitenverhältnis mit Farbe/Unschärfe, Thumbnail, Safe-Area-Vorschau.
- Mac-Media-Service (`Backend/`): FastAPI, Token-Auth, Allowlist/SSRF-Schutz, Job-Queue, TTL-Bereinigung, VP9→H.264, TikTok-OAuth-Token-Tausch; Setup-Skript + launchd.

## 0.1.0 – Creator Workspace (2026-11-27)

### Neu
- Natives SwiftUI-Projekt (iOS 18+, iPhone + iPad), reproduzierbar generiertes Xcode-Projekt, CI auf macOS 26/Xcode 26.
- Designsystem aus der Web-Referenz (Glas, Mint, Ambient-Hintergrund, Hell/Dunkel).
- Dashboard mit 11 konfigurierbaren Modulen, globaler Accountfilter mit gespeicherten Filtern.
- Accountverwaltung (beliebig viele Plattformen, Farben/Symbole, Profilbild, Zeitzone, Postingziele, Standards, Uploadzeiten, Archiv, Löschfolgen).
- Offizielle Statistik-Anbindungen (YouTube Data API, Instagram API, TikTok Display API über Mac-Service) mit Quelle/Zeitpunkt; manuelle Erfassung und CSV-Import (kompatibel zur Web-Referenz).
- Content-Kalender (Tag/Woche/Monat/Agenda), Filterreihenfolge Accounts → Formate → Zusatzfilter, Uploadslots, Drag & Drop, Wochenvorlage, ICS-Export, Erinnerungen.
- Beiträge mit vollständiger Detailansicht, Kanban mit frei definierbaren Status, Caption-Zähler mit Limits, Kopierfunktionen, Checklisten, Änderungsverlauf.
- Ideenbibliothek, Content-Serien mit Folgennummerierung, Prompt Manager (Ebenen A–D, Versionen, Variablen, Builder, Snapshots).
- Analytics mit Swift Charts, Periodenvergleich, altersbereinigter Performance nach Uploadzeit/Wochentag/Format/Kategorie/Serie, Werbeausgaben/Kosten pro Follower.
- Upload-Assistent, lokale Mitteilungen, JSON-Backup/Restore, CSV-Export, automatische lokale Backups, Systemstatus.
