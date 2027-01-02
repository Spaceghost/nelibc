#define _GNU_SOURCE
#include <nl_types.h>
#include <stdlib.h>
#include <string.h>
#include "profile_bench.h"

int main(void)
{
  const char *path = getenv("NELIBC_CATALOG");
  if (!path) return 1;
  nl_catd cat = catopen(path, NL_CAT_LOCALE);
  if (cat == (nl_catd)-1) return 2;
  /* Time lookups on the already open catalog. Compare contents every time
   * and check that a miss returns the caller's actual fallback pointer. */
  static const char fallback[] = "no message";
  SAMPLE("catalog-hit", 500000,
         !strcmp(catgets(cat, 1, 9, fallback), "nine"));
  SAMPLE("catalog-collision", 500000,
         !strcmp(catgets(cat, 1, 2, fallback), "two"));
  SAMPLE("catalog-miss", 500000,
         catgets(cat, 15, 1, fallback) == fallback);
  return catclose(cat) != 0;
}
