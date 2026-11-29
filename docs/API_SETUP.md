# Offizielle Plattform-APIs einrichten

Creator Studio ist ohne jede API vollständig nutzbar (manuelle Werte, CSV-Import). Offizielle Schnittstellen sind optional
und liefern Werte **mit Quelle und Zeitpunkt**. Es gibt keine inoffiziellen Scraper und keine gefälschten Verbindungen.
Zugangsdaten liegen ausschließlich im iOS-Schlüsselbund bzw. (TikTok-Client-Secret) in `Backend/.env` auf deinem Mac –
nie im App-Bundle, nie im Repository, nie in Backups.

| Plattform | Schnittstelle | Was geliefert wird | Voraussetzung | Status |
| --- | --- | --- | --- | --- |
| YouTube | YouTube Data API v3 (`channels.list` mit `forHandle`/`id`, `playlistItems.list`, `videos.list`) | Abonnenten (gerundet, ggf. verborgen), Gesamtaufrufe, Videoanzahl, Views/Likes/Kommentare der letzten 25 Uploads | Kostenloser API-Key (Google Cloud) | Implementiert; Parser getestet; Live-Abruf nicht in CI getestet (Key nötig) |
| Instagram | Instagram API mit Instagram-Login (`graph.instagram.com/v26.0/me`, `/me/media`) | Follower, Following, Beitragsanzahl, Likes/Kommentare je Beitrag | Professional-Account, Meta-App, Zugriffstoken | Implementiert; Parser getestet; Live-Abruf: externe Einrichtung erforderlich |
| TikTok | Login Kit v2 + Display API (`/v2/user/info/`, `/v2/video/list/`) | Follower, Following, erhaltene Likes, Videoanzahl, Views/Likes/Kommentare/Shares je Video | TikTok-Developer-App mit Scopes `user.info.basic`, `user.info.profile`, `user.info.stats`, `video.list` (Sandbox oder freigegeben) + Mac-Media-Service mit https-Redirect | Implementiert (App + Service, OAuth gemockt getestet); Plattformfreigabe erforderlich |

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

TikTok verlangt für den Token-Tausch das Client-Secret; es darf nicht in die App. Deshalb läuft die Anmeldung über deinen
privaten Mac-Media-Service (siehe `DOWNLOADER_SETUP.md`).

1. https://developers.tiktok.com → App anlegen → Produkte **Login Kit** und **Display API** hinzufügen.
2. Scopes: `user.info.basic`, `user.info.profile`, `user.info.stats`, `video.list`.
3. Redirect-URI (https, exakt): `https://<dein-mac>.<tailnet>.ts.net/v1/oauth/tiktok/callback`
   – erzeugt mit `tailscale serve --https=443 http://127.0.0.1:8787` auf dem Mac.
4. Zum Testen ohne Review: **Sandbox** aktivieren und deinen TikTok-Account als Zielnutzer eintragen.
   Für den Dauerbetrieb: App zur Prüfung einreichen.
5. `Backend/.env`: `TIKTOK_CLIENT_KEY`, `TIKTOK_CLIENT_SECRET`, `TIKTOK_REDIRECT_URI` setzen, Service neu starten.
6. App: Account (Plattform TikTok) → „Offizielle Verbindung“ → „Mit TikTok anmelden“. Nach der Anmeldung leitet der Mac auf
   `creatorstudio://oauth/tiktok?handoff=…` zurück; die App holt die Tokens einmalig ab und speichert sie im Schlüsselbund.
7. Access-Tokens laufen nach 24 h ab; die App erneuert sie automatisch über `/v1/oauth/tiktok/refresh` (Mac muss erreichbar sein).

Ablauf des PKCE-Verfahrens: `code_challenge` = hex(SHA-256(`code_verifier`)), `code_challenge_method=S256`,
Token-Endpunkt `POST https://open.tiktokapis.com/v2/oauth/token/` (form-urlencoded).

## Automatische Aktualisierung

Aktualisierung erfolgt bewusst manuell („Live aktualisieren“ im Account) – iOS erlaubt keine verlässlichen periodischen
Hintergrundabrufe ohne zusätzlichen Background-Task-Aufwand; die Werte zeigen stets ihren Stand und werden nach 36 h als
„veraltet“ markiert. Ein `BGAppRefreshTask` ist für eine spätere Version vorgesehen (siehe `ROADMAP.md`).

## Datenschutz

- Statistiken werden nur lokal gespeichert.
- Es werden ausschließlich die oben genannten offiziellen Endpunkte aufgerufen.
- Backups enthalten Verbindungsmetadaten (Handle, Scopes, letzter Abruf), aber keine Tokens/Keys.
