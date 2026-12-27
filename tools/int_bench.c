#define _POSIX_C_SOURCE 200809L
#ifdef NELIBC_RAW_BENCH
#include <inttypes.h>
#include <stdlib.h>
#else
#include "nelibc_stdlib.h"
#endif
#include <stdint.h>
#include <stdio.h>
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

#define SAMPLES 7
#define ITERATIONS 1000000

typedef unsigned long long (*parse_fn)(const char *, char **, int);
typedef struct { const char *text; int base; } input_case;
static const input_case inputs[] = {
  {"123456789012345", 10}, {"-98765432101234", 10},
  {"0x123456789abcdef", 0}, {"777777777777777", 8},
  {"zzzzzzzzzzzz", 36}
};
static volatile unsigned long long sink;

static unsigned long long bench_strtol(const char *s, char **e, int b) { return (unsigned long long)strtol(s, e, b); }
static unsigned long long bench_strtoul(const char *s, char **e, int b) { return (unsigned long long)strtoul(s, e, b); }
static unsigned long long bench_strtoll(const char *s, char **e, int b) { return (unsigned long long)strtoll(s, e, b); }
static unsigned long long bench_strtoull(const char *s, char **e, int b) { return strtoull(s, e, b); }

static unsigned long long now_ns(void) {
  struct timespec ts;
  if (clock_gettime(CLOCK_MONOTONIC, &ts) != 0) return 0;
  return (unsigned long long)ts.tv_sec * 1000000000 + ts.tv_nsec;
}

static unsigned long long measure(parse_fn fn) {
  unsigned long long sum = 0, start = now_ns();
  for (size_t i = 0; i < ITERATIONS; ++i) {
    const input_case *item = &inputs[i % (sizeof inputs / sizeof inputs[0])];
    char *end;
    unsigned long long value = fn(item->text, &end, item->base);
    sum += value + (unsigned long long)(end - item->text);
  }
  unsigned long long end = now_ns();
  sink = sum;
  return start && end > start ? end - start : 0;
}

#ifdef NELIBC_RAW_BENCH
static unsigned long long bench_strtoimax(const char *s, char **e, int b) { return (unsigned long long)strtoimax(s, e, b); }
static unsigned long long bench_strtoumax(const char *s, char **e, int b) { return strtoumax(s, e, b); }
static void report(const char *function, parse_fn fn) {
  unsigned long long elapsed = measure(fn);
  printf("%s,%d,%llu,%llu\n", function, ITERATIONS, elapsed, sink);
}
#else
static double median_ns(parse_fn fn) {
  double samples[SAMPLES];
  for (size_t sample = 0; sample < SAMPLES; ++sample)
    samples[sample] = (double)measure(fn) / ITERATIONS;
  for (size_t i = 1; i < SAMPLES; ++i) {
    double value = samples[i];
    size_t j = i;
    while (j && samples[j - 1] > value) { samples[j] = samples[j - 1]; --j; }
    samples[j] = value;
  }
  return samples[SAMPLES / 2];
}

static void report(const char *function, parse_fn fn) {
  printf("%s,%s,%s,%s,%zu,%.2f\n", BENCH_COMPILER, BENCH_LIBC,
         BENCH_IMPLEMENTATION, function, (size_t)ITERATIONS, median_ns(fn));
}

#endif

int main(void) {
#ifndef NELIBC_RAW_BENCH
  puts("compiler,libc,implementation,function,iterations,median_ns_per_call");
#endif
  report("strtol", bench_strtol);
  report("strtoul", bench_strtoul);
  report("strtoll", bench_strtoll);
  report("strtoull", bench_strtoull);
#ifdef NELIBC_RAW_BENCH
  report("strtoimax", bench_strtoimax);
  report("strtoumax", bench_strtoumax);
#endif
  return 0;
}
