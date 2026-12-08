/* Example: call libtapffmpeg.so (tapff_run) to convert a video's audio track to MP3.
 * Build (Android NDK): $CC run_example.c -I../tapmedia/ffmpeg/include -L<dir with libtapffmpeg.so> -ltapffmpeg */
#include <inttypes.h>
#include <stdio.h>
#include "tapff.h"

static void on_progress(void *opaque, int64_t out_time_us)
{
    (void)opaque;
    printf("progress: %" PRId64 " ms\n", out_time_us / 1000);
}

static void on_log(void *opaque, int level, const char *line)
{
    (void)opaque;
    if (level <= 16 /* AV_LOG_ERROR */)
        fputs(line, stderr);
}

int main(int argc, char **argv)
{
    if (argc < 3) {
        fprintf(stderr, "usage: %s <input> <output.mp3>\n", argv[0]);
        return 2;
    }
    char *args[] = {
        "ffmpeg", "-y", "-i", argv[1], "-vn", "-c:a", "libmp3lame", "-b:a", "128k", argv[2],
    };
    int n = (int)(sizeof(args) / sizeof(args[0]));
    printf("libtapffmpeg %s\n", tapff_version());
    int ret = tapff_run(n, args, on_progress, on_log, NULL);
    if (ret == TAPFF_CANCELLED)
        printf("cancelled\n");
    else if (ret != 0)
        printf("failed: %d\n", ret);
    return ret == 0 ? 0 : 1;
}
