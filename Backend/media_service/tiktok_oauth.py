"""TikTok Login Kit (OAuth 2.0 v2) – keeps the client secret on the Mac.

Flow: app → POST /v1/oauth/tiktok/start (authenticated) → authorize_url (with PKCE + state)
→ user logs in at TikTok → TikTok redirects the browser to TIKTOK_REDIRECT_URI
(= https://<your-mac>/v1/oauth/tiktok/callback) → the service exchanges the code and
redirects to creatorstudio://oauth/tiktok?handoff=<one-time code> → the app fetches the
tokens once via POST /v1/oauth/tiktok/handoff and stores them in the iOS Keychain.
"""
from __future__ import annotations

import base64
import hashlib
import secrets
import threading
import time
from dataclasses import dataclass
from urllib.parse import urlencode

import httpx

AUTHORIZE_URL = "https://www.tiktok.com/v2/auth/authorize/"
TOKEN_URL = "https://open.tiktokapis.com/v2/oauth/token/"
SCOPES = "user.info.basic,user.info.profile,user.info.stats,video.list"
APP_CALLBACK = "creatorstudio://oauth/tiktok"
STATE_TTL = 600


class OAuthError(RuntimeError):
    pass


@dataclass
class _Pending:
    verifier: str
    created: float


@dataclass
class _Handoff:
    tokens: dict
    created: float


class TikTokOAuth:
    def __init__(self, client_key: str, client_secret: str, redirect_uri: str, http: httpx.Client | None = None):
        self.client_key = client_key
        self.client_secret = client_secret
        self.redirect_uri = redirect_uri
        self.http = http or httpx.Client(timeout=20)
        self._pending: dict[str, _Pending] = {}
        self._handoffs: dict[str, _Handoff] = {}
        self._lock = threading.Lock()

    def _purge(self) -> None:
        now = time.time()
        self._pending = {k: v for k, v in self._pending.items() if now - v.created < STATE_TTL}
        self._handoffs = {k: v for k, v in self._handoffs.items() if now - v.created < STATE_TTL}

    def start(self) -> str:
        verifier = secrets.token_urlsafe(64)
        # TikTok expects the hex-encoded SHA-256 of the verifier as code_challenge.
        challenge = hashlib.sha256(verifier.encode()).hexdigest()
        state = secrets.token_urlsafe(24)
        with self._lock:
            self._purge()
            self._pending[state] = _Pending(verifier, time.time())
        query = urlencode({
            "client_key": self.client_key, "scope": SCOPES, "response_type": "code", "redirect_uri": self.redirect_uri,
            "state": state, "code_challenge": challenge, "code_challenge_method": "S256",
        })
        return f"{AUTHORIZE_URL}?{query}"

    def callback(self, code: str | None, state: str | None, error: str | None = None) -> str:
        if error:
            raise OAuthError(f"TikTok hat die Anmeldung abgelehnt: {error}")
        with self._lock:
            self._purge()
            pending = self._pending.pop(state or "", None)
        if pending is None or not code:
            raise OAuthError("Ungültiger oder abgelaufener Anmeldestatus.")
        tokens = self._token_request({
            "client_key": self.client_key, "client_secret": self.client_secret, "code": code,
            "grant_type": "authorization_code", "redirect_uri": self.redirect_uri, "code_verifier": pending.verifier,
        })
        handoff = secrets.token_urlsafe(32)
        with self._lock:
            self._handoffs[handoff] = _Handoff(tokens, time.time())
        return f"{APP_CALLBACK}?{urlencode({'handoff': handoff})}"

    def redeem(self, handoff: str) -> dict:
        with self._lock:
            self._purge()
            item = self._handoffs.pop(handoff, None)
        if item is None:
            raise OAuthError("Übergabecode ungültig oder bereits verwendet.")
        return item.tokens

    def refresh(self, refresh_token: str) -> dict:
        return self._token_request({
            "client_key": self.client_key, "client_secret": self.client_secret, "grant_type": "refresh_token",
            "refresh_token": refresh_token,
        })

    def _token_request(self, data: dict) -> dict:
        response = self.http.post(TOKEN_URL, data=data, headers={"Content-Type": "application/x-www-form-urlencoded"})
        payload = response.json() if response.content else {}
        if response.status_code != 200 or "access_token" not in payload:
            raise OAuthError(payload.get("error_description") or payload.get("error") or f"HTTP {response.status_code}")
        return {key: payload.get(key) for key in ("access_token", "refresh_token", "expires_in", "scope", "open_id")}


def pkce_challenge(verifier: str) -> str:
    """Base64url S256 variant (documented for completeness; TikTok uses hex)."""
    return base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
