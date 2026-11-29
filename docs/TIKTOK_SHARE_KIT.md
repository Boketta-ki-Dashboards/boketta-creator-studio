# TikTok-Übergabe: Share Kit, Entwurfs-Upload und manueller Weg

Ziel: Einen vorbereiteten Beitrag mit einem Tipp an **TikToks eigenen Editor** übergeben. Musik, Effekte,
KI-Kennzeichnung und das eigentliche Veröffentlichen erledigst du in TikTok. Creator Studio veröffentlicht nie
selbst und wertet eine Übergabe **nie** als Veröffentlichung.

## Die drei Wege (alle offiziell)

| Weg | Was passiert | Voraussetzung | Status im Beitrag |
| --- | --- | --- | --- |
| **Share Kit** (TikTok OpenSDK 2.5) | Medien werden in Fotos gesichert (Originale, Reihenfolge wie im Beitrag) und TikTok öffnet seinen Editor mit genau diesen Dateien | Client-Key + Share-Kit-Produkt in der TikTok-App, Rückkehr-URL | „An TikTok übergeben“ |
| **Entwurf in den TikTok-Posteingang** (Content Posting API „Upload“) | Ein einzelnes Video wird hochgeladen und landet als Entwurf in der TikTok-Inbox | Scope `video.upload`, Account damit verbunden | „An TikTok übergeben“; „Veröffentlicht“ nur, wenn TikTok `PUBLISH_COMPLETE` meldet |
| **Manuell** (immer verfügbar) | Medien in Fotos (geordnet), Caption in die Zwischenablage, TikTok öffnet sich | keine | „An TikTok übergeben“ |

Danach bestätigst du im Upload-Assistenten „In TikTok als Entwurf gespeichert“ oder „Veröffentlichung bestätigen“
(Datum + optional Link).

## Offizielle Grenzen (TikTok-Doku, Nov. 2026)

- Share Kit: **nur Bilder oder nur Videos** pro Übergabe, höchstens **35 Bilder** oder **12 Videos**, Seitenverhältnis
  1:2,2 bis 2,2:1, Videos bis 10 Minuten (regional unterschiedlich). Medien kommen aus der Fotomediathek.
- Share Kit überträgt **keine Caption, keine Hashtags, keine KI-Kennzeichnung** und kann **den TikTok-Account nicht
  wählen** – es nutzt den Account, der in der TikTok-App gerade angemeldet ist. Creator Studio kopiert die Caption
  deshalb vorher in die Zwischenablage und zeigt vor der Übergabe den Account aus Creator Studio zur Kontrolle an.
- Content Posting API „Upload“: Video-Chunks 5–64 MB (letzter bis 128 MB), max. 4 GB, höchstens **5 offene Entwürfe
  in 24 Stunden**. Fotos gehen über diese API nur per Download von einer verifizierten Domain – daher übergibt
  Creator Studio Slideshows über Share Kit oder manuell.
- **Wichtig:** TikToks Content-Sharing-Richtlinien schließen Werkzeuge zur Verwaltung der eigenen Accounts vom
  Audit für die Content Posting API aus. Ohne Audit gilt: höchstens 5 Nutzer in 24 h, Inhalte nur privat sichtbar.
  Der Entwurfs-Upload ist daher eine optionale Zusatzfunktion; der Hauptweg ist Share Kit bzw. der manuelle Weg.

## Share Kit einrichten (optional)

1. TikTok-Developer-Portal → deine App → **Add products → Share Kit**.
2. Plattform **iOS** hinzufügen: Bundle-ID = `BUNDLE_ID_PREFIX.creatorstudio` aus deiner `Configs/Local.xcconfig`.
3. Als **Universal Link / Redirect** die Rückkehr-Adresse des Workers eintragen:
   `https://boketta-connect.DEINNAME.workers.dev/v1/share/tiktok/callback`.
   Universal Links (Associated Domains) stehen mit einem kostenlosen Apple-Team nicht zur Verfügung. Deshalb öffnet
   TikTok diese Adresse im Browser, und der Worker leitet sofort an `creatorstudio://share/tiktok?...` zurück –
   Creator Studio übernimmt dann TikToks Ergebnis (z. B. „als Entwurf gespeichert“).
4. In `Configs/Local.xcconfig` ergänzen (der Client-Key ist nicht geheim, das Secret gehört nie hierher):

   ```
   TIKTOK_CLIENT_KEY = awxxxxxxxxxxxxxx
   TIKTOK_SHARE_REDIRECT_URI = https:/$()/boketta-connect.DEINNAME.workers.dev/v1/share/tiktok/callback
   ```

   (`$()` verhindert, dass xcconfig `//` als Kommentar liest.)
5. App neu bauen und installieren. Einstellungen → Verbindungen zeigt dann „Share Kit: eingerichtet“.

Ohne diese Einrichtung bleibt der manuelle Weg aktiv – der Knopf „In TikTok weiterbearbeiten“ funktioniert immer.

## Was in dieser Runde getestet wurde

- Automatisiert: Statuslogik (Übergabe ≠ Veröffentlichung, Entwurf bestätigt, Fehler), Medienregeln
  (gemischt/zu viele/leer), Chunk-Plan und Requests der Upload-API, Worker-Weiterleitung.
- **Nicht** automatisiert (braucht dein iPhone, TikTok-App und Freigaben): die echte Übergabe an TikTok,
  die tatsächlich erreichte Medienqualität in TikTok und der Entwurfs-Upload. Diese stehen als manuelle
  Abnahmetests 18, 19 und 21 in `TEST_REPORT.md`.
