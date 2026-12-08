/* Phần LGPL bọc fftools/ffmpeg (đã vá, xem fftools-patch/) thành C API tapff_*. */
#include <stdarg.h>
#include "tapff.h"
#include "libavutil/avutil.h"
#include "libavutil/log.h"

int ffmpeg_main(int argc, char **argv);

static tapff_progress_fn g_progress;
static tapff_log_fn g_log;
static void *g_opaque;

void tapff_report_progress(int64_t out_time_us)
{
    if (g_progress && out_time_us != AV_NOPTS_VALUE)
        g_progress(g_opaque, out_time_us);
}

static void log_cb(void *avcl, int level, const char *fmt, va_list vl)
{
    static int print_prefix = 1; /* shortcut: chung giữa các thread như av_log_default_callback */
    char line[1024];
    /* đọc 1 lần: thread probe có thể log đúng lúc tapff_run kết thúc và xoá callback */
    tapff_log_fn log = g_log;
    void *opaque = g_opaque;
    if (level > av_log_get_level() || !log)
        return;
    av_log_format_line2(avcl, level, fmt, vl, line, sizeof(line), &print_prefix);
    log(opaque, level, line);
}

int tapff_run(int argc, char **argv, tapff_progress_fn on_progress, tapff_log_fn on_log, void *opaque)
{
    int ret;
    g_progress = on_progress;
    g_log = on_log;
    g_opaque = opaque;
    av_log_set_level(AV_LOG_INFO); /* -loglevel của lần trước không được dính sang */
    av_log_set_callback(log_cb);
    ret = ffmpeg_main(argc, argv);
    av_log_set_callback(av_log_default_callback);
    g_progress = NULL;
    g_log = NULL;
    g_opaque = NULL;
    return ret;
}

const char *tapff_version(void)
{
    return av_version_info();
}
