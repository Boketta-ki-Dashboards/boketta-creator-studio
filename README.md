# Boketta Creator Studio

Natives iOS-/iPadOS-Creator-Dashboard (SwiftUI + SwiftData) zur Verwaltung von Social-Media-Accounts, Content-Produktion,
Uploadplanung, Prompts, Statistiken und Mediendateien – ohne Abos, ohne Werbung, lokal auf dem Gerät.

**Version 0.2.0** (enthält 0.1 „Creator Workspace“ + 0.2 „Download & Media Center“).
Primär für iPhone 17 Pro, mit eigenem iPad-Layout (Sidebar). Minimum: iOS 18.

![CI](https://github.com/Boketta-ki-Dashboards/boketta-creator-studio/actions/workflows/ci.yml/badge.svg)

## Funktionen

| Bereich | Inhalt |
| --- | --- |
| **Home** | Konfigurierbares Dashboard (11 Module), globaler Accountfilter, Schnellaktionen |
| **Kalender** | Tag/Woche/Monat/Agenda, Filter Accounts → Formate → Zusatzfilter, Uploadslots je Account/Wochentag, Drag & Drop, Wochenvorlage, ICS-Export, Erinnerungen |
| **Content** | Beiträge, Kanban mit eigenen Status, Ideen, Serien mit Folgennummern, Prompt Manager (A–D) + Prompt Builder |
| **Tools** | Downloader (native Engine + optionaler Mac-Service), Medienbibliothek, Video-Tools (Zielgröße 25/28/30 MB, Konvertierung, Schnitt, Zusammenfügen, Ton, Seitenverhältnis, Thumbnail, Safe-Area) |
| **Mehr** | Accounts (offizielle APIs: YouTube, Instagram, TikTok), Analytics (Swift Charts, altersbereinigte Vergleiche), Einstellungen, Backup, Systemstatus |

## Schnellstart

```bash
git clone https://github.com/Boketta-ki-Dashboards/boketta-creator-studio.git
cd boketta-creator-studio
cp Configs/Local.xcconfig.example Configs/Local.xcconfig   # Team-ID + Bundle-Präfix eintragen
open CreatorStudio.xcodeproj                                # Schema „CreatorStudio“, iPhone wählen, ⌘R
```

Ausführlich: [docs/INSTALLATION.md](docs/INSTALLATION.md). Optionaler Mac-Service für Plattform-Downloads:
[docs/DOWNLOADER_SETUP.md](docs/DOWNLOADER_SETUP.md). Offizielle Statistik-APIs: [docs/API_SETUP.md](docs/API_SETUP.md).

## Projektstruktur

```
CreatorStudio/            App-Quellcode (synchronisierte Xcode-Gruppe)
  App/ DesignSystem/ Models/ Services/
  Dashboard/ Accounts/ Calendar/ ContentPlanner/ PromptManager/ Analytics/ Settings/
  MediaLibrary/ Downloader/ VideoTools/ Resources/ Info.plist
CreatorStudio.xcodeproj   generiert durch Scripts/generate_xcodeproj.py
Packages/CreatorStudioCore  plattformneutrale Logik + Tests (iOS/macOS/Linux)
Tests/CreatorStudioTests  App-Tests (Abnahme-Workflows, echte Medienverarbeitung)
Backend/                  optionaler privater Mac-Media-Service (FastAPI, yt-dlp, FFmpeg) + Tests
Configs/                  xcconfig (persönliche Signierung in Local.xcconfig, git-ignoriert)
Scripts/                  Projektgenerator, Simulatorauswahl, Mac-Setup
Reference/                Original-Web-App (unverändert, nur Referenz)
docs/                     Dokumentation
```

## Dokumentation

[Projektumfang](docs/PROJECT_SCOPE.md) · [Referenzanalyse](docs/REFERENCE_ANALYSIS.md) · [Funktionsmatrix](docs/FEATURE_MATRIX.md) ·
[Architektur](docs/ARCHITECTURE.md) · [Implementierungsstatus](docs/IMPLEMENTATION_STATUS.md) · [Testbericht](docs/TEST_REPORT.md) ·
[API-Einrichtung](docs/API_SETUP.md) · [Downloader](docs/DOWNLOADER_SETUP.md) · [Installation](docs/INSTALLATION.md) ·
[Roadmap](docs/ROADMAP.md) · [Changelog](docs/CHANGELOG.md)

## Grundsätze

- Keine erfundenen Statistiken: jede Zahl hat Quelle (manuell, CSV, offizielle API) und Zeitpunkt.
- Keine Secrets im Repository oder App-Bundle; Tokens nur im iOS-Schlüsselbund.
- Kein automatisches Posting ohne offizielle Schnittstelle, keine Browserautomatisierung.
- Downloads nur für rechtmäßig herunterladbare Inhalte; keine Umgehung von Logins, DRM oder Download-Sperren.
- Das Repository ist öffentlich: keine Account-Daten, Medien oder Zugangsdaten committen.
