# Roadmap

## Erledigt in 0.3 / 0.4

- TikTok-Verbindung ohne Mac (Cloudflare-Worker), Live-Statistiken, `BGAppRefreshTask`, Pull-to-Refresh.
- Cloud-Media-Service (Container) – Downloader unabhängig vom Mac (mit ehrlich dokumentierten Plattformgrenzen).
- Integrierter Beitragseditor, Slideshows mit fester Reihenfolge, 40k-Captions, Kopieren überall, KI-Kennzeichnung.
- TikTok-Übergabe: Share Kit, Entwurfs-Upload (Content Posting API), manueller Fallback; Upload-Status ≠ Veröffentlichung.
- Einfache Prompt-Bibliothek, Kalender-Wischgesten + Tagesblatt, Scrollindikatoren ausgeblendet.
- Gesichter verpixeln (Vision), Stabilisierung, Transkription & Untertitel (Speech, SRT/VTT, einbrennen).
- Upload-Zeit-Empfehlungen, Beitragsperformance, Werbekampagnen, Kurzbefehle (neuer Beitrag, Idee, Link, Prompts, Heute).

## 0.4.x – Abnahme & Feinschliff (nächste Schritte)

- Manuelle Abnahme auf dem iPhone (TEST 02–05, 17–19, 21, 23, 27–29 in `TEST_REPORT.md`) und Befunde beheben.
- Share Kit mit eigener TikTok-App freischalten und Medienqualität in TikTok prüfen.
- UI-Tests (XCUITest) für Editor, Kalender-Wischen und Upload-Assistent.
- Kanban: Reihenfolge innerhalb einer Spalte per Drag & Drop (`boardSortIndex` vorbereitet).
- Gesichtsverfolgung zwischen Stichproben mit `VNTrackObjectRequest` verfeinern (derzeit Stichproben alle 0,2 s + Interpolation).
- iOS 26 `SpeechAnalyzer` als Alternative zu `SFSpeechRecognizer` für lange Aufnahmen.

## Widgets & Share Extension (zurückgestellt, mit Begründung)

- **Widgets** brauchen ein eigenes Extension-Target und – um Daten zu lesen – eine **App Group**. Mit einem kostenlosen
  Apple-Team erhöht jedes zusätzliche Target die Zahl der Bundle-IDs (Limit pro Woche) und App Groups sind dort nicht
  zuverlässig verfügbar; ein Fehler würde die Installation der Haupt-App blockieren. **Fallback jetzt:** Die App-Kurzbefehle
  (Neuer Beitrag, Idee speichern, Link laden, Prompts, Heutige Uploads) lassen sich über das **Kurzbefehle-Widget** auf den
  Home-Bildschirm legen.
- **Share Extension**: gleiche Entitlement-Frage. **Fallback jetzt:** Kurzbefehl „Link in Creator Studio laden“ bzw.
  „Idee speichern“ im Teilen-Menü (Kurzbefehle-App → Kurzbefehl im Share Sheet anzeigen) und URL-Schema
  `creatorstudio://download?url=…`, `creatorstudio://idea?text=…`, `creatorstudio://new?date=2026-12-01`.
- Umsetzung, sobald ein bezahltes Developer-Team vorhanden ist: Extension-Targets im Projektgenerator, App Group für
  einen kleinen JSON-Schnappschuss (keine Verlagerung der SwiftData-Datenbank).

## Später

- iCloud-Synchronisierung über SwiftData + CloudKit (Schema ist CloudKit-kompatibel; benötigt CloudKit-Container).
- Native macOS-App auf Basis von `CreatorStudioCore` + Modellen; yt-dlp dort direkt als Prozess.
- Vollständige englische und russische Oberfläche (String Catalog `Localizable.xcstrings` ist angelegt, Quellsprache Deutsch).
- Instagram-Insights (Views/Reach) mit `instagram_business_manage_insights`.

## Bewusst nicht geplant

- Automatisches Veröffentlichen ohne genehmigte Schnittstelle, Browser-Automatisierung, Scraping.
- Umgehung von Zugangsbeschränkungen, Bot-Prüfungen, DRM oder deaktivierten Downloads.
- Eigener Passwort-Tresor (stattdessen iOS Passwörter-App).
