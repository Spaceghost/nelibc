#define _GNU_SOURCE
#include <netinet/ether.h>
#include <stdio.h>
#include <time.h>

#define LOOPS 200000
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
  const char *cases[] = {"aton-r", "aton", "ntoa-r", "ntoa"};
  const char *source = "0a:bc:de:01:23:ff";
  struct ether_addr address = {{0x0a, 0xbc, 0xde, 0x01, 0x23, 0xff}};
  char buffer[20];
  for (int kind = 0; kind < 4; ++kind) {
    unsigned long sum = 0;
    unsigned long long start = now_ns();
    for (int i = 0; i < LOOPS; ++i) {
      if (kind == 0) {
        struct ether_addr output;
        if (ether_aton_r(source, &output) == NULL) return 3;
        sum += output.ether_addr_octet[5];
      } else if (kind == 1) {
        struct ether_addr *output = ether_aton(source);
        if (output == NULL) return 4;
        sum += output->ether_addr_octet[5];
      } else if (kind == 2) {
        if (ether_ntoa_r(&address, buffer) != buffer) return 5;
        sum += (unsigned char)buffer[0];
      } else {
        char *output = ether_ntoa(&address);
        if (output == NULL) return 6;
        sum += (unsigned char)output[0];
      }
    }
    unsigned long long elapsed = now_ns() - start;
    sink += sum;
    printf("%s,%s,%s,%.3f\n", argv[1], cases[kind], argv[2],
           (double)elapsed / LOOPS);
  }
  return 0;
}
