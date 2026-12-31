#define _GNU_SOURCE
#include <errno.h>
#include <limits.h>
#include <signal.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>
#include <sys/signalfd.h>
#include <time.h>
#include <unistd.h>
#include <wchar.h>

#define CHECK(expr) do { if (!(expr)) { \
  printf("signal API line %d: %s (errno %d)\n", __LINE__, #expr, errno); \
  return 1; \
} } while (0)

_Static_assert(sizeof(siginfo_t) == 128, "Linux siginfo size");
_Static_assert(offsetof(siginfo_t, si_pid) == 16, "SI_QUEUE sender");
_Static_assert(offsetof(siginfo_t, si_value) == 24, "SI_QUEUE value");
_Static_assert(sizeof(struct sigevent) == 64, "Linux sigevent size");
#ifdef __aarch64__
_Static_assert(offsetof(ucontext_t, uc_sigmask) == 40, "AArch64 mask");
_Static_assert(offsetof(ucontext_t, uc_mcontext) == 176, "AArch64 context");
#else
_Static_assert(offsetof(ucontext_t, uc_sigmask) == 296, "x86-64 mask");
_Static_assert(offsetof(ucontext_t, uc_mcontext) == 40, "x86-64 context");
#endif

static volatile sig_atomic_t delivered, payload, context_ok;

static void receive(int signo, siginfo_t *info, void *context)
{
  const ucontext_t *uc = context;
  if (info && info->si_signo == signo && info->si_code == SI_QUEUE)
    payload = info->si_int;
  if (uc && (uc->uc_sigmask.__bits[0] & (1UL << (SIGUSR2 - 1))) &&
      !(uc->uc_sigmask.__bits[0] & (1UL << (SIGUSR1 - 1)))) {
#ifdef __aarch64__
    context_ok = uc->uc_mcontext.pc != 0 && uc->uc_mcontext.sp != 0;
#else
    /* Linux x86-64 saves RSP and RIP as general registers 15 and 16. */
    context_ok = uc->uc_mcontext.gregs[15] != 0 && uc->uc_mcontext.gregs[16] != 0;
#endif
  }
  delivered = signo;
}

static void record(int signo) { delivered = signo; }
static void replacement(int signo) { delivered = -signo; }

static int masks(void)
{
  sigset_t set, old;
  CHECK(sigemptyset(&set) == 0 && sigprocmask(SIG_SETMASK, &set, NULL) == 0);
  memset(&old, 0xa5, sizeof old);
  CHECK(sigprocmask(SIG_SETMASK, NULL, &old) == 0);
  CHECK(!memcmp(&old, &set, sizeof old) && sigisemptyset(&old));
  memset(&old, 0xa5, sizeof old);
  CHECK(pthread_sigmask(SIG_SETMASK, NULL, &old) == 0);
  CHECK(!memcmp(&old, &set, sizeof old) && sigisemptyset(&old));

  /* A kernel signal frame only defines the first 64 bits of the mask. */
  memset(&set, 0xff, sizeof set);
  set.__bits[0] = 3UL << 31;
  CHECK(sigisemptyset(&set) && !sigismember(&set, 32) && !sigismember(&set, 33));
  CHECK(sigprocmask(SIG_BLOCK, &set, NULL) == 0);
  CHECK(sigprocmask(SIG_SETMASK, NULL, &old) == 0 && !old.__bits[0]);
  CHECK(sigfillset(&set) == 0);
  for (int n = 1; n <= SIGRTMAX; ++n) CHECK(sigdelset(&set, n) == 0);
  CHECK(sigisemptyset(&set));
  return 0;
}

static int queued(void)
{
  int signo = SIGRTMIN + 1;
  pid_t self = getpid();
  sigset_t set, pending;
  siginfo_t info;
  struct timespec poll = {0, 0};
  union sigval number = {.sival_int = -123456};
  union sigval address = {.sival_ptr = &set};
  CHECK(__libc_current_sigrtmin() == SIGRTMIN && __libc_current_sigrtmax() == SIGRTMAX);
  CHECK(sigqueue(self, 0, number) == 0);
  CHECK(sigqueue(0, 0, number) == -1 && errno == ESRCH);
  CHECK(sigqueue(self, SIGRTMAX + 1, number) == -1 && errno == EINVAL);
  CHECK(sigqueue(self, 32, number) == -1 && errno == EINVAL);
  CHECK(sigqueue(self, 33, number) == -1 && errno == EINVAL);
  CHECK(sigemptyset(&set) == 0 && sigaddset(&set, signo) == 0);
  CHECK(sigprocmask(SIG_BLOCK, &set, NULL) == 0);
  CHECK(sigqueue(self, signo, number) == 0 && sigqueue(self, signo, address) == 0);
  CHECK(sigpending(&pending) == 0 && sigismember(&pending, signo) == 1);
  CHECK(sigwaitinfo(&set, &info) == signo);
  CHECK(info.si_signo == signo && info.si_code == SI_QUEUE && info.si_errno == 0);
  CHECK(info.si_pid == self && info.si_uid == getuid() && info.si_value.sival_int == -123456);
  CHECK(sigtimedwait(&set, &info, &poll) == signo);
  CHECK(info.si_code == SI_QUEUE && info.si_ptr == &set);
  CHECK(sigtimedwait(&set, NULL, &poll) == -1 && errno == EAGAIN);
  int fd = signalfd(-1, &set, SFD_NONBLOCK | SFD_CLOEXEC);
  struct signalfd_siginfo event;
  CHECK(fd >= 0 && sigqueue(self, signo, number) == 0);
  CHECK(read(fd, &event, sizeof event) == (ssize_t)sizeof event);
  CHECK(event.ssi_code == SI_QUEUE && event.ssi_pid == (unsigned)self && event.ssi_int == -123456);
  CHECK(close(fd) == 0 && sigprocmask(SIG_UNBLOCK, &set, NULL) == 0);
  return 0;
}

static int actions(void)
{
  struct sigaction sa = {.sa_sigaction = receive, .sa_flags = SA_SIGINFO | SA_RESTART};
  struct sigaction old, observed;
  sigset_t set;
  CHECK(sighold(SIGUSR2) == 0);
  CHECK(sigaddset(&sa.sa_mask, SIGTERM) == 0);
  CHECK(sigaction(SIGUSR1, &sa, &old) == 0);
  CHECK(siginterrupt(SIGUSR1, 1) == 0 && sigaction(SIGUSR1, NULL, &observed) == 0);
  CHECK(!(observed.sa_flags & SA_RESTART) && (observed.sa_flags & SA_SIGINFO));
  CHECK(observed.sa_sigaction == receive && sigismember(&observed.sa_mask, SIGTERM));
  CHECK(sigqueue(getpid(), SIGUSR1, (union sigval){.sival_int = 413}) == 0);
  CHECK(delivered == SIGUSR1 && payload == 413 && context_ok);
  CHECK(siginterrupt(SIGUSR1, 0) == 0 && sigaction(SIGUSR1, NULL, &observed) == 0);
  CHECK((observed.sa_flags & SA_RESTART) && (observed.sa_flags & SA_SIGINFO));
  CHECK(sigaction(SIGUSR1, &old, NULL) == 0 && sigrelse(SIGUSR2) == 0);

  CHECK(bsd_signal(SIGUSR1, record) == old.sa_handler);
  CHECK(sigaction(SIGUSR1, NULL, &observed) == 0 && (observed.sa_flags & SA_RESTART));
  CHECK(sigset(SIGUSR1, SIG_HOLD) == record);
  CHECK(sigset(SIGUSR1, SIG_HOLD) == SIG_HOLD);
  delivered = 0;
  CHECK(raise(SIGUSR1) == 0 && !delivered);
  CHECK(sigset(SIGUSR1, replacement) == SIG_HOLD && delivered == -SIGUSR1);
  CHECK(sigset(SIGUSR1, record) == replacement);
  CHECK(sighold(SIGUSR1) == 0 && raise(SIGUSR1) == 0);
  CHECK(sigpause(SIGUSR1) == -1 && errno == EINTR && delivered == SIGUSR1);
  CHECK(sigprocmask(SIG_SETMASK, NULL, &set) == 0 && sigismember(&set, SIGUSR1));
  CHECK(sigignore(SIGUSR1) == 0 && sigrelse(SIGUSR1) == 0);
  delivered = 0;
  CHECK(raise(SIGUSR1) == 0 && !delivered);
  CHECK(sigset(SIGUSR1, SIG_DFL) == SIG_IGN);
  CHECK(sigaction(SIGUSR1, &old, NULL) == 0);
  CHECK(sighold(0) == -1 && errno == EINVAL);
  CHECK(sigrelse(33) == -1 && errno == EINVAL);
  CHECK(sigignore(SIGSTOP) == -1 && errno == EINVAL);
  CHECK(siginterrupt(SIGKILL, 1) == -1 && errno == EINVAL);
  CHECK(sigset(SIGKILL, record) == SIG_ERR && errno == EINVAL);
  CHECK(sigset(SIGUSR1, SIG_ERR) == SIG_ERR && errno == EINVAL);
  CHECK(sigpause(0) == -1 && errno == EINVAL);
  return 0;
}

static int diagnostics(void)
{
  static const char expected[] = "send: User defined signal 1\nInterrupt\nReal-time signal 0\n";
  char buffer[sizeof expected];
  siginfo_t info = {.si_signo = SIGINT};
  CHECK(!strcmp(strsignal(INT_MIN), "Unknown signal -2147483648"));
  int saved = dup(2), pipefd[2];
  CHECK(saved >= 0 && pipe(pipefd) == 0 && dup2(pipefd[1], 2) == 2);
  CHECK(close(pipefd[1]) == 0 && fwide(stderr, 0) == 0);
  errno = EDOM;
  psignal(SIGUSR1, "send");
  CHECK(errno == EDOM && !ferror(stderr) && fwide(stderr, 0) == 0);
  CHECK(fwide(stderr, 1) > 0);
  psiginfo(&info, "");
  psignal(SIGRTMIN, NULL);
  CHECK(errno == EDOM && !ferror(stderr) && fwide(stderr, 0) > 0);
  CHECK(fflush(stderr) == 0 && close(2) == 0);
  psiginfo(&info, NULL);
  CHECK(errno == EBADF && ferror(stderr));
  clearerr(stderr);
  CHECK(dup2(saved, 2) == 2 && close(saved) == 0);
  CHECK(read(pipefd[0], buffer, sizeof buffer) == (ssize_t)sizeof expected - 1);
  CHECK(!memcmp(buffer, expected, sizeof expected - 1));
  CHECK(close(pipefd[0]) == 0);
  return 0;
}

int main(void)
{
  sigset_t saved;
  CHECK(sigprocmask(SIG_SETMASK, NULL, &saved) == 0);
  CHECK(masks() == 0);
  alarm(10); /* Bound the blocking sigwaitinfo and sigpause cases. */
  CHECK(queued() == 0 && actions() == 0);
  alarm(0);
  CHECK(sigprocmask(SIG_SETMASK, &saved, NULL) == 0);
  return diagnostics();
}
