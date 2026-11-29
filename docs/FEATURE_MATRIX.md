# Funktionsmatrix – Web-Referenz → Creator Studio (iOS)

Legende Priorität: **A** = Kern, **B** = wichtig, **C** = später. Status Referenz: ✅ lauffähig im Browser · ⚠️ benötigt nicht mitgeliefertes Backend · ❌ nicht funktionsfähig.

| Bestehende Funktion | Implementierungsstatus (Referenz) | Nutzen für Creator Studio | Native Umsetzung | Prio | Version | Begründung bei Nichtübernahme |
| --- | --- | --- | --- | --- | --- | --- |
| Glas-Design, Ambient-Hintergrund, Hell/Dunkel | ✅ | Wiedererkennung | `DesignSystem/*` (dynamische Farben, `glassCard`, `BokettaBackground`) | A | 0.1 | – |
| Sidebar mit Gruppen (Workspace/Create/Discover/Organize) | ✅ | Orientierung | iPhone: 5 Tabs; iPad: `NavigationSplitView`-Sidebar mit Gruppen | A | 0.1 | – |
| Module ein-/ausblenden (Einstellungen) | ✅ | Individualisierung | Dashboard-Module konfigurierbar (an/aus, Reihenfolge) | A | 0.1 | – |
| Dashboard-Kennzahlen | ✅ (manuell) | Überblick | `DashboardView` mit 11 konfigurierbaren Modulen aus echten Daten | A | 0.1 | – |
| Content-Performance (Tageswerte manuell, Diagramm) | ✅ | Statistiken ohne API | Account- & Beitrags-Snapshots mit Quelle/Zeitpunkt, Swift Charts | A | 0.1 | – |
| Social Planner (Beitrag, Plattform, Handle, Datum, Caption) | ✅ | Kernfunktion | `ContentPost` + Kalender (Tag/Woche/Monat/Agenda) + Kanban | A | 0.1 | – |
| Caption kopieren / Plattform öffnen | ✅ | Upload-Workflow | Upload-Assistent (Caption+Hashtags kopieren, offizielle App öffnen) | A | 0.1 | – |
| ICS-Kalender-Erinnerung | ✅ | Kalender-Integration | ICS-Export (RFC 5545, Core-Tests) + lokale Mitteilungen | A | 0.1 | – |
| Als veröffentlicht markieren | ✅ | Statusverfolgung | Status-Rolle „Veröffentlicht“, Zeitpunkt + Link, Abweichung zum Plan | A | 0.1 | – |
| Kanäle TikTok/Instagram/YouTube/Facebook | ✅ | Mehrere Plattformen | `SocialPlatform` inkl. eigener Plattformen, beliebig viele Accounts | A | 0.1 | – |
| CSV-Import (title,platform,category,format,…) | ✅ | Datenimport | `MetricsCSVImporter` – kompatibel mit `testdaten.csv`, `,`/`;`/Tab, deutsche Zahlen | A | 0.1 | – |
| CSV-Vorlagen herunterladen | ✅ | Bequemlichkeit | Vorlagen + Export (Analytics, Backup) | B | 0.1 | – |
| Lokale Speicherung (localStorage) | ✅ | Offline | SwiftData (versioniert) + JSON-Backup/Restore + automatische lokale Backups | A | 0.1 | – |
| Mehrsprachigkeit DE/EN/RU | ✅ | gering (persönliche App, Deutsch) | UI-Texte als lokalisierbare Strings, Sprache Deutsch | C | – | Nur ein Nutzer, Deutsch; Strings sind lokalisierbar vorbereitet |
| YouTube-Converter (MP3/MP4) | ❌ (Backend fehlt) | hoch | Downloader: native Engine + privater Mac-Service (yt-dlp, FFmpeg), MP4/MOV/M4A/MP3 | A | 0.2 | – |
| „Ich habe die nötigen Rechte“-Bestätigung | ✅ (UI) | Rechtssicherheit | Pflichtangabe „Rechtegrundlage“ je Download, gespeichert am Medium | A | 0.2 | – |
| Library (Exporte, Keep, Löschen) | ⚠️ | Medienverwaltung | Lokale Medienbibliothek (Import Fotos/Dateien, Suche, Filter, Duplikate, Export) | A | 0.2 | – |
| Video-Editor: Schneiden | ✅ | hoch | Zuschneiden (Start/Ende, Passthrough) | A | 0.2 | – |
| Video-Editor: Clips hintereinander | ✅ | mittel | Zusammenfügen mehrerer Clips | A | 0.2 | – |
| Video-Editor: Formate 16:9 / 9:16 … | ✅ | hoch | Seitenverhältnis 9:16, 16:9, 1:1, 4:5 mit Farbe oder Unschärfe | B | 0.2 | – |
| Video-Editor: Export 720p/1080p | ✅ | hoch | Auflösung ändern, Konvertieren (H.264/HEVC, MP4/MOV) | A | 0.2 | – |
| Video-Editor: Musik/Lautstärke | ✅ | mittel | Lautstärke ändern, Ton entfernen, Ton extrahieren (M4A) | A | 0.2 | – |
| Video-Editor: Titel-/Bildebenen, Timeline, Undo, Projektdatei | ✅ | gering | – | C | – | Vollwertiger Mehrspur-Editor gehört in CapCut/Final Cut; hoher Aufwand, geringer Zusatznutzen |
| FFmpeg-WebAssembly-Engine | ✅ | – | Durch AVFoundation ersetzt | – | – | 32 MB GPL-WASM, auf iOS langsam/speicherintensiv; AVFoundation ist nativ, hardwarebeschleunigt |
| Zielgrößen-Komprimierung | – (neu) | hoch | 25/28/30 MB + eigener Wert, Bitratenplanung, Messung, Korrekturdurchgänge | A | 0.2 | – |
| Thumbnail | – (neu) | mittel | Standbild-Export als JPEG | B | 0.2 | – |
| Safe-Area-Vorschau | – (neu) | mittel | Overlay TikTok/Reels/Shorts | B | 0.2 | – |
| Zitate-Studio (15-s-Zitatvideos, Voiceover, OCR) | ⚠️ | gering für Workflow | – | C | – | Hängt an fehlendem Backend und kostenpflichtigen KI-Diensten (Z.AI, Whisper) |
| Clips Studio (Wortzeitmarken, Untertitel) | ⚠️ | mittel | – | C | – | Benötigt Transkription (Server/KI); später mit Apple Speech evaluieren |
| App-Store-Analyse | ⚠️ | gering | – | C | – | Nicht Teil des Creator-Workflows; Live-Daten nur über Backend |
| Meta Ads & Märkte / Trend Radar | ✅ (CSV/Links) | gering–mittel | Werbeausgaben in Snapshots + Kosten pro Follower in Analytics; Recherchelinks als Quellen in Ideen | C | (teilweise 0.1) | Kein offizielles Live-Ranking verfügbar; Links ohne Mehrwert in der App |
| Schlüsselbund (Passwort-Tresor) | ✅ | gering | Nur API-Tokens im iOS-Keychain | – | – | iOS Passwörter-App ist sicherer und geprüft; keine Eigenentwicklung eines Passwortmanagers |
| TikTok Studio (3-Kanal-Plan) | ⚠️ | hoch (Idee) | Beliebig viele Accounts, Sprache je Account, Upload-Slots je Wochentag | A | 0.1 | – |
| Hilfe/Impressum/Datenschutz/Cookie-Hinweis | ✅ | Web-spezifisch | Hinweise in Einstellungen/Systemstatus | – | – | Private iOS-App ohne Tracking/Cookies |

## Zusätzlich (neu, nicht in der Referenz)

| Funktion | Version |
| --- | --- |
| Accountverwaltung mit Farben, Symbolen, Zeitzonen, Postingzielen, Standards, Löschfolgen-Anzeige | 0.1 |
| Offizielle Statistik-Anbindungen: YouTube Data API (API-Key), Instagram Graph (Token), TikTok Display API (Login über Mac-Service) | 0.1 |
| Kalender: Uploadslots je Account/Wochentag, freie/verpasste Slots, Drag & Drop, Wochenvorlage | 0.1 |
| Kanban mit frei definierbaren Status (Rollen) | 0.1 |
| Ideenbibliothek mit Schnelleingabe, Umwandlung in Beiträge | 0.1 |
| Content-Serien mit Standards, Prompt-Vorlagen und Folgennummerierung | 0.1 |
| Prompt Manager (4 Ebenen, Versionen, Variablen, Builder, Snapshots) | 0.1 |
| Analytics mit altersbereinigtem Vergleich (Views nach X Tagen) | 0.1 |
| Upload-Assistent + lokale Mitteilungen | 0.1 |
| Downloader mit Warteschlange, Verlauf, Fotos-/Dateien-Export | 0.2 |
