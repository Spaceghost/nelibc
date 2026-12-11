#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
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

enum { SAMPLES = 7, REPEATS = 500000 };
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
  printf("%s,%s,%s,%s,%ld,%d,%.2f\n", BENCH_COMPILER, BENCH_LIBC,           \
         BENCH_IMPLEMENTATION, label, observed, REPEATS, median(samples));    \
} while (0)

int main(void)
{
  long (*volatile decode)(const char *) = a64l;
  char *(*volatile encode)(long) = l64a;
  if (decode("/") != 1 ||
      decode(encode(0x12345678L)) != 0x12345678L) return 1;
  printf("compiler,libc,implementation,function,observed,iterations,median_ns_per_call\n");
  MEASURE("a64l_one_digit", decode("a"));
  MEASURE("a64l_six_digits", decode("zzzzzz"));
  MEASURE("l64a_one_digit", encode(1)[0]);
  MEASURE("l64a_six_digits", encode(-1)[0]);
  return 0;
}
