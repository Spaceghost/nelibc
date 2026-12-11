#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <pty.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>

int main(void)
{
  int master = -1, slave = -1;
  char name[128] = {0}, found[128] = {0};
  struct winsize requested = {.ws_row = 37, .ws_col = 101}, actual = {0};
  int result = openpty(&master, &slave, name, NULL, &requested);
  if (result) return 2;
  int slave_error = ttyname_r(slave, found, sizeof found);
  int window_error = ioctl(slave, TIOCGWINSZ, &actual);
  printf("openpty,success=%d,master_tty=%d,slave_tty=%d,name_prefix=%d,name_matches=%d,window=%d\n",
         result == 0, isatty(master) == 1, isatty(slave) == 1,
         strncmp(name, "/dev/pts/", 9) == 0,
         slave_error == 0 && strcmp(name, found) == 0,
         window_error == 0 && actual.ws_row == requested.ws_row &&
         actual.ws_col == requested.ws_col);

  char buffer[128] = "X";
  errno = 0;
  int error = ttyname_r(-1, buffer, sizeof buffer);
  printf("ttyname_invalid,return=%d,errno=%d,first=%d\n", error, errno, buffer[0]);

  int ordinary = open("/dev/null", O_RDONLY);
  if (ordinary < 0) return 3;
  buffer[0] = 'X';
  errno = 0;
  error = ttyname_r(ordinary, buffer, sizeof buffer);
  printf("ttyname_ordinary,return=%d,errno=%d,first=%d\n", error, errno, buffer[0]);
  close(ordinary);

  buffer[0] = 'X';
  errno = 0;
  error = ttyname_r(slave, buffer, 1);
  printf("ttyname_short,return=%d,errno=%d,first=%d\n", error, errno, buffer[0]);

  close(slave);
  close(master);
  return 0;
}
