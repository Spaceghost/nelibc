#define _GNU_SOURCE
#include <pty.h>
#include <stdio.h>
#include <time.h>
#include <unistd.h>

#define OPEN_LOOPS 3000
#define NAME_LOOPS 20000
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
  int master, slave;
  if (openpty(&master, &slave, NULL, NULL, NULL)) return 3;
  char name[128];
  unsigned long sum = 0;
  unsigned long long start = now_ns();
  for (int i = 0; i < NAME_LOOPS; ++i) {
    if (ttyname_r(slave, name, sizeof name)) return 4;
    sum += (unsigned char)name[9];
  }
  unsigned long long elapsed = now_ns() - start;
  sink += sum;
  printf("%s,ttyname_r,%s,%.3f\n", argv[1], argv[2], (double)elapsed / NAME_LOOPS);
  close(slave);
  close(master);

  sum = 0;
  start = now_ns();
  for (int i = 0; i < OPEN_LOOPS; ++i) {
    if (openpty(&master, &slave, NULL, NULL, NULL)) return 5;
    sum += (unsigned long)(master + slave);
    close(slave);
    close(master);
  }
  elapsed = now_ns() - start;
  sink += sum;
  printf("%s,openpty,%s,%.3f\n", argv[1], argv[2], (double)elapsed / OPEN_LOOPS);
  return 0;
}
