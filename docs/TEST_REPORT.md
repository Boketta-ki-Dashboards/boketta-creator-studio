# Testbericht – Version 0.3 / 0.4

Stand: 29.11.2026. Aufgeführt wird nur, was tatsächlich ausgeführt wurde. Belege: GitHub-Actions-Läufe des Branches
`claude/creator-studio-v0.3-v0.4` (Workflow `CI`). Die endgültige Lauf-Nummer steht im Pull Request.
Basis 0.2 (CI-Lauf 11, Commit `c1a8ac0`) war vollständig grün.

## 1. Automatisierte Suites

| Suite | Umgebung | Anzahl | Ergebnis |
| --- | --- | --- | --- |
| `CreatorStudioCore` (Swift Package) | Linux Swift 6.2 (lokal + CI-Container) und macOS 26 / Swift 6.3.3 | 64 (39 + 25 neu) | ✅ bestanden |
| `Cloud/connect-worker` (Node 22, `node:test`) | Ubuntu 24.04 + lokal | 8 | ✅ bestanden |
| `Backend/tests` (pytest, echtes FFmpeg) | Ubuntu 24.04, Python 3.12 + lokal 3.13 | 43 (40 + 3 neu) | ✅ bestanden |
| Media-Service-Container | Docker-Build, Start im Cloud-Modus, `/healthz`, 401 ohne Token, FFmpeg/yt-dlp/Deno vorhanden, Abbruch bei kurzem Token | Smoke-Test | ✅ bestanden |
| App-Build (`build-for-testing`) | Xcode 26.6, iOS-26.5-SDK, Ziel iOS 18.0, inkl. TikTok OpenSDK 2.5 (SPM) | – | ✅ erfolgreich |
| `CreatorStudioTests` | iPhone-17-Pro-Max-Simulator, iOS 26.5 | 29 (15 bestehende + 14 neu) | ✅ 29/29 bestanden (Lauf 20) |

### Neue App-Tests (0.3/0.4) mit Messwerten aus CI-Lauf 19 und 20

Zwei Werte = Lauf 19 / Lauf 20 (gleicher Code für diese Tests; die Streuung zeigt die Messungenauigkeit des Simulators).

| Test | Ergebnis |
| --- | --- |
| `testV1StoreMigratesToV2WithoutDataLoss` – echte Datenbankdatei mit eingefrorenem 0.2-Schema → 0.3 | ✅ 4,8 s / 5,1 s |
| `testPromptOnlyPostIsSavedAndScheduledWithoutTitle` | ✅ |
| `testEightSlidesImportedInOrderAndReorderPersists` – 8 × 1080×1920-JPEG | ✅ Import 0,17 s / 0,14 s |
| `testVideoAndCaptionOnFirstCreation` – echtes H.264-Video | ✅ |
| `testLongCaptionRoundTripAndTypingCost` – > 40 000 Zeichen | ✅ Speichern 0,004 s / 0,008 s; 0,17 / 0,20 ms pro Tastendruck (0.2-Weg: 14,45 / 14,82 ms) |
| `testSimpleTemplateAndImmutablePostPrompt` | ✅ |
| `testUnchangedStarterTemplatesAreHiddenNotDeleted` | ✅ |
| `testAIDisclosureAndHandoffStates` | ✅ |
| `testHandoffValidationRules` | ✅ |
| `testBackupRoundTripKeepsVersion03Fields` | ✅ |
| `testStatisticsSnapshotsAreDeduplicatedButHistoryKept` | ✅ |
| `testFaceAnonymizationPixelatesRegionInExportedVideo` | ✅ Detail im Bereich 85,6 → 3,4 / 84,6 → 3,5; außerhalb 86,5 / 86,9 |
| `testStabilizationReducesMeasuredJitter` | ✅ Bewegung 22,9 → 0,8 px/Bild (beide Läufe) |
| `testSubtitleBurnInChangesFrames` | Lauf 19: Absturz der Core-Animation-Variante im Simulator → auf Core-Image-Compositing umgestellt. Lauf 20: ✅ Detail im Textbereich 0,0 → 3,1 (Text sichtbar eingebrannt), SRT-Zeitformat korrekt |

## 2. Abnahmetests 01–30

Legende: ✅ automatisiert bestanden · 🟡 automatisiert auf Datenebene, Bedienung auf dem iPhone ausstehend ·
⏳ manueller Abnahmetest ausstehend (braucht dein iPhone, Zugangsdaten oder Plattformfreigaben)

| Test | Status | Nachweis / Durchführung auf dem iPhone |
| --- | --- | --- |
| 01 Daten bleiben nach dem Update | ✅ / ⏳ | Migrationstest; vor dem Update Backup, dann über Xcode installieren (nicht löschen) |
| 02 Mehrere TikTok-Accounts unabhängig autorisierbar | ⏳ | Worker + TikTok-App einrichten, „TikTok-Account verbinden“ ×2 (Logik: Worker-Tests, Duplikat-Schutz im Code) |
| 03 Follower/Likes/Beitragsdaten über offizielle Schnittstelle | ⏳ | nach 02: Dashboard herunterziehen; Parser mit TikTok-Beispielantworten getestet |
| 04 TikTok-Verbindung ohne MacBook | ⏳ | Mac aus, App öffnen, aktualisieren |
| 05 Medienlink ohne MacBook herunterladen | ⏳ | Cloud-Media-Service einrichten (Container-Smoke-Test ✅), eigenen TikTok-Link laden |
| 06 Fehlende Plattformunterstützung verständlich | ✅ / 🟡 | Downloader-Fehlerpfad-Test, Statuszeile; Instagram/YouTube aus der Cloud zeigen die Plattformablehnung |
| 07 Beitrag nur mit Masterprompt speichern und einplanen | ✅ | Kalender-Tag → „Neuer Beitrag an diesem Tag“ → Prompt einfügen → Speichern |
| 08 Acht Slideshow-Bilder ohne Caption | ✅ | Editor → Medien → Fotos (8 auswählen) |
| 09 Reihenfolge ändern und dauerhaft speichern | ✅ / 🟡 | Drag & Drop im Raster, App neu starten |
| 10 Video + Caption beim Erstellen | ✅ | |
| 11 Editor im Boketta-Design statt Formular | 🟡 | Screenshots (Artefakt `screenshots`: `*-editor`, `*-newpost`) |
| 12 Bereichswechsel ohne Datenverlust | ✅ / 🟡 | Wischen zwischen Masterprompt/Medien/Caption |
| 13 Caption ≥ 40 000 Zeichen | ✅ | |
| 14 TikTok-Planungslimit angezeigt | ✅ / 🟡 | Zähler + Fortschritt; Limit in Einstellungen → Verbindungen ändern |
| 15 Masterprompt/Titel/Caption mit einem Tipp kopieren | 🟡 | Kopierknöpfe oben rechts |
| 16 Eigene Vorlage ohne Variablen | ✅ | Prompts → „+“ → Name + Text |
| 17 Vorlagenänderung ändert keine Beitrags-Prompts | ✅ | |
| 18 Einzelnes Video über offizielle Integration an TikTok | ⏳ | Share Kit einrichten (`TIKTOK_SHARE_KIT.md`) oder manueller Weg |
| 19 Slideshow in gespeicherter Reihenfolge übergeben | ✅ Regeln / ⏳ | Reihenfolge der Photos-Identifier = Beitragsreihenfolge; Prüfung in TikTok |
| 20 KI-Kennzeichnung gespeichert und im Upload angezeigt | ✅ | |
| 21 Übergabe ≠ Veröffentlichung | ✅ | |
| 22 Kalenderfilter und Farben weiterhin | ✅ | bestehende Tests `testCalendarFilteringByAccountsAndFormats` |
| 23 Horizontale Wischgesten zuverlässig | ⏳ | Kalender, Editor, Slide-Vorschau |
| 24 Keine störenden Scrollindikatoren | 🟡 | Screenshots |
| 25 Editor bei langen Texten und vielen Bildern bedienbar | ✅ Messung / ⏳ Gerät | 0,17–0,20 ms/Tastendruck im Simulator |
| 26 Bestehende Medienwerkzeuge funktionieren | ✅ | `MediaTests` (Komprimierung, Schnitt, 9:16, Thumbnail …) |
| 27 Verpixelung verändert die exportierte Datei | ✅ | |
| 28 Untertitel/Transkription | ✅ Untertitel eingebrannt + SRT / ⏳ Transkription | Spracherkennung braucht die Berechtigung auf dem Gerät |
| 29 Bauen und auf dem iPhone installieren | ✅ Build / ⏳ Installation | `INSTALLATION.md` |
| 30 Alle automatisierten Tests ausgeführt | ✅ | Abschnitt 1 und 4 |

## 3. Ehrlich ausgewiesene Grenzen

- Keine echten Zugangsdaten in der Testumgebung: TikTok-Anmeldung, Live-Statistiken, Share Kit, Entwurfs-Upload und
  Cloud-Downloads gegen echte Plattformen sind **nicht** getestet (Tabellenzeilen ⏳).
- YouTube/Instagram aus Rechenzentren werden häufig gesperrt – dokumentiert in `CLOUD_DEPLOYMENT.md`.
- UI-Bedienung (Gesten, Tastatur, Sheets) ist nicht automatisiert; Screenshots dienen als Sichtprüfung.
- Gesichtserkennung wurde mit synthetischen Bildern geprüft (kein Gesicht → keine Spur; manueller Bereich wird
  verpixelt). Die Erkennungsqualität echter Gesichter muss am eigenen Material geprüft werden.

## 4. Abschlusslauf

Lauf **20** (Commit `14c72ad`, https://github.com/Boketta-ki-Dashboards/boketta-creator-studio/actions/runs/46268222399) – alle
fünf Jobs ✅:

| Job | Dauer | Ergebnis |
| --- | --- | --- |
| Core package (Linux, Swift 6.2) | 50 s | ✅ 64 Tests |
| Boketta Connect worker (Node 22) | 14 s | ✅ 8 Tests |
| Media service (Python 3.12, FFmpeg) | 1 min 9 s | ✅ 43 Tests |
| Media service container (Docker) | 44 s | ✅ Build + Smoke-Test |
| iOS app (Xcode 26.6, macOS 26) | 35 min 40 s | ✅ Projekt-Generator aktuell, Core-Tests macOS, `build-for-testing`, **29/29 App-Tests** in 74,7 s, 60 Screenshots (iPhone + iPad, hell + dunkel, 15 Bereiche) |

Bekannte Hinweise im Protokoll (kein Fehler der App): SQLite meldet beim Aufräumen des bestehenden Tests
`testBackupRoundTrip` „vnode unlinked while in use“ – der Test löscht seine temporäre Datenbank, während der Container
noch offen ist. Build-Warnungen stammen aus dem unveränderten 0.2-Videomodul (veraltete `AVAssetExportSession`-API,
Sendable-Hinweise); sie sind dokumentiert, aber nicht Teil dieses Updates.

Sichtprüfung der Screenshots aus Lauf 20 und daraus folgende Korrekturen (Commit nach Lauf 20):

- Editor-Kopf auf dem iPhone: Status-Chips wurden abgeschnitten („Gepl…“, „I…“) → Status rutscht bei Platzmangel in
  eine eigene Zeile, Chips werden nicht mehr gekürzt.
- iPad: Editor und Upload-Assistent öffneten als kleines Formularblatt → jetzt seitengroßes Blatt (`.page`).
- Dashboard-Schnellaktion „Statistik erfass…“ abgeschnitten → „Statistiken“.

Diese Korrekturen wurden von einem weiteren CI-Lauf geprüft; dessen Nummer und Ergebnis stehen im Pull Request.
