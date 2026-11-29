"""Real FFmpeg/FFprobe integration (skipped when the tools are not installed)."""
import shutil
import subprocess

import pytest

from media_service import engine

pytestmark = pytest.mark.skipif(shutil.which("ffmpeg") is None or shutil.which("ffprobe") is None, reason="ffmpeg not installed")


def make(path, vcodec, extra=()):
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "lavfi", "-i", "testsrc=size=320x240:rate=25", "-f", "lavfi",
                    "-i", "sine=frequency=440:sample_rate=44100", "-t", "2", "-c:v", vcodec, *extra, "-shortest", str(path)], check=True)


def test_verify_real_h264_file(tmp_path):
    path = tmp_path / "output.mp4"
    make(path, "libx264", ["-pix_fmt", "yuv420p", "-c:a", "aac"])
    info = engine.verify(path)
    assert info["video_codec"] == "h264"
    assert info["audio_codec"] == "aac"
    assert info["width"] == 320 and info["height"] == 240
    assert 1.5 < info["duration_seconds"] < 2.5
    assert len(info["sha256"]) == 64
    assert info["mime_type"] == "video/mp4"


def test_vp9_is_converted_to_h264_for_ios(tmp_path):
    source = tmp_path / "output.mp4"
    try:
        make(source, "libvpx-vp9", ["-c:a", "aac"])
    except subprocess.CalledProcessError:
        pytest.skip("ffmpeg without libvpx")
    converted = engine.ensure_ios_video_codec(source)
    assert converted.exists()
    assert engine.verify(converted)["video_codec"] == "h264"


def test_verify_rejects_empty_and_fake(tmp_path):
    empty = tmp_path / "empty.mp4"
    empty.write_bytes(b"")
    with pytest.raises(engine.EngineError):
        engine.verify(empty)
    fake = tmp_path / "fake.mp4"
    fake.write_bytes(b"<html>no video</html>")
    with pytest.raises(engine.EngineError):
        engine.verify(fake)
