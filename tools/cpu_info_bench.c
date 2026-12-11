#define _GNU_SOURCE
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/sysinfo.h>
#include <time.h>

#define LOOPS 100000
static volatile unsigned long sink;

static unsigned long long now_ns(void)
{
  struct timespec t;
  if (clock_gettime(CLOCK_MONOTONIC, &t)) return 0;
  return (unsigned long long)t.tv_sec * 1000000000ull + (unsigned long long)t.tv_nsec;
}

int main(int argc, char **argv)
{
  if (argc != 2) return 2;
  const char *names[] = {"get_nprocs", "get_nprocs_conf", "get_phys_pages",
                         "get_avphys_pages", "getloadavg", "sched_getcpu"};
  for (int kind = 0; kind < 6; kind++) {
    for (int sample = 0; sample < 5; sample++) {
      unsigned long sum = 0;
      unsigned long long start = now_ns();
      for (int i = 0; i < LOOPS; i++) {
        double loads[3];
        long value;
        switch (kind) {
        case 0: value = get_nprocs(); break;
        case 1: value = get_nprocs_conf(); break;
        case 2: value = get_phys_pages(); break;
        case 3: value = get_avphys_pages(); break;
        case 4: value = getloadavg(loads, 3); break;
        default: value = sched_getcpu(); break;
        }
        if (value < 0) return 3;
        sum += (unsigned long)value;
        if (kind == 4) sum += (unsigned long)loads[0];
      }
      unsigned long long elapsed = now_ns() - start;
      sink += sum;
      printf("%s,%s,%d,%.3f\n", argv[1], names[kind], sample + 1,
             (double)elapsed / LOOPS);
    }
  }
  return 0;
}
