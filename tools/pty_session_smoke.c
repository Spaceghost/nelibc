#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <pty.h>
#include <signal.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <unistd.h>
#include <utmp.h>

#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)

enum fault { NONE, NO_PROCESS, NO_SESSION, NO_DUP, INTERRUPT, CHILD_EXIT };
static enum fault fault;
static volatile int handlers;
static void prepare(void) { handlers |= 1; }
static void parent(void) { handlers |= 2; }
static void child(void) { handlers |= 4; }

pid_t __real_fork(void);
pid_t __wrap_fork(void)
{
  if (fault == NO_PROCESS) { errno = EAGAIN; return -1; }
  return __real_fork();
}

pid_t __real_setsid(void);
pid_t __wrap_setsid(void)
{
  if (fault == NO_SESSION) { errno = EACCES; return -1; }
  if (fault == CHILD_EXIT) _exit(88);
  return __real_setsid();
}

int __real_dup2(int, int);
int __wrap_dup2(int fd, int target)
{
  if (fault == NO_DUP && target == 1) { errno = EBUSY; return -1; }
  if (fault == INTERRUPT) { fault = NONE; errno = EINTR; return -1; }
  return __real_dup2(fd, target);
}

static uint64_t descriptors(void)
{
  uint64_t mask = 0;
  for (int i = 0; i < 64; ++i)
    if (fcntl(i, F_GETFD) >= 0) mask |= (uint64_t)1 << i;
  return mask;
}

static int restored(void)
{
  sigset_t set;
  int state;
  if (pthread_sigmask(SIG_SETMASK, NULL, &set) ||
      !sigismember(&set, SIGUSR1) || sigismember(&set, SIGUSR2)) return 0;
  if (pthread_setcancelstate(PTHREAD_CANCEL_ENABLE, &state)) return 0;
  return state == PTHREAD_CANCEL_ENABLE;
}

static const struct winsize window = {.ws_row = 53, .ws_col = 137};
static struct termios settings;

static int terminal(const char *name)
{
  CHECK(getsid(0) == getpid() && tcgetsid(0) == getpid() && tcgetpgrp(0) == getpid());
  for (int i = 0; i < 3; ++i) {
    CHECK(fcntl(i, F_GETFD) == 0 && isatty(i));
    char *path = ttyname(i);
    CHECK(path && !strcmp(path, name));
  }
  int tty = open("/dev/tty", O_RDWR | O_NOCTTY);
  CHECK(tty >= 3 && !close(tty));
  return 0;
}

static int check_child(const char *name, uint64_t before)
{
  CHECK(handlers == 5 && restored() && descriptors() == (before | 7));
  int error = terminal(name);
  if (error) return error;
  struct termios actual;
  struct winsize size;
  CHECK(!tcgetattr(0, &actual) && !(actual.c_lflag & ECHO));
  CHECK(!ioctl(1, TIOCGWINSZ, &size));
  CHECK(size.ws_row == window.ws_row && size.ws_col == window.ws_col);
  CHECK(write(2, "ready", 5) == 5);
  return 0;
}

static int session(void)
{
  int master = -1, status;
  char name[64] = {0}, data[8];
  uint64_t before = descriptors();
  handlers = 0;
  pid_t pid = forkpty(&master, name, &settings, &window);
  if (!pid) _exit(check_child(name, before));
  CHECK(pid > 0 && master >= 0 && handlers == 3 && restored());
  CHECK(!strncmp(name, "/dev/pts/", 9) && isatty(master));
  CHECK(waitpid(pid, &status, 0) == pid && WIFEXITED(status));
  if (WEXITSTATUS(status)) return WEXITSTATUS(status);
  CHECK(read(master, data, sizeof data) == 5 && !memcmp(data, "ready", 5));
  CHECK(!close(master) && descriptors() == before);
  return 0;
}

static int failed_session(enum fault kind, int error)
{
  int master = -7;
  char name[64] = "untouched";
  uint64_t before = descriptors();
  fault = kind;
  pid_t pid = forkpty(&master, name, NULL, NULL);
  if (!pid) _exit(99);
  CHECK(pid == -1 && errno == error);
  fault = NONE;
  CHECK(master == -7 && !strcmp(name, "untouched") && restored());
  CHECK(waitpid(-1, NULL, WNOHANG) < 0 && errno == ECHILD);
  CHECK(descriptors() == before);
  return 0;
}

/* Exercise the same-descriptor dup2 case and the session-leader path. */
static int direct_login(int target)
{
  int master, slave, status;
  char name[64];
  CHECK(!openpty(&master, &slave, name, NULL, NULL));
  pid_t pid = fork();
  CHECK(pid >= 0);
  if (!pid) {
    close(master);
    if (setsid() < 0 || dup2(slave, target) != target || close(slave) ||
        fcntl(target, F_SETFD, FD_CLOEXEC) || login_tty(target)) _exit(__LINE__);
    _exit(terminal(name));
  }
  close(slave);
  CHECK(waitpid(pid, &status, 0) == pid && WIFEXITED(status));
  close(master);
  return WEXITSTATUS(status);
}

int main(void)
{
  alarm(30);
  int master, slave, status;
  char path[64];
  CHECK(!openpty(&master, &slave, path, NULL, NULL));
  CHECK(ttyname(slave) && !strcmp(path, ttyname(slave)));
  CHECK(!tcgetattr(slave, &settings));
  settings.c_lflag &= ~ECHO;
  close(slave);
  close(master);
  CHECK(!ttyname(-1) && errno == EBADF);
  int ordinary = open("/dev/null", O_RDWR);
  CHECK(ordinary >= 0 && !ttyname(ordinary) && errno == ENOTTY);
  CHECK(login_tty(ordinary) < 0 && errno == ENOTTY && !close(ordinary));

  sigset_t mask;
  sigemptyset(&mask);
  sigaddset(&mask, SIGUSR1);
  CHECK(!pthread_sigmask(SIG_SETMASK, &mask, NULL));
  CHECK(!pthread_atfork(prepare, parent, child));
  int result;
  if ((result = failed_session(NO_PROCESS, EAGAIN)) ||
      (result = failed_session(NO_SESSION, EACCES)) ||
      (result = failed_session(NO_DUP, EBUSY)) ||
      (result = failed_session(CHILD_EXIT, EIO))) return result;
  fault = INTERRUPT;
  if ((result = session())) return result;
  fault = NONE;
  for (int fd = 0; fd < 3; ++fd)
    if ((result = direct_login(fd))) return result;
  for (int closed = 0; closed < 8; ++closed) {
    pid_t pid = fork();
    CHECK(pid >= 0);
    if (!pid) {
      for (int i = 0; i < 3; ++i) if (closed & (1 << i)) close(i);
      _exit(session());
    }
    CHECK(waitpid(pid, &status, 0) == pid && WIFEXITED(status));
    if (WEXITSTATUS(status)) return WEXITSTATUS(status);
  }
  return 0;
}
