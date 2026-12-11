#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <sys/sysinfo.h>
#include <time.h>

#ifndef BENCH_COMPILER
#define BENCH_COMPILER "unspecified"
#endif
#ifndef BENCH_LIBC
#define BENCH_LIBC "unspecified"
#endif
#ifndef BENCH_IMPLEMENTATION
#define BENCH_IMPLEMENTATION "unspecified"
#endif

enum { SAMPLES = 7, REPEATS = 40000 };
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
  if (observed < 0) return 1;                                                  \
  for (int sample = 0; sample < SAMPLES; ++sample) {                            \
    long total = 0;                                                            \
    double start = now();                                                       \
    for (int i = 0; i < REPEATS; ++i) total += (long)(expression);             \
    samples[sample] = (now() - start) * 1e9 / REPEATS;                         \
    sink ^= total;                                                              \
  }                                                                            \
  printf("%s,%s,%s,%s,%ld,,%d,%.2f\n", BENCH_COMPILER, BENCH_LIBC,        \
         BENCH_IMPLEMENTATION, label, observed, REPEATS, median(samples));    \
} while (0)

int main(void)
{
  int (*volatile cpu_online)(void) = get_nprocs;
  int (*volatile cpu_configured)(void) = get_nprocs_conf;
  long (*volatile pages_total)(void) = get_phys_pages;
  long (*volatile pages_available)(void) = get_avphys_pages;
  int (*volatile load_average)(double *, int) = getloadavg;
  double loads[3] = {0, 0, 0};

  printf("compiler,libc,implementation,function,observed,load1,iterations,median_ns_per_call\n");
  MEASURE("get_nprocs", cpu_online());
  MEASURE("get_nprocs_conf", cpu_configured());
  MEASURE("get_phys_pages", pages_total());
  MEASURE("get_avphys_pages", pages_available());

  double samples[SAMPLES];
  int observed = load_average(loads, 3);
  if (observed != 3 || loads[0] < 0) return 1;
  double first_load = loads[0];
  for (int sample = 0; sample < SAMPLES; ++sample) {
    long total = 0;
    double start = now();
    for (int i = 0; i < REPEATS; ++i) total += load_average(loads, 3);
    samples[sample] = (now() - start) * 1e9 / REPEATS;
    sink ^= total;
  }
  printf("%s,%s,%s,getloadavg,%d,%.5f,%d,%.2f\n", BENCH_COMPILER,
         BENCH_LIBC, BENCH_IMPLEMENTATION, observed, first_load, REPEATS,
         median(samples));
  return 0;
}
