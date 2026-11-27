Boketta self-hosted browser export engine

Runtime: @ffmpeg/ffmpeg 0.12.15 (MIT), npm registry tarball
https://registry.npmjs.org/@ffmpeg/ffmpeg/-/ffmpeg-0.12.15.tgz
https://github.com/ffmpegwasm/ffmpeg.wasm/tree/v12.15

Single-thread core: @ffmpeg/core 0.12.10 (GPL-2.0-or-later; includes GPL components)
https://registry.npmjs.org/@ffmpeg/core/-/core-0.12.10.tgz
Corresponding source and build scripts:
https://github.com/ffmpegwasm/ffmpeg.wasm/tree/v12.15
https://github.com/ffmpegwasm/ffmpeg.wasm/tree/v12.15

Files are unmodified upstream artifacts. No media is sent to an external server.
Single-thread core avoids SharedArrayBuffer / cross-origin isolation requirements.
Only loaded when an audio/video format export is requested.
