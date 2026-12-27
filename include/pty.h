#ifndef NELIBC_PTY_WRAPPER_H
#define NELIBC_PTY_WRAPPER_H

#ifdef NELIBC_STANDALONE

#include <sys/ioctl.h>
#include <sys/types.h>
#include <termios.h>

#else

#include_next <pty.h>

#endif

/* The same implementation is exported by the standalone and hybrid archives. */
#ifdef __cplusplus
extern "C" {
#endif
int openpty(int *master, int *slave, char *name,
            const struct termios *term, const struct winsize *size);
pid_t forkpty(int *master, char *name,
              const struct termios *term, const struct winsize *size);
#ifdef __cplusplus
}
#endif

#endif
