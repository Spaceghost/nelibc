#define _GNU_SOURCE
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <termios.h>
#include <time.h>
#include <unistd.h>

/* Run each executable on the same pinned CPU and compare medians of its CSV. */
static volatile unsigned int sink;

static unsigned long long now_ns(void)
{
  struct timespec t;
  if (clock_gettime(CLOCK_MONOTONIC, &t) != 0) return 0;
  return (unsigned long long)t.tv_sec * 1000000000ull + (unsigned long long)t.tv_nsec;
}

int main(int argc, char **argv)
{
  if (argc != 2) return 2;
  int master = posix_openpt(O_RDWR | O_NOCTTY);
  if (master < 0 || grantpt(master) || unlockpt(master)) return 3;
  char *name = ptsname(master);
  if (!name) return 4;
  int slave = open(name, O_RDWR | O_NOCTTY);
  if (slave < 0) return 5;
  struct termios t;
  if (tcgetattr(slave, &t)) return 6;
  const int loops[] = {3000000, 3000000, 3000000, 3000000, 3000000, 100000, 100000};
  const char *names[] = {"cfgetispeed", "cfgetospeed", "cfsetispeed", "cfsetospeed", "cfsetspeed", "tcgetattr", "tcsetattr"};
  for (int kind = 0; kind < 7; kind++) {
    for (int sample = 0; sample < 5; sample++) {
      unsigned int sum = 0;
      unsigned long long start = now_ns();
      for (int i = 0; i < loops[kind]; i++) {
        switch (kind) {
        case 0: sum += cfgetispeed(&t); break;
        case 1: sum += cfgetospeed(&t); break;
        case 2: sum += (unsigned)cfsetispeed(&t, B9600); break;
        case 3: sum += (unsigned)cfsetospeed(&t, B9600); break;
        case 4: sum += (unsigned)cfsetspeed(&t, B9600); break;
        case 5: sum += (unsigned)tcgetattr(slave, &t); break;
        case 6: sum += (unsigned)tcsetattr(slave, TCSANOW, &t); break;
        }
      }
      unsigned long long elapsed = now_ns() - start;
      sink += sum;
      printf("%s,%s,%d,%.3f\n", argv[1], names[kind], sample + 1,
             (double)elapsed / (double)loops[kind]);
    }
  }
  if (close(slave) || close(master)) return 7;
  return 0;
}
