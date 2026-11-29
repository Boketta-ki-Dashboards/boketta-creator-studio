# Connectivity-Analyse (0.3)

Stand der Recherche: 29.11.2026 – offizielle Seiten von TikTok for Developers, Cloudflare, Render, Koyeb,
Google Cloud und Fly.io. Plattformregeln ändern sich; vor der Einrichtung bitte die verlinkten Seiten prüfen.

## Ausgangslage (0.2)

- TikTok-Login lief über den Mac-Media-Service, der für das iPhone per HTTPS erreichbar sein musste.
  → Für den Alltag zu umständlich, Mac musste laufen.
- Plattform-Downloads (TikTok/Instagram/YouTube) liefen nur über den Mac.

## TikTok-Statistiken

| Option | Bewertung |
| --- | --- |
| Login Kit für iOS (nativ) | Redirect muss ein **Universal Link** sein (Associated Domains) → mit kostenlosem Apple-Team nicht nutzbar; Token-Tausch braucht trotzdem das Secret auf einem Server. **Verworfen.** |
| Login Kit für Web + **Cloudflare Worker** | Offizieller OAuth-Weg, Redirect auf https-Adresse des Workers, Secret nur dort, kostenlos (100 000 Anfragen/Tag, 10 ms CPU/Anfrage genügen), kein Kaltstart, kein Mac. **Umgesetzt** (`Cloud/connect-worker`). |
| Mac-Service als OAuth-Broker | Bleibt als Ausweichweg erhalten (identische API). |
| Öffentliche Profilabfrage ohne Login | Offiziell nur über TikToks Research API (für Forschungseinrichtungen). **Nicht genutzt.** oEmbed (offiziell, ohne Login) liefert nur Titel/Autor/Vorschaubild eines Videos – wird für Link-Vorschauen verwendet, nie als „Verbindung“. |
| Scraper / inoffizielle APIs | **Ausgeschlossen.** |

Ablauf: App → Worker `/start` (App-Token) → offizielle TikTok-Anmeldung in einer frischen Browsersitzung
(`ASWebAuthenticationSession`, ephemer) → TikTok → Worker `/callback` (Code + Secret → Tokens, 120 s im KV) →
`creatorstudio://oauth/tiktok?handoff=…` → App holt Tokens einmalig ab → Schlüsselbund. Danach ruft die App
`/v2/user/info/` und `/v2/video/list/` **direkt** bei TikTok auf. Access-Token ~2 h, Refresh-Token 180 Tage
(wird bei jeder Erneuerung ersetzt – die App speichert den neuen sofort).

Statistik-Aktualisierung: App-Start/Rückkehr (höchstens alle 30 min), Pull-to-Refresh, „Alle aktualisieren“,
`BGAppRefreshTask` (iOS entscheidet über den Zeitpunkt). Verlauf: neuer Snapshot bei Änderung oder spätestens alle
3 h, sonst wird der letzte als „bestätigt“ markiert. Offline: zuletzt gespeicherte Werte mit Zeitstempel.

## Downloads ohne Mac

| Option | Plattformen | Zuverlässigkeit | Recht | Kosten | Bewertung |
| --- | --- | --- | --- | --- | --- |
| A. Native iOS-Engine | nur direkte Dateien | hoch | unproblematisch | 0 | bleibt für Direktlinks |
| B. Offizielle Plattform-Downloads | TikTok Display API liefert Metadaten/Links, **keine Videodateien**; YouTube/Instagram bieten keine Download-API | – | – | – | nicht verfügbar |
| C. Privater Cloud-Media-Service (Container) | TikTok meist; YouTube/Instagram oft durch Bot-/Login-Sperren für Rechenzentren blockiert | mittel | nur erlaubte Inhalte, keine Umgehung | 0 € (Free-Tier) | **umgesetzt** (Dockerfile, Cloud-Modus) |
| D. Hosting | Koyeb (Frankfurt, 512 MB), Render (512 MB, 1 min Kaltstart), Cloud Run (Abrechnungskonto) | – | – | 0 € bis geringe Kosten | Anleitung in `CLOUD_DEPLOYMENT.md` |
| E. Mac-Service | alle (private IP) | hoch | wie C | 0 € | optionaler Ausweichweg |

Ergebnis ehrlich: **Eine dauerhaft kostenlose, vom Mac unabhängige und für alle Plattformen zuverlässige Lösung
gibt es nicht**, weil YouTube und Instagram Server-Adressen gezielt sperren. TikTok funktioniert aus der Cloud in
der Regel. Die App versucht zuerst die Cloud, dann den Mac, und zeigt verständlich, warum ein Link nicht geht.

Datenschutz: Links und Dateien laufen nur durch deinen eigenen Container; Dateien werden nach Abruf bzw. 1 h gelöscht.
Wartung: yt-dlp muss regelmäßig aktualisiert werden (Container neu bauen).

## TikTok-Übergabe

Siehe `TIKTOK_SHARE_KIT.md`: Share Kit (OpenSDK 2.5, Medien über Fotos, max. 35 Bilder/12 Videos, keine Caption,
kein Account-Wechsel), Content Posting API „Upload“ (Entwurf im Posteingang, `video.upload`, max. 5 offene Entwürfe/24 h,
Audit für Eigenverwaltungs-Tools ausgeschlossen) und manueller Fallback.
