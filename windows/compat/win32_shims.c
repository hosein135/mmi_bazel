/* Win32 compatibility shims for the Unix-era MMI CAD sources.
 * Linked only into the Windows build (libmmiwin32.a). */
#include <windows.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stddef.h>

/* BSD string aliases used by MAX utilities. */
char *index(const char *s, int c)
{
    return strchr(s, c);
}

char *rindex(const char *s, int c)
{
    return strrchr(s, c);
}

/* BSD random number aliases used by gemini. */
long random(void)
{
    return rand();
}

void srandom(unsigned int seed)
{
    srand(seed);
}

/* Tk's Win32 GDI Xlib has no X protocol flush. */
void XFlush(void *display)
{
    (void) display;
}

/* Called from MAX's Tk console initialization failure path. */
void WinPanic(char *msg)
{
    fprintf(stderr, "Micro Magic: %s\n", msg ? msg : "fatal error");
    exit(1);
}

/* MAX's memory allocator grows its heap with sbrk(). Reserve a 256 MiB
 * region and commit it in chunks on demand. */
#define MMI_BRK_RESERVE (256 * 1024 * 1024)

static char *mmi_brk_base = NULL;
static char *mmi_brk_cur = NULL;

char *sbrk(int incr)
{
    char *old;

    if (mmi_brk_base == NULL) {
        mmi_brk_base = (char *) VirtualAlloc(NULL, MMI_BRK_RESERVE,
                                             MEM_RESERVE, PAGE_READWRITE);
        if (mmi_brk_base == NULL) {
            return (char *) -1;
        }
        mmi_brk_cur = mmi_brk_base;
    }
    old = mmi_brk_cur;
    if (incr > 0) {
        char *next = old + incr;
        if (next > mmi_brk_base + MMI_BRK_RESERVE) {
            return (char *) -1;
        }
        if (VirtualAlloc(old, (size_t) incr, MEM_COMMIT,
                         PAGE_READWRITE) == NULL) {
            return (char *) -1;
        }
        mmi_brk_cur = next;
    } else if (incr < 0) {
        mmi_brk_cur = old + incr;
    }
    return old;
}
