#define _GNU_SOURCE
#include <search.h>
#include <stdio.h>

struct node { struct node *next, *prev; int value; };

static int compare_int(const void *a, const void *b)
{
  int x = *(const int *)a, y = *(const int *)b;
  return (x > y) - (x < y);
}

int main(void)
{
  int values[8] = {3, 5, 7, 9};
  size_t count = 4;
  int key = 7;
  int ok = lfind(&key, values, &count, sizeof *values, compare_int) == &values[2];
  printf("lfind-hit,%d,%zu\n", ok, count);
  if (!ok) return 1;
  key = 8;
  ok = lfind(&key, values, &count, sizeof *values, compare_int) == NULL;
  printf("lfind-miss,%d,%zu\n", ok, count);
  if (!ok) return 2;
  ok = lsearch(&key, values, &count, sizeof *values, compare_int) == &values[4]
    && values[4] == 8 && count == 5;
  printf("lsearch-append,%d,%zu\n", ok, count);
  if (!ok) return 3;
  ok = lsearch(&key, values, &count, sizeof *values, compare_int) == &values[4]
    && count == 5;
  printf("lsearch-hit,%d,%zu\n", ok, count);
  if (!ok) return 4;

  struct node a = {0, 0, 1}, b = {0, 0, 2}, c = {0, 0, 3};
  insque(&a, NULL);
  insque(&b, &a);
  insque(&c, &b);
  ok = a.next == &b && b.prev == &a && b.next == &c && c.prev == &b;
  printf("insque-chain,%d\n", ok);
  if (!ok) return 5;
  remque(&b);
  ok = a.next == &c && c.prev == &a;
  printf("remque-middle,%d\n", ok);
  if (!ok) return 6;
  remque(&c);
  ok = a.next == NULL;
  printf("remque-tail,%d\n", ok);
  if (!ok) return 7;
  return 0;
}
