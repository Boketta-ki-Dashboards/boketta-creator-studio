# Roadmap

## 0.2.x – Stabilisierung (nächste Schritte)

- Auf dem iPhone 17 Pro manuell abnehmen: Abnahmetests 01–22 durchklicken (`TEST_REPORT.md`) und Befunde beheben.
- Mac-Media-Service mit eigenen TikTok-/Instagram-/YouTube-Videos testen (TEST 22) und Plattformtabelle aktualisieren.
- UI-Tests (XCUITest) für die Kern-Workflows (Account anlegen, Beitrag planen, Filter, Prompt Builder).
- Kanban: Reihenfolge innerhalb einer Spalte per Drag & Drop (Feld `boardSortIndex` ist vorbereitet).
- Kalender-Tagesansicht: Drag & Drop auf freie Zeitfenster (aktuell: Tag-genaues Verschieben, Zeit über Editor).

## 0.3 – Komfort & Automatisierung

- `BGAppRefreshTask` für periodische Statistik-Aktualisierung verbundener Accounts.
- App Intents / Kurzbefehle: „Idee notieren“, „Link herunterladen“, „Heutige Uploads“ (URL-Schema `creatorstudio://` ist bereits vorhanden).
- Share-Extension für Links (benötigt App-Group-Entitlement + gemeinsamen Store).
- Widgets: Heutige Uploads, Wochenziel.
- Instagram-Insights (Views/Reach) mit `instagram_business_manage_insights`.
- Untertitel/Transkript mit Apple Speech (Ersatz für das Clips Studio der Web-Version).
- Gesichtserkennung + Verpixelung (Vision) und Stabilisierung als Video-Tools (Priorität B, zurückgestellt).
- Mehrsprachigkeit (String Catalog DE/EN/RU wie in der Web-Version).

## 0.4 – Sync & Mac

- iCloud-Synchronisierung über SwiftData + CloudKit (Schema ist bereits CloudKit-kompatibel: Defaults, optionale Beziehungen, keine Unique-Constraints).
- Native macOS-App (SwiftUI) auf Basis von `CreatorStudioCore` + Modellen; dort kann yt-dlp direkt als Prozess laufen.
- Medien-Sync zwischen Geräten (große Dateien bewusst getrennt von der Datenbank).

## Bewusst nicht geplant

- Automatisches Posting ohne offiziell freigegebene Content-Posting-API.
- Browser-Automatisierung, Scraping, Umgehung von Zugangsbeschränkungen/DRM.
- Eigener Passwort-Tresor (stattdessen iOS Passwörter-App).
