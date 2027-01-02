#ifndef NELIBC_PTHREAD_TYPES_H
#define NELIBC_PTHREAD_TYPES_H

#include <sys/types.h>

/* Shared by standalone sys/types.h, pthread.h and sched.h. */
struct sched_param {
  int sched_priority;
};

typedef struct __nelibc_pthread *pthread_t;
typedef volatile int pthread_spinlock_t;
typedef unsigned int pthread_key_t;
typedef int pthread_once_t;
typedef struct {
  uintptr_t __magic;
  int __detachstate;
  int __scope;
  size_t __stacksize;
  size_t __guardsize;
  int __inheritsched;
  int __schedpolicy;
  struct sched_param __schedparam;
  void *__stackaddr;
} pthread_attr_t;
typedef struct {
  uintptr_t __magic;
  int __type;
  int __pshared;
  int __robust;
  int __protocol;
  int __prioceiling;
} pthread_mutexattr_t;
typedef struct {
  uintptr_t __magic;
  int __pshared;
  clockid_t __clock;
} pthread_condattr_t;
typedef struct {
  uintptr_t __magic;
  int __state;
  int __type;
  int __owner;
  int __count;
  int __pshared;
  int __robust;
  int __robust_state;
  int __protocol;
  void *__robust_next;
  int __prioceiling;
  void *__protect_next;
} pthread_mutex_t;
typedef struct {
  uintptr_t __magic;
  int __sequence;
  int __waiters;
  int __pshared;
  clockid_t __clock;
} pthread_cond_t;
typedef struct {
  uintptr_t __magic;
  int __pshared;
} pthread_barrierattr_t;
typedef struct {
  uintptr_t __magic;
  int __count;
  int __arrived;
  int __generation;
  int __pshared;
} pthread_barrier_t;
typedef struct {
  uintptr_t __magic;
  int __pshared;
  int __kind;
} pthread_rwlockattr_t;
typedef struct {
  uintptr_t __magic;
  int __state;
  int __writer;
  int __waiting_writers;
  int __sequence;
  int __pshared;
  int __kind;
  int __rt_waiting_writers;
  int __waiting_writer_priority_counts[99];
  int __waiting_readers;
  int __rt_waiting_readers;
  int __waiting_reader_priority_counts[99];
} pthread_rwlock_t;

#endif
