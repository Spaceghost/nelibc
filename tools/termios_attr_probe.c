#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <termios.h>
#include <unistd.h>

static void report(const char *name, const struct termios *state, int result)
{
  unsigned int speeds[2] = {0, 0};
  memcpy(speeds, (const char *)state + 52, sizeof speeds);
  printf("%s,%d,%d,%u,%u,%u,%u,%u,%u\n", name, result, errno,
         (unsigned)cfgetispeed(state), (unsigned)cfgetospeed(state),
         state->c_iflag, state->c_cflag, speeds[0], speeds[1]);
}

int main(void)
{
  if (sizeof(struct termios) != 60) return 9;
  struct termios state;
  memset(&state, 0, sizeof state);
  state.c_cflag = B9600;
  report("initial", &state, 0);
  errno = 0;
  int rc = cfsetispeed(&state, 0);
  report("set-input-zero", &state, rc);
  errno = 0;
  rc = cfsetospeed(&state, B115200);
  report("set-output-115200", &state, rc);
  errno = 0;
  rc = cfsetspeed(&state, B57600);
  report("set-both-57600", &state, rc);
  errno = 0;
  rc = cfsetospeed(&state, 12345);
  report("set-output-invalid", &state, rc);
  errno = 0;
  rc = cfsetispeed(&state, 12345);
  report("set-input-invalid", &state, rc);
  errno = 0;
  rc = cfsetispeed(&state, B9600);
  report("set-input-9600", &state, rc);

  int master = posix_openpt(O_RDWR | O_NOCTTY);
  if (master < 0 || grantpt(master) || unlockpt(master)) return 1;
  char *name = ptsname(master);
  if (!name) return 2;
  int slave = open(name, O_RDWR | O_NOCTTY);
  if (slave < 0) return 3;
  memset(&state, 0xa5, sizeof state);
  errno = 0;
  rc = tcgetattr(slave, &state);
  report("get-pty", &state, rc);
  printf("cc-tail,%u,%u,%u\n", state.c_cc[19], state.c_cc[25], state.c_cc[31]);
  errno = 0;
  rc = tcsetattr(slave, TCSANOW, &state);
  report("set-pty", &state, rc);
  errno = 0;
  rc = tcsetattr(slave, 3, &state);
  report("set-invalid-action", &state, rc);
  if (close(slave) || close(master)) return 4;
  return 0;
}
