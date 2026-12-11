#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <sys/file.h>
#include <sys/resource.h>
#include <sys/wait.h>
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

#define MEASURE(label, expression, expected) do {                            \
  double samples[SAMPLES];                                                     \
  long observed = (long)(expression);                                          \
  if (observed != (expected)) return 2;                                        \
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
  int (*volatile effective_access)(const char *, int) = eaccess;
  int (*volatile effective_access_alias)(const char *, int) = euidaccess;
  int (*volatile advisory_lock)(int, int) = flock;
  pid_t (*volatile any_child)(int *, int, struct rusage *) = wait3;
  char path[64];
  int path_length = snprintf(path, sizeof path, "build/access-lock-bench-%ld.lock", (long)getpid());
  if (path_length < 0 || (size_t)path_length >= sizeof path) return 1;
  int fd = open(path, O_CREAT | O_RDWR, 0600);
  if (fd < 0) return 1;

  printf("compiler,libc,implementation,function,observed,iterations,median_ns_per_call\n");
  MEASURE("eaccess", effective_access("/dev/null", R_OK), 0);
  MEASURE("euidaccess", effective_access_alias("/dev/null", R_OK), 0);
  MEASURE("flock_lock_unlock", (advisory_lock(fd, LOCK_EX | LOCK_NB) == 0 ?
                               advisory_lock(fd, LOCK_UN) : -1), 0);
  errno = 0;
  if (any_child(NULL, WNOHANG, NULL) != -1 || errno != ECHILD) return 3;
  MEASURE("wait3_no_child", any_child(NULL, WNOHANG, NULL), -1);

  if (close(fd) != 0 || unlink(path) != 0) return 4;
  return 0;
}
