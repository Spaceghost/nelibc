#define _GNU_SOURCE
#include <net/if.h>
#include <stdio.h>
#include <time.h>

#define BATCH 100
#define ROUNDS 20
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
  struct if_nameindex *lists[BATCH];
  unsigned long long get_elapsed = 0, free_elapsed = 0;
  unsigned long count = 0;
  for (int round = 0; round < ROUNDS; ++round) {
    unsigned long long start = now_ns();
    for (int i = 0; i < BATCH; ++i) {
      lists[i] = if_nameindex();
      if (!lists[i]) return 3;
      count += lists[i][0].if_index != 0;
    }
    unsigned long long middle = now_ns();
    for (int i = 0; i < BATCH; ++i) if_freenameindex(lists[i]);
    unsigned long long end = now_ns();
    get_elapsed += middle - start;
    free_elapsed += end - middle;
  }
  sink += count;
  printf("%s,if_nameindex,%s,%.3f\n", argv[1], argv[2],
         (double)get_elapsed / (BATCH * ROUNDS));
  printf("%s,if_freenameindex,%s,%.3f\n", argv[1], argv[2],
         (double)free_elapsed / (BATCH * ROUNDS));
  return 0;
}
