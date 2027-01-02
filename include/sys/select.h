#ifndef NELIBC_SYS_SELECT_WRAPPER_H
#define NELIBC_SYS_SELECT_WRAPPER_H

#ifdef NELIBC_STANDALONE

#ifndef FD_SETSIZE
#define FD_SETSIZE 1024
#endif

typedef struct {
  unsigned long __bits[FD_SETSIZE / (8 * sizeof(unsigned long))];
} fd_set;

#include <stddef.h>
#include <sys/time.h>

#include <nelibc_sets.h>
#define FD_ZERO(set) __nelibc_set_zero((set), sizeof(fd_set))
#define FD_SET(fd, set) __nelibc_set_add((size_t)(fd), (set), sizeof(fd_set))
#define FD_CLR(fd, set) __nelibc_set_remove((size_t)(fd), (set), sizeof(fd_set))
#define FD_ISSET(fd, set) __nelibc_set_contains((size_t)(fd), (set), sizeof(fd_set))

#else

#include_next <sys/select.h>

#endif

#ifdef NELIBC_STANDALONE
/* Standalone needs the declarations supplied by Nelibc's syscall layer. */
#include "nelibc_syscall.h"
int pselect(int nfds, fd_set *readfds, fd_set *writefds, fd_set *exceptfds,
            const struct timespec *timeout, const sigset_t *sigmask);
#endif

#endif
