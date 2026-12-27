#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <pty.h>
#include <signal.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>
#include <utmp.h>

enum { PTY_PATH_SIZE = 64 };

int openpty(int *master, int *slave, char *name,
            const struct termios *term, const struct winsize *size)
{
  int first = posix_openpt(O_RDWR | O_NOCTTY);
  if (first == -1) return -1;
  int second = -1;
  if (grantpt(first) || unlockpt(first)) goto failed;

  char path[PTY_PATH_SIZE];
  if (name) {
    int error = ptsname_r(first, path, sizeof path);
    if (error) {
      errno = error;
      goto failed;
    }
  }

#ifdef TIOCGPTPEER
  second = ioctl(first, TIOCGPTPEER, O_RDWR | O_NOCTTY);
  if (second < 0 && errno != ENOTTY && errno != EINVAL) goto failed;
#endif
  if (second < 0) {
    if (!name) {
      int error = ptsname_r(first, path, sizeof path);
      if (error) {
        errno = error;
        goto failed;
      }
    }
    second = open(path, O_RDWR | O_NOCTTY | O_NOFOLLOW);
    if (second < 0) goto failed;
  }
  if (term && tcsetattr(second, TCSANOW, term)) goto failed;
  if (size && ioctl(second, TIOCSWINSZ, size)) goto failed;
  if (name) strcpy(name, path);
  *master = first;
  *slave = second;
  return 0;

failed:
  ;
  int error = errno;
  if (second >= 0) close(second);
  close(first);
  errno = error;
  return -1;
}

int ttyname_r(int fd, char *name, size_t size)
{
  if (!isatty(fd)) return errno;
  char link[32], target[4096], digits[12];
  const char prefix[] = "/proc/self/fd/";
  size_t used = sizeof prefix - 1, count = 0;
  unsigned int value = (unsigned int)fd;
  memcpy(link, prefix, used);
  do {
    digits[count++] = (char)('0' + value % 10);
    value /= 10;
  } while (value);
  while (count) link[used++] = digits[--count];
  link[used] = 0;
  ssize_t length = readlink(link, target, sizeof target);
  if (length < 0) return errno;
  if ((size_t)length >= sizeof target) {
#ifdef NELIBC_GLIBC_PTY_BRIDGE
    errno = ERANGE;
#endif
    return ERANGE;
  }
  if ((size_t)length >= size) {
#ifdef NELIBC_GLIBC_PTY_BRIDGE
    errno = ERANGE;
#else
    /* musl exposes the readlink prefix when the caller's buffer is short. */
    if (name && size) memcpy(name, target, size);
#endif
    return ERANGE;
  }
  if (!length || target[0] != '/') return ENODEV;
  target[length] = 0;
  struct stat open_file, named_file;
  if (fstat(fd, &open_file) || stat(target, &named_file)) return errno;
  if (open_file.st_dev != named_file.st_dev || open_file.st_ino != named_file.st_ino)
    return ENODEV;
  memcpy(name, target, length + 1);
  return 0;
}

char *ttyname(int fd)
{
  static char path[4096];
  int error = ttyname_r(fd, path, sizeof path);
  if (!error) return path;
  errno = error;
  return NULL;
}

int login_tty(int fd)
{
  if (!isatty(fd)) return -1;
  if (setsid() < 0 && (errno != EPERM || getsid(0) != getpid())) return -1;
  if (ioctl(fd, TIOCSCTTY, 0UL) < 0) return -1;
  for (int target = 0; target <= STDERR_FILENO; ++target) {
    /* dup2(fd, fd) would leave FD_CLOEXEC set. */
    int result;
    do {
      result = fd == target ? fcntl(fd, F_SETFD, 0) : dup2(fd, target);
    } while (result < 0 && errno == EINTR);
    if (result < 0) return -1;
  }
  if (fd > STDERR_FILENO) close(fd);
  return 0;
}

/* Report setup failures before handing a PID or master to the caller.
 * A single int is atomic on the blocking pipe. EOF without a report means
 * the child died before it could finish setting up the terminal. */
static pid_t start_session(int master, int slave)
{
  int status[2];
  if (pipe2(status, O_CLOEXEC)) return -1;
  if (status[1] <= STDERR_FILENO) {
    int safe = fcntl(status[1], F_DUPFD_CLOEXEC, STDERR_FILENO + 1);
    if (safe < 0) goto failed;
    close(status[1]);
    status[1] = safe;
  }

  pid_t pid = fork();
  if (pid < 0) goto failed;
  int error;
  ssize_t n;
  if (!pid) {
    close(status[0]);
    close(master);
    error = login_tty(slave) ? errno : 0;
    do n = write(status[1], &error, sizeof error);
    while (n < 0 && errno == EINTR);
    close(status[1]);
    if (error || n != sizeof error) _exit(127);
    return 0;
  }

  close(status[1]);
  do n = read(status[0], &error, sizeof error);
  while (n < 0 && errno == EINTR);
  if (n != sizeof error) error = n < 0 ? errno : EIO;
  close(status[0]);
  if (!error) return pid;

  while (waitpid(pid, NULL, 0) < 0 && errno == EINTR) {}
  errno = error;
  return -1;

failed:
  error = errno;
  close(status[0]);
  close(status[1]);
  errno = error;
  return -1;
}

pid_t forkpty(int *master, char *name, const struct termios *term,
              const struct winsize *size)
{
  char path[PTY_PATH_SIZE];
  int first, second, state;
  sigset_t all, previous;
  pid_t pid = -1;
  pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &state);
  sigfillset(&all);
  int error = pthread_sigmask(SIG_BLOCK, &all, &previous);
  if (error) goto done;
  if (openpty(&first, &second, name ? path : NULL, term, size)) {
    error = errno;
  } else {
    pid = start_session(first, second);
    if (pid < 0) {
      error = errno;
      close(first);
    }
    if (pid != 0) close(second);
    if (pid > 0) *master = first;
    if (pid >= 0 && name) strcpy(name, path);
  }
  pthread_sigmask(SIG_SETMASK, &previous, NULL);
done:
  pthread_setcancelstate(state, NULL);
  if (error) errno = error;
  return pid;
}
