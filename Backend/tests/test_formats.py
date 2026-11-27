from media_service import formats

INFO = {
    "duration": 60,
    "formats": [
        {"format_id": "140", "vcodec": "none", "acodec": "mp4a.40.2", "abr": 128, "filesize": 1_000_000, "ext": "m4a"},
        {"format_id": "251", "vcodec": "none", "acodec": "opus", "abr": 160, "filesize": 1_200_000, "ext": "webm"},
        {"format_id": "137", "vcodec": "avc1.640028", "acodec": "none", "height": 1080, "width": 1920, "fps": 30, "filesize": 30_000_000, "ext": "mp4"},
        {"format_id": "248", "vcodec": "vp9", "acodec": "none", "height": 1080, "width": 1920, "fps": 30, "filesize": 20_000_000, "ext": "webm"},
        {"format_id": "271", "vcodec": "vp9", "acodec": "none", "height": 1440, "width": 2560, "fps": 60, "filesize_approx": 50_000_000, "ext": "webm"},
        {"format_id": "22", "vcodec": "avc1.64001F", "acodec": "mp4a.40.2", "height": 720, "width": 1280, "fps": 30, "tbr": 1500, "ext": "mp4"},
        {"format_id": "sb0", "vcodec": "none", "acodec": "none", "protocol": "mhtml"},
    ],
}


def test_only_real_heights_offered_and_best_first():
    options = formats.build_options(INFO)
    video = [o for o in options if o["kind"] == "video"]
    assert video[0]["id"] == "best"
    assert [o["id"] for o in video[1:]] == ["h1440", "h1080", "h720"]
    assert "2160" not in " ".join(o["label"] for o in options)


def test_prefers_ios_codecs_and_flags_conversion():
    options = {o["id"]: o for o in formats.build_options(INFO)}
    assert options["h1080"]["video_codec"] == "avc1"
    assert options["h1080"]["note"] is None
    assert options["h1440"]["video_codec"] == "vp9"
    assert "H.264" in options["h1440"]["note"]
    assert options["h1440"]["label"].endswith("60 fps")


def test_size_estimates_add_audio_and_mark_approximation():
    options = {o["id"]: o for o in formats.build_options(INFO)}
    assert options["h1080"]["estimated_bytes"] == 31_000_000
    assert options["h1080"]["estimate_is_approximate"] is False
    assert options["h720"]["estimate_is_approximate"] is True
    assert options["h720"]["estimated_bytes"] == int(1500 * 1000 / 8 * 60)
    assert options["audio-m4a"]["containers"] == ["m4a"]
    assert options["audio-mp3"]["containers"] == ["mp3"]


def test_selectors_are_fixed_strings():
    assert "height=1080" in formats.ytdlp_format_selector("h1080")
    assert formats.ytdlp_format_selector("best").startswith("bv*[vcodec^=avc1]")
    for bad in ("h1080;rm -rf", "bestvideo", "../x", "h"):
        try:
            formats.ytdlp_format_selector(bad)
        except ValueError:
            continue
        raise AssertionError(bad)
    assert formats.allowed_containers("h720") == {"mp4", "mov"}
    assert formats.allowed_containers("audio-mp3") == {"mp3"}
