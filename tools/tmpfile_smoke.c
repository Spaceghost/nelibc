#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)

#ifdef NELIBC_TMPFILE_FAULTS
#include "nelibc_sys.h"

enum { NORMAL, UNSUPPORTED, DENIED, FULL, UNLINK_FAILED };
static int fault, anonymous, named, removed, opened;
long __real_nelibc_cancellable_sys6(unsigned long, unsigned long, unsigned long,
    unsigned long, unsigned long, unsigned long, unsigned long);
long __real_nelibc_sys3(unsigned long, unsigned long, unsigned long, unsigned long);

long __wrap_nelibc_cancellable_sys6(unsigned long op, unsigned long a, unsigned long b,
    unsigned long c, unsigned long d, unsigned long e, unsigned long f)
{
  if (fault && op == NELIBC_SYS_OPENAT) {
    if ((c & O_TMPFILE) == O_TMPFILE) {
      ++anonymous;
      return fault == FULL ? -EMFILE : -EOPNOTSUPP;
    }
    ++named;
    if (fault == DENIED || fault == FULL) return -EACCES;
    opened = __real_nelibc_cancellable_sys6(op, a, b, c, d, e, f);
    return opened;
  }
  return __real_nelibc_cancellable_sys6(op, a, b, c, d, e, f);
}

long __wrap_nelibc_sys3(unsigned long op, unsigned long a, unsigned long b, unsigned long c)
{
  if (fault && op == NELIBC_SYS_UNLINKAT) {
    ++removed;
    if (opened < 0) return -EPERM; /* Never remove an unowned path. */
    long rc = __real_nelibc_sys3(op, a, b, c);
    if (!rc && fault == UNLINK_FAILED) return -EIO;
    return rc;
  }
  return __real_nelibc_sys3(op, a, b, c);
}
#endif

static int roundtrip(void)
{
  mode_t mask = umask(0);
  FILE *file = tmpfile();
  umask(mask);
  CHECK(file);
  struct stat info;
  int fd = fileno(file);
  CHECK(fd >= 0 && !fstat(fd, &info));
  CHECK(S_ISREG(info.st_mode) && !info.st_nlink && (info.st_mode & 0777) == 0600);
  CHECK((fcntl(fd, F_GETFL) & O_ACCMODE) == O_RDWR);
  CHECK(fcntl(fd, F_GETFD) == FD_CLOEXEC);
  CHECK(fwrite("abc", 1, 3, file) == 3 && !fseek(file, 0, SEEK_SET));
  char bytes[3];
  CHECK(fread(bytes, 1, 3, file) == 3 && !memcmp(bytes, "abc", 3));
  CHECK(!fclose(file) && fcntl(fd, F_GETFD) == -1 && errno == EBADF);
  return 0;
}

int main(void)
{
  int rc = roundtrip();
  if (rc) return rc;
#ifdef NELIBC_TMPFILE_FAULTS
  for (int i = UNSUPPORTED; i <= UNLINK_FAILED; ++i) {
    fault = i;
    anonymous = named = removed = 0;
    opened = -1;
    if (i == UNSUPPORTED) {
      rc = roundtrip();
      if (rc) return rc;
    } else {
      errno = 0;
      CHECK(!tmpfile());
      CHECK(errno == (i == DENIED ? EACCES : i == FULL ? EMFILE : EIO));
    }
    CHECK(anonymous == 1 && named == (i != FULL));
    CHECK(removed == (i == UNSUPPORTED || i == UNLINK_FAILED));
    if (i == UNLINK_FAILED)
      CHECK(opened >= 0 && fcntl(opened, F_GETFD) == -1 && errno == EBADF);
    fault = NORMAL;
  }
#endif
  return 0;
}
