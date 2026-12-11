#define _DEFAULT_SOURCE
#include <arpa/inet.h>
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

enum { SAMPLES = 7, ITERATIONS = 1000000 };
static volatile uint64_t sink;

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

#define MEASURE(name, expression, expected) do {                              \
  double samples[SAMPLES];                                                     \
  uint32_t observed = (expression);                                            \
  for (int sample = 0; sample < SAMPLES; ++sample) {                            \
    uint64_t total = 0;                                                        \
    double start = now();                                                       \
    for (int i = 0; i < ITERATIONS; ++i) total += (expression);                 \
    samples[sample] = (now() - start) * 1e9 / ITERATIONS;                      \
    sink ^= total;                                                              \
  }                                                                            \
  printf("%s,%s,%s,%s,%u,%u,%d,%d,%.2f\n", BENCH_COMPILER, BENCH_LIBC,     \
         BENCH_IMPLEMENTATION, name, observed, (uint32_t)(expected),           \
         observed == (uint32_t)(expected), ITERATIONS, median(samples));       \
} while (0)

int main(void)
{
  in_addr_t (*volatile network_fn)(const char *) = inet_network;
  struct in_addr (*volatile makeaddr_fn)(in_addr_t, in_addr_t) = inet_makeaddr;
  in_addr_t (*volatile netof_fn)(struct in_addr) = inet_netof;
  in_addr_t (*volatile lnaof_fn)(struct in_addr) = inet_lnaof;
  const struct in_addr address = {htonl(0xc0000207u)};

  printf("compiler,libc,implementation,function,observed,expected,matches_expected,iterations,median_ns_per_call\n");
  MEASURE("inet_network", network_fn("192.0.2.7"), 0xc0000207u);
  MEASURE("inet_makeaddr", ntohl(makeaddr_fn(0xc00002u, 7).s_addr), 0xc0000207u);
  MEASURE("inet_netof", netof_fn(address), 0xc00002u);
  MEASURE("inet_lnaof", lnaof_fn(address), 7u);
  return 0;
}
