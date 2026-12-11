#define _GNU_SOURCE
#include <arpa/nameser.h>
#include <stdio.h>
#include <time.h>

#define LOOPS 5000000
static volatile unsigned long sink;

static unsigned long long now_ns(void)
{
  struct timespec t;
  if (clock_gettime(CLOCK_MONOTONIC, &t)) return 0;
  return (unsigned long long)t.tv_sec * 1000000000ull + (unsigned long long)t.tv_nsec;
}

int main(int argc, char **argv)
{
  if (argc != 3) return 2;
  const char *cases[] = {"get16", "get32", "put16", "put32"};
  unsigned char wire[8] = {0xee, 0x12, 0x34, 0x56, 0x78, 0x9a, 0xbc, 0xff};
  for (int kind = 0; kind < 4; ++kind) {
    unsigned long sum = 0;
    unsigned long long start = now_ns();
    for (int i = 0; i < LOOPS; ++i) {
      if (kind == 0) sum += ns_get16(wire + 1);
      else if (kind == 1) sum += ns_get32(wire + 1);
      else if (kind == 2) {
        ns_put16((unsigned)i, wire + 1);
        sum += wire[1];
      } else {
        ns_put32((unsigned long)i, wire + 1);
        sum += wire[1];
      }
    }
    unsigned long long elapsed = now_ns() - start;
    sink += sum;
    printf("%s,%s,%s,%.3f\n", argv[1], cases[kind], argv[2],
           (double)elapsed / LOOPS);
  }
  return 0;
}
