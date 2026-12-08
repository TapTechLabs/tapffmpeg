# Patch fftools (FFmpeg 9.1) — chạy `ffmpeg` như hàm thư viện

`0001-tapff-library-mode.patch` áp lên `fftools/` (`patch -p1` ở gốc source; `scripts/build-ffmpeg.sh` tự áp).

| Thay đổi | Lý do |
|---|---|
| `ffmpeg.h`: `#define TAPFF_LIB 1` + khai báo `ffmpeg_main`, `ffmpeg_opt_reset_globals`, `tapff_cancel`, `tapff_report_progress` | Cây fftools này chỉ build vào `libtapffmpeg.so` |
| `main()` → `ffmpeg_main()` | Gọi từ `tapff_run` (tapff.c). FFmpeg 9.1 không còn `exit_program`; `main` đã trả mã lỗi (255 khi bị signal, `AVERROR_EXIT`→0) |
| `ffmpeg_reset_globals()` + `ffmpeg_opt_reset_globals()` gọi đầu mỗi lần chạy | Chạy lặp trong 1 process: `nb_input_files`/`nb_output_files`/`nb_filtergraphs`/`nb_decoders` không được `ffmpeg_cleanup` đưa về 0; cờ huỷ, option toàn cục (`-stats_period`, `-copyts`…) không được dính sang lần sau. Con trỏ đã được `ffmpeg_cleanup` giải phóng |
| `stdin_interaction = 0` khi reset | Không đọc fd 0, không hỏi ghi đè (`signal(SIGINT, SIG_DFL)` trong `assert_file_overwrite`) |
| Bỏ `android_binder_threadpool_init_if_required()` | Viết cho CLI; trong process app pool binder đã chạy, thu nhỏ có thể abort (Android 15+) |
| `finish:` trả 255 nếu đã nhận huỷ | Huỷ lúc đang mở input/output trả `AVERROR_EXIT` qua `goto finish` → trước đây thành 0 |
| Biến `static` trong `print_report`/`check_keyboard_interaction` đưa ra file scope | Để reset được |
| `term_init()`/`term_exit()` → no-op | Không đụng terminal, **không cài signal handler** (SIGINT/SIGTERM/SIGPIPE) vào process Android |
| `tapff_cancel()`: `received_sigterm = SIGTERM; received_nb_signals++` | Huỷ từ thread khác: vòng `transcode` thoát, `decode_interrupt_cb` dừng I/O lúc mở file; kết quả 255 |
| `tapff_report_progress(transcode_ts)` trong vòng `transcode` (mỗi `stats_period` = 0,5 s) và lần cuối | Progress `out_time` (µs) kể cả khi `-nostats` |

Không vá (app không dùng; dùng thì phải reset thêm): `-report`/`FFREPORT` (`report_file` toàn cục), `-progress` khi lỗi trước report cuối (rò fd), `-cpuflags`/`-max_alloc`/`-cpucount` (trạng thái libavutil).

Huỷ lúc đang ghi trailer (mp4 `+faststart`): 1 lần `tapff_cancel` không ngắt I/O; libtapmedia áp lại cờ ở mỗi callback log/progress.
