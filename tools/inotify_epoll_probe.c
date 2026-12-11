#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/epoll.h>
#include <sys/inotify.h>
#include <unistd.h>

static void report(const char *name, int result)
{
  printf("%s,%d,%d\n", name, result, errno);
}

int main(void)
{
  errno = 0;
  report("epoll-size-zero", epoll_create(0));
  errno = 0;
  report("epoll-size-negative", epoll_create(-1));
  errno = 0;
  int epoll = epoll_create(1);
  report("epoll-create", epoll < 0 ? -1 : 0);
  if (epoll < 0) return 1;
  int fd_flags = fcntl(epoll, F_GETFD);
  if (fd_flags < 0) return 2;
  printf("epoll-cloexec,%d\n", !!(fd_flags & FD_CLOEXEC));
  if (close(epoll)) return 3;

  errno = 0;
  report("inotify-flags-invalid", inotify_init1(0x40000000));
  errno = 0;
  int plain = inotify_init();
  report("inotify-init", plain < 0 ? -1 : 0);
  if (plain < 0) return 4;
  printf("inotify-plain-flags,%d,%d\n",
         !!(fcntl(plain, F_GETFD) & FD_CLOEXEC),
         !!(fcntl(plain, F_GETFL) & O_NONBLOCK));
  if (close(plain)) return 5;

  errno = 0;
  int fd = inotify_init1(IN_CLOEXEC | IN_NONBLOCK);
  report("inotify-init1", fd < 0 ? -1 : 0);
  if (fd < 0) return 6;
  printf("inotify-new-flags,%d,%d\n",
         !!(fcntl(fd, F_GETFD) & FD_CLOEXEC),
         !!(fcntl(fd, F_GETFL) & O_NONBLOCK));
  errno = 0;
  report("inotify-watch-bad-fd", inotify_add_watch(-1, "/", IN_MODIFY));
  errno = 0;
  report("inotify-remove-bad-watch", inotify_rm_watch(fd, -1));

  const char *scratch = getenv("TMPDIR");
  if (!scratch) scratch = "/tmp";
  char path[512];
  if (snprintf(path, sizeof path, "%s/inotify-epoll-XXXXXX", scratch) >= (int)sizeof path)
    return 7;
  int file = mkstemp(path);
  if (file < 0) return 8;
  errno = 0;
  int watch = inotify_add_watch(fd, path, IN_MODIFY);
  report("inotify-add-watch", watch < 0 ? -1 : 0);
  if (watch < 0 || write(file, "x", 1) != 1) return 9;
  struct pollfd ready = {fd, POLLIN, 0};
  if (poll(&ready, 1, 1000) != 1) return 10;
  unsigned char bytes[sizeof(struct inotify_event) + 32];
  ssize_t length = read(fd, bytes, sizeof bytes);
  if (length < (ssize_t)sizeof(struct inotify_event)) return 11;
  struct inotify_event event;
  memcpy(&event, bytes, sizeof event);
  printf("inotify-modify-event,%d,%u,%u\n", event.wd == watch,
         event.mask, event.len);
  errno = 0;
  report("inotify-remove-watch", inotify_rm_watch(fd, watch));
  if (poll(&ready, 1, 1000) != 1) return 12;
  length = read(fd, bytes, sizeof bytes);
  if (length < (ssize_t)sizeof(struct inotify_event)) return 13;
  memcpy(&event, bytes, sizeof event);
  printf("inotify-ignored-event,%d,%u,%u\n", event.wd == watch,
         event.mask, event.len);
  if (close(file) || close(fd) || unlink(path)) return 14;
  return 0;
}
