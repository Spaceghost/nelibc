#ifndef NELIBC_SYS_WAIT_WRAPPER_H
#define NELIBC_SYS_WAIT_WRAPPER_H

#include <sys/types.h>
#include <sys/resource.h>
#include <signal.h>

#ifdef NELIBC_STANDALONE
#include "nelibc_wait_status.h"
#ifndef P_ALL
typedef enum { P_ALL = 0, P_PID = 1, P_PGID = 2 } idtype_t;
#define P_PIDFD 3
#endif
#else
#include_next <sys/wait.h>
#endif

/* Linux wait4 backs wait, waitpid, wait3, and wait4. */
struct rusage;
pid_t wait(int *status);
pid_t waitpid(pid_t pid, int *status, int options);
pid_t wait4(pid_t pid, int *status, int options, struct rusage *usage);
pid_t wait3(int *status, int options, struct rusage *usage);
int waitid(idtype_t idtype, id_t id, siginfo_t *info, int options);

#endif
