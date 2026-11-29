# Referenzanalyse – Boketta Social Media Manager (Web)

Stand: 27.11.2026 · Quelle: `Reference/` (unverändert, nur gelesen)

## 1. Vollständigkeit der Referenzdateien

| Datei / Ordner | Vorhanden | Größe | Bemerkung |
| --- | --- | --- | --- |
| `Reference/index.html` | ✅ | 3.702.163 B | Ein-Datei-Build (React 19, gebündelt, ~944 KB JS + 61 KB CSS, 3 eingebettete TTF-Fonts, 1 PNG-Logo) |
| `Reference/backgrounds/` | ✅ | `blocks-1.jpg`, `blocks-2.jpg`, `quote-night.png`, `credits.txt` | Hintergrundbilder des Zitate-Studios (CC BY-SA 4.0 bzw. eigenes KI-Bild) |
| `Reference/media-engine/` | ✅ | `ffmpeg-core.wasm` (32,2 MB), `ffmpeg-core.js`, `ffmpeg.js`, `814.ffmpeg.js`, Lizenzen | @ffmpeg/ffmpeg 0.12.15 (MIT) + @ffmpeg/core 0.12.10 (GPL-2.0-or-later) |
| Lizenzen | ✅ | `license-dejavu.txt`, `license-simple-icons.txt`, `license-fix-webm-duration.txt` | |
| `Reference/testdaten.csv` | ✅ | 3 Demo-Zeilen | Spalten `title,platform,category,format,country,date,views,likes,spend,url` |
| `Reference/netlify.toml` | ✅ | | Verweist auf eine vollständige Next.js-App + Media-Worker unter `src/` – **nicht** im Archiv enthalten |

Die HTML-Datei ist ein **Testbuild** („Boketta · Testversion“). Mehrere Module rufen `/api/*`-Endpunkte einer nicht
mitgelieferten Next.js-/Netlify-Backend-App auf und zeigen ohne diese nur Hinweise. Die Analyse unten unterscheidet daher
streng zwischen „im Browser lauffähig“ und „benötigt fehlendes Backend“.

Methode: Entbündeln von CSS/JS, AST-Analyse der 17 Hauptkomponenten (acorn), Extraktion aller UI-Texte, Auswertung der
`localStorage`-Schlüssel und Playwright-Screenshots aller Module in Hell/Dunkel (1400 px) und Mobil (402 px).

## 2. Struktur & Navigation

- Einstieg: Landingpage („Weniger Tabs. Mehr dein Ding.“), Hash-Routing (`#home`, `#planner` …).
- Topbar (`.topbar.glass`): Boketta-Logo + „Social Media Management“, Sprachwahl (DE/EN/RU), Hell/Dunkel, Hilfe, Modulauswahl, Menü.
- Sidebar (`.sidebar.glass`), gruppiert:
  - **WORKSPACE:** Übersicht
  - **CREATE:** Zitate, Video-Editor, Clips Studio, Library, Converter
  - **DISCOVER:** App-Store-Analyse, Meta Ads & Märkte, Trend Radar
  - **ORGANIZE:** Social Planner, Schlüsselbund, TikTok Studio
- Einstellungen: Module ein-/ausblenden (`boketta-modules`), Kanäle (`boketta-channels`), Funktionsstand.
- Rechtliches: Hilfe, Impressum, Datenschutz, AGB; Cookie-/Speicherhinweis.

## 3. Designsystem (extrahiert)

| Token | Hell | Dunkel | Verwendung |
| --- | --- | --- | --- |
| Hintergrund | `#edf3f0` | `#101917` + radiale Verläufe `#223e35`, `#2b354b` | Seite |
| Ink (Text) | `#092b25` | `#e1ece7` | Fließtext |
| Headline | `#101413` | `#f7faf9` | H1 |
| Sub | `#69736f` | `#a5b9ae` | Sekundärtext |
| Mint (Marke) | `#00674f` | `#a2ddc5` | Akzent, Links |
| Primärbutton | Verlauf `#08765e → #00513f` | `#397c64 → #24614d` | `.primary` |
| Glas | `linear-gradient(125deg,#ffffffb0,#ffffff55 60%,#ffffff70)` + `backdrop-filter: blur(28px) saturate(150%)`, Rand `#ffffffe0`, Radius 24 | `#55746628 → #80958d20`, Rand `#b8d6ca35` | `.glass` Karten |
| Ambient-Blobs | Mint `#bce7d4`, Lavendel `#d9def1`, Sand `#e9e6c8`, blur 65 px, Deckkraft .65 | Deckkraft .12 | Hintergrund |
| Auswahl | `#baf0de8c`, Rand `#80ceb5`, Text `#075c47` | `#91c6ab30`, Text `#bee6d4` | `.selected`, aktive Navigation |
| Hinweis | `#f6efd68c`, Rand `#eee0b7`, Text `#7a6944` | `#ae914d18`, Text `#e3cf9c` | `.notice` |
| Eingabefelder | `#ffffff85`, Rand `#d4e0d9`, Radius 12 | `#14271d8c` | `input/textarea/select` |

Typografie: System-UI (`-apple-system`), H1 `clamp(33px,3.7vw,53px)` Gewicht 750–800, Laufweite −2,3 px; Hero bis 90 px / −5 px.
Eyebrow 10 px, Gewicht 650, Laufweite 2 px, Großbuchstaben, `#648173`; Micro 9 px. DejaVu-Fonts nur für Video-Text-Overlays.
Radien: Karten 24–25, Buttons 14, Felder 12, Chips 100. Buttons: weißer Glasverlauf mit Innen-Highlight, `translateY(-1px)` bei Hover.
Logo: blaues „B“ + „BOKETTA INTL.“ (PNG, 2022×778) – in der App als `BrandLogo`/`BrandMark` und für das App-Icon verwendet.

**Native Umsetzung:** `CreatorStudio/DesignSystem/` (`Theme.swift`, `Surfaces.swift`, `Buttons.swift`, `Components.swift`,
`Pickers.swift`, `DomainViews.swift`, `FilterBar.swift`) bildet diese Tokens 1:1 als dynamische Farben (Hell/Dunkel) ab:
Glaskarten (`.glassCard()` = `ultraThinMaterial` + Glasverlauf + Highlight-Rand), Ambient-Hintergrund mit drei geblurrten Blobs,
Eyebrow-/PageHeader-Muster („SOCIAL PLANNER / Ein Plan. Deine Kanäle.“), Primär-/Sekundär-Buttons, Chips, Notice-Banner.

## 4. Module im Detail

| Modul | Was es tut | Persistenz | Funktionsstatus im gelieferten Build |
| --- | --- | --- | --- |
| Übersicht (Dashboard) | Kennzahlen „Geplante Beiträge / Erstellte Exporte / Analysierte Apps“, Content-Performance (Tageswerte Views/Likes/Gespeichert je Plattform manuell erfassen, Diagramme), Veröffentlichungsplan, nächste Veröffentlichungen | `boketta-performance` (max. 365 Einträge), `boketta-export-log`, `boketta-offline-planner` | ✅ im Browser (manuelle Daten) |
| Zitate (Content Studio) | 15-s-Zitatvideos DE/EN/RU, Hintergründe, Voiceover (Z.AI), Text aus Bild/Video, YouTube-Musik | `boketta-quote-draft` | ⚠️ überwiegend Backend (`/api/generate-quote`, `/api/extract-text`, `/api/youtube-audio`) – fehlt |
| Video-Editor | Mehrspur-Schnitt im Browser: Clips, Bildebenen, Titel-Spur, Musik, Crop/Zoom/Kontrast, Undo/Redo, Projektdatei (JSON), Export 720p/1080p (MediaRecorder/WebM bzw. FFmpeg-WASM für MP4) | Projektdatei-Download | ✅ im Desktop-Browser, ⚠️ max. 30 min, Tab muss sichtbar bleiben |
| Clips Studio | Clips aus Wortzeitmarken (JSON-Transkript), Untertitel einbrennen | Server-Projekte | ⚠️ Backend nötig (`projects/`, `media/`) |
| Library | Liste erzeugter Videos, „Keep“, Löschen, SRT | Server (`/api/videos`) | ⚠️ Backend nötig |
| Converter (YouTube → MP3/MP4) | Rechte-Checkbox, Format MP3/MP4 | – | ❌ Laut UI-Text „noch nicht verbunden … yt-dlp und FFmpeg benötigt“ |
| App-Store-Analyse | Apple-Charts/Suche über `/api/research`, CSV-Import eigener Tagesumsätze, Diagramme | `boketta-market-daily`, `boketta-market-import` | ⚠️ Live-Daten Backend; CSV-Teil ✅ |
| Meta Ads & Märkte / Trend Radar | Links zu Meta Ad Library, TikTok Creative Center, YouTube; CSV-Import eigener Daten mit Filter/Sortierung | Session | ✅ CSV + Links; ❌ kein Live-Ranking |
| Social Planner | Beitrag mit Titel, Plattform (TikTok/Instagram/YouTube/Facebook), Handle, Datum/Uhrzeit (Berlin), Caption; Liste; „Caption kopieren“, „Plattform öffnen“, ICS-Erinnerung, „Als veröffentlicht markieren“, Löschen | `boketta-offline-planner` | ✅ im Browser |
| Schlüsselbund (Tresor) | Lokaler AES-256-GCM/PBKDF2-Passworttresor für Account-Logins, Auto-Sperre, verschlüsseltes Backup | `boketta-vault` | ✅ im Browser |
| TikTok Studio | Plan für 3 Kanäle (DE/EN/RU), Upload-Wege-Hinweise, Planung über `/api/videos` | Server | ⚠️ Backend nötig |
| Einstellungen | Module/Kanäle wählen, Funktionsstand, Medien-Backend-Status | `boketta-modules`, `boketta-channels`, `boketta-theme`, `boketta-ui-language` | ✅ |

Mehrsprachigkeit: Wörterbuch DE→EN/RU für UI-Texte (`h`/`I`-Hilfsfunktionen), Sprachwahl in der Topbar.
Externe Abhängigkeiten im Bundle: React 19, Sonner (Toasts), Lucide-Icons, Zod, FFmpeg-WASM (lazy).

## 5. Schlussfolgerungen für die native App

1. **Designsprache übernehmen** (Glas, Mint, Eyebrow + große enge Headlines, Ambient-Blobs) – umgesetzt als natives Designsystem.
2. **Social Planner wird zum Kern** – stark erweitert: mehrere Accounts, Formate, Kategorien, Status-Kanban, Kalender, Slots, Erinnerungen, ICS-Export, Upload-Assistent („Caption kopieren“ + „Plattform öffnen“ + „Als veröffentlicht markieren“ als Ablauf übernommen).
3. **Performance-Erfassung** (manuelle Tageswerte, „keine erfundene Live-Verbindung“, CSV-Import im Format `testdaten.csv`) → Analytics mit Quelle/Zeitpunkt je Wert, CSV-kompatibel zur Referenz.
4. **Converter** war nicht funktionsfähig → ersetzt durch Downloader mit nativer Engine + privatem Mac-Service (yt-dlp/FFmpeg).
5. **Browser-Video-Editor / FFmpeg-WASM** wird nicht portiert (32 MB GPL-WASM, im iPhone-Kontext ungeeignet); stattdessen gezielte native AVFoundation-Werkzeuge.
6. **Schlüsselbund mit Passwörtern** wird bewusst nicht übernommen: iOS hat mit dem Passwörter-App/iCloud-Schlüsselbund ein geprüftes System; die App speichert nur API-Tokens im iOS-Keychain.
7. Recherche-Module (App-Store, Meta Ads, Trend Radar) und Zitate-/Clips-Studio hängen am fehlenden Backend oder sind für den Creator-Workflow sekundär → zurückgestellt (siehe `FEATURE_MATRIX.md`).
