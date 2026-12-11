#define _GNU_SOURCE
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <time.h>
#include <unistd.h>

#define LOOPS 50000
static volatile unsigned long sink;

static unsigned long long now_ns(void)
{
  struct timespec t;
  if (clock_gettime(CLOCK_MONOTONIC, &t)) return 0;
  return (unsigned long long)t.tv_sec * 1000000000ull + (unsigned long long)t.tv_nsec;
}

int main(int argc, char **argv)
{
  if (argc != 3) return 2;
  const char *cases[] = {"posix_openpt", "grantpt", "unlockpt", "ptsname_r", "ptsname"};
  int master = posix_openpt(O_RDWR | O_NOCTTY);
  if (master < 0 || grantpt(master) || unlockpt(master)) return 3;
  char buffer[64];
  for (int kind = 0; kind < 5; ++kind) {
    unsigned long sum = 0;
    unsigned long long start = now_ns();
    for (int i = 0; i < LOOPS; ++i) {
      if (kind == 0) {
        int fd = posix_openpt(O_RDWR | O_NOCTTY);
        if (fd < 0) return 4;
        sum += fd;
        close(fd);
      } else if (kind == 1) {
        if (grantpt(master)) return 5;
        ++sum;
      } else if (kind == 2) {
        if (unlockpt(master)) return 6;
        ++sum;
      } else if (kind == 3) {
        if (ptsname_r(master, buffer, sizeof buffer)) return 7;
        sum += (unsigned char)buffer[9];
      } else {
        char *name = ptsname(master);
        if (!name) return 8;
        sum += (unsigned char)name[9];
      }
    }
    unsigned long long elapsed = now_ns() - start;
    sink += sum;
    printf("%s,%s,%s,%.3f\n", argv[1], cases[kind], argv[2],
           (double)elapsed / LOOPS);
  }
  close(master);
  return 0;
}
