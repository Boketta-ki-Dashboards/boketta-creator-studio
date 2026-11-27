"""Turns a yt-dlp info dict into the honest list of qualities the app may offer.

Rules:
* only heights that really exist in the source are offered (no upscaling),
* H.264/HEVC sources are preferred for MP4/MOV compatibility on iOS,
* sizes are estimates when the platform reports only approximate values.
"""
from __future__ import annotations

from typing import Any

IOS_VIDEO_CODECS = ("avc1", "h264", "hvc1", "hev1", "hevc")
IOS_AUDIO_CODECS = ("mp4a", "aac")


def _codec(value: str | None) -> str | None:
    if not value or value == "none":
        return None
    return value.split(".")[0].lower()


def _size(fmt: dict[str, Any], duration: float | None) -> tuple[int | None, bool]:
    if fmt.get("filesize"):
        return int(fmt["filesize"]), False
    if fmt.get("filesize_approx"):
        return int(fmt["filesize_approx"]), True
    tbr = fmt.get("tbr")
    if tbr and duration:
        return int(tbr * 1000 / 8 * duration), True
    return None, True


def _label(height: int, fps: float | None) -> str:
    base = {2160: "2160p (4K)", 1440: "1440p", 1080: "1080p (Full HD)", 720: "720p (HD)"}.get(height, f"{height}p")
    if fps and fps > 31:
        base += f" · {int(round(fps))} fps"
    return base


def build_options(info: dict[str, Any]) -> list[dict[str, Any]]:
    formats = [f for f in info.get("formats") or [] if f.get("protocol") not in ("mhtml",)]
    duration = info.get("duration")
    audio_only = [f for f in formats if _codec(f.get("vcodec")) is None and _codec(f.get("acodec")) is not None]
    best_audio = max(audio_only, key=lambda f: (_codec(f.get("acodec")) in IOS_AUDIO_CODECS, f.get("abr") or f.get("tbr") or 0), default=None)
    audio_size, audio_approx = _size(best_audio, duration) if best_audio else (None, True)

    by_height: dict[int, dict[str, Any]] = {}
    for f in formats:
        vcodec = _codec(f.get("vcodec"))
        height = f.get("height")
        if vcodec is None or not height:
            continue
        current = by_height.get(height)
        rank = (vcodec in IOS_VIDEO_CODECS, f.get("fps") or 0, f.get("tbr") or 0)
        if current is None or rank > current["_rank"]:
            by_height[height] = {**f, "_rank": rank}

    options: list[dict[str, Any]] = []
    for height in sorted(by_height, reverse=True):
        f = by_height[height]
        vcodec = _codec(f.get("vcodec"))
        has_audio = _codec(f.get("acodec")) is not None
        size, approx = _size(f, duration)
        if size is not None and not has_audio and audio_size:
            size += audio_size
            approx = approx or audio_approx
        compatible = vcodec in IOS_VIDEO_CODECS
        options.append({
            "id": f"h{height}",
            "label": _label(height, f.get("fps")),
            "kind": "video",
            "height": height,
            "width": f.get("width"),
            "fps": f.get("fps"),
            "video_codec": vcodec,
            "audio_codec": _codec(f.get("acodec")) or (_codec(best_audio.get("acodec")) if best_audio else None),
            "source_ext": f.get("ext"),
            "estimated_bytes": size,
            "estimate_is_approximate": approx,
            "containers": ["mp4", "mov"],
            "note": None if compatible else f"Quelle {vcodec.upper()} – wird auf dem Mac nach H.264 umgewandelt (dauert länger)",
        })
    if options:
        best = dict(options[0])
        best.update({"id": "best", "label": "Beste verfügbare Qualität · " + options[0]["label"]})
        options.insert(0, best)
    if best_audio or options:
        size = audio_size
        options.append({
            "id": "audio-m4a", "label": "Nur Audio · M4A (AAC)", "kind": "audio", "height": None, "width": None, "fps": None,
            "video_codec": None, "audio_codec": _codec(best_audio.get("acodec")) if best_audio else None, "source_ext": "m4a",
            "estimated_bytes": size, "estimate_is_approximate": True, "containers": ["m4a"], "note": None,
        })
        options.append({
            "id": "audio-mp3", "label": "Nur Audio · MP3 (192 kbit/s)", "kind": "audio", "height": None, "width": None, "fps": None,
            "video_codec": None, "audio_codec": "mp3", "source_ext": "mp3",
            "estimated_bytes": int(192_000 / 8 * duration) if duration else None, "estimate_is_approximate": True,
            "containers": ["mp3"], "note": "Neukodierung mit FFmpeg",
        })
    return options


def ytdlp_format_selector(option_id: str) -> str:
    """yt-dlp format expression for an option id (never user-controlled free text)."""
    if option_id == "best":
        return "bv*[vcodec^=avc1]+ba[acodec^=mp4a]/bv*[vcodec^=avc1]+ba/b[vcodec^=avc1]/bv*+ba/b"
    if option_id.startswith("h") and option_id[1:].isdigit():
        h = int(option_id[1:])
        return (f"bv*[height={h}][vcodec^=avc1]+ba[acodec^=mp4a]/bv*[height={h}][vcodec^=avc1]+ba/"
                f"b[height={h}][vcodec^=avc1]/bv*[height={h}]+ba/b[height={h}]")
    if option_id in ("audio-m4a", "audio-mp3"):
        return "ba[acodec^=mp4a]/ba/b"
    raise ValueError("Unbekannte Qualitätsstufe")


def allowed_containers(option_id: str) -> set[str]:
    if option_id == "audio-m4a":
        return {"m4a"}
    if option_id == "audio-mp3":
        return {"mp3"}
    return {"mp4", "mov"}
