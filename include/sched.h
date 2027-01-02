#ifndef NELIBC_SCHED_WRAPPER_H
#define NELIBC_SCHED_WRAPPER_H

#ifdef NELIBC_STANDALONE

#include <stddef.h>
#include <sys/types.h>
#include <time.h>

#define SCHED_OTHER 0
#define SCHED_FIFO 1
#define SCHED_RR 2
#define SCHED_BATCH 3
#define SCHED_IDLE 5
#define SCHED_RESET_ON_FORK 0x40000000

#define CPU_SETSIZE 1024
#define __NELIBC_CPU_BITS (8 * sizeof(unsigned long))

typedef struct { unsigned long __bits[CPU_SETSIZE / __NELIBC_CPU_BITS]; }
    cpu_set_t;

#include <nelibc_sets.h>
#define CPU_ZERO_S(size, set) __nelibc_set_zero((set), (size))
#define CPU_SET_S(cpu, size, set) __nelibc_set_add((size_t)(cpu), (set), (size))
#define CPU_CLR_S(cpu, size, set) __nelibc_set_remove((size_t)(cpu), (set), (size))
#define CPU_ISSET_S(cpu, size, set) __nelibc_set_contains((size_t)(cpu), (set), (size))
#define CPU_COUNT_S(size, set) nelibc_cpu_count((set), (size))

#define CPU_ZERO(set) CPU_ZERO_S(sizeof(cpu_set_t), (set))
#define CPU_SET(cpu, set) CPU_SET_S((cpu), sizeof(cpu_set_t), (set))
#define CPU_CLR(cpu, set) CPU_CLR_S((cpu), sizeof(cpu_set_t), (set))
#define CPU_ISSET(cpu, set) CPU_ISSET_S((cpu), sizeof(cpu_set_t), (set))
#define CPU_COUNT(set) CPU_COUNT_S(sizeof(cpu_set_t), (set))

int sched_yield(void);
int sched_getcpu(void);
int sched_getaffinity(pid_t process, size_t size, cpu_set_t *mask);
int sched_setaffinity(pid_t process, size_t size, const cpu_set_t *mask);

#else

#include_next <sched.h>
#include "nelibc_syscall.h"

#endif

int sched_get_priority_max(int policy);
int sched_get_priority_min(int policy);
int sched_getparam(pid_t pid, struct sched_param *param);
int sched_getscheduler(pid_t pid);
int sched_setparam(pid_t pid, const struct sched_param *param);
int sched_setscheduler(pid_t pid, int policy,
                       const struct sched_param *param);
int sched_rr_get_interval(pid_t pid, struct timespec *interval);

#endif
