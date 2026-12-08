# Nguồn thư viện native trong `libtapffmpeg.so`

Version ghim ở `VERSION`; sha256 ghim trong `scripts/build-ffmpeg.sh`. Build lại: `scripts/build-ffmpeg.sh all`.

| Thư viện | Version | Tải chính thức | License |
|---|---|---|---|
| FFmpeg | 9.1 | https://ffmpeg.org/releases/ffmpeg-9.1.tar.xz | LGPL v2.1+ (build không `--enable-gpl`, không `--enable-nonfree`) |
| LAME | 3.100 | https://downloads.sourceforge.net/project/lame/lame/3.100/lame-3.100.tar.gz | LGPL v2+ |
| OpenH264 | 2.7.0 | https://github.com/cisco/openh264/archive/refs/tags/v2.7.0.tar.gz | BSD 2-Clause (build từ source; không dùng binary Cisco nên không kèm license patent của Cisco) |

Danh sách encoder/muxer/filter bật: `scripts/ffmpeg-components.txt`.
