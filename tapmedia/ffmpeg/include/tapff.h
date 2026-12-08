/* C API của libtapffmpeg.so (LGPL): chạy fftools ffmpeg như hàm thư viện. */
#ifndef TAPFF_H
#define TAPFF_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif

#define TAPFF_CANCELLED 255

typedef void (*tapff_progress_fn)(void *opaque, int64_t out_time_us);
typedef void (*tapff_log_fn)(void *opaque, int level, const char *line);

/* argv[0] phải là "ffmpeg". Trả 0 = OK; TAPFF_CANCELLED = bị huỷ; < 0 = AVERROR; > 0 = lỗi chung (1, 69).
   Không re-entrant: gọi tuần tự (libtapmedia giữ mutex). on_log có thể bị gọi từ nhiều thread. */
int tapff_run(int argc, char **argv, tapff_progress_fn on_progress, tapff_log_fn on_log, void *opaque);
void tapff_cancel(void);            /* an toàn gọi từ thread khác */
const char *tapff_version(void);

#ifdef __cplusplus
}
#endif
#endif
