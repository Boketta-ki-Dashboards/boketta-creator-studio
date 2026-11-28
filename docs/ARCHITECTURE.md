# Architektur

## Überblick

```
┌──────────────────────────── iOS / iPadOS App (CreatorStudio target) ────────────────────────────┐
│  App/            Einstieg, AppServices (Composition Root), AppRouter, Root-Navigation            │
│  DesignSystem/   Tokens, Glas-Komponenten, Buttons, Chips, Picker, Filterleiste                 │
│  Dashboard/ Accounts/ Calendar/ ContentPlanner/ PromptManager/ Analytics/ Settings/              │
│  MediaLibrary/ Downloader/ VideoTools/            ← SwiftUI-Features (nur UI + Interaktion)      │
│  Services/       Geschäftslogik mit SwiftData-Zugriff: ContentService, PromptComposer,          │
│                  MetricsService, PlatformSyncService, BackupService, ReminderScheduler, Keychain │
│  Models/         SwiftData-Schema V1 (versioniert), Enums, Settings                              │
└───────────────┬──────────────────────────────────────────────────────────────────────────────────┘
                │ import
┌───────────────▼──────────── Packages/CreatorStudioCore (Swift Package, Foundation-only) ─────────┐
│  PromptEngine · CaptionAnalyzer · CSV/MetricsImport · ICSCalendar · LinkAnalyzer · ContentFilter │
│  CompressionPlanner · SlotPlanner · AnalyticsMath · Formatting · MediaServiceAPI (Client+DTOs)   │
│  PlatformAPIs (TikTok Display, YouTube Data, Instagram Graph – Requests + Parser)               │
│  → läuft auf iOS, macOS und Linux; 38 Unit-Tests (CI: Linux + macOS)                             │
└──────────────────────────────────────────────────────────────────────────────────────────────────┘
                │ HTTP (Bearer-Token, privat: LAN/Tailscale)
┌───────────────▼──────────── Backend/media_service (optional, auf dem eigenen Mac) ──────────────┐
│  FastAPI · URL-Allowlist · yt-dlp (analyse/download) · FFmpeg/ffprobe (Merge, Remux, Verify)    │
│  Job-Queue · TikTok-OAuth-Token-Tausch (Secret bleibt auf dem Mac) · 40 pytest-Tests             │
└──────────────────────────────────────────────────────────────────────────────────────────────────┘
```

## Entscheidungen

| Thema | Entscheidung | Begründung |
| --- | --- | --- |
| UI | SwiftUI, keine WebView | Anforderung; natives Verhalten, Accessibility, Dynamic Type |
| Mindest-iOS | **iOS 18.0** | SwiftData stabiler als iOS 17, neue `Tab`-API, `@Previewable`/`@Entry`; iPhone 17 Pro läuft mit iOS 26 |
| Swift-Modus | Swift 5 Sprachmodus, `SWIFT_STRICT_CONCURRENCY=minimal` (Compiler Swift 6.x) | Stabile Builds; Concurrency ist trotzdem strukturiert (`@MainActor`-Services, `async/await`) |
| Persistenz | SwiftData, `VersionedSchema` + `SchemaMigrationPlan` | Migrationsfähig; alle Attribute mit Defaults, Beziehungen optional, keine `unique`-Constraints → CloudKit-kompatibel für spätere iCloud-Sync |
| Enums in Modellen | als `String`/`Int`-Rohwerte + berechnete Properties | Robust gegenüber Predicate-Einschränkungen und Migrationen |
| Strukturierte Listen (Checkliste, Variablen, Dashboard-Module, Filter) | JSON in `Data`-Attributen | Vermeidet Composite-Attribute-Bugs, einfach migrierbar |
| Einheitliche Datenquelle | Ein `ModelContainer` für Dashboard, Kalender, Beiträge, Analytics, Prompts, Medien | Keine redundanten Modelle |
| Globale Filter | `ContentFilter` (Core) als JSON in `AppSettings`; Reihenfolge Accounts → Formate → Zusatzfilter | Bleibt über Neustarts erhalten, gilt in allen Modulen |
| Prompt-Ebenen | A Bibliothek / B Account / C Serie als `PromptTemplate.scope`; D als unveränderlicher `PostPromptSnapshot` | Keine unkontrollierte Überschreibung; Priorität `manuell > Beitrag > Serie > Account > Vorlage`, Quelle je Wert sichtbar |
| Statistiken | `AccountMetricSnapshot`/`PostMetricSnapshot` mit `source`, `capturedAt`, `recordedAt` | Jede Zahl hat Herkunft & Zeitpunkt; Freshness „aktuell/veraltet/manuell/nicht verfügbar“ |
| Secrets | iOS-Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`); TikTok-Client-Secret nur in `Backend/.env` | Keine Secrets im Bundle/Repo/Backup |
| Medienablage | `Application Support/CreatorStudio/Media/{Originals,Downloads,Exports,Thumbnails}`, nur **relative** Pfade in SwiftData | Pfade überleben Neustarts/Container-Wechsel; SHA-256-Duplikaterkennung |
| Downloads | Background `URLSession` (`de.boketta.creatorstudio.downloads`) + Bridge-Delegate, der Dateien synchron verschiebt | iOS-konform; Hintergrundübertragung ohne Dauerprozess |
| Download-Provider | A: native Engine (direkte Mediendateien, HEAD-Prüfung des Inhaltstyps); B: Mac-Service (Plattformlinks) | iOS kann keine `Process`/yt-dlp ausführen; UI bleibt einheitlich, Provider wird angezeigt |
| Verifikation | App: `MediaInspector.verify` (Größe, Spuren, Dauer, Bild dekodierbar) + Service-SHA-256; Service: ffprobe | „Erfolgreich“ erst bei realer, nicht leerer, lesbarer Datei |
| Video-Tools | AVFoundation (AVAssetReader/Writer-Transcoder, AVAssetExportSession, AVMutableComposition, Core-Image-Komposition) | Hardwarebeschleunigt, keine GPL-WASM-Engine |
| Zielgrößen-Komprimierung | `CompressionPlanner` (Core): Bitratenbudget minus Audio, 2 % Container-Overhead, 4 % Sicherheitsmarge, Auflösungsleiter nach Bits/Pixel; Messung + bis zu 3 Korrekturdurchgänge (`correctivePass`: Bitrate proportional, bei > 25 % Überschreitung auch Auflösung, kurze Seite ≥ 240 px) | Ergebnis wird real gemessen, Abweichung angezeigt |
| Projekt | `CreatorStudio.xcodeproj` mit dateisystem-synchronisierten Gruppen (objectVersion 77), erzeugt durch `Scripts/generate_xcodeproj.py` (`--check` in CI) | Reproduzierbar, keine pbxproj-Merge-Konflikte bei neuen Dateien |
| Signierung | `Configs/CreatorStudio.xcconfig` + git-ignorierte `Configs/Local.xcconfig` (Team, Bundle-Präfix) | Persönliche Daten nicht im Repo |
| macOS-Vorbereitung | Geschäftslogik im plattformneutralen Core-Package; Modelle/Services ohne UIKit-Abhängigkeit außer Medien-Export | Spätere Mac-App kann Core + Modelle wiederverwenden |

## Datenmodell (SwiftData, Schema V1)

| Modell | Zweck | Wichtige Beziehungen |
| --- | --- | --- |
| `SocialAccount` | Account inkl. Darstellung, Zielgruppe, Zeitzone, Standards, Postingziel | → Posts (nullify), PostingTimes/Snapshots/Connection (cascade), Serien/Ideen/Medien/Prompts (nullify) |
| `PlatformConnection` | Offizielle API-Verbindung (ohne Secrets) | ↔ Account (1:1) |
| `AccountMetricSnapshot` | Follower, Following, Likes, Videos, Views, Werbeausgaben + Quelle/Zeit | → Account |
| `PostMetricSnapshot` | Views, Likes, Kommentare, Shares, Gespeichert (+ externe Video-ID) | → Post, Account |
| `PostingTimePreset` | Upload-Zeitfenster pro Wochentag | → Account |
| `ContentFormat`, `ContentCategory` | frei definierbar mit Farbe/Symbol | ← Posts, Serien, Ideen |
| `ProductionStatus` | frei definierbar, mit semantischer **Rolle** | ← Posts |
| `ContentPost` | Beitrag/Folge mit allen Inhalten, Planung, Checkliste (JSON), Veröffentlichung | → Account/Format/Kategorie/Status/Serie; Medien, Prompt-Snapshots, Metriken, Verlauf |
| `ContentSeries` | Serie mit Standards, Folgennummer, Titelmuster | → Episoden, Ideen, Serien-Vorlagen (cascade) |
| `ContentIdea` | Ideenbibliothek | → Account/Kategorie/Format/Serie; `convertedPostID` |
| `PromptFolder`, `PromptTemplate`, `PromptVersion` | Bibliothek, Ebenen A–C, Versionen, eigene Variablen (JSON) | Template → Versionen (cascade) |
| `PostPromptSnapshot` | Ebene D, unveränderlicher Prompt eines Beitrags | → Post |
| `ActivityEntry` | Letzte Aktivitäten + Änderungsverlauf je Beitrag | → Post (optional) |
| `MediaAsset` | Datei-Metadaten, relativer Pfad, Hash, Herkunft, Rechtegrundlage | → Account, Post |
| `DownloadJob` | Download-Verlauf/Warteschlange | lose IDs (Ergebnis-Asset, Ziel-Account/-Beitrag) |
| `MediaOperationRecord` | Verlauf der Medienbearbeitungen/Exporte | lose IDs |
| `AppSettings` | Singleton: Darstellung, Zeitzone, Erinnerung, Filter, Dashboard-Module, Service-URL … | – |
| `SavedFilter` | gespeicherte Filterkombinationen | – |

Gegenüber der Vorgabe zusammengelegt: `UploadSchedule` ist Teil von `ContentPost` (Termin, Zeitzone, Erinnerung),
`ExportJob` heißt `MediaOperationRecord`, `DashboardConfiguration`/`CalendarFilterConfiguration`/`UserSettings` sind in
`AppSettings` + `SavedFilter` zusammengefasst, `PromptVariable` ist als JSON-Liste am Template gespeichert – so werden
identische Informationen nicht doppelt gehalten.

## Navigation

- **iPhone:** `TabView` (iOS-18-`Tab`-API) mit Home, Kalender, Content (Chips: Beiträge · Produktion · Ideen · Serien · Prompts),
  Tools (Downloader · Medien · Video-Tools), Mehr (Accounts · Analytics · Einstellungen · Backup · Systemstatus).
  Jeder Tab hat einen eigenen `NavigationStack`; Modelle werden direkt als `NavigationLink(value:)` gepusht.
- **iPad (regular width):** `NavigationSplitView` mit gruppierter Sidebar aller Module und Detail-Stack; Karten-Raster und
  Kanban nutzen die Breite (mehrspaltig).
- **Globale Sheets:** Neuer Beitrag, Idee, Upload-Assistent (auch aus Mitteilungen), Beitrags-Editor (Deep Links).
- **URL-Schema:** `creatorstudio://download?url=…`, `creatorstudio://idea?text=…`, `creatorstudio://post/<uuid>`,
  `creatorstudio://upload/<uuid>` (z. B. für Kurzbefehle/Teilen-Workflows).

## Nebenläufigkeit & Performance

- UI-nahe Services sind `@MainActor` (`DownloadManager`, `MediaProcessingCenter`, `MediaStore`, `ReminderScheduler`).
- Schwere Arbeit läuft außerhalb des Main Threads: SHA-256 (`Task.detached`), Thumbnails, AVFoundation-Transcoding (eigene Queues),
  Netzwerk (`URLSession`). Fortschritt wird gedrosselt an den Main Actor gemeldet.
- Abbrechbare Tasks: Downloads (`URLSessionTask.cancel`, Service-Cancel), Bearbeitungen (`withTaskCancellationHandler`).
- Thumbnails werden lazy geladen und in `NSCache` gehalten; Listen nutzen `Lazy*Stack/Grid`.
- Maximal 2 parallele Downloads; Mac-Service begrenzt ebenfalls (`MEDIA_SERVICE_MAX_CONCURRENT_JOBS`).
