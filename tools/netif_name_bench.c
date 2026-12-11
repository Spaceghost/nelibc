#define _GNU_SOURCE
#include <net/if.h>
#include <stdio.h>
#include <time.h>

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
  unsigned int index = if_nametoindex("lo");
  if (!index) return 3;
  char name[IF_NAMESIZE];
  unsigned long sum = 0;
  unsigned long long start = now_ns();
  for (int i = 0; i < LOOPS; ++i) sum += if_nametoindex("lo");
  unsigned long long elapsed = now_ns() - start;
  sink += sum;
  printf("%s,nametoindex,%s,%.3f\n", argv[1], argv[2], (double)elapsed / LOOPS);

  sum = 0;
  start = now_ns();
  for (int i = 0; i < LOOPS; ++i) {
    if (if_indextoname(index, name) != name) return 4;
    sum += (unsigned char)name[0];
  }
  elapsed = now_ns() - start;
  sink += sum;
  printf("%s,indextoname,%s,%.3f\n", argv[1], argv[2], (double)elapsed / LOOPS);
  return 0;
}
