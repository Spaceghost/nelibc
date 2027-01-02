#define _GNU_SOURCE
#include <float.h>
#include <locale.h>
#include <monetary.h>
#include <stdio.h>
#include <string.h>

/* Compare finite amounts with glibc, including ties and carries across a
 * group boundary. POSIX's trailing sign padding with "(#" and signed zeros
 * in parentheses have their own checks in monetary_smoke.c. */
int main(int argc, char **argv)
{
  if (argc != 2) return 1;
  locale_t loc = newlocale(LC_MONETARY_MASK, argv[1], (locale_t)0);
  if (!loc) {
    fprintf(stderr, "Cannot open LC_MONETARY=%s\n", argv[1]);
    return 2;
  }
  static const double values[] = {
    0, 0.01, 0.125, 0.375, 1.005, 1.25, 1.5, 2.5, 12.125, 99.995,
    999.5, 999.999, 1000.0, 12345.675, 1000000.125, 1234567890.25,
    0x1p-1074, DBL_MIN, 0x1.fffffffffffffp52, DBL_MAX
  };
  static const char *const formats[] = {
    "%n", "%i", "%!n", "%^n", "%^!i", "%+n", "%(i", "%!(n",
    "%18n", "%-20i", "%#0n", "%=*#5n", "%=0#9i", "%!#8n",
    "%-!21#7.1i", "%^#9.4n", "%=X+19#6.3n", "%^!(17.2i",
    "%.0n", "%.1n", "%.3i", "%.6n", "%.17i", "%.50n", "%.330n",
    "Total: %n (100%%)"
  };
  char s[1024];
  for (size_t i = 0; i < sizeof formats / sizeof *formats; i++) {
    for (size_t j = 0; j < sizeof values / sizeof *values; j++) {
      for (int neg = 0; neg <= (values[j] != 0); neg++) {
        const double value = neg ? -values[j] : values[j];
        ssize_t n = strfmon_l(s, sizeof s, loc, formats[i], value);
        if (n < 0 || (size_t)n >= sizeof s || (size_t)n != strlen(s)) return 3;
        printf("%zu %zu %d %ld [%s]\n", i, j, neg, (long)n, s);
      }
    }
  }
  freelocale(loc);
  return 0;
}
