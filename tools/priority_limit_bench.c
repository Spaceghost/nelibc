#define _GNU_SOURCE
#include <stdio.h>
#include <sys/resource.h>
#include <time.h>
#include <unistd.h>

#ifndef BENCH_COMPILER
#define BENCH_COMPILER "unspecified"
#endif
#ifndef BENCH_LIBC
#define BENCH_LIBC "unspecified"
#endif
#ifndef BENCH_IMPLEMENTATION
#define BENCH_IMPLEMENTATION "unspecified"
#endif

enum { SAMPLES = 7, REPEATS = 20000 };
static volatile long sink;

static double now(void)
{
  struct timespec stamp;
  if (clock_gettime(CLOCK_MONOTONIC, &stamp)) return 0;
  return (double)stamp.tv_sec + (double)stamp.tv_nsec / 1e9;
}

static double median(double samples[SAMPLES])
{
  for (int i = 1; i < SAMPLES; ++i) {
    double value = samples[i];
    int j = i;
    while (j && samples[j - 1] > value) {
      samples[j] = samples[j - 1];
      --j;
    }
    samples[j] = value;
  }
  return samples[SAMPLES / 2];
}

#define MEASURE(label, expression) do {                                        \
  double samples[SAMPLES];                                                     \
  long observed = (long)(expression);                                          \
  for (int sample = 0; sample < SAMPLES; ++sample) {                            \
    long total = 0;                                                            \
    double start = now();                                                       \
    for (int i = 0; i < REPEATS; ++i) total += (long)(expression);             \
    samples[sample] = (now() - start) * 1e9 / REPEATS;                         \
    sink ^= total;                                                              \
  }                                                                            \
  printf("%s,%s,%s,%s,%ld,%d,%.2f\n", BENCH_COMPILER, BENCH_LIBC,          \
         BENCH_IMPLEMENTATION, label, observed, REPEATS, median(samples));    \
} while (0)

int main(void)
{
  struct rlimit limits = {0, 0};
  int priority = getpriority(PRIO_PROCESS, 0);
  if (priority < -20 || priority > 19 ||
      prlimit(0, RLIMIT_NOFILE, NULL, &limits) != 0 || !limits.rlim_cur ||
      nice(0) != priority) return 1;
  printf("compiler,libc,implementation,function,observed,iterations,median_ns_per_call\n");
  MEASURE("getpriority_self", getpriority(PRIO_PROCESS, 0));
  MEASURE("nice_zero", nice(0));
  MEASURE("getrlimit_nofile", getrlimit(RLIMIT_NOFILE, &limits));
  MEASURE("prlimit_nofile", prlimit(0, RLIMIT_NOFILE, NULL, &limits));
  return 0;
}
