#ifndef NELIBC_PROFILE_BENCH_H
#define NELIBC_PROFILE_BENCH_H

#include <stdio.h>
#include <time.h>

/* Raw checked samples consumed by profile_shootout.py. */
static unsigned long long now_ns(void)
{
  struct timespec t;
  if (clock_gettime(CLOCK_MONOTONIC, &t)) return 0;
  return (unsigned long long)t.tv_sec * 1000000000 + t.tv_nsec;
}

#define MEASURE(name, count, call, expected) do {                             \
  unsigned long long sum = 0, start = now_ns();                              \
  for (int i = 0; i < (count); ++i) sum += (call);                          \
  unsigned long long end = now_ns();                                         \
  if (!start || end <= start || sum != (unsigned long long)(count) * (expected)) \
    return __LINE__;                                                        \
  printf("%s,%d,%llu,%llu\n", name, count, end - start, sum);               \
} while (0)

#define SAMPLE(name, count, test) MEASURE(name, count, !!(test), 1)

#endif
