#define _GNU_SOURCE
#include <fcntl.h>
#include <libgen.h>
#include <stdio.h>
#include <string.h>
#include <sys/statvfs.h>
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

enum { SAMPLES = 7, PATH_REPEATS = 100000, STAT_REPEATS = 4000 };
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

static int base_case(void)
{
  char path[] = "alpha/beta///";
  return (unsigned char)basename(path)[0];
}

static int dir_case(void)
{
  char path[] = "alpha/beta///";
  return (unsigned char)dirname(path)[0];
}

static int ctermid_case(void)
{
  char path[L_ctermid];
  return (unsigned char)ctermid(path)[0];
}

static int stat_case(void)
{
  struct statvfs info;
  if (statvfs(".", &info) != 0) return -1;
  return (int)info.f_bsize;
}

static int fstat_case(int fd)
{
  struct statvfs info;
  if (fstatvfs(fd, &info) != 0) return -1;
  return (int)info.f_bsize;
}

#define MEASURE(label, repeats, expression) do {                               \
  double samples[SAMPLES];                                                     \
  long observed = (long)(expression);                                          \
  for (int sample = 0; sample < SAMPLES; ++sample) {                            \
    long total = 0;                                                            \
    double start = now();                                                       \
    for (int i = 0; i < (repeats); ++i) total += (long)(expression);           \
    samples[sample] = (now() - start) * 1e9 / (repeats);                       \
    sink ^= total;                                                              \
  }                                                                            \
  printf("%s,%s,%s,%s,%ld,%d,%.2f\n", BENCH_COMPILER, BENCH_LIBC,          \
         BENCH_IMPLEMENTATION, label, observed, repeats, median(samples));   \
} while (0)

int main(void)
{
  int fd = open(".", O_RDONLY | O_DIRECTORY);
  if (fd < 0 || base_case() != 'b' || dir_case() != 'a' ||
      ctermid_case() != '/' || stat_case() <= 0 || fstat_case(fd) <= 0)
    return 1;
  printf("compiler,libc,implementation,function,observed,iterations,median_ns_per_call\n");
  MEASURE("basename_trailing_slashes", PATH_REPEATS, base_case());
  MEASURE("dirname_trailing_slashes", PATH_REPEATS, dir_case());
  MEASURE("ctermid_buffer", PATH_REPEATS, ctermid_case());
  MEASURE("statvfs_dot", STAT_REPEATS, stat_case());
  MEASURE("fstatvfs_dot", STAT_REPEATS, fstat_case(fd));
  return close(fd) != 0;
}
