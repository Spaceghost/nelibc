#ifndef NELIBC_UTMP_WRAPPER_H
#define NELIBC_UTMP_WRAPPER_H

#ifdef NELIBC_STANDALONE
/* Only the terminal helper is available. Session accounting is separate. */
#ifdef __cplusplus
extern "C" {
#endif
int login_tty(int fd);
#ifdef __cplusplus
}
#endif
#else
#include_next <utmp.h>
#endif

#endif
