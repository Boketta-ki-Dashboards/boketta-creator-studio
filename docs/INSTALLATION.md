# Installation auf dem iPhone (Xcode)

## Voraussetzungen

- Mac mit **Xcode 26** (getestet in CI mit Xcode 26.6, iOS-26.5-SDK). Xcode 16.x sollte funktionieren (Projektformat 77).
- Apple-ID in Xcode (kostenloses Konto reicht; Apps laufen dann 7 Tage – mit kostenpflichtigem Developer-Programm 1 Jahr).
- iPhone mit iOS 18 oder neuer, USB-Kabel oder WLAN-Pairing.
- Internet beim ersten Öffnen in Xcode: Xcode lädt das offizielle **TikTok OpenSDK** (Swift Package,
  `github.com/tiktok/tiktok-opensdk-ios`, ab 2.5.0) einmalig herunter.

## Update von 0.2 auf 0.3/0.4 (deine Daten bleiben erhalten)

Vorher in der App: **Mehr → Backup → Backup erstellen** und die Datei unter „In Dateien sichern“ ablegen
(Sicherheitskopie; die Migration ist getestet, siehe `MIGRATION_REPORT.md`). Die App **nicht löschen** – nur
darüber installieren, sonst gehen die lokalen Daten verloren.

Im vorhandenen Klon:

```bash
cd boketta-creator-studio
```

```bash
git fetch origin
```

```bash
git checkout claude/creator-studio-v0.3-v0.4
```

```bash
git pull
```

Deine `Configs/Local.xcconfig` bleibt unverändert (git-ignoriert). Dann:

```bash
open CreatorStudio.xcodeproj
```

In Xcode: **File → Packages → Resolve Package Versions** (einmalig, lädt das TikTok-SDK), oben Schema **CreatorStudio**
und dein iPhone wählen, **⌘R**. Gleiche Bundle-ID und gleiches Team wie bisher ⇒ iOS behandelt es als Update.

Nach dem Merge von Pull Request #2 genügt künftig `git checkout main` und `git pull`.

## Neuinstallation

```bash
git clone https://github.com/Boketta-ki-Dashboards/boketta-creator-studio.git
```

```bash
cd boketta-creator-studio
```

```bash
cp Configs/Local.xcconfig.example Configs/Local.xcconfig
```

In `Configs/Local.xcconfig` eintragen:

- `DEVELOPMENT_TEAM` = deine Team-ID (Xcode → Settings → Accounts → Team)
- `BUNDLE_ID_PREFIX` = eindeutiges Präfix, z. B. `com.deinname` (Bundle-ID wird `com.deinname.creatorstudio`)
- optional `TIKTOK_CLIENT_KEY` und `TIKTOK_SHARE_REDIRECT_URI` für Share Kit (`TIKTOK_SHARE_KIT.md`)

Dann `open CreatorStudio.xcodeproj`, Schema **CreatorStudio**, iPhone wählen, ⌘R. Auf dem iPhone einmalig
Einstellungen → Datenschutz & Sicherheit → **Entwicklermodus** aktivieren und unter Allgemein → VPN &
Geräteverwaltung dem Entwickler vertrauen.

Per Kommandozeile (ohne Xcode-Oberfläche, Gerät angeschlossen):

```bash
xcodebuild -project CreatorStudio.xcodeproj -scheme CreatorStudio -configuration Debug -destination "generic/platform=iOS" -allowProvisioningUpdates build
```

Installation aufs Gerät erfolgt am einfachsten über ⌘R in Xcode.

## Einmalige Einrichtung danach

1. **TikTok-Verbindung:** `TIKTOK_QUICKSTART.md` (Cloudflare-Worker + TikTok-Developer-App, ca. 20–30 min).
2. **Downloads ohne Mac (optional):** `CLOUD_DEPLOYMENT.md`.
3. In der App: Mehr → Einstellungen → **Verbindungen** → Adressen und Tokens eintragen → testen.

## Berechtigungen beim ersten Gebrauch

| Berechtigung | Wann | Zweck |
| --- | --- | --- |
| Mitteilungen | Erste Upload-Erinnerung | Lokale Erinnerungen an geplante Uploads |
| Fotos (nur Hinzufügen) | Erster Export / erste TikTok-Übergabe | Medien in Fotos sichern; TikTok liest sie dort. Import über den Systemauswahldialog ohne Vollzugriff |
| Spracherkennung | Erstes Transkript | Untertitel/Transkripte (bevorzugt auf dem Gerät) |
| Lokales Netzwerk | Erster Kontakt zum Mac-Service | nur für den optionalen Mac-Ausweichweg |
| Hintergrundaktualisierung | automatisch | Statistiken aktualisieren, wenn iOS es zulässt |

## Tests lokal ausführen

```bash
cd Packages/CreatorStudioCore && swift test
```

```bash
xcodebuild test -project CreatorStudio.xcodeproj -scheme CreatorStudio -destination "platform=iOS Simulator,name=iPhone 17 Pro" CODE_SIGNING_ALLOWED=NO
```

```bash
cd Backend && .venv/bin/python -m pytest -q
```

```bash
cd Cloud/connect-worker && npm test
```

## Projekt neu erzeugen (nur bei Änderungen an Targets/Build-Settings/Paketen)

```bash
python3 Scripts/generate_xcodeproj.py
```

Neue Swift-Dateien in `CreatorStudio/` oder `Tests/CreatorStudioTests/` erscheinen automatisch (synchronisierte Ordner).

## Daten & Backup

- Daten liegen lokal in `Application Support/CreatorStudio` (SwiftData-Store, Medien, Backups) und sind Teil des iPhone-Backups.
- Mehr → Backup: JSON-Export/Import (inkl. 0.3-Felder), CSV-Export, tägliche automatische lokale Backups.
- iCloud-Synchronisierung ist vorbereitet (CloudKit-kompatibles Schema), aber nicht aktiv: Sie benötigt das kostenpflichtige
  Apple-Developer-Programm (CloudKit-Container). Die vollständig lokale Variante bleibt Standard.
