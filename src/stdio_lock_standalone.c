#include "../include/nelibc_sys.h"

#ifdef NELIBC_STANDALONE
extern int nelibc_thread_current_tid(void);
#else
/* Hybrid callers use the host fork, which cannot reset our TLS cache. */
static int nelibc_thread_current_tid(void) {
  return (int)nelibc_sys3(NELIBC_SYS_GETTID, 0, 0, 0);
}
#endif

/* 0 = free, 1 = held, 2 = held with possible waiters. The contended path
 * retains state 2 after acquiring so a chain of sleepers keeps waking. */
static int acquire(int *word, int *owner, int *depth, int wait) {
  int tid = nelibc_thread_current_tid();
  if (__atomic_load_n(owner, __ATOMIC_ACQUIRE) == tid) {
    ++*depth;
    return 0;
  }
  int expected = 0;
  if (!__atomic_compare_exchange_n(word, &expected, 1, 0,
                                   __ATOMIC_ACQUIRE, __ATOMIC_RELAXED)) {
    if (!wait) return 1;
    while (__atomic_exchange_n(word, 2, __ATOMIC_ACQUIRE) != 0)
      nelibc_sys6(NELIBC_SYS_FUTEX, (unsigned long)word, 128, 2, 0, 0, 0);
  }
  *depth = 1;
  __atomic_store_n(owner, tid, __ATOMIC_RELEASE);
  return 0;
}

void nelibc_stdio_lock(int *word, int *owner, int *depth) {
  acquire(word, owner, depth, 1);
}

int nelibc_stdio_trylock(int *word, int *owner, int *depth) {
  return acquire(word, owner, depth, 0);
}

void nelibc_stdio_unlock(int *word, int *owner, int *depth) {
  if (__atomic_load_n(owner, __ATOMIC_ACQUIRE) != nelibc_thread_current_tid()) return;
  if (--*depth) return;
  __atomic_store_n(owner, 0, __ATOMIC_RELEASE);
  if (__atomic_exchange_n(word, 0, __ATOMIC_RELEASE) == 2)
    nelibc_sys6(NELIBC_SYS_FUTEX, (unsigned long)word, 129, 1, 0, 0, 0);
}
