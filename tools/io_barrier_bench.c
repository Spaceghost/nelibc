#define _GNU_SOURCE
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/membarrier.h>
#include <sys/syscall.h>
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

#ifdef BENCH_HOST
static int query_barrier(void) { return (int)syscall(SYS_membarrier, MEMBARRIER_CMD_QUERY, 0, 0); }
static int close_copy(int fd) { return close(fd); }
#else
static int query_barrier(void) { return membarrier(MEMBARRIER_CMD_QUERY, 0); }
static int close_copy(int fd) { return posix_close(fd, 0); }
#endif

static int close_cycle(int fd)
{
  int copy = dup(fd);
  if (copy < 0) return -1;
  return close_copy(copy);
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
  int length = snprintf(path, sizeof path, "%s/nelibc-io-barrier-bench-XXXXXX", scratch);
  if (length < 0 || (size_t)length >= sizeof path) return 1;
  int fd = mkstemp(path);
  if (fd < 0 || unlink(path) != 0 || sync_file_range(fd, 0, 0, 0) != 0 ||
      query_barrier() < 0 || close_cycle(fd) != 0) return 1;
  printf("compiler,libc,implementation,function,observed,iterations,median_ns_per_call\n");
  MEASURE("sync_file_range_empty", sync_file_range(fd, 0, 0, 0));
  MEASURE("membarrier_query", query_barrier());
  MEASURE("dup_close", close_cycle(fd));
  return close(fd) != 0;
}
