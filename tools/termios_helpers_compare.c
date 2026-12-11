#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>

static void report_error(const char *name, int result)
{
  printf("%s,%d,%d\n", name, result, errno);
}

int main(void)
{
  struct termios raw;
  memset(&raw, 0xff, sizeof raw);
  cfmakeraw(&raw);
  printf("raw,%u,%u,%u,%u,%u,%u\n", raw.c_iflag, raw.c_oflag,
         raw.c_cflag, raw.c_lflag, raw.c_cc[VMIN], raw.c_cc[VTIME]);

  errno = 0;
  report_error("flow-invalid", tcflow(-1, TCOON));
  errno = 0;
  report_error("flush-invalid", tcflush(-1, TCIOFLUSH));
  errno = 0;
  report_error("break-invalid", tcsendbreak(-1, 0));
  errno = 0;
  report_error("sid-invalid", tcgetsid(-1));

  int master = posix_openpt(O_RDWR | O_NOCTTY);
  if (master < 0 || grantpt(master) || unlockpt(master)) return 1;
  char *name = ptsname(master);
  if (!name) return 1;
  int slave = open(name, O_RDWR | O_NOCTTY);
  if (slave < 0) return 1;
  errno = 0;
  report_error("flow-pty", tcflow(slave, TCOON));
  errno = 0;
  report_error("flush-pty", tcflush(slave, TCIOFLUSH));
  errno = 0;
  report_error("break-pty", tcsendbreak(slave, 0));
  errno = 0;
  report_error("sid-pty", tcgetsid(slave));
  return close(slave) || close(master);
}
