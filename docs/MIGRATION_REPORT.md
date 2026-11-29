# Migrationsbericht 0.2 → 0.3/0.4

## Grundsatz

Deine bereits auf dem iPhone gespeicherten Daten (Accounts, Beiträge, Medien, Prompts, Einstellungen) bleiben
erhalten. **Bundle-ID, Signierung und Speicherort** (`Application Support/CreatorStudio/CreatorStudio.store`) sind
unverändert. Medien-Dateien werden nicht angefasst.

## Technik

- SwiftData identifiziert den Datenbankstand über die exakte Modelldefinition. Deshalb wurden die Modelle von 0.2
  (Commit `c1a8ac0`) **unverändert eingefroren** (`CreatorStudio/Models/SchemaV1Frozen.swift`, per Skript aus den
  0.2-Quellen erzeugt: nur gespeicherte Eigenschaften und Beziehungen).
- `CreatorStudioSchemaV2` enthält ausschließlich **additive** Änderungen; der Übergang ist eine
  `MigrationStage.lightweight(V1 → V2)`. Dabei werden keine vorhandenen Werte umgeschrieben.

| Modell | Neue Felder (Standardwert) |
| --- | --- |
| `ContentPost` | `aiDisclosureRaw` (""), `uploadStateRaw` (""), `publishPreferencesData` (leer), `handoffAt` (nil), `handoffChannel`, `handoffMessage`, `tiktokPublishID`, `externalVideoID` (""), `masterPromptUpdatedAt` (nil) |
| `MediaAsset` | `postSortIndex` (0) – Reihenfolge der Slides |
| `SocialAccount`, `ContentFormat`, `ContentSeries` | `defaultAIDisclosureRaw` ("") |
| `PlatformConnection` | `refreshTokenExpiresAt`, `brokerRaw`, `lastVideoSyncAt`, `profileDisplayName`, `profileUsername` |
| `PromptTemplate` | `isSample` (false), `formatID`, `categoryID` (nil) |
| `AppSettings` | `connectServiceURLString`, `cloudMediaServiceURLString`, `tiktokPlanningCaptionLimit` (4000), `refreshStatsOnLaunch` (true), `copyCaptionBeforeTikTokHandoff` (true), `showAdvancedPromptFeatures`, `promptLibraryCleanupVersion`, `editorDefaultSectionRaw` |
| **neu** `AdCampaign` | Werbekampagnen (manuell) |

## Was sich beim ersten Start von 0.3 ändert

- **Upload-Status** wird für vorhandene Beiträge aus den bisherigen Daten abgeleitet (veröffentlicht → „Veröffentlicht“,
  Status-Rolle uploadbereit → „Uploadbereit“, Termin → „Geplant“, sonst „Entwurf“). Gespeichert wird nichts Neues.
- **Prompt-Bibliothek:** Die mit 0.1/0.2 mitgelieferten Startvorlagen werden **nur dann ausgeblendet**, wenn Titel und
  Text exakt dem Original entsprechen und es keine weitere Version gibt. Selbst erstellte oder bearbeitete Vorlagen
  bleiben sichtbar. **Gelöscht wird nichts**; „Beispielvorlagen anzeigen“ blendet sie wieder ein.
- **Slide-Reihenfolge** vorhandener Medien: bisherige Importreihenfolge (alle `postSortIndex` = 0 → Sortierung nach
  Importzeit). Sobald du umsortierst, wird die Reihenfolge gespeichert.
- **Backups:** Neue Felder stehen in zusätzlichen, optionalen JSON-Abschnitten. 0.2-Backups lassen sich weiterhin
  wiederherstellen; 0.2 ignoriert die neuen Abschnitte.

## Prüfung

- Automatisierter Test `Version03Tests.testV1StoreMigratesToV2WithoutDataLoss`: legt mit dem eingefrorenen 0.2-Schema
  eine echte Datenbankdatei an (Account, Beitrag mit Caption/Prompt/Termin, Medium, Vorlage), öffnet sie mit 0.3 und
  prüft alle Werte, Beziehungen und die neuen Standardwerte; danach wird eine neue `AdCampaign` gespeichert.
- Backup-Rundlauf mit allen 0.3-Feldern: `Version03Tests.testBackupRoundTripKeepsVersion03Fields`.
- **Manuell (TEST 01):** Vor dem Update in der App **Backup & Export → Backup erstellen** und die Datei in Dateien
  sichern. Dann 0.3 über Xcode installieren (nicht löschen!) und prüfen, ob Accounts, Beiträge und Medien da sind.
