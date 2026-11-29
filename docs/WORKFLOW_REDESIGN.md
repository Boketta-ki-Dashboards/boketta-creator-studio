# Workflow-Redesign 0.3: Beitrag in einem Schritt vorbereiten

## Vorher (0.2)

„Neuer Beitrag“ war ein iOS-Formular mit Pflichttitel. Nach „Erstellen“ schloss sich das Blatt, nach einer
eingebauten Wartezeit öffnete sich die Detailansicht – erst dort konnten Prompt, Medien und Caption ergänzt werden.

## Jetzt (0.3)

Ein **einziger Editor** für Neu und Bearbeiten, im Boketta-Design (Glaskarten, Mint-Akzente, Formatkarten):

1. **Kopf:** Account-Chips mit Avatar, Formatkarten (Slideshow, KI-Video, Real-Life-Clip, eigene), Titel (optional,
   mit Kopierknopf), Termin (optional, Datum + Uhrzeit), Produktionsstatus (optional).
2. **Drei Bereiche** – per Segmentsteuerung oder **seitlichem Wischen**:
   - **Masterprompt:** großes Feld, Einfügen/Kopieren/Vollbild, Zeichenanzahl, optionale Vorlage, „Weiter in
     ChatGPT/Claude“ (kopiert + öffnet die App; keine automatische Eingabe, da es keine offizielle Schnittstelle gibt).
   - **Medien:** bis zu 35 Bilder auf einmal aus Fotos (Reihenfolge der Auswahl), Dateien oder Medienbibliothek/
     Downloads; nummeriertes Raster, Drag & Drop zum Umsortieren, Vollbild mit Wischen, Ersetzen, Entfernen; bei einem
     Video: Vorschau, Dauer, Auflösung, Größe, Format, Ersetzen, Bearbeiten. Originale werden nicht neu kodiert.
   - **Caption:** großes Feld inkl. Hashtags, Einfügen/Kopieren/Vollbild, Zähler mit Fortschritt zum Limit
     (TikTok-Planungslimit 4 000, in Einstellungen → Verbindungen änderbar; Account-Limit hat Vorrang), Warnung bei
     Überschreitung, keine Kürzung. Gespeichert werden auch Texte über 40 000 Zeichen.
3. **KI-Kennzeichnung** (KI-generiert / teilweise / nicht / offen) mit geerbtem Standard (Serie → Format → Account).
4. **Upload-Einstellungen** (eingeklappt): Sichtbarkeit, Kommentare, Duett, Stitch, Sound, Notizen – als lokale Wünsche.
5. **Weitere Optionen** (eingeklappt): Kategorie, Serie, Sprechertext, Notizen; Recherche, Quellen, Checkliste,
   Priorität, Statistiken und Verlauf unter ⋯ → „Alle Details & Verlauf“ (bisherige Detailansicht, nichts entfernt).
6. **Produktionsstand:** Prompt ✓ · Medien n · Caption ✓ · Geplant · KI – plus „Uploadbereit“.
7. **Speichern-Leiste** unten, immer erreichbar und über der Tastatur.

### Unvollständige Beiträge

Nichts ist Pflicht. Ohne Titel vergibt die App „Slideshow-Entwurf 29.11. 14:32“ (änderbar). Termin und
Produktionsstatus sind unabhängig: Ein Beitrag kann geplant sein, obwohl er noch nicht produziert ist.
Beispiele A–D aus dem Auftrag sind als automatisierte Tests abgebildet (TEST 07, 08, 10, 13).

### Kalender

Tag antippen → Tagesblatt mit allen Beiträgen dieses Tages (inkl. Fortschritt) und **„Neuer Beitrag an diesem Tag“**
(Datum übernommen, Uhrzeit aus den Uploadzeiten des Accounts, sonst 18:00). Eintrag antippen → Editor.
Wischen wechselt Tag/Woche/Monat.

### Upload-Vorbereitung

Editor → ⋯ → „Upload vorbereiten“ (oder Kontextmenü eines Beitrags): Account, Termin, Titel, Medien in
Upload-Reihenfolge, Caption mit Limit, KI-Hinweis, fehlende Teile, Wünsche, Checkliste – dann
„In TikTok weiterbearbeiten“ (Bestätigung mit Account-Hinweis). Status: Geplant → Uploadbereit → An TikTok übergeben →
Entwurf bestätigt → Veröffentlicht (manuell bestätigt oder von TikTok gemeldet) bzw. Übergabe fehlgeschlagen.

### Prompt-Bibliothek

Standard: eigene Vorlagen mit Name + Text, Kopieren direkt in der Liste, optional Account/Format/Serie/Kategorie/
Ordner/Farbe/Symbol. Ebenen A–D, Variablen, Versionen und der Prompt-Builder bleiben unter „Erweitert“.
Vorlagen werden **als Text kopiert** in den Beitrag übernommen (plus Snapshot) – spätere Änderungen an der Vorlage
verändern gespeicherte Beitrags-Prompts nie.
