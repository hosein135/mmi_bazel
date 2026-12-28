/* Minimal POSIX <pwd.h> for MinGW-w64 builds of MMI CAD.
 * Windows has no password database; getpwnam() simply returns NULL so
 * ~user expansion falls back to the HOME environment variable. */
#ifndef MMI_COMPAT_PWD_H
#define MMI_COMPAT_PWD_H

struct passwd {
    char *pw_name;
    char *pw_passwd;
    int pw_uid;
    int pw_gid;
    char *pw_gecos;
    char *pw_dir;
    char *pw_shell;
};

static inline struct passwd *mmi_getpwnam(const char *name)
{
    (void) name;
    return NULL;
}
#define getpwnam mmi_getpwnam

#endif /* MMI_COMPAT_PWD_H */
