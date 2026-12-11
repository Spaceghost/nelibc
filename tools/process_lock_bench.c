#define _GNU_SOURCE
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/fsuid.h>
#include <sys/personality.h>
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

static int lock_cycle(int fd)
{
  if (lockf(fd, F_TLOCK, 0) != 0) return -1;
  return lockf(fd, F_ULOCK, 0);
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
  char path[256];
  const char *scratch = getenv("TMPDIR");
  if (!scratch) scratch = ".";
  int path_length = snprintf(path, sizeof path, "%s/nelibc-process-lock-bench-XXXXXX", scratch);
  if (path_length < 0 || (size_t)path_length >= sizeof path) return 1;
  int fd = mkstemp(path);
  if (fd < 0 || unlink(path) != 0 || lockf(fd, F_TEST, 0) != 0 ||
      personality(~0UL) < 0 || lock_cycle(fd) != 0) return 1;
  printf("compiler,libc,implementation,function,observed,iterations,median_ns_per_call\n");
  MEASURE("setfsuid_query", setfsuid((uid_t)-1));
  MEASURE("setfsgid_query", setfsgid((gid_t)-1));
  MEASURE("personality_query", personality(~0UL));
  MEASURE("lockf_test", lockf(fd, F_TEST, 0));
  MEASURE("lockf_tlock_unlock", lock_cycle(fd));
  return close(fd) != 0;
}
