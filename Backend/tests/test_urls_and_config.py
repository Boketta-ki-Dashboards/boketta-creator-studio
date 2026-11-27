import pytest

from media_service import urls
from media_service.config import ConfigError, Settings

TOKEN = "x" * 40


@pytest.mark.parametrize("raw,platform,normalized", [
    ("https://www.tiktok.com/@frankfurtred/video/7312345678901234567?lang=de", "tiktok", "https://www.tiktok.com/@frankfurtred/video/7312345678901234567"),
    ("https://vm.tiktok.com/ZMabc123/", "tiktok", "https://vm.tiktok.com/ZMabc123/"),
    ("https://www.instagram.com/reel/C1aBcD2eF3g/?igsh=x", "instagram", "https://www.instagram.com/reel/C1aBcD2eF3g/"),
    ("https://www.instagram.com/frankfurtred/reel/C1aBcD2eF3g/", "instagram", "https://www.instagram.com/reel/C1aBcD2eF3g/"),
    ("https://youtu.be/dQw4w9WgXcQ", "youtube", "https://www.youtube.com/watch?v=dQw4w9WgXcQ"),
    ("https://youtube.com/shorts/dQw4w9WgXcQ?feature=share", "youtube", "https://www.youtube.com/shorts/dQw4w9WgXcQ"),
    ("https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL1", "youtube", "https://www.youtube.com/watch?v=dQw4w9WgXcQ"),
])
def test_accepts_single_platform_videos(raw, platform, normalized):
    result = urls.validate(raw)
    assert result.platform == platform
    assert result.url == normalized


@pytest.mark.parametrize("raw", [
    "",
    "ftp://youtube.com/watch?v=dQw4w9WgXcQ",
    "file:///etc/passwd",
    "http://127.0.0.1:8787/v1/health",
    "http://169.254.169.254/latest/meta-data",
    "http://localhost/video.mp4",
    "https://evil.example/youtube.com/watch?v=dQw4w9WgXcQ",
    "https://youtube.com.evil.example/watch?v=dQw4w9WgXcQ",
    "https://user:pw@www.youtube.com/watch?v=dQw4w9WgXcQ",
    "https://www.youtube.com:8443/watch?v=dQw4w9WgXcQ",
    "https://www.youtube.com/playlist?list=PL123",
    "https://www.youtube.com/@channel",
    "https://www.instagram.com/stories/someone/123/",
    "https://www.tiktok.com/@frankfurtred",
    "https://x.com/someone/status/1",
    "https://www.youtube.com/watch?v=" + "a" * 3000,
])
def test_rejects_everything_else(raw):
    with pytest.raises(urls.URLRejected):
        urls.validate(raw)


def test_config_validation():
    Settings(token=TOKEN).validate()
    with pytest.raises(ConfigError):
        Settings(token="short").validate()
    with pytest.raises(ConfigError):
        Settings(token=TOKEN, host="0.0.0.0").validate()
    with pytest.raises(ConfigError):
        Settings(token=TOKEN, host="8.8.8.8", allow_lan=True).validate()
    with pytest.raises(ConfigError):
        Settings(token=TOKEN, host="192.168.1.20").validate()
    Settings(token=TOKEN, host="192.168.1.20", allow_lan=True).validate()
    Settings(token=TOKEN, host="100.101.102.103", allow_lan=True).validate()
