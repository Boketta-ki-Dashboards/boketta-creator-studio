# Scripts

| Skript | Zweck |
| --- | --- |
| `generate_xcodeproj.py` | Erzeugt `CreatorStudio.xcodeproj` reproduzierbar (`--check` prüft, ob das eingecheckte Projekt aktuell ist). Dank synchronisierter Ordner müssen neue Swift-Dateien nicht eingetragen werden. |
| `ci_select_simulator.sh` | Wählt in CI/lokal den neuesten verfügbaren iPhone-Simulator. |
| `setup_media_service_mac.sh` | Richtet den optionalen Mac-Media-Service ein (Homebrew, venv, Token, optional launchd-Autostart mit `--launchd`). |
| `de.boketta.creatorstudio.mediaservice.plist` | launchd-Vorlage für den Autostart (wird vom Setup-Skript befüllt). |

Keine Secrets oder heruntergeladenen Videos committen.
