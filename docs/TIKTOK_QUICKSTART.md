# TikTok-Verbindung einrichten (einmalig, ohne dauerhaft laufenden Mac)

Ziel: In Creator Studio auf **Accounts → „TikTok-Account verbinden“** tippen, sich bei TikTok anmelden – danach
erscheinen Profilbild, Follower, Likes, Videoanzahl und die Werte deiner öffentlichen Videos automatisch.
Das funktioniert für **FrankfurtRed, FrankfurtRedNews und weitere Accounts** unabhängig voneinander.

Dafür braucht es einmalig zwei Dinge:

1. eine **TikTok-Developer-App** (kostenlos, für deine eigenen Accounts im Sandbox-Modus),
2. den **Boketta-Connect-Worker** bei Cloudflare (kostenlos, ohne Server, ohne Mac).

Warum der Worker? TikTok verlangt beim Anmelden ein **Client-Secret**. Das darf weder in der App noch im
öffentlichen Repository stehen. Der Worker bewahrt es auf, tauscht den Anmeldecode einmalig gegen Tokens und
reicht sie über einen 2-Minuten-Einmalcode an die App weiter. Statistiken lädt die App danach **direkt bei TikTok**.
Die native „Login Kit für iOS“-Variante scheidet aus, weil sie Universal Links (Associated Domains) verlangt,
die mit einem kostenlosen Apple-Entwicklerteam nicht verfügbar sind.

Zeitbedarf: ca. 20–30 Minuten. Alles geht im Browser – auch auf dem iPad.

---

## Schritt 1 – Cloudflare-Worker anlegen (kostenlos)

1. Konto auf <https://dash.cloudflare.com> anlegen (Free-Plan genügt: 100 000 Anfragen/Tag).
2. **Workers & Pages → Erstellen → Worker erstellen**, Name: `boketta-connect` → **Bereitstellen**.
   Notiere die Adresse, z. B. `https://boketta-connect.DEINNAME.workers.dev`.
3. **Code bearbeiten**: Inhalt von [`Cloud/connect-worker/src/index.js`](../Cloud/connect-worker/src/index.js) vollständig
   einfügen → **Bereitstellen**.
4. **Speicher & Datenbanken → KV → Namespace erstellen**, Name `HANDOFF`.
5. Worker → **Einstellungen → Bindungen → Bindung hinzufügen → KV-Namespace**: Variablenname `HANDOFF`,
   Namespace `HANDOFF`.
6. Worker → **Einstellungen → Variablen und Geheimnisse**:

   | Name | Typ | Wert |
   | --- | --- | --- |
   | `TIKTOK_REDIRECT_URI` | Text | `https://boketta-connect.DEINNAME.workers.dev/v1/oauth/tiktok/callback` |
   | `TIKTOK_CLIENT_KEY` | Text | kommt in Schritt 2 |
   | `TIKTOK_CLIENT_SECRET` | **Geheimnis** | kommt in Schritt 2 |
   | `APP_TOKEN` | **Geheimnis** | lange Zufallszeichenkette (≥ 32 Zeichen) – siehe unten |
   | `STATE_SECRET` | **Geheimnis** | zweite, andere Zufallszeichenkette (≥ 32 Zeichen) |

   Zufallswerte erzeugen: in der iOS-App **Passwörter** zwei „starke Passwörter“ generieren und aneinanderhängen,
   oder am Mac `openssl rand -base64 36`. `APP_TOKEN` gibst du später einmal in der App ein.

Alternative per Kommandozeile (einmalig an einem Rechner mit Node.js):

```bash
cd Cloud/connect-worker
```

```bash
npx wrangler@4 login
```

```bash
npx wrangler@4 kv namespace create HANDOFF
```

ID in `wrangler.toml` eintragen, dort auch `TIKTOK_CLIENT_KEY` und `TIKTOK_REDIRECT_URI`, dann:

```bash
npx wrangler@4 secret put TIKTOK_CLIENT_SECRET
```

```bash
npx wrangler@4 secret put APP_TOKEN
```

```bash
npx wrangler@4 secret put STATE_SECRET
```

```bash
npx wrangler@4 deploy
```

## Schritt 2 – TikTok-Developer-App anlegen

1. <https://developers.tiktok.com> → mit deinem TikTok-Konto anmelden → **Manage apps → Connect an app**
   (Typ „Individual“ genügt).
2. App-Details ausfüllen (Name z. B. „Boketta Creator Studio“, Icon, Kategorie, Beschreibung).
3. **Add products → Login Kit**. Scopes aktivieren: `user.info.basic` (Standard), `user.info.profile`,
   `user.info.stats`, `video.list`. Optional `video.upload` (für „Als Entwurf an TikTok senden“, Content Posting API).
4. **Login Kit → Web → Redirect URI**: exakt `https://boketta-connect.DEINNAME.workers.dev/v1/oauth/tiktok/callback`
   (https, ohne Parameter, muss genau mit `TIKTOK_REDIRECT_URI` übereinstimmen).
5. **Sandbox** anlegen (oben „Sandbox“) → **Target users** hinzufügen: deine eigenen TikTok-Accounts
   (z. B. FrankfurtRed, FrankfurtRedNews; bis zu 10). In der Sandbox brauchst du **kein App-Review**.
6. In der Sandbox **Client key** und **Client secret** kopieren und im Worker eintragen
   (`TIKTOK_CLIENT_KEY` als Text, `TIKTOK_CLIENT_SECRET` als Geheimnis) → Worker erneut bereitstellen.

Hinweise:
- TikTok-Tokens laufen nach ca. 2 Stunden ab; Creator Studio erneuert sie automatisch über den Worker
  (der Refresh-Token gilt 180 Tage und wird bei jeder Erneuerung ersetzt). Wer die App länger als 180 Tage
  nicht öffnet, muss den Account einmal neu verbinden.
- Ob einzelne Scopes im Sandbox-Modus freigeschaltet sind, entscheidet TikTok im Portal. Fehlt z. B. `video.list`,
  verbindet Creator Studio trotzdem und lädt die übrigen Werte; der fehlende Bereich wird als „nicht verfügbar“ angezeigt.
- Für den **Live-Modus** (andere Nutzer) verlangt TikTok ein App-Review. Für deine eigenen Accounts ist die
  Sandbox der vorgesehene Weg.

## Schritt 3 – Creator Studio verbinden

1. App → **Mehr → Einstellungen → Verbindungen**.
2. Bei **„1 · TikTok-Verbindungsdienst“** die Worker-Adresse eintragen und das `APP_TOKEN` speichern
   (landet nur im iOS-Schlüsselbund).
3. **Verbindung testen** → Ergebnis muss lauten: „TikTok-Anmeldung bereit“.

## Schritt 4 – Accounts verbinden

- **Neuer Account:** Mehr → Accounts → **„TikTok-Account verbinden“** → TikTok-Anmeldeseite → mit dem gewünschten
  Account anmelden → Zugriff erlauben. Name, Benutzername, Profilbild und Statistiken werden übernommen.
- **Vorhandener Account** (z. B. dein bisheriger „FrankfurtRed“-Eintrag mit allen Beiträgen):
  Account öffnen → **„Mit TikTok verbinden“**. Deine bisherigen Daten bleiben erhalten.
- Für den zweiten Account einfach wiederholen. Die Anmeldeseite startet jedes Mal frisch (keine geteilten Cookies),
  damit du bewusst den richtigen Account wählst. Wird derselbe TikTok-Account ein zweites Mal verbunden, warnt die App.

Aktualisierung: beim Öffnen der App (höchstens alle 30 Minuten), per **Herunterziehen im Dashboard**,
über den Aktualisieren-Knopf der Accountübersicht und – sofern iOS es zulässt – im Hintergrund.
iOS garantiert für Hintergrundaktualisierungen **keine festen Intervalle**.

## Fehlerbehebung

| Meldung | Ursache / Lösung |
| --- | --- |
| „Dienst erreichbar, aber TikTok-Zugangsdaten fehlen“ | `TIKTOK_CLIENT_KEY`, `TIKTOK_CLIENT_SECRET`, `TIKTOK_REDIRECT_URI`, `STATE_SECRET` oder KV-Bindung fehlt |
| „App-Token abgelehnt“ | Token in der App ≠ `APP_TOKEN` im Worker |
| TikTok zeigt „redirect_uri“-Fehler | Redirect-URI im Portal und im Worker nicht exakt gleich |
| „Übergabe abgelaufen“ | Anmeldung dauerte länger als 2 Minuten – erneut verbinden |
| „scope_not_authorized“ / Werte fehlen | Scope im Portal nicht aktiviert oder in der Sandbox nicht freigegeben |
| Account nicht als Target User eingetragen | Sandbox → Target users ergänzen |

## Sicherheit & Kosten

- Client-Secret nur im Worker, Tokens nur im iOS-Schlüsselbund, nichts im Repository.
- Der Worker speichert Tokens höchstens 120 Sekunden (Einmal-Übergabe) und protokolliert keine Tokens.
- Ohne gültiges `APP_TOKEN` beantwortet der Worker keine Anfrage außer `/health`.
- Cloudflare Free-Plan: keine Kosten. Es wurde **keine kostenpflichtige Infrastruktur gebucht**.
- Eine offizielle öffentliche Profilabfrage ohne Login gibt es bei TikTok nur über die Research API (für
  Forschungseinrichtungen) – Creator Studio nutzt sie nicht und stellt nichts als Verbindung dar, was keine ist.
