#define _GNU_SOURCE
#include <errno.h>
#include <limits.h>
#include <net/if.h>
#include <stdio.h>
#include <string.h>

static void check_name(const char *label, const char *name)
{
  errno = 0;
  unsigned int index = if_nametoindex(name);
  printf("name,%s,%u,%d\n", label, index, errno);
}

static void check_index(const char *label, unsigned int index)
{
  char name[IF_NAMESIZE];
  memset(name, 0xa5, sizeof name);
  errno = 0;
  char *result = if_indextoname(index, name);
  printf("index,%s,%d,%s,%d\n", label, result == name,
         result ? result : "", errno);
}

int main(void)
{
  unsigned int loopback = if_nametoindex("lo");
  if (!loopback) return 1;
  check_name("lo", "lo");
  check_name("missing", "no-if-test-4242");
  check_name("empty", "");
  check_name("too-long", "abcdefghijklmnopq");
  check_index("lo", loopback);
  check_index("zero", 0);
  check_index("max", UINT_MAX);
  return 0;
}
