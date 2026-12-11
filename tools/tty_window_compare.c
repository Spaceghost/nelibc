#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

static int get_window(int fd, struct winsize *window)
{
#ifdef NELIBC_WINDOW_API
  return tcgetwinsize(fd, window);
#else
  return ioctl(fd, TIOCGWINSZ, window);
#endif
}

static int set_window(int fd, const struct winsize *window)
{
#ifdef NELIBC_WINDOW_API
  return tcsetwinsize(fd, window);
#else
  return ioctl(fd, TIOCSWINSZ, window);
#endif
}

static void report(const char *name, int result)
{
  printf("%s,%d,%d\n", name, result, errno);
}

int main(void)
{
  struct winsize window = {37, 113, 2, 3};
  errno = 0;
  report("get-window-invalid", get_window(-1, &window));
  errno = 0;
  report("set-window-invalid", set_window(-1, &window));
  errno = 0;
  report("get-pgrp-invalid", tcgetpgrp(-1));
  errno = 0;
  report("set-pgrp-invalid", tcsetpgrp(-1, getpgrp()));

  int master = posix_openpt(O_RDWR | O_NOCTTY);
  if (master < 0 || grantpt(master) || unlockpt(master)) return 1;
  char *name = ptsname(master);
  if (!name) return 2;
  int slave = open(name, O_RDWR | O_NOCTTY);
  if (slave < 0) return 3;
  errno = 0;
  report("set-window-pty", set_window(master, &window));
  struct winsize found = {0, 0, 0, 0};
  errno = 0;
  int got = get_window(slave, &found);
  printf("get-window-pty,%d,%d,%u,%u,%u,%u\n", got, errno, found.ws_row,
         found.ws_col, found.ws_xpixel, found.ws_ypixel);
  errno = 0;
  report("get-pgrp-no-ctty", tcgetpgrp(slave));
  errno = 0;
  report("set-pgrp-no-ctty", tcsetpgrp(slave, getpgrp()));

  fflush(stdout);
  pid_t child = fork();
  if (child < 0) return 4;
  if (child == 0) {
    if (setsid() < 0) _exit(5);
    int ctty = open(name, O_RDWR);
    if (ctty < 0 || ioctl(ctty, TIOCSCTTY, 0) != 0) _exit(6);
    pid_t group = getpgrp();
    int before = tcgetpgrp(ctty) == group;
    int changed = tcsetpgrp(ctty, group);
    int after = tcgetpgrp(ctty) == group;
    printf("pgrp-ctty,%d,%d,%d\n", before, changed, after);
    fflush(stdout);
    _exit(before && changed == 0 && after ? 0 : 7);
  }
  int status = 0;
  if (waitpid(child, &status, 0) != child || !WIFEXITED(status) || WEXITSTATUS(status))
    return 8;
  return close(slave) || close(master);
}
