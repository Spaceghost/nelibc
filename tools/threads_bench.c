/* C11 synchronization and thread lifetime, the same calls on both sides. */
#include <stdio.h>
#include <threads.h>
#include <time.h>

#include "profile_bench.h"

static once_flag flag = ONCE_FLAG_INIT;
static int initialized;
static void init(void) { ++initialized; }
static int worker(void *arg) { return -*(int *)arg; }

static int run(void)
{
  thrd_t thread;
  int value = 91, result;
  return thrd_create(&thread, worker, &value) == thrd_success &&
         thrd_join(thread, &result) == thrd_success && result == -91;
}

int main(void)
{
  enum { LOOPS = 200000 };
  thrd_t self = thrd_current();
  thrd_t (*volatile current)(void) = thrd_current;
  SAMPLE("thrd_current_equal", LOOPS, thrd_equal(self, current()));
  mtx_t mutex;
  if (mtx_init(&mutex, mtx_plain) != thrd_success) return 1;
  SAMPLE("mtx_lock_unlock", LOOPS,
         mtx_lock(&mutex) == thrd_success && mtx_unlock(&mutex) == thrd_success);
  SAMPLE("mtx_trylock_unlock", LOOPS,
         mtx_trylock(&mutex) == thrd_success && mtx_unlock(&mutex) == thrd_success);
  mtx_destroy(&mutex);
  if (mtx_init(&mutex, mtx_recursive) != thrd_success ||
      mtx_lock(&mutex) != thrd_success) return 2;
  SAMPLE("mtx_recursive", LOOPS,
         mtx_lock(&mutex) == thrd_success && mtx_unlock(&mutex) == thrd_success);
  if (mtx_unlock(&mutex) != thrd_success) return 3;
  mtx_destroy(&mutex);

  call_once(&flag, init);
  SAMPLE("call_once", 1000000, (call_once(&flag, init), initialized == 1));
  tss_t key;
  if (tss_create(&key, NULL) != thrd_success || tss_set(key, &flag) != thrd_success) return 4;
  SAMPLE("tss_get", 1000000, tss_get(key) == &flag);
  tss_delete(key);
  SAMPLE("thrd_create_join", 128, run());
  return 0;
}
