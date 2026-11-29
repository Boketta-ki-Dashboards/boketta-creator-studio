"""Strict URL validation. Only single videos of allow-listed platforms are accepted.

This is the primary SSRF protection: the service never fetches arbitrary hosts, never
follows user-provided IPs/ports/credentials and never acts as a generic proxy.
"""
from __future__ import annotations

import re
from dataclasses import dataclass
from urllib.parse import parse_qs, urlsplit

PLATFORM_HOSTS = {
    "tiktok": {"tiktok.com", "www.tiktok.com", "m.tiktok.com", "vm.tiktok.com", "vt.tiktok.com"},
    "instagram": {"instagram.com", "www.instagram.com", "m.instagram.com"},
    "youtube": {"youtube.com", "www.youtube.com", "m.youtube.com", "youtu.be"},
}
# yt-dlp extractor keys that may run (generic extractor and playlists are excluded).
ALLOWED_EXTRACTOR_KEYS = {"Youtube", "TikTok", "VMTikTok", "Instagram"}
ALLOWED_EXTRACTOR_PATTERNS = ["youtube", "tiktok", "vm.tiktok", "instagram"]
MAX_URL_LENGTH = 2048
_YT_ID = re.compile(r"^[A-Za-z0-9_-]{11}$")


class URLRejected(ValueError):
    pass


@dataclass(frozen=True)
class ValidatedURL:
    url: str
    platform: str
    kind: str


def validate(raw: str) -> ValidatedURL:
    text = (raw or "").strip()
    if not text or len(text) > MAX_URL_LENGTH:
        raise URLRejected("Ungültige oder zu lange URL.")
    parts = urlsplit(text)
    if parts.scheme not in ("https", "http"):
        raise URLRejected("Nur http(s)-Links sind erlaubt.")
    if parts.username or parts.password:
        raise URLRejected("Links mit Zugangsdaten sind nicht erlaubt.")
    if parts.port not in (None, 80, 443):
        raise URLRejected("Links mit abweichendem Port sind nicht erlaubt.")
    host = (parts.hostname or "").lower().rstrip(".")
    platform = next((name for name, hosts in PLATFORM_HOSTS.items() if host in hosts), None)
    if platform is None:
        raise URLRejected("Plattform nicht unterstützt. Erlaubt: TikTok, Instagram, YouTube.")
    segments = [s for s in parts.path.split("/") if s]

    if platform == "tiktok":
        if host in ("vm.tiktok.com", "vt.tiktok.com"):
            if len(segments) != 1:
                raise URLRejected("Unbekanntes TikTok-Kurzlinkformat.")
            return ValidatedURL(f"https://{host}/{segments[0]}/", platform, "short_link")
        if segments[:1] == ["t"] and len(segments) == 2:
            return ValidatedURL(f"https://www.tiktok.com/t/{segments[1]}/", platform, "short_link")
        for i, seg in enumerate(segments[:-1]):
            if seg in ("video", "photo") and segments[i + 1].isdigit():
                user = next((s for s in segments if s.startswith("@")), "@")
                return ValidatedURL(f"https://www.tiktok.com/{user}/{seg}/{segments[i + 1]}", platform, seg)
        raise URLRejected("Nur einzelne TikTok-Videos werden unterstützt.")

    if platform == "instagram":
        for i, seg in enumerate(segments[:2]):
            if seg in ("reel", "reels", "p", "tv") and i + 1 < len(segments):
                kind = "reel" if seg in ("reel", "reels") else seg
                return ValidatedURL(f"https://www.instagram.com/{kind}/{segments[i + 1]}/", platform, kind)
        raise URLRejected("Nur einzelne Instagram-Reels oder -Beiträge werden unterstützt (keine Stories/Profile).")

    # youtube
    if host == "youtu.be":
        if segments and _YT_ID.match(segments[0]):
            return ValidatedURL(f"https://www.youtube.com/watch?v={segments[0]}", platform, "video")
        raise URLRejected("Ungültige YouTube-ID.")
    if segments[:1] == ["shorts"] and len(segments) >= 2 and _YT_ID.match(segments[1]):
        return ValidatedURL(f"https://www.youtube.com/shorts/{segments[1]}", platform, "short")
    if segments[:1] in (["live"], ["embed"]) and len(segments) >= 2 and _YT_ID.match(segments[1]):
        return ValidatedURL(f"https://www.youtube.com/watch?v={segments[1]}", platform, "video")
    if segments[:1] == ["watch"]:
        video_id = parse_qs(parts.query).get("v", [""])[0]
        if _YT_ID.match(video_id):
            return ValidatedURL(f"https://www.youtube.com/watch?v={video_id}", platform, "video")
    raise URLRejected("Nur einzelne YouTube-Videos oder Shorts werden unterstützt (keine Playlists/Kanäle).")
