# UI-Audit (Bildschirmaufnahme 29.11.2026, iPhone, 0.2)

Quelle: `CreatorStudio_iPhone_UI_Review.mov` (60,7 s, 512×1112, H.264). Ausgewertet wurde jedes Einzelbild im
Sekundentakt; die Befunde wurden mit dem Quellcode abgeglichen.

| Zeit | Bereich | Befund | Ursache im Code | Änderung in 0.3 |
| --- | --- | --- | --- | --- |
| 00:00–00:07 | Dashboard | Accountkarten zeigen „Nicht verfügbar“ und „–“ | Keine offizielle Verbindung möglich ohne Mac-Service | Live-Verbindung über Cloudflare-Worker, Profilbild, Werte mit Veränderung, Zeitstempel, Status, Pull-to-Refresh, „Alle aktualisieren“ |
| 00:08–00:11 | Kalender | Monatsansicht korrekt, aber Einträge nur als winzige Balken; Filterzeile verwaschen | Zellen zu klein für Inhalte; iOS-26-Kanteneffekt | Tag antippen → Tagesblatt mit allen Beiträgen, Fortschritts-Chips und „Neuer Beitrag an diesem Tag“; Wischen zwischen Tagen/Wochen/Monaten mit Übergang |
| 00:12–00:24 | Prompt Manager | Ebenen A–D, Ordner, Tags, Kategorien, Variablen, Empfehlungen, Versionen in der Standardansicht; Kategorie-Label bricht als „Mas-ter-“ um | Expertenansicht als Standard | Einfache Bibliothek (Name, Text, Kopieren); Ebenen/Variablen/Versionen nur unter „Erweitert“; Beispielvorlagen ausgeblendet |
| 00:28–00:34 | Downloader | Zwei Provider-Karten + gelber Hinweis dominieren | Technik in der Hauptansicht | Eine Statuszeile; Details in Einstellungen → Verbindungen; Cloud zuerst, Mac als Ausweichweg |
| 00:36–00:40 | Mehr/Module | gefällt – unverändert | – | – |
| 00:44–00:50 | Neuer Beitrag | Standard-iOS-Formular (Zeilen, Toggles), „Erstellen“ erst mit Titel aktiv, danach zweiter Schritt „öffnen“; spürbare Verzögerung | `Form` + Pflichttitel; nach dem Erstellen `dismiss` + 350 ms `sleep` + neues Sheet (`postEditor`); Detailansicht band Textfelder direkt an SwiftData (Neuberechnung des 500-Zeilen-Views pro Tastendruck, Caption-Analyse mit Regex pro Tastendruck); `ModelLookup` lud bei jedem Rendern alle Beiträge | Ein Editor für Neu & Bearbeiten im Boketta-Design, nichts ist Pflicht, Autosave gebündelt nach 1,5 s, Felder einzeln beobachtet, Zählung ohne Regex, `ModelLookup` einmalig per Prädikat |
| 00:52–01:00 | Navigation | sichtbare Scrollbalken, keine horizontalen Gesten | Standardverhalten | Scrollindikatoren app-weit ausgeblendet (`bokettaScreen` + einzelne Listen), Wischgesten: Kalenderzeiträume, Editor-Bereiche (Masterprompt/Medien/Caption), Slide-Vorschau |

## Weitere Prüfungen

- **Swipe-Konflikte:** Kalender-Wischen verlangt eine klar horizontale Bewegung (> 70 pt, |dx| > 1,8·|dy|), damit
  vertikales Scrollen und Drag & Drop von Beiträgen (Long-Press) funktionieren. Editor-Bereiche nutzen natives
  Paging; Textauswahl läuft über Long-Press und kollidiert nicht. Ein Wischen zwischen Haupttabs wurde geprüft und
  **bewusst nicht** eingebaut: Es kollidiert mit der Zurück-Geste, horizontalen Chip-Leisten und dem Kanban-Board.
- **Accessibility:** Segment-Steuerung mit `isSelected`-Traits, Slides mit „Nach vorne/hinten“-Aktionen für
  VoiceOver, Mindestgrößen ≥ 40 pt, Dynamic Type über Systemschriften, Hell/Dunkel über Theme-Tokens.
- **Kopieren:** Titel, Masterprompt, Caption, Sprechertext, Vorlagen (direkt in der Liste), Veröffentlichungslink –
  ein Tipp, Haptik + Häkchen, kein Dialog.
