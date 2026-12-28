/* Minimal POSIX <sys/resource.h> for MinGW-w64 builds of MMI CAD.
 * getrusage() reports CPU time via clock(); other fields are zero. */
#ifndef MMI_COMPAT_SYS_RESOURCE_H
#define MMI_COMPAT_SYS_RESOURCE_H

#include <string.h>
#include <time.h>
#include <sys/time.h>

#define RUSAGE_SELF 0
#define RUSAGE_CHILDREN (-1)

struct rusage {
    struct timeval ru_utime;
    struct timeval ru_stime;
    long ru_maxrss;
    long ru_ixrss;
    long ru_idrss;
    long ru_isrss;
    long ru_minflt;
    long ru_majflt;
    long ru_nswap;
    long ru_inblock;
    long ru_oublock;
    long ru_msgsnd;
    long ru_msgrcv;
    long ru_nsignals;
    long ru_nvcsw;
    long ru_nivcsw;
};

static inline int getrusage(int who, struct rusage *ru)
{
    clock_t t;
    (void) who;
    if (!ru) return -1;
    memset(ru, 0, sizeof(*ru));
    t = clock();
    ru->ru_utime.tv_sec = t / CLOCKS_PER_SEC;
    ru->ru_utime.tv_usec = (t % CLOCKS_PER_SEC) * 1000000 / CLOCKS_PER_SEC;
    return 0;
}

#endif /* MMI_COMPAT_SYS_RESOURCE_H */
