#define _GNU_SOURCE
#include <threads.h>
#include <limits.h>
#include <signal.h>
#include <unistd.h>
#ifdef NELIBC_STANDALONE
#include <pthread.h>
#include <sys/wait.h>
#endif

#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)

enum { N = 6 };
static once_flag once = ONCE_FLAG_INIT;
static tss_t key;
static mtx_t mutex;
static cnd_t ready, proceed;
static int initialized, arrived, released, detached;
static thread_local int local = -1;
struct task { thrd_t identity; int index, cleanups; };

static void initialize(void) { ++initialized; }

static void destructor(void *value)
{
  struct task *task = value;
  if (tss_get(key) || local != task->index) {
    task->cleanups = -1;
    return;
  }
  if (++task->cleanups < TSS_DTOR_ITERATIONS) tss_set(key, value);
}

static int worker(void *arg)
{
  struct task *task = arg;
  call_once(&once, initialize);
  CHECK(initialized == 1 && !tss_get(key) && local == -1);
  local = task->index;
  CHECK(tss_set(key, task) == thrd_success && tss_get(key) == task);
  CHECK(mtx_lock(&mutex) == thrd_success);
#ifdef NELIBC_STANDALONE
  CHECK(mutex.__owner == gettid());
#endif
  task->identity = thrd_current();
  ++arrived;
  CHECK(cnd_signal(&ready) == thrd_success);
  while (!released) CHECK(cnd_wait(&proceed, &mutex) == thrd_success);
  CHECK(mtx_unlock(&mutex) == thrd_success);
  thrd_yield();
  CHECK(local == task->index && tss_get(key) == arg);
  if (task->index == 0) thrd_exit(INT_MIN);
  return INT_MAX - task->index;
}

static int busy(void *arg)
{
  (void)arg;
  struct timespec expired = {1, 0};
  CHECK(mtx_trylock(&mutex) == thrd_busy);
  CHECK(mtx_timedlock(&mutex, &expired) == thrd_timedout);
  return -1;
}

static int finish(void *arg)
{
  (void)arg;
  CHECK(mtx_lock(&mutex) == thrd_success);
  detached = 1;
  CHECK(cnd_signal(&ready) == thrd_success);
  CHECK(mtx_unlock(&mutex) == thrd_success);
  return 0;
}

#ifdef NELIBC_STANDALONE
/* Warm the owner cache before copying TLS, then check the child against
 * the kernel and verify the parent's owner ID is still its own. */
static int child_peer(void *unused)
{
  (void)unused;
  return 29;
}

static int fork_owner(void *unused)
{
  (void)unused;
  thrd_t self = thrd_current();
  for (int i = 0; i < 2; ++i) {
    CHECK(mtx_lock(&mutex) == thrd_success && mutex.__owner == gettid());
    CHECK(mtx_unlock(&mutex) == thrd_success);
    int status;
    pid_t pid = i ? _Fork() : fork();
    CHECK(pid >= 0);
    if (!pid) {
      /* The saved handle must already identify this child, even before
       * another call to thrd_current. Creating a peer must not reuse it. */
      if (pthread_kill(self, 0)) _exit(2);
      thrd_t peer;
      int result;
      if (thrd_create(&peer, child_peer, NULL) != thrd_success ||
          thrd_join(peer, &result) != thrd_success || result != 29) _exit(3);
      if (pthread_kill(self, 0) || !thrd_equal(self, thrd_current())) _exit(4);
      if (mtx_lock(&mutex) != thrd_success || mutex.__owner != gettid() ||
          mtx_unlock(&mutex) != thrd_success) _exit(1);
      _exit(0);
    }
    CHECK(waitpid(pid, &status, 0) == pid && WIFEXITED(status));
    if (WEXITSTATUS(status)) return 200 + i * 10 + WEXITSTATUS(status);
    CHECK(mtx_lock(&mutex) == thrd_success && mutex.__owner == gettid());
    CHECK(mtx_unlock(&mutex) == thrd_success);
  }
  return 0;
}
#endif

static volatile sig_atomic_t interrupted;
static void interrupt(int sig) { interrupted = sig; }

int main(void)
{
  struct timespec delay = {0, 1000000}, rest;
  CHECK(!thrd_sleep(&delay, NULL));
  delay.tv_nsec = 1000000000;
  CHECK(thrd_sleep(&delay, NULL) < -1);
  CHECK(signal(SIGALRM, interrupt) != SIG_ERR);
  delay = (struct timespec){2, 0};
  ualarm(20000, 20000);
  int rc = thrd_sleep(&delay, &rest);
  ualarm(0, 0);
  CHECK(rc == -1 && interrupted == SIGALRM && rest.tv_sec >= 0 && rest.tv_sec < 2);
  CHECK(signal(SIGALRM, SIG_DFL) != SIG_ERR);
  alarm(30);

  thrd_t self = thrd_current(), threads[N];
  CHECK(thrd_equal(self, thrd_current()));
  CHECK(tss_create(&key, destructor) == thrd_success);
  CHECK(mtx_init(&mutex, mtx_timed) == thrd_success);
#ifdef NELIBC_STANDALONE
  int owner_error = fork_owner(NULL);
  if (owner_error) return owner_error;
  CHECK(thrd_create(threads, fork_owner, NULL) == thrd_success);
  CHECK(thrd_join(threads[0], &owner_error) == thrd_success);
  if (owner_error) return owner_error + 20;
#endif
  CHECK(cnd_init(&ready) == thrd_success && cnd_init(&proceed) == thrd_success);
  CHECK(mtx_lock(&mutex) == thrd_success);
  struct timespec expired = {1, 0};
  CHECK(cnd_timedwait(&ready, &mutex, &expired) == thrd_timedout);
  int code;
  CHECK(thrd_create(threads, busy, NULL) == thrd_success);
  CHECK(thrd_join(threads[0], &code) == thrd_success && code == -1);
  struct task tasks[N] = {0};
  for (int i = 0; i < N; ++i) {
    tasks[i].index = i;
    CHECK(thrd_create(threads+i, worker, tasks+i) == thrd_success);
  }
  while (arrived != N) CHECK(cnd_wait(&ready, &mutex) == thrd_success);
  for (int i = 0; i < N; ++i) {
    CHECK(thrd_equal(threads[i], tasks[i].identity));
    CHECK(!thrd_equal(self, threads[i]));
  }
  released = 1;
  CHECK(cnd_broadcast(&proceed) == thrd_success);
  CHECK(mtx_unlock(&mutex) == thrd_success);
  for (int i = 0; i < N; ++i) {
    CHECK(thrd_join(threads[i], &code) == thrd_success);
    CHECK(code == (i ? INT_MAX - i : INT_MIN));
    CHECK(tasks[i].cleanups == TSS_DTOR_ITERATIONS);
  }
  call_once(&once, initialize);
  CHECK(initialized == 1 && local == -1 && !tss_get(key));
  tss_delete(key);
  /* Keep old values in this thread while repeatedly recycling a key slot. */
  for (int i = 0; i < 300; ++i) {
    CHECK(tss_create(&key, NULL) == thrd_success && !tss_get(key));
    CHECK(tss_set(key, &mutex) == thrd_success && tss_get(key) == &mutex);
    tss_delete(key);
  }

  CHECK(thrd_create(threads, finish, NULL) == thrd_success);
  CHECK(thrd_join(threads[0], NULL) == thrd_success);
  detached = 0;
  CHECK(mtx_lock(&mutex) == thrd_success);
  CHECK(thrd_create(threads, finish, NULL) == thrd_success);
  CHECK(thrd_detach(threads[0]) == thrd_success);
  while (!detached) CHECK(cnd_wait(&ready, &mutex) == thrd_success);
  CHECK(mtx_unlock(&mutex) == thrd_success);
  cnd_destroy(&ready);
  cnd_destroy(&proceed);
  mtx_destroy(&mutex);

  CHECK(mtx_init(&mutex, mtx_recursive | mtx_timed) == thrd_success);
  CHECK(mtx_timedlock(&mutex, &expired) == thrd_success);
  CHECK(mtx_trylock(&mutex) == thrd_success);
  CHECK(mtx_unlock(&mutex) == thrd_success && mtx_unlock(&mutex) == thrd_success);
  mtx_destroy(&mutex);
  return 0;
}
