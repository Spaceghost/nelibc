#include <errno.h>
#include <fcntl.h>
#include <pty.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

int openpty(int *master, int *slave, char *name,
            const struct termios *term, const struct winsize *size)
{
  int first = posix_openpt(O_RDWR | O_NOCTTY);
  if (first == -1) return -1;
  int second = -1;
  if (grantpt(first) || unlockpt(first)) goto failed;

  char path[64];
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
  char link[64], target[4096];
  snprintf(link, sizeof link, "/proc/self/fd/%d", fd);
  ssize_t length = readlink(link, target, sizeof target);
  if (length < 0) return errno;
  if ((size_t)length >= sizeof target || (size_t)length >= size) return ERANGE;
  if (!length || target[0] != '/') return ENODEV;
  target[length] = 0;
  struct stat open_file, named_file;
  if (fstat(fd, &open_file) || stat(target, &named_file)) return errno;
  if (open_file.st_dev != named_file.st_dev || open_file.st_ino != named_file.st_ino)
    return ENODEV;
  memcpy(name, target, length + 1);
  return 0;
}
