#define _GNU_SOURCE
#include <errno.h>
#include <stdio.h>
#include <string.h>
#include <termios.h>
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

enum { SAMPLES = 7, REPEATS = 100000 };
static volatile long sink;
static struct termios state;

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

static int raw_case(void)
{
  cfmakeraw(&state);
  return (int)state.c_cc[VMIN];
}

#define MEASURE(label, expression) do {                                        \
  double samples[SAMPLES];                                                    \
  long observed = (long)(expression);                                         \
  for (int sample = 0; sample < SAMPLES; ++sample) {                           \
    long total = 0;                                                           \
    double start = now();                                                      \
    for (int i = 0; i < REPEATS; ++i) total += (long)(expression);            \
    samples[sample] = (now() - start) * 1e9 / REPEATS;                         \
    sink ^= total;                                                             \
  }                                                                           \
  printf("%s,%s,%s,%s,%ld,%d,%.2f\n", BENCH_COMPILER, BENCH_LIBC,         \
         BENCH_IMPLEMENTATION, label, observed, REPEATS, median(samples));   \
} while (0)

int main(void)
{
  memset(&state, 0xff, sizeof state);
  printf("compiler,libc,implementation,function,observed,iterations,median_ns_per_call\n");
  MEASURE("cfmakeraw", raw_case());
  MEASURE("tcflow_invalid_fd", tcflow(-1, TCOON));
  MEASURE("tcflush_invalid_fd", tcflush(-1, TCIOFLUSH));
  MEASURE("tcsendbreak_invalid_fd", tcsendbreak(-1, 0));
  MEASURE("tcgetsid_invalid_fd", tcgetsid(-1));
  return sink == -123456789;
}
