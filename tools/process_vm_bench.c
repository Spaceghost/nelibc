#define _GNU_SOURCE
#include <stdio.h>
#include <sys/uio.h>
#include <time.h>
#include <unistd.h>

#define LOOPS 20000
static char local[65536];
static char remote[65536];
static volatile unsigned long sink;

static unsigned long long now_ns(void)
{
  struct timespec t;
  if (clock_gettime(CLOCK_MONOTONIC, &t)) return 0;
  return (unsigned long long)t.tv_sec * 1000000000ull + (unsigned long long)t.tv_nsec;
}

int main(int argc, char **argv)
{
  if (argc != 2) return 2;
  const size_t sizes[] = {64, 4096, 65536};
  pid_t self = getpid();
  for (int kind = 0; kind < 2; ++kind) {
    for (unsigned size_index = 0; size_index < 3; ++size_index) {
      size_t size = sizes[size_index];
      struct iovec liov = {local, size};
      struct iovec riov = {remote, size};
      for (int sample = 0; sample < 5; ++sample) {
        unsigned long sum = 0;
        unsigned long long start = now_ns();
        for (int i = 0; i < LOOPS; ++i) {
          ssize_t result = kind == 0
            ? process_vm_readv(self, &liov, 1, &riov, 1, 0)
            : process_vm_writev(self, &liov, 1, &riov, 1, 0);
          if (result != (ssize_t)size) return 3;
          sum += (unsigned long)result;
        }
        unsigned long long elapsed = now_ns() - start;
        sink += sum;
        printf("%s,%s,%zu,%d,%.3f\n", argv[1],
               kind == 0 ? "readv" : "writev", size, sample + 1,
               (double)elapsed / LOOPS);
      }
    }
  }
  return 0;
}
