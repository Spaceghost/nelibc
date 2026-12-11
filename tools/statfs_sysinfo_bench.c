#define _GNU_SOURCE
#include <fcntl.h>
#include <stdio.h>
#include <sys/statfs.h>
#include <sys/sysinfo.h>
#include <time.h>
#include <unistd.h>

#define LOOPS 250000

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
  int fd = open("/proc", O_RDONLY | O_DIRECTORY);
  if (fd < 0) return 3;
  const char *names[] = {"statfs", "fstatfs", "sysinfo"};
  struct statfs filesystem;
  struct sysinfo system;
  for (int kind = 0; kind < 3; kind++) {
    for (int sample = 0; sample < 5; sample++) {
      unsigned long sum = 0;
      unsigned long long start = now_ns();
      for (int i = 0; i < LOOPS; i++) {
        int result;
        if (kind == 0) {
          result = statfs("/proc", &filesystem);
          sum += (unsigned long)filesystem.f_type;
        } else if (kind == 1) {
          result = fstatfs(fd, &filesystem);
          sum += (unsigned long)filesystem.f_type;
        } else {
          result = sysinfo(&system);
          sum += system.totalram;
        }
        if (result) return 4;
      }
      unsigned long long elapsed = now_ns() - start;
      sink += sum;
      printf("%s,%s,%d,%.3f\n", argv[1], names[kind], sample + 1,
             (double)elapsed / LOOPS);
    }
  }
  if (close(fd)) return 5;
  return 0;
}
