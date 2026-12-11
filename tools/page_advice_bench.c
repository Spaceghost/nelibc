#define _GNU_SOURCE
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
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
static volatile uintptr_t sink;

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

static int allocation_cycle(void)
{
  void *memory = valloc(128);
  if (!memory) return 1;
  sink ^= (uintptr_t)memory;
  free(memory);
  return 0;
}

static int lock_cycle(const void *page, size_t page_size, int lazy)
{
  int result = lazy ? mlock2(page, page_size, MLOCK_ONFAULT)
                    : mlock(page, page_size);
  if (result) return result;
  return munlock(page, page_size);
}

#define MEASURE(label, expression) do {                                        \
  double samples[SAMPLES];                                                     \
  for (int sample = 0; sample < SAMPLES; ++sample) {                            \
    double start = now();                                                       \
    for (int i = 0; i < REPEATS; ++i) {                                         \
      int result = (expression);                                                \
      if (result) return 2;                                                     \
      sink += (uintptr_t)result;                                                \
    }                                                                          \
    samples[sample] = (now() - start) * 1e9 / REPEATS;                          \
  }                                                                            \
  printf("%s,%s,%s,%s,%d,%.2f\n", BENCH_COMPILER, BENCH_LIBC,              \
         BENCH_IMPLEMENTATION, label, REPEATS, median(samples));               \
} while (0)

int main(void)
{
  size_t page_size = (size_t)getpagesize();
  unsigned char *page = mmap(NULL, page_size, PROT_READ | PROT_WRITE,
                             MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
  if (page == MAP_FAILED) return 1;
  page[0] = 0x5a;
  if (posix_madvise(page, page_size, POSIX_MADV_DONTNEED) || page[0] != 0x5a)
    return 1;
  printf("compiler,libc,implementation,function,iterations,median_ns_per_call\n");
  MEASURE("posix_madvise_normal", posix_madvise(page, page_size, POSIX_MADV_NORMAL));
  MEASURE("posix_madvise_dontneed", posix_madvise(page, page_size, POSIX_MADV_DONTNEED));
  unsigned char residency = 0;
  MEASURE("mincore_resident", mincore(page, page_size, &residency));
  if (!(residency & 1)) return 1;
  MEASURE("mlock_munlock_4k", lock_cycle(page, page_size, 0));
  MEASURE("mlock2_onfault_munlock_4k", lock_cycle(page, page_size, 1));
  MEASURE("valloc_free_128", allocation_cycle());
  return munmap(page, page_size) != 0;
}
