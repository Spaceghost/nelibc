#define _GNU_SOURCE
#include <err.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <signal.h>
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/socket.h>
#include <sys/syslog.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <syslog.h>
#include <unistd.h>

#define CHECK(expr) do { if (!(expr)) { \
  printf("diagnostics line %d: %s (errno %d)\n", __LINE__, #expr, errno); \
  return 1; \
} } while (0)

/* Redirect only the logger's destination. The descriptor, send and receive
 * paths use real sockets in the Linux abstract namespace. No test message
 * should ever reach the machine's /dev/log or its console. */
static struct sockaddr_un destination;
static socklen_t dest_size;
static int connections, last_fd = -1, offline, require_stream, console_fd = -1;
static int bad_destination, interrupt_send, fail_send, split_send;

int __real_connect(int, const struct sockaddr *, socklen_t);
int __wrap_connect(int fd, const struct sockaddr *sa, socklen_t length)
{
  const struct sockaddr_un *path = (const struct sockaddr_un *)sa;
  if (length < offsetof(struct sockaddr_un, sun_path) + sizeof "/dev/log" ||
      sa->sa_family != AF_UNIX || strcmp(path->sun_path, "/dev/log") ||
      fd < 3 || !(fcntl(fd, F_GETFD) & FD_CLOEXEC)) {
    bad_destination = 1;
    errno = EINVAL;
    return -1;
  }
  connections++;
  last_fd = fd;
  if (offline) { errno = ENOENT; return -1; }
  if (require_stream) {
    require_stream = 0;
    errno = EPROTOTYPE;
    return -1;
  }
  return __real_connect(fd, (const struct sockaddr *)&destination, dest_size);
}

ssize_t __real_send(int, const void *, size_t, int);
ssize_t __wrap_send(int fd, const void *buf, size_t size, int flags)
{
  if (!(flags & MSG_NOSIGNAL)) bad_destination = 1;
  if (interrupt_send) { interrupt_send = 0; errno = EINTR; return -1; }
  if (fail_send) { fail_send = 0; errno = ECONNREFUSED; return -1; }
  if (split_send && size > 4) { split_send = 0; size = 4; }
  return __real_send(fd, buf, size, flags);
}

int __real_open(const char *, int, ...);
int __wrap_open(const char *path, int flags, ...)
{
  if (!strcmp(path, "/dev/console")) {
    if (!(flags & O_NOCTTY) || !(flags & O_CLOEXEC)) bad_destination = 1;
    return dup(console_fd);
  }
  mode_t mode = 0;
  if (flags & O_CREAT) {
    va_list args;
    va_start(args, flags);
    mode = va_arg(args, mode_t);
    va_end(args);
  }
  return __real_open(path, flags, mode);
}

static int listener(int kind)
{
  int fd = socket(AF_UNIX, kind | SOCK_CLOEXEC, 0);
  memset(&destination, 0, sizeof destination);
  destination.sun_family = AF_UNIX;
  dest_size = sizeof destination;
  if (fd < 0 || bind(fd, (struct sockaddr *)&destination, sizeof(sa_family_t)) ||
      getsockname(fd, (struct sockaddr *)&destination, &dest_size) ||
      (kind == SOCK_STREAM && listen(fd, 2))) return -1;
  return fd;
}

static int capture(int pair[2])
{
  int old = dup(2);
  if (old < 0 || pipe(pair) || dup2(pair[1], 2) != 2 || close(pair[1]))
    return -1;
  return old;
}

static int expect_text(int fd, const char *text)
{
  char buf[8192];
  ssize_t length = read(fd, buf, sizeof buf);
  CHECK(length >= 0 && (size_t)length == strlen(text));
  CHECK(!memcmp(buf, text, length));
  CHECK(!read(fd, buf, 1));
  return close(fd);
}

static int expect_record(int fd, int priority, const char *text, int stream)
{
  char buf[8192], pri[16];
  int len = snprintf(pri, sizeof pri, "<%d>", priority);
  size_t size = len + 16 + strlen(text) + stream;
  CHECK(size <= sizeof buf);
  ssize_t n = recv(fd, buf, stream ? size : sizeof buf, stream ? MSG_WAITALL : 0);
  CHECK(n == (ssize_t)size && !memcmp(buf, pri, len));
  const char *stamp = buf + len;
  CHECK(stamp[3] == ' ' && stamp[6] == ' ' && stamp[9] == ':' &&
        stamp[12] == ':' && stamp[15] == ' ');
  CHECK(!memcmp(stamp + 16, text, strlen(text) + stream));
  return 0;
}

static void from_list(int which, const char *format, ...)
{
  va_list args;
  va_start(args, format);
  switch (which) {
    case 0: vwarn(format, args); break;
    case 1: vwarnx(format, args); break;
    case 2: verr(32, format, args);
    case 3: verrx(33, format, args);
    default: vsyslog(LOG_NOTICE, format, args); break;
  }
  va_end(args);
}

static void on_exit_marker(void) { (void)write(2, "done\n", 5); }

static int warnings(const char *name)
{
  char expected[2048];
  int pipefd[2], old = capture(pipefd);
  CHECK(old >= 0);
  flockfile(stderr);
  errno = ENOENT;
  warn("missing %s", "item");
  warn(NULL);
  warnx("progress %d%%", 20);
  from_list(0, "value %d", 17);
  from_list(1, "literal %%m, %m, %d", 8);
  CHECK(errno == ENOENT);
  funlockfile(stderr);
  CHECK(dup2(old, 2) == 2 && !close(old));
  const char *reason = strerror(ENOENT);
  snprintf(expected, sizeof expected,
      "%s: missing item: %s\n%s: %s\n%s: progress 20%%\n"
      "%s: value 17: %s\n%s: literal %%m, %s, 8\n",
      name, reason, name, reason, name, name, reason, name, reason);
  CHECK(!expect_text(pipefd[0], expected));
  for (int which = 0; which < 4; ++which) {
    CHECK(!pipe(pipefd));
    pid_t child = fork();
    CHECK(child >= 0);
    if (!child) {
      if (close(pipefd[0]) || dup2(pipefd[1], 2) != 2 || close(pipefd[1]) ||
          atexit(on_exit_marker)) _exit(120);
      errno = ENOENT;
      if (which == 0) err(30, "exit %d", which);
      if (which == 1) errx(31, "exit %d", which);
      from_list(which, "exit %d", which);
      _exit(121);
    }
    int status;
    CHECK(!close(pipefd[1]) && waitpid(child, &status, 0) == child);
    CHECK(WIFEXITED(status) && WEXITSTATUS(status) == which + 30);
    snprintf(expected, sizeof expected, "%s: exit %d%s%s\ndone\n",
             name, which, which & 1 ? "" : ": ", which & 1 ? "" : reason);
    CHECK(!expect_text(pipefd[0], expected));
  }
  return 0;
}

/* A precision-bounded %s may end exactly at the last accessible byte. */
static int formatted_strings(void)
{
  char result[128], expected[128];
  size_t page = getpagesize();
  char *base = mmap(NULL, 2 * page, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
  CHECK(base != MAP_FAILED && !mprotect(base, page, PROT_READ | PROT_WRITE));
  memcpy(base + page - 3, "end", 3);
  errno = ENOENT;
  int length = snprintf(result, sizeof result, "%.*s%.*s[%8.4m] %d",
                        3, base + page - 3, 0, base + page, 42);
  CHECK(length == snprintf(expected, sizeof expected, "end[%8.4s] 42", strerror(ENOENT)));
  CHECK(!strcmp(result, expected));
  CHECK(!munmap(base, 2 * page));
  return 0;
}

static void *log_thread(void *unused)
{
  (void)unused;
  errno = ERANGE;
  syslog(LOG_INFO, "worker %d", 7);
  return errno == ERANGE ? NULL : (void *)1;
}

static int datagrams(const char *name)
{
  int receiver = listener(SOCK_DGRAM);
  CHECK(receiver >= 0);
  int initial = setlogmask(LOG_UPTO(LOG_NOTICE));
  CHECK(initial == 255 && setlogmask(0) == LOG_UPTO(LOG_NOTICE));
  int touched = 100;
  openlog("worker", LOG_ODELAY | LOG_PID | LOG_PERROR, LOG_LOCAL4);
  syslog(LOG_DEBUG, "%n", &touched);
  CHECK(!connections && touched == 100);
  int pair[2], old = capture(pair);
  CHECK(old >= 0);
  errno = EACCES;
  from_list(4, "%s %m %d", "read", 5);
  CHECK(errno == EACCES && connections == 1);
  CHECK(dup2(old, 2) == 2 && !close(old));
  char expected[6000];
  int n = snprintf(expected, sizeof expected, "worker[%d]: read %s 5", getpid(), strerror(EACCES));
  CHECK(!expect_record(receiver, LOG_LOCAL4 | LOG_NOTICE, expected, 0));
  strcpy(expected + n, "\n");
  CHECK(!expect_text(pair[0], expected));
  int previous_fd = last_fd;
  closelog();
  CHECK(fcntl(previous_fd, F_GETFD) == -1 && errno == EBADF);
  CHECK(setlogmask(initial) == LOG_UPTO(LOG_NOTICE));

  openlog(NULL, LOG_NDELAY, LOG_USER);
  CHECK(connections == 2);
  interrupt_send = fail_send = 1;
  errno = EIO;
  syslog(LOG_MAIL | LOG_ERR, "again");
  CHECK(errno == EIO && !interrupt_send && !fail_send && connections == 3);
  snprintf(expected, sizeof expected, "%s: again", name);
  CHECK(!expect_record(receiver, LOG_MAIL | LOG_ERR, expected, 0));

  char large[4000];
  memset(large, 'a', sizeof large - 1);
  large[sizeof large - 1] = 0;
  openlog("large", 0, LOG_DAEMON);
  errno = EINVAL;
  syslog(LOG_WARNING, "%s / %m %d", large, 23);
  CHECK(errno == EINVAL);
  snprintf(expected, sizeof expected, "large: %s / %s 23", large, strerror(EINVAL));
  CHECK(!expect_record(receiver, LOG_DAEMON | LOG_WARNING, expected, 0));
  openlog(large, 0, LOG_USER);
  syslog(LOG_WARNING, "%s", "long tag");
  snprintf(expected, sizeof expected, "%s: long tag", large);
  CHECK(!expect_record(receiver, LOG_USER | LOG_WARNING, expected, 0));

  openlog("thread", 0, LOG_LOCAL1);
  pthread_t threads[4];
  for (int i = 0; i < 4; i++)
    CHECK(!pthread_create(&threads[i], NULL, log_thread, NULL));
  for (int i = 0; i < 4; i++) {
    void *result;
    CHECK(!pthread_join(threads[i], &result) && !result);
    CHECK(!expect_record(receiver, LOG_LOCAL1 | LOG_INFO, "thread: worker 7", 0));
  }
  openlog("fork", LOG_PID, LOG_MAIL);
  pid_t child = fork();
  CHECK(child >= 0);
  if (!child) {
    syslog(LOG_INFO, "child");
    closelog();
    _exit(0);
  }
  int status;
  CHECK(waitpid(child, &status, 0) == child && status == 0);
  snprintf(expected, sizeof expected, "fork[%d]: child", child);
  CHECK(!expect_record(receiver, LOG_MAIL | LOG_INFO, expected, 0));
  syslog(LOG_INFO, "parent");
  snprintf(expected, sizeof expected, "fork[%d]: parent", getpid());
  CHECK(!expect_record(receiver, LOG_MAIL | LOG_INFO, expected, 0));
  closelog();
  CHECK(recv(receiver, expected, 1, MSG_DONTWAIT) == -1 && errno == EAGAIN);
  return close(receiver);
}

static int stream_and_console(void)
{
  int server = listener(SOCK_STREAM);
  CHECK(server >= 0);
  require_stream = 1;
  openlog("stream", LOG_NDELAY, LOG_LOCAL7);
  CHECK(!require_stream);
  int peer = accept(server, NULL, NULL);
  CHECK(peer >= 0);
  split_send = 1;
  syslog(LOG_ERR, "partial");
  syslog(LOG_NOTICE, "second");
  CHECK(!split_send);
  CHECK(!expect_record(peer, LOG_LOCAL7 | LOG_ERR, "stream: partial", 1));
  CHECK(!expect_record(peer, LOG_LOCAL7 | LOG_NOTICE, "stream: second", 1));
  closelog();
  CHECK(!close(peer) && !close(server));

  int console[2], pair[2], old = capture(pair);
  CHECK(old >= 0 && !pipe(console));
  offline = 1;
  console_fd = console[1];
  errno = EIO;
  openlog("offline", LOG_CONS | LOG_PERROR, LOG_DAEMON);
  syslog(LOG_ALERT, "failed %d\n", 9);
  closelog();
  CHECK(errno == EIO);
  CHECK(dup2(old, 2) == 2 && !close(old) && !close(console_fd));
  CHECK(!expect_text(pair[0], "offline: failed 9\n"));
  CHECK(!expect_text(console[0], "offline: failed 9\r\n"));
  return 0;
}

int main(int argc, char **argv)
{
  alarm(30);
  CHECK(argc > 0 && program_invocation_name == argv[0]);
  const char *name = strrchr(argv[0], '/');
  name = name ? name + 1 : argv[0];
  CHECK(!strcmp(name, program_invocation_short_name));
  CHECK(LOG_PRI(LOG_LOCAL3 | LOG_ERR) == LOG_ERR && LOG_FAC(LOG_LOCAL3 | LOG_ERR) == 19);
  CHECK(!formatted_strings());
  CHECK(!warnings(name));
  CHECK(!datagrams(name));
  CHECK(!stream_and_console());
  CHECK(!bad_destination);
  alarm(0);
  return 0;
}
