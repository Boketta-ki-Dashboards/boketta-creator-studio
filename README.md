# Boketta Creator Studio

Natives iOS-/iPadOS-Creator-Dashboard (SwiftUI + SwiftData) zur Verwaltung von Social-Media-Accounts, Content-Produktion,
Uploadplanung, Prompts, Statistiken und Mediendateien – ohne Abos, ohne Werbung, lokal auf dem Gerät.

**Version 0.4.0** (enthält 0.1 „Creator Workspace“, 0.2 „Download & Media Center“, 0.3 „Connectivity & Workflow“,
0.4 „Creator Pro Tools“). Primär für iPhone 17 Pro, mit eigenem iPad-Layout (Sidebar). Minimum: iOS 18.

![CI](https://github.com/Boketta-ki-Dashboards/boketta-creator-studio/actions/workflows/ci.yml/badge.svg)

## Neu in 0.3 / 0.4

- **TikTok-Accounts direkt verbinden** – offizielle Anmeldung, Live-Statistiken, mehrere Accounts, ohne Mac
  (kostenloser Cloudflare-Worker als Schlüsselverwahrer): [TikTok-Quickstart](docs/TIKTOK_QUICKSTART.md)
- **Downloader ohne Mac** über einen privaten Cloud-Media-Service (Container), Mac nur noch Ausweichweg:
  [Cloud-Deployment](docs/CLOUD_DEPLOYMENT.md)
- **Neuer Beitragseditor**: Masterprompt · Medien · Caption in einem Schritt, Slideshows bis 35 Bilder mit fester
  Reihenfolge, 40 000-Zeichen-Captions, Kopieren überall, KI-Kennzeichnung, Entwürfe ohne Pflichtfelder:
  [Workflow-Redesign](docs/WORKFLOW_REDESIGN.md)
- **An TikTok übergeben** über Share Kit (offizielles SDK), Entwurfs-Upload oder manuell – Übergabe ≠ Veröffentlichung:
  [Share Kit](docs/TIKTOK_SHARE_KIT.md)
- **Einfache Prompt-Bibliothek**, Kalender mit Wischgesten und Tagesblatt, keine Scrollbalken
- **Pro Tools**: Gesichter verpixeln (lokal), Stabilisieren, Transkript & Untertitel (SRT/VTT, einbrennen),
  Upload-Zeit-Empfehlungen, Beitragsperformance, Werbekampagnen, Kurzbefehle

## Funktionen

| Bereich | Inhalt |
| --- | --- |
| **Home** | Konfigurierbares Dashboard, Accountkarten mit Live-Werten und Veränderung, Pull-to-Refresh, globaler Accountfilter |
| **Kalender** | Tag/Woche/Monat/Agenda, Wischen zwischen Zeiträumen, Tagesblatt mit Schnellerstellung, Filter Accounts → Formate → Zusatzfilter, Uploadslots, Drag & Drop, ICS-Export, Erinnerungen |
| **Content** | Beiträge mit integriertem Editor, Kanban, Ideen, Serien, persönliche Prompt-Bibliothek (Erweitert: Ebenen A–D, Variablen, Versionen, Builder) |
| **Tools** | Downloader (Cloud → Mac → nativ), Medienbibliothek, Video-Tools (Zielgröße, Konvertierung, Schnitt, Zusammenfügen, Ton, Seitenverhältnis, Thumbnail, Safe-Area, Verpixeln, Stabilisieren, Untertitel) |
| **Mehr** | Accounts (TikTok-Verbindung, YouTube, Instagram), Analytics (Swift Charts, altersbereinigt, Empfehlungen, Kampagnen), Einstellungen (Verbindungen), Backup, Systemstatus |

## Schnellstart

```bash
git clone https://github.com/Boketta-ki-Dashboards/boketta-creator-studio.git
```

```bash
cd boketta-creator-studio
```

```bash
cp Configs/Local.xcconfig.example Configs/Local.xcconfig
```

`Configs/Local.xcconfig` mit Team-ID und Bundle-Präfix füllen, dann:

```bash
open CreatorStudio.xcodeproj
```

Schema „CreatorStudio“, dein iPhone wählen, ⌘R. Ausführlich: [docs/INSTALLATION.md](docs/INSTALLATION.md).

## Projektstruktur

```
CreatorStudio/            App-Quellcode (synchronisierte Xcode-Gruppe)
  App/ DesignSystem/ Models/ Services/ Connectivity/ Editor/
  Dashboard/ Accounts/ Calendar/ ContentPlanner/ PromptManager/ Analytics/ Settings/
  MediaLibrary/ Downloader/ VideoTools/ Resources/ Info.plist
CreatorStudio.xcodeproj   generiert durch Scripts/generate_xcodeproj.py (inkl. TikTok OpenSDK via SPM)
Packages/CreatorStudioCore  plattformneutrale Logik + Tests (iOS/macOS/Linux)
Tests/CreatorStudioTests  App-Tests (Migration, Abnahme-Workflows, echte Medienverarbeitung)
Cloud/connect-worker/     Boketta Connect: TikTok-OAuth-Broker (Cloudflare Worker) + Tests
Cloud/media-service/      Render-Blueprint für den Cloud-Media-Service
Backend/                  Media-Service (FastAPI, yt-dlp, FFmpeg) für Mac oder Container (Dockerfile) + Tests
Configs/                  xcconfig (persönliche Werte in Local.xcconfig, git-ignoriert)
Scripts/                  Projektgenerator, Simulatorauswahl, Mac-Setup
Reference/                Original-Web-App (unverändert, nur Referenz)
docs/                     Dokumentation
```

## Dokumentation

[Installation](docs/INSTALLATION.md) · [TikTok-Quickstart](docs/TIKTOK_QUICKSTART.md) · [Cloud-Deployment](docs/CLOUD_DEPLOYMENT.md) ·
[Share Kit](docs/TIKTOK_SHARE_KIT.md) · [Connectivity-Analyse](docs/CONNECTIVITY_ANALYSIS.md) · [Workflow-Redesign](docs/WORKFLOW_REDESIGN.md) ·
[Migration](docs/MIGRATION_REPORT.md) · [Performance](docs/PERFORMANCE_AUDIT.md) · [UI-Audit](docs/UI_AUDIT.md) ·
[Implementierungsstatus](docs/IMPLEMENTATION_STATUS.md) · [Testbericht](docs/TEST_REPORT.md) · [API-Einrichtung](docs/API_SETUP.md) ·
[Downloader](docs/DOWNLOADER_SETUP.md) · [Architektur](docs/ARCHITECTURE.md) · [Roadmap](docs/ROADMAP.md) · [Changelog](docs/CHANGELOG.md)

## Grundsätze

- Keine erfundenen Statistiken: jede Zahl hat Quelle (manuell, CSV, offizielle API) und Zeitpunkt.
- Keine Secrets im Repository oder App-Bundle; Tokens nur im iOS-Schlüsselbund, Client-Secret nur im eigenen Worker.
- Keine vorgetäuschten Verbindungen oder Veröffentlichungen; eine Übergabe an TikTok ist keine Veröffentlichung.
- Kein automatisches Posting ohne offizielle Schnittstelle, keine Browserautomatisierung, keine Scraper.
- Downloads nur für rechtmäßig herunterladbare Inhalte; keine Umgehung von Logins, Bot-Prüfungen, DRM oder Download-Sperren.
- Das Repository ist öffentlich: keine Account-Daten, Medien oder Zugangsdaten committen.
