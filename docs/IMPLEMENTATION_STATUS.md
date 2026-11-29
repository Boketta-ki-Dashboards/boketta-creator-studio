# Implementierungsstatus (Version 0.4.0)

Kategorien (wie gefordert):

- **✅ Implementiert & getestet** – Code vorhanden, automatisierte Tests in CI grün (Belege: `TEST_REPORT.md`).
- **🟡 Implementiert, nicht automatisiert getestet** – Code vorhanden und kompiliert in CI; Bedienung muss auf dem Gerät manuell abgenommen werden.
- **🔑 Externe Einrichtung erforderlich** – funktioniert erst nach Einrichtung (API-Key, Token, Mac-Service).
- **🛂 Plattformfreigabe erforderlich** – benötigt Freigabe/Review durch die Plattform.
- **⛔ Technisch eingeschränkt** – durch iOS/Plattform begrenzt (Grenze dokumentiert).
- **⏳ Noch offen** – nicht umgesetzt (siehe `ROADMAP.md`).

Stand der Builds: Die App kompiliert in GitHub Actions auf `macos-26` mit **Xcode 26.6** (Swift 6.3.3, iOS-26.5-Simulator-SDK).
Ergebnisse der Testläufe: siehe `TEST_REPORT.md`.

## Version 0.1 – Creator Workspace

| Anforderung | Status | Ort |
| --- | --- | --- |
| Xcode-Projekt, Shared Scheme, App- + Test-Target, Info.plist, Assets, reproduzierbare Generierung | ✅ | `Scripts/generate_xcodeproj.py`, `CreatorStudio.xcodeproj` |
| GitHub Actions (macOS-Build + Simulator-Tests, Linux-Core-Tests, Backend-Tests) | ✅ | `.github/workflows/ci.yml` |
| Designsystem (Farben, Typografie, Glas, Karten, Buttons, Felder, Chips, Badges, Status, Fortschritt, Leer-/Lade-/Fehlerzustände) | 🟡 | `DesignSystem/` |
| iPhone-Tabs (Home, Kalender, Content, Tools, Mehr), iPad-Sidebar | 🟡 | `App/RootView.swift` |
| Dashboard mit 11 Modulen, hinzufügen/entfernen/sortieren, Accountfilter, globale Übersicht | 🟡 | `Dashboard/` |
| Accounts: anlegen, bearbeiten, archivieren, löschen mit Auswirkungsanzeige; alle Felder inkl. Profilbild, Farbe, Symbol, Zeitzone, Uploadzeiten | ✅ (Datenebene) / 🟡 (UI) | `Accounts/`, Tests `AcceptanceTests` |
| Lokal vs. offiziell verbundener Account | ✅ | `AccountConnectionKind`, `PlatformConnection` |
| Globaler Accountfilter (alle/einer/mehrere/gespeichert), persistent | ✅ | `ContentFilter` (Core-Tests), `FilterBar.swift` |
| Statistiken mit Quelle, Erfassungs- und Aktualisierungszeitpunkt, Freshness | ✅ | `AccountMetricSnapshot`, `MetricFreshness` |
| Manuelle Erfassung, CSV-Import (kompatibel zur Referenz), historische Snapshots | ✅ | `MetricsService`, `MetricsCSVImporter` |
| YouTube Data API (öffentliche Kanalstatistiken) | ✅ Parser / 🔑 API-Key | `PlatformAPIs.swift`, `PlatformSyncService` |
| Instagram API mit Instagram-Login | ✅ Parser / 🔑 Token | dto. |
| TikTok Login Kit + Display API (user.info.stats, video.list) | ✅ Parser + OAuth-Ablauf (gemockt) / 🔑 Mac-Service / 🛂 TikTok-App-Freigabe | App + `Backend/media_service/tiktok_oauth.py` |
| Automatische Aktualisierung im Hintergrund | ⏳ | manuelle Live-Aktualisierung vorhanden |
| Kalender Tag/Woche/Monat/Agenda, mehrere Uploads/Tag, Überfällig/Ungeplant | 🟡 | `Calendar/CalendarScreen.swift` |
| Filterreihenfolge Accounts → Formate → Kategorie/Status/Priorität/Plattform | ✅ | Core-Tests + `ContentFilterBar` |
| Farben/Symbole für Accounts, Formate, Kategorien frei wählbar (Farbwähler + durchsuchbarer SF-Symbol-Picker) | 🟡 | `Pickers.swift`, `TaxonomyManagerView` |
| Kalenderfarbe nach Account/Format/Kategorie, Symbol = Format | 🟡 | `CalendarColoring` |
| Standard-Uploadzeiten je Account & Wochentag, freie/belegte/verpasste Slots | ✅ (SlotPlanner-Tests) / 🟡 UI | `SlotPlanner`, `PostingTimesEditor` |
| Wochenvorlage (freie Slots mit Entwürfen füllen), Duplizieren, Verschieben (Drag & Drop + Editor) | ✅ Verschieben (Test) / 🟡 UI | `ContentService.move` |
| Erinnerungen (lokale Mitteilungen) | 🟡 (Gerät) | `ReminderScheduler` |
| ICS-Export | ✅ | `ICSCalendarWriter` (Core-Tests) |
| Kanban mit 12 Standardstatus, frei anpassbar (Name, Farbe, Symbol, Reihenfolge, Archiv, Rolle) | 🟡 | `KanbanBoardView`, `TaxonomyManagerView` |
| Beitrags-Detailansicht mit allen Feldern, Autosave, Kopieren | 🟡 | `PostDetailView` |
| Caption-Zählung (Leerzeichen, Hashtags, Umbrüche, Emoji) + Limits je Account/Plattform | ✅ | `CaptionAnalyzer` (Core-Tests), `CaptionMeter` |
| Content-Serien mit Standards, Prompt-Vorlagen, Folgennummer, Titelmuster | ✅ (Test 08/09) | `SeriesViews`, `ContentService.newEpisode` |
| Ideen: Schnelleingabe, Suche, Filter, Favoriten, Archiv, Duplizieren, Umwandeln | ✅ Umwandeln (Test 11) / 🟡 UI | `IdeasView` |
| Teilen-Erweiterung für Links | ⛔/⏳ | Ersatz: App Intents „Idee speichern“/„Link laden“ (Kurzbefehle, auch im Teilen-Menü nutzbar) + URL-Schema |
| Prompt Manager: Bibliothek, Ordner, Kategorien, Farben, Symbole, Tags, Favoriten, Suche, Duplizieren, Versionen, Import/Export, Kopieren, Modell/Thinking, Zuordnungen | 🟡 | `PromptManager/` |
| Prompt-Ebenen A–D ohne unkontrolliertes Überschreiben, Variablen, Builder, Snapshot je Beitrag | ✅ (Core + Test 10) | `PromptEngine`, `PromptComposer` |
| Analytics: Accounts/Gesamt, Zeiträume, Tag/Woche/Monat, Wachstum, Engagement, Werbeausgaben, Kosten/Follower, Performance nach Zeit/Format/Kategorie/Serie, Altersbereinigung | ✅ Mathematik (Core) / 🟡 UI | `AnalyticsView`, `AnalyticsMath` |
| Upload-Assistent (Account, Zeit, Datei, Caption, Hashtags, Checkliste, Fotos, Share Sheet, App öffnen, Veröffentlichung + Link) | 🟡 | `UploadAssistantView` |
| Automatisches Publishing | ⛔ | Nur mit offiziell genehmigter Posting-API (nicht Teil dieser Version) |
| Persistenz SwiftData, versioniertes Schema, Migrationsplan | ✅ (Neustart-Test) | `Models/Schema.swift` |
| JSON-Export/-Import, CSV-Export, lokales Backup, Wiederherstellung | ✅ (Roundtrip-Test) | `BackupService` |
| iCloud-Sync vorbereitet | ✅ vorbereitet / ⏳ aktiv | CloudKit-kompatibles Schema |

## Version 0.2 – Download & Media Center

| Anforderung | Status | Ort |
| --- | --- | --- |
| Provider-Architektur, einheitliche UI, Provider sichtbar, automatische Wahl | ✅ | `DownloadManager` |
| Provider A: native Engine (URLSession, Background-Session, HEAD-Prüfung, Verifikation) | 🟡 (kein Netz-Download in CI) | `DownloadManager`, `BackgroundTransferBridge` |
| Provider B: Mac-Service (FastAPI, yt-dlp, FFmpeg, ffprobe, Auth, SSRF-Schutz, Jobs, Fortschritt, Bereinigung) | ✅ (40 Tests, echtes FFmpeg) / 🔑 Einrichtung | `Backend/` |
| Plattformerkennung TikTok/Instagram/YouTube/direkt | ✅ | `LinkAnalyzer` (Core) + `urls.py` |
| Reale Qualitätsstufen (keine Hochskalierung), Größe exakt/≈, Formate MP4/MOV/M4A/MP3 | ✅ (Service-Tests) | `formats.py`, `DownloaderView` |
| Echte Plattform-Downloads TikTok/Instagram/YouTube | 🔑 / ⛔ in CI (Bot-Schutz für Server-IPs) | Test auf eigenem Mac: `TEST_REPORT.md` |
| Warteschlange, mehrere Links, Fortschritt, Geschwindigkeit, Restzeit, Abbrechen, Erneut, Verlauf, Fehlerdetails | 🟡 | `DownloaderView`, `DownloadJob` |
| Erfolg erst nach verifizierter, nicht leerer Datei | ✅ (Verifikationstests App + Service) | `MediaInspector.verify`, `engine.verify` |
| Mac aus/nicht erreichbar erkennen, Offline erkennen | ✅ (Fehlerpfad-Test) / 🟡 UI | `ServiceStatus`, `NetworkMonitor` |
| Export in Fotos (add-only), Dateien, Share Sheet; Account-/Beitragszuordnung | 🟡 (Gerät) | `PhotoLibraryExporter`, `DocumentExporter` |
| Medienbibliothek: Import Fotos/Dateien, Vorschau, Suche, Filter, Sortierung, Mehrfachauswahl, Duplikate, Speicher, fehlende Dateien, relative Pfade | ✅ Import/Duplikate/fehlende Dateien (Tests) / 🟡 UI | `MediaStore`, `MediaLibraryView` |
| Komprimierung auf Zielgröße (25/28/30 MB/eigener Wert), Messung, Abweichung, bis zu 3 Korrekturdurchgänge | ✅ (Planner-Tests + echter Simulator-Test) | `CompressionPlanner`, `MediaProcessingCenter.compress` |
| Konvertierung, Auflösung, Zuschneiden, Zusammenfügen, Ton entfernen/extrahieren, Lautstärke | ✅ Schnitt/Auflösung (Tests) / 🟡 übrige | `VideoEngine` |
| Seitenverhältnis 9:16/16:9/1:1/4:5 mit Farbe/Unschärfe, Thumbnail, Safe-Area-Vorschau | ✅ Seitenverhältnis + Thumbnail (Tests) / 🟡 Safe-Area | `VideoEngine`, `SafeAreaPreview` |
| Gesichtserkennung/Verpixelung, Stabilisierung | ⏳ | Roadmap 0.3 |
| Originale nie überschreiben | ✅ (Test) | Ausgaben immer neue Dateien |
| Übernahme sinnvoller HTML-Werkzeuge, Liste übernommen/zurückgestellt | ✅ | `FEATURE_MATRIX.md` |

## Version 0.3 – Connectivity & Workflow

Legende: ✅ umgesetzt und automatisiert getestet · 🟡 umgesetzt, Test nur auf dem Gerät/mit Zugangsdaten möglich · ⏸ zurückgestellt (Begründung)

| Anforderung | Status | Wo |
| --- | --- | --- |
| TikTok-Accountanbindung (Login Kit for Web, Worker, mehrere Accounts, Token-Erneuerung) | ✅ Worker + Core · 🟡 echte Anmeldung | `Cloud/connect-worker`, `Connectivity/`, `Services/MetricsService.swift` |
| Live-Statistiken, Verlauf, Avatar, Veränderung, Pull-to-Refresh, Start/Rückkehr, `BGAppRefreshTask` | ✅ Logik · 🟡 echte Werte | `AppServices`, `DashboardView`, `PlatformSyncService` |
| Mac-unabhängiger Downloader (Cloud-Container, Provider-Kette, oEmbed) | ✅ Container-Smoke-Test · 🟡 Plattform-Downloads | `Backend/Dockerfile`, `DownloadManager` |
| Neuer Beitragseditor (Design, 3 Bereiche + Wischen, Entwürfe, Autosave, Speichern-Leiste) | ✅ | `CreatorStudio/Editor/` |
| Masterprompt (Einfügen, Kopieren, Vollbild, Vorlage, „Weiter in ChatGPT/Claude“) | ✅ | `EditorPanels.swift` |
| Slideshow-Medien (35 Bilder, Reihenfolge, Drag & Drop, Vollbild, Ersetzen/Entfernen) | ✅ Datenebene · 🟡 Gesten | `PostEditorModel`, `MediaPanel` |
| Videoeditor-Karte (Dauer, Auflösung, Größe, Format, Ersetzen, Bearbeiten) | ✅ | `VideoMediaCard` |
| Caption (40k, Limit 4 000 änderbar, Warnung, keine Kürzung, Hashtags im Text) | ✅ | `CaptionPanel`, `CaptionBudget` |
| Einheitliches Kopieren (Titel, Prompt, Caption, Sprechertext, Vorlagen, Link) | ✅ | `CopyButton`, Listen |
| Weitere Optionen eingeklappt, nichts entfernt | ✅ | `MoreOptionsCard`, „Alle Details & Verlauf“ |
| KI-Kennzeichnung + Standards je Account/Format/Serie; Upload-Wünsche | ✅ | `AIDisclosure`, `PublishPreferences` |
| Share Kit (OpenSDK 2.5) | 🟡 Client-Key + TikTok-Freigabe nötig | `TikTokHandoffService` |
| Content Posting API Upload (Entwurf) | 🟡 Scope `video.upload` | `TikTokContentPostingAPI`, `TikTokHandoffService` |
| Upload-Assistent mit Status, Fallback, Bestätigung | ✅ Status · 🟡 Übergabe | `UploadAssistantView` |
| Prompt Manager vereinfacht, Vorlage ≠ Beitrags-Prompt | ✅ | `PromptLibraryView`, `SimplePromptEditorView` |
| Kalender (Wischen, Tagesblatt, Schnellerstellung, Editor) | ✅ | `CalendarScreen.swift` |
| Scrollindikatoren aus, Swipe-Gesten | ✅ (Tab-Swipe bewusst nicht, siehe `UI_AUDIT.md`) | `bokettaScreen()` |
| Performance-Audit + Maßnahmen | ✅ Messungen in CI | `PERFORMANCE_AUDIT.md` |
| Migration 0.2 → 0.3 ohne Datenverlust | ✅ | `Schema.swift`, `SchemaV1Frozen.swift` |

## Version 0.4 – Creator Pro Tools

| Anforderung | Status | Wo |
| --- | --- | --- |
| Erweiterte Analytics (Empfehlungen, Video-Performance, Vergleiche) | ✅ Mathematik · 🟡 echte Daten | `InsightsViews.swift`, `PostingTimeAdvisor` |
| Werbekampagnen | ✅ | `AdCampaign`, `CampaignsCard` |
| Gesichtserkennung + Verpixelung | ✅ Export verändert Datei (Test) · 🟡 Erkennungsqualität echter Gesichter | `FaceAnonymizer` |
| Videostabilisierung | ✅ gemessene Reduktion (Test) | `VideoStabilizer` |
| Transkription | 🟡 Spracherkennung braucht Berechtigung auf dem Gerät | `TranscriptionService` |
| Untertitel (SRT/VTT, einbrennen) | ✅ | `SubtitleBuilder`, `SubtitleBurner` |
| Medienwerkzeuge erhalten | ✅ (bestehende Tests) | `VideoTools/` |
| Widgets | ⏸ Extension + App Group (Signierungsrisiko mit kostenlosem Team); Fallback: Kurzbefehle-Widget | `ROADMAP.md` |
| App Intents / Kurzbefehle | ✅ | `AppIntents.swift` |
| Share Extension | ⏸ wie Widgets; Fallback: Kurzbefehl im Teilen-Menü + URL-Schema | `ROADMAP.md` |
| Backup/JSON/CSV/Migrationen | ✅ | `BackupService` |
| iCloud-Sync | ⏸ vorbereitet (CloudKit-kompatibles Schema), benötigt CloudKit-Container (bezahltes Team) | `INSTALLATION.md` |
| macOS-Vorbereitung | ✅ Core-Package plattformneutral | `Packages/CreatorStudioCore` |
| Mehrsprachigkeit | 🟡 String Catalog angelegt, Oberfläche Deutsch | `Resources/Localizable.xcstrings` |
| Accessibility (VoiceOver-Aktionen, Traits, Dynamic Type, Hell/Dunkel) | ✅ in neuen Ansichten | Editor, Kalender |
