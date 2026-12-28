/* Minimal POSIX <sys/times.h> for MinGW-w64 builds of MMI CAD.
 * clock() returns CPU time in CLOCKS_PER_SEC units, which equals CLK_TCK
 * on MinGW-w64. */
#ifndef MMI_COMPAT_SYS_TIMES_H
#define MMI_COMPAT_SYS_TIMES_H

#include <time.h>

struct tms {
    clock_t tms_utime;
    clock_t tms_stime;
    clock_t tms_cutime;
    clock_t tms_cstime;
};

static clock_t times(struct tms *buf)
{
    clock_t t = clock();
    if (buf) {
        buf->tms_utime = t;
        buf->tms_stime = 0;
        buf->tms_cutime = 0;
        buf->tms_cstime = 0;
    }
    return t;
}

#endif /* MMI_COMPAT_SYS_TIMES_H */
