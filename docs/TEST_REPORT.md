# Testbericht

Stand: 28.11.2026 (letzter vollständiger Lauf: CI-Lauf Nr. 10, Commit `233f004`). Es werden nur Tests als bestanden aufgeführt, die tatsächlich ausgeführt wurden; die Belege sind die
GitHub-Actions-Läufe des Branches `claude/boketta-creator-studio-ios-oqe0vk` (Workflow `CI`).

## 1. Automatisierte Tests

| Suite | Umgebung | Anzahl | Ergebnis |
| --- | --- | --- | --- |
| `CreatorStudioCore` (Swift Package) | Linux, Swift 6.2 (lokal + CI-Container `swift:6.2-noble`) | 39 | ✅ bestanden |
| `CreatorStudioCore` (Swift Package) | macOS 26, Swift 6.3.3 (CI `macos-26`) | 39 | ✅ bestanden |
| App-Build (`build-for-testing`, Debug, Simulator) | Xcode 26.6, iOS-26.5-SDK, Ziel iOS 18.0 | – | ✅ erfolgreich |
| `CreatorStudioTests` (App, Simulator) | iPhone 17 Pro Max Simulator, iOS 26.5 | 15 | ✅ bestanden (Zielgrößen-Komprimierung real 33–45 s je Lauf) |
| `Backend/tests` (pytest) | Ubuntu 24.04, Python 3.12, echtes FFmpeg (CI) + lokal Python 3.13 | 40 | ✅ bestanden |

### Inhalte

- **Core (39):** Prompt-Ebenen/Priorität/Platzhalter (5), Caption-Zählung/Limits/Hashtags (3), CSV/Zahlen/Import inkl. `Reference/testdaten.csv`-Format (6),
  ICS (1), Linkerkennung TikTok/Instagram/YouTube/direkt/abgelehnt (4), Zielgrößen-Planung/Evaluierung/Korrekturdurchgang (5), Slot-Planung (2), Analytics-Mathematik inkl.
  Altersbereinigung (3), Filterlogik/Persistenz (1), Plattform-API-Parser TikTok/YouTube/Instagram (5), Mac-Service-Client (4).
- **App (15):** Abnahme-Workflows auf Datenebene (Accounts über Neustart, Filter, Verschieben, Serie/Prompt-Snapshot, Idee→Beitrag, Statistiken/CSV, Backup-Roundtrip,
  Account-Löschung, Status-Rollen) und echte Medienverarbeitung (Import + SHA-256-Duplikate + fehlende Dateien, Verifikation leerer/gefälschter Dateien,
  **Komprimierung eines real erzeugten H.264-Videos auf 2 MB mit Messung**, Zuschneiden, Auflösung, 9:16-Komposition, Thumbnail, Audio-Fehlerpfad,
  Downloader-Fehlerpfade ohne Service/mit Playlist).
- **Backend (40):** URL-Allowlist/SSRF (23 Fälle), Konfigurationsprüfung (öffentliche IPs/0.0.0.0/kurzes Token), Formatauswahl ohne Hochskalierung,
  Auth (401), Analyse-Fehler, Job-Lebenszyklus mit Datei-Abruf und Löschung, Validierung, Abbruch, TikTok-OAuth (gemockt, Einmal-Übergabe),
  echte FFmpeg/ffprobe-Verifikation und VP9→H.264-Umwandlung.

### Nicht automatisiert getestet (ehrlich ausgewiesen)

- Bedienung der SwiftUI-Oberflächen (Tippen, Drag & Drop, Sheets) – keine UI-Tests in dieser Runde; Screenshots aus dem Simulator dienen als Sichtprüfung.
- Lokale Mitteilungen, Fotos-Export, Dateien-Export (erfordern Berechtigungsdialoge auf dem Gerät).
- Netzwerk-Downloads der nativen Engine gegen echte Server; Mac-Service gegen echte Plattformen (siehe Abschnitt 3).
- Offizielle APIs mit echten Zugangsdaten (YouTube-Key, Instagram-Token, TikTok-App).

## 2. Abnahmetests 01–22

| Test | Automatisiert (Datenebene) | Manuell auf dem iPhone durchzuführen |
| --- | --- | --- |
| 01 Drei Accounts erstellen, gestalten, nach Neustart anzeigen | `testAccountsPersistAcrossRestartWithCustomAppearance` | Mehr → Accounts → „+“ ×3, Farbe/Symbol wählen, App beenden, neu starten |
| 02 Mehrere Beiträge für Accounts/Formate | `testCalendarFilteringByAccountsAndFormats` | Neuer Beitrag ×n mit verschiedenen Accounts/Formaten |
| 03 Alle Beiträge im Kalender | dto. (`ContentFilter.all`) | Kalender → „Alle Accounts“ |
| 04 Nur ein Account | dto. (`showOnly`) | Account-Chip lange drücken → „Nur dieser Account“ |
| 05 Mehrere Accounts + Format | dto. | Zwei Account-Chips + Format-Chip |
| 06 Accountfarben/Formatsymbole ändern und speichern | `testAccountsPersist…` (Farbe/Symbol) | Einstellungen → Content-Formate → Symbol; Account → Bearbeiten → Farbe |
| 07 Beitrag verschieben + Erinnerung | `testMovePostKeepsTimeAndSetsReminder` | Kalender Woche: Beitrag auf anderen Tag ziehen; Beitrag → Erinnerung wählen, Mitteilungen erlauben |
| 08 Serie mit Standard-Prompt-Vorlage | `testSeriesEpisodePromptSnapshotIsImmutable` | Content → Serien → „+“, Vorlage hinzufügen, Stern = Standard |
| 09 Neue Folge + Masterprompt | dto. | Serie → „Folge anlegen & Prompt bauen“ → Kopieren → „Beim Beitrag speichern“ |
| 10 Vorlage ändern, alte Prompts unverändert | dto. (Version 2, Snapshot v1 unverändert) | Vorlage bearbeiten → Beitrag → „Gespeicherte Prompts“ prüfen |
| 11 Idee → Beitrag | `testIdeaConversion` | Ideen → nach rechts wischen „Beitrag“ |
| 12 Statistiken im Dashboard + Analytics | `testMetricsManualAndCSV` | Account → „Werte erfassen“ ×2 (verschiedene Tage) → Dashboard/Analytics |
| 13 Autorisierten Medienlink analysieren | Fehlerpfade: `testDownloaderReportsUnsupportedAndMissingService`; Service-Analyse: `test_analyze_returns_real_formats` (gemockter Extraktor) | Mac-Service einrichten, eigenen Link einfügen → „Medieninformationen abrufen“ |
| 14 Reale Qualitätsstufen | `test_only_real_heights_offered_and_best_first` | Liste mit Codec/Größe prüfen |
| 15 Tatsächliche Datei herunterladen | Service-Job-Lebenszyklus (Fake-Downloader) | Download starten, Verlauf „Fertig“ |
| 16 In Medienbibliothek anzeigen + Beitrag zuordnen | `testImportDetectsDuplicatesAndKeepsRelativePaths` | Datei anzeigen → Zuordnung → Beitrag |
| 17 In Fotos exportieren | – | Medium → „In Fotos“, Berechtigung „Hinzufügen“ |
| 18 In Dateien exportieren | – | Medium → „In Dateien“ |
| 19 Video auf Zielgröße komprimieren | `testCompressToTargetSizeProducesVerifiedSmallerFile` | Video-Tools → Komprimieren 25 MB |
| 20 Echte Medienbearbeitung + Prüfung | `testTrimResizeAndAspectRatio` | Video-Tools → Zuschneiden/9:16 |
| 21 Fehler: Download, Netzwerk, Provider | App- + Backend-Fehlerpfadtests | Flugmodus; Mac ausschalten → Statusanzeige |
| 22 Plattformunterstützung getrennt prüfen | siehe Abschnitt 3 | mit eigenen Videos |

## 3. Plattformunterstützung (TEST 22)

| Plattform | Linktypen | Analyse/Formate | Download | Ergebnis in dieser Runde |
| --- | --- | --- | --- | --- |
| TikTok | `/@user/video/<id>`, `/photo/<id>`, `vm.`/`vt.`-Kurzlinks | yt-dlp-Extraktor `TikTok` | MP4 (H.264), Audio M4A/MP3 | Nicht live getestet (kein eigenes Testvideo/Account-Zugang in der Cloud-Umgebung) |
| Instagram | `/reel/<code>`, `/p/<code>`, `/tv/<code>` | `Instagram` | MP4, Audio | Nicht live getestet; öffentliche Reels erfordern teils Anmeldung → wird abgelehnt statt umgangen |
| YouTube | `watch?v=`, `youtu.be/`, `/shorts/`, `/live/` | `Youtube` (+ Deno/yt-dlp-ejs) | bis zur Quellauflösung; VP9/AV1 → H.264 | Versuch mit CC-BY-Testvideo „Big Buck Bunny“ (Blender Foundation) aus der Cloud-Umgebung: **von YouTube mit Bot-Prüfung blockiert** (Rechenzentrums-IP). Der Dienst meldet das korrekt und umgeht es nicht. |
| Direkte Dateien | http(s) mit Medien-Inhaltstyp | HEAD (Typ/Größe) | Original | Native Engine; Verifikation getestet, Netzdownload manuell zu prüfen |

**Protokoll für den eigenen Mac (TEST 22):** je Plattform ein eigenes, öffentliches Video verwenden →
`curl -H "Authorization: Bearer $TOKEN" -X POST http://<mac>:8787/v1/analyze -d '{"url":"…"}' -H 'Content-Type: application/json'`
→ Formate notieren → in der App herunterladen → Ergebnis (Auflösung, Codec, Größe, Prüfung) hier eintragen.

## 4. Sichtprüfung

Die CI erzeugt bei erfolgreichem Testlauf Screenshots als Artefakt `screenshots`: 12 Module × iPhone 17 Pro Max + iPad Pro ×
hell/dunkel = 48 Bilder. Sie zeigen ausschließlich DEBUG-Demo-Daten („Demo Red“, „Demo News“, „Demo Insta“) aus einem In-Memory-Speicher.
Die Module werden per DEBUG-Startargument `-CreatorStudioOpenModule <modul>` geöffnet; leere Startbildschirme werden erkannt und neu aufgenommen.

**Sichtprüfung 28.11.2026 (CI-Läufe 8 und 10) – gefunden und behoben:**

| Befund | Korrektur |
| --- | --- |
| Deep-Link-Screenshots zeigten nur den iOS-Dialog „In Creator Studio öffnen?“ | Startargument statt `simctl openurl` |
| Accountübersicht: Kennzahlen brachen mitten im Wort um („1.52 / 0“, „Follow- / er“) | `ViewThatFits`: Kennzahlen rutschen unter den Namen |
| iPad-Dashboard: Karten wurden auf die Höhe der Nachbarkarte gestreckt | zwei unabhängige Spalten |
| Plattform-Symbol am Avatar im Dunkelmodus unsichtbar | feste dunkle Plakette |
| Badges „Manuell“ / „Lokal angelegt“ abgeschnitten | Badges behalten ihre volle Breite |
| Abschnitts-Chips (Content/Tools) durch den iOS-26-Kanteneffekt verwaschen | `safeAreaBar` (iOS 26), Fallback `safeAreaInset` (iOS 18) |

Nicht als Fehler gewertet: identische Demo-Werte zweier Accounts ergeben deckungsgleiche Linien im Follower-Diagramm.
