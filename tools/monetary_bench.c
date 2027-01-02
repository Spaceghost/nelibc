#define _GNU_SOURCE
#include <locale.h>
#include <monetary.h>
#include <string.h>
#include "profile_bench.h"

/* The C locale is available on every host. Verify a varying amount on
 * each iteration, including the byte count and the terminating NUL. */
int main(void)
{
  char text[64];
  locale_t loc = newlocale(LC_MONETARY_MASK, "C", (locale_t)0);
  if (!loc) return 1;
  SAMPLE("money-amount", 60000,
         strfmon(text, sizeof text, "%n", i & 1 ? 1234.5 : -123.25) == 7 &&
         !memcmp(text, i & 1 ? "1234.50" : "-123.25", 8));
  SAMPLE("money-receipt", 40000,
         strfmon_l(text, sizeof text, loc, "USD %(i / %!.0n", -23.5, i & 1 ? 11.75 : 15.0) == 16 &&
         !memcmp(text, i & 1 ? "USD (23.50) / 12" : "USD (23.50) / 15", 17));
  SAMPLE("money-padding", 60000,
         strfmon(text, sizeof text, "%=0#8.2n", i & 1 ? 42.0 : -42.0) == 12 &&
         !memcmp(text, i & 1 ? " 00000042.00" : "-00000042.00", 13));
  freelocale(loc);
  return 0;
}
