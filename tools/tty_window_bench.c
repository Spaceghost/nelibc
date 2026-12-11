#define _GNU_SOURCE
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/ioctl.h>
#include <termios.h>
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

enum { SAMPLES = 7, REPEATS = 100000 };
static volatile long sink;
static struct winsize window = {37, 113, 2, 3};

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

static int get_window(int fd)
{
#ifdef NELIBC_WINDOW_API
  return tcgetwinsize(fd, &window);
#else
  return ioctl(fd, TIOCGWINSZ, &window);
#endif
}

static int set_window(int fd)
{
#ifdef NELIBC_WINDOW_API
  return tcsetwinsize(fd, &window);
#else
  return ioctl(fd, TIOCSWINSZ, &window);
#endif
}

#define MEASURE(label, expression, expected) do {                              \
  double samples[SAMPLES];                                                      \
  long observed = (long)(expression);                                           \
  if (observed != (expected)) return 3;                                         \
  for (int sample = 0; sample < SAMPLES; ++sample) {                             \
    long total = 0;                                                             \
    double start = now();                                                        \
    for (int i = 0; i < REPEATS; ++i) total += (long)(expression);              \
    samples[sample] = (now() - start) * 1e9 / REPEATS;                           \
    sink ^= total;                                                               \
  }                                                                             \
  printf("%s,%s,%s,%s,%ld,%d,%.2f\n", BENCH_COMPILER, BENCH_LIBC,           \
         BENCH_IMPLEMENTATION, label, observed, REPEATS, median(samples));     \
} while (0)

int main(void)
{
  int master = posix_openpt(O_RDWR | O_NOCTTY);
  if (master < 0 || grantpt(master) || unlockpt(master)) return 1;
  if (set_window(master) != 0) return 2;
  pid_t group = getpgrp();
  printf("compiler,libc,implementation,function,observed,iterations,median_ns_per_call\n");
  MEASURE("tcgetwinsize_pty", get_window(master), 0);
  MEASURE("tcsetwinsize_pty", set_window(master), 0);
  MEASURE("tcgetpgrp_invalid_fd", tcgetpgrp(-1), -1);
  MEASURE("tcsetpgrp_invalid_fd", tcsetpgrp(-1, group), -1);
  return close(master) != 0 || sink == -123456789;
}
