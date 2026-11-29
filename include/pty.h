#ifndef NELIBC_PTY_WRAPPER_H
#define NELIBC_PTY_WRAPPER_H

#ifdef NELIBC_STANDALONE

#include <sys/ioctl.h>
#include <termios.h>

#ifdef __cplusplus
extern "C" {
#endif

int openpty(int *master, int *slave, char *name,
            const struct termios *term, const struct winsize *size);

#ifdef __cplusplus
}
#endif

#else

#include_next <pty.h>

#endif

#endif
