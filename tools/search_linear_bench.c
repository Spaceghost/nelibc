#define _GNU_SOURCE
#include <search.h>
#include <stdio.h>
#include <time.h>

#define LOOPS 200000
struct node { struct node *next, *prev; int value; };
static volatile unsigned long sink;

static int compare_int(const void *a, const void *b)
{
  int x = *(const int *)a, y = *(const int *)b;
  return (x > y) - (x < y);
}

static unsigned long long now_ns(void)
{
  struct timespec t;
  if (clock_gettime(CLOCK_MONOTONIC, &t)) return 0;
  return (unsigned long long)t.tv_sec * 1000000000ull + (unsigned long long)t.tv_nsec;
}

int main(int argc, char **argv)
{
  if (argc != 2) return 2;
  int values[33];
  for (int i = 0; i < 32; ++i) values[i] = i * 2;
  const char *cases[] = {"lfind-hit", "lfind-miss", "lsearch-hit", "lsearch-append", "insque-remque"};
  for (int kind = 0; kind < 5; ++kind) {
    for (int sample = 0; sample < 5; ++sample) {
      unsigned long sum = 0;
      unsigned long long start = now_ns();
      for (int i = 0; i < LOOPS; ++i) {
        size_t count = 32;
        int key = kind == 0 || kind == 2 ? 40 : 65;
        if (kind == 0 || kind == 1)
          sum += lfind(&key, values, &count, sizeof *values, compare_int) != NULL;
        else if (kind == 2 || kind == 3)
          sum += lsearch(&key, values, &count, sizeof *values, compare_int) != NULL;
        else {
          struct node a = {0, 0, 1}, b = {0, 0, 2};
          insque(&a, NULL);
          insque(&b, &a);
          remque(&b);
          sum += a.next == NULL;
        }
      }
      unsigned long long elapsed = now_ns() - start;
      sink += sum;
      printf("%s,%s,%d,%.3f\n", argv[1], cases[kind], sample + 1,
             (double)elapsed / LOOPS);
    }
  }
  return 0;
}
