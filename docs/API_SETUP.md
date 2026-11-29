# Offizielle Plattform-APIs einrichten

Creator Studio ist ohne jede API vollständig nutzbar (manuelle Werte, CSV-Import). Offizielle Schnittstellen sind optional
und liefern Werte **mit Quelle und Zeitpunkt**. Es gibt keine inoffiziellen Scraper und keine gefälschten Verbindungen.
Zugangsdaten liegen ausschließlich im iOS-Schlüsselbund bzw. (TikTok-Client-Secret) im eigenen Cloudflare-Worker (oder optional in `Backend/.env` auf dem Mac) –
nie im App-Bundle, nie im Repository, nie in Backups.

| Plattform | Schnittstelle | Was geliefert wird | Voraussetzung | Status |
| --- | --- | --- | --- | --- |
| YouTube | YouTube Data API v3 (`channels.list` mit `forHandle`/`id`, `playlistItems.list`, `videos.list`) | Abonnenten (gerundet, ggf. verborgen), Gesamtaufrufe, Videoanzahl, Views/Likes/Kommentare der letzten 25 Uploads | Kostenloser API-Key (Google Cloud) | Implementiert; Parser getestet; Live-Abruf nicht in CI getestet (Key nötig) |
| Instagram | Instagram API mit Instagram-Login (`graph.instagram.com/v26.0/me`, `/me/media`) | Follower, Following, Beitragsanzahl, Likes/Kommentare je Beitrag | Professional-Account, Meta-App, Zugriffstoken | Implementiert; Parser getestet; Live-Abruf: externe Einrichtung erforderlich |
| TikTok | Login Kit for Web + Display API (`/v2/user/info/`, `/v2/video/list/`) | Profilbild, Name, Bio, Follower, Following, erhaltene Likes, Videoanzahl, Views/Likes/Kommentare/Shares je Video, `is_aigc` | TikTok-Developer-App (Sandbox reicht für eigene Accounts) + Boketta-Connect-Worker (kostenlos, ohne Mac) | Implementiert; Worker in CI getestet, echte Anmeldung = manueller Abnahmetest |

Hinweis: Eine Summe „erhaltene Likes“ liefern YouTube und Instagram nicht über die API – die App zeigt dann „nicht verfügbar“.

## YouTube Data API v3

1. https://console.cloud.google.com → Projekt anlegen.
2. „APIs & Dienste“ → „YouTube Data API v3“ aktivieren.
3. „Anmeldedaten“ → „API-Schlüssel erstellen“ → Schlüssel einschränken: API-Einschränkung „YouTube Data API v3“
   (optional App-Einschränkung iOS-Bundle-ID).
4. App: Einstellungen → Plattform-APIs → YouTube-Key speichern (oder direkt im Account unter „Offizielle Verbindung“).
5. Account (Plattform YouTube) → „Offizielle Verbindung“ → Kanal-Handle (`@kanal`) oder Kanal-ID (`UC…`) → „Speichern & testen“.
6. Kontingent: `channels.list`, `playlistItems.list`, `videos.list` kosten je 1 Einheit (10.000 Einheiten/Tag frei) – eine Aktualisierung ≈ 3 Einheiten.

## Instagram (API mit Instagram-Login)

1. Instagram-Account auf **Professional** (Creator oder Business) umstellen.
2. https://developers.facebook.com → App erstellen → Produkt „Instagram“ → „API setup with Instagram login“.
3. Unter „Instagram-Tester“ deinen Account hinzufügen und die Einladung in Instagram annehmen.
4. Im Dashboard „Generate token“ für deinen Account → langlebiges Token (60 Tage) kopieren.
   Benötigte Berechtigungen: `instagram_business_basic` (für Insights zusätzlich `instagram_business_manage_insights`).
5. App: Account (Plattform Instagram) → „Offizielle Verbindung“ → Token einfügen → „Speichern & testen“.
6. Token vor Ablauf erneuern (Meta: `GET https://graph.instagram.com/refresh_access_token?grant_type=ig_refresh_token&access_token=…`)
   und neu einfügen. Die API-Version ist in Einstellungen → Plattform-APIs änderbar (Standard `v26.0`).

## TikTok (Login Kit + Display API)

Komplette Schritt-für-Schritt-Anleitung: **[TIKTOK_QUICKSTART.md](TIKTOK_QUICKSTART.md)**.

Kurz: TikTok verlangt für den Token-Tausch das Client-Secret. Es liegt im kostenlosen **Boketta-Connect-Worker**
(`Cloud/connect-worker`, Cloudflare). Die App öffnet die offizielle TikTok-Anmeldung, der Worker tauscht den Code und
übergibt die Tokens einmalig (120 s) an die App; danach fragt die App TikTok direkt ab und erneuert Tokens über den
Worker (Access-Token ~2 h, Refresh-Token 180 Tage, wird jedes Mal ersetzt). Der Mac-Media-Service bietet dieselbe API
und dient nur noch als Ausweichweg (`TIKTOK_REDIRECT_URI=https://<mac>/v1/oauth/tiktok/callback` in `Backend/.env`).

Scopes: `user.info.basic`, `user.info.profile`, `user.info.stats`, `video.list`; optional `video.upload` für
„Als Entwurf an TikTok senden“ (siehe `TIKTOK_SHARE_KIT.md` – Einschränkungen der Content Posting API beachten).

## Automatische Aktualisierung

Aktualisierung erfolgt bewusst manuell („Live aktualisieren“ im Account) – iOS erlaubt keine verlässlichen periodischen
Hintergrundabrufe ohne zusätzlichen Background-Task-Aufwand; die Werte zeigen stets ihren Stand und werden nach 36 h als
„veraltet“ markiert. Ein `BGAppRefreshTask` ist für eine spätere Version vorgesehen (siehe `ROADMAP.md`).

## Datenschutz

- Statistiken werden nur lokal gespeichert.
- Es werden ausschließlich die oben genannten offiziellen Endpunkte aufgerufen.
- Backups enthalten Verbindungsmetadaten (Handle, Scopes, letzter Abruf), aber keine Tokens/Keys.
