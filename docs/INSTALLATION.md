# Installation auf dem iPhone (Xcode)

## Voraussetzungen

- Mac mit **Xcode 26** (getestet in CI mit Xcode 26.6, iOS-26.5-SDK). Xcode 16.x funktioniert ebenfalls (Projektformat 77, iOS 18 SDK).
- Apple-ID in Xcode (kostenloses Konto reicht für die eigene Installation; Apps laufen dann 7 Tage und müssen neu installiert werden –
  mit kostenpflichtigem Developer-Programm 1 Jahr).
- iPhone mit iOS 18 oder neuer (z. B. iPhone 17 Pro mit iOS 26), USB-Kabel oder WLAN-Pairing.

## Schritte

1. Repository klonen:
   ```bash
   git clone https://github.com/Boketta-ki-Dashboards/boketta-creator-studio.git
   cd boketta-creator-studio
   ```
2. Signierung einrichten (persönlich, wird nicht committed):
   ```bash
   cp Configs/Local.xcconfig.example Configs/Local.xcconfig
   ```
   In `Configs/Local.xcconfig` eintragen:
   - `DEVELOPMENT_TEAM` = deine Team-ID (Xcode → Settings → Accounts → Team; bzw. developer.apple.com → Membership)
   - `BUNDLE_ID_PREFIX` = eindeutiges Präfix, z. B. `com.deinname` (die Bundle-ID wird `com.deinname.creatorstudio`)
3. `CreatorStudio.xcodeproj` in Xcode öffnen. Xcode löst das lokale Swift-Package `Packages/CreatorStudioCore` automatisch auf.
4. Oben Schema **CreatorStudio** und dein iPhone als Ziel wählen.
5. Auf dem iPhone: Einstellungen → Datenschutz & Sicherheit → **Entwicklermodus** aktivieren (einmalig, Neustart).
6. In Xcode ⌘R (Run). Beim ersten Start auf dem iPhone ggf. Einstellungen → Allgemein → VPN & Geräteverwaltung → Entwickler-App vertrauen.

## Berechtigungen beim ersten Gebrauch

| Berechtigung | Wann | Zweck |
| --- | --- | --- |
| Mitteilungen | Erste Upload-Erinnerung | Lokale Erinnerungen an geplante Uploads |
| Fotos (nur Hinzufügen) | Erster Export in Fotos | Speichern von Downloads/Bearbeitungen; die App liest deine Mediathek nicht (Import über den Systemauswahldialog) |
| Lokales Netzwerk | Erster Kontakt zum Mac-Service | Verbindung zum privaten Mac im Heimnetz |

## Tests lokal ausführen

```bash
# Core-Logik (macOS oder Linux)
cd Packages/CreatorStudioCore && swift test
# App-Tests im Simulator
xcodebuild test -project CreatorStudio.xcodeproj -scheme CreatorStudio \
  -destination "platform=iOS Simulator,name=iPhone 17 Pro" CODE_SIGNING_ALLOWED=NO
# Mac-Service
cd Backend && .venv/bin/python -m pytest -q
```

## Projekt neu erzeugen (nur bei Änderungen an Targets/Build-Settings)

```bash
python3 Scripts/generate_xcodeproj.py
```

Neue Swift-Dateien in `CreatorStudio/` oder `Tests/CreatorStudioTests/` erscheinen automatisch (synchronisierte Ordner).

## Daten & Backup

- Daten liegen lokal in `Application Support/CreatorStudio` (SwiftData-Store, Medien, Backups) und sind Teil des normalen iPhone-Backups.
- Einstellungen → Backup: JSON-Export/Import, CSV-Export, tägliche automatische lokale Backups (die letzten 7).
- Exporte in die Dateien-App erfolgen gezielt über „In Dateien sichern“ (iCloud Drive, „Auf meinem iPhone“, andere Anbieter).
