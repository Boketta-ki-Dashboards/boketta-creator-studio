# Performance-Audit (Beitragseditor & Navigation)

Grundlage: Code-Analyse der Version 0.2 (Commit `c1a8ac0`) und Messungen in der CI (iPhone-17-Pro-Max-Simulator,
iOS 26.5, Apple-Silicon-Runner). Simulatorwerte sind keine Gerätewerte; sie zeigen Größenordnungen und Vergleiche.
Instruments auf dem echten iPhone war in dieser Umgebung nicht verfügbar.

## Gefundene Ursachen der Verzögerung (0.2)

| # | Ursache | Wirkung |
| --- | --- | --- |
| 1 | „Neuer Beitrag“ → „Erstellen“ schloss das Blatt, wartete fest **350 ms** (`Task.sleep`) und öffnete ein zweites Blatt | sichtbare Pause + zwei Animationen bei jedem neuen Beitrag |
| 2 | Detailansicht band alle Textfelder per `@Bindable` direkt an das SwiftData-Objekt | jeder Tastendruck änderte das gespeicherte Modell; die ~500-Zeilen-Ansicht mit 5 `@Query`-Abfragen wurde vollständig neu berechnet |
| 3 | `CaptionMeter` lief bei jedem Tastendruck über den gesamten Text inkl. zwei regulären Ausdrücken (Hashtags, Erwähnungen) | Kosten wachsen mit der Textlänge – bei langen Captions spürbar |
| 4 | `ModelLookup` (Sheets aus Deep Links/Mitteilungen) lud bei jedem Rendern **alle** Beiträge und suchte im Speicher | unnötige Datenbankarbeit bei jeder Aktualisierung des Blatts |
| 5 | Sichtbare Scrollindikatoren/Formulare | kein Performance-, aber ein Ruhe-Problem in der Darstellung |

## Maßnahmen (0.3)

- **Ein Editor ohne Zwischenschritt** (Ursache 1 entfällt).
- **Lokaler Editor-Zustand** (`PostEditorModel`): jedes Feld einzeln beobachtet (eigene Observation-Accessoren),
  Änderungen landen gesammelt **1,5 s nach der letzten Eingabe**, beim Speichern, beim Schließen und beim Wechsel in
  den Hintergrund in SwiftData. Kein Datenbank-Schreibzugriff pro Tastendruck (Ursache 2).
- **Zähler ohne Regex** pro Tastendruck (`CaptionBudget.evaluate`: ein Graphem-Durchlauf); die Hashtag-Analyse läuft
  entprellt 400 ms nach der Eingabe (Ursache 3).
- `ModelLookup` löst **einmal per Prädikat** auf (Ursache 4).
- Bilder: Vorschaubilder aus dem bestehenden Thumbnail-Cache, Vollbild über `CGImageSource`-Downsampling (max. 2 400 px)
  im Hintergrund; keine Neukodierung beim Import.
- Stabile View-Identitäten (`ForEach` über Asset-IDs), Medienreihenfolge als Index pro Asset.

## Messungen (CI)

Die Messwerte stammen aus `Version03Tests` (Ausgabe „PERF …“ im CI-Protokoll); siehe Tabelle in `TEST_REPORT.md`.

| Messung | Ergebnis |
| --- | --- |
| 300 Tastendrücke auf 40 000-Zeichen-Caption, Editor-Zustand + Zähler (0.3) | **0,052 s / 0,060 s** gesamt = **0,17 / 0,20 ms pro Tastendruck** (CI-Lauf 19 / 20) |
| 300 Tastendrücke direkt auf dem SwiftData-Modell + vollständige Analyse (0.2-Weg) | **4,335 s / 4,445 s** gesamt = **14,45 / 14,82 ms pro Tastendruck** – rund **74–85× langsamer**; knapp unter einem 60-Hz-Frame allein für Zählen/Analyse, ohne Neuberechnung der Oberfläche |
| Speichern einer Caption mit > 40 000 Zeichen | **0,004 s / 0,008 s** |
| Import von 8 Bildern (1080×1920 JPEG) inkl. SHA-256, Metadaten, Thumbnails | **0,17 s / 0,14 s** (Simulator; auf dem Gerät abhängig von Bildgröße und Speicher) |

Grenzwerte im Test: < 16 ms pro Tastendruck (ein Bild bei 60 Hz), Speichern < 2 s, Import < 30 s.
Nicht gemessen (nur auf dem Gerät/mit Instruments sinnvoll): tatsächliche Bildrate beim Tippen, Tastatur- und
Sheet-Animationen, Speicherverbrauch mit 35 Bildern.
