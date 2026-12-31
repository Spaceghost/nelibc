#ifndef NELIBC_WAIT_STATUS_H
#define NELIBC_WAIT_STATUS_H

#ifndef WNOHANG
#define WNOHANG 0x00000001
#endif
#ifndef WUNTRACED
#define WUNTRACED 0x00000002
#endif
#ifndef WSTOPPED
#define WSTOPPED WUNTRACED
#endif
#ifndef WEXITED
#define WEXITED 0x00000004
#endif
#ifndef WCONTINUED
#define WCONTINUED 0x00000008
#endif
#ifndef WNOWAIT
#define WNOWAIT 0x01000000
#endif
#ifndef WCOREDUMP
#define WCOREDUMP(status) ((status) & 0x80)
#endif
/* Use integer predicates, including in constant expressions. */
#ifndef WIFEXITED
#define WIFEXITED(status) (((status) & 0x7f) == 0 ? 1 : 0)
#endif
#ifndef WEXITSTATUS
#define WEXITSTATUS(status) (((status) & 0xff00) >> 8)
#endif
#ifndef WIFSIGNALED
#define WIFSIGNALED(status) \
  ((((status) & 0x7f) - 1U) < 0x7eU ? 1 : 0)
#endif
#ifndef WTERMSIG
#define WTERMSIG(status) ((status) & 0x7f)
#endif
#ifndef WIFSTOPPED
#define WIFSTOPPED(status) (((status) & 0xff) == 0x7f ? 1 : 0)
#endif
#ifndef WSTOPSIG
#define WSTOPSIG(status) WEXITSTATUS(status)
#endif
#ifndef WIFCONTINUED
#define WIFCONTINUED(status) ((status) == 0xffff ? 1 : 0)
#endif

#endif
