#define _GNU_SOURCE
#include <errno.h>
#include <float.h>
#include <locale.h>
#include <math.h>
#include <monetary.h>
#include <stdio.h>
#include <string.h>

#define CHECK(test) do { \
  if (!(test)) { fprintf(stderr, "%s:%d: %s\n", __FILE__, __LINE__, #test); return 1; } \
} while (0)

/* Use the same arguments for a roomy buffer, an exact fit and every
 * shorter prefix. The bytes outside the requested range must stay intact. */
#define MONEY(expected, ...) do { \
  const char *want = (expected); \
  size_t len = strlen(want); \
  char storage[160]; \
  CHECK(len + 3 < sizeof storage); \
  for (size_t n = 0; n <= len + 2; n++) { \
    memset(storage, 0x55, sizeof storage); \
    errno = 0; \
    ssize_t written = strfmon(storage + 1, n, __VA_ARGS__); \
    CHECK(storage[0] == 0x55 && storage[n+1] == 0x55); \
    if (n <= len) { \
      CHECK(written == -1 && errno == E2BIG); \
    } else if (written != (ssize_t)len || memcmp(storage + 1, want, len+1)) { \
      fprintf(stderr, "line %d: expected <%s>, got <%.*s> (%ld)\n", \
              __LINE__, want, (int)n, storage + 1, (long)written); \
      return 1; \
    } \
  } \
} while (0)

int main(void)
{
  char buf[128];
  CHECK(setlocale(LC_ALL, "C"));
  MONEY("", "");
  MONEY("50% off", "50%% off");
  MONEY("1.25 / -2.50 / (3.00)", "%i / %n / %(n", 1.25, -2.5, -3.0);
  MONEY("-0.00", "%!n", -0.0);
  MONEY("12 -14 10.00", "%.0n %.0n %.2n", 12.5, -13.5, 9.999);
  MONEY(" 00012.25", "%=0#5n", 12.25);
  MONEY("-**123.50", "%=*#5i", -123.5);
  MONEY("  (12.5)", "%(8.1i", -12.5);
  MONEY("12.50    |", "%-9n|", 12.5);
  MONEY("  12.50 ", "%(#3n", 12.5);
  MONEY("( 12.50)", "%(#3n", -12.5);
  MONEY("inf (inf) nan", "%n %(n %!i", INFINITY, -INFINITY, NAN);
  /* The GNU L extension must keep the extra significand bits. */
  MONEY("9007199254740993 / 0.125 / 8.00", "%.0Ln / %.3Li / %n",
        9007199254740993.0L, 0.125L, 8.0);
  MONEY("0.00000000000000000000", "%.20Ln", 0.0L);

  /* The numeric radix is independent of the monetary one. */
  CHECK(setlocale(LC_NUMERIC, "de_DE.UTF-8"));
  MONEY("12345.75", "%n", 12345.75);
  CHECK(setlocale(LC_NUMERIC, "C"));
  CHECK(setlocale(LC_MONETARY, "de_DE.UTF-8"));
  MONEY("1.234.567,50 €", "%n", 1234567.5);
  MONEY("(1.234,25 EUR)", "%(i", -1234.25);
  MONEY("-1234,25", "%^!+i", -1234.25);
  MONEY("-***123,50 €", "%=*#5n", -123.5);
  MONEY(" **123,50 €", "%=*^#5n", 123.5);
  MONEY("1.000 €", "%.0n", 999.75);
  MONEY(" 12,50 €", "%10n", 12.5);
  MONEY("Zeit 12,50 € 4,00 EUR %", "Zeit %n %i %%", 12.5, 4.0);

  locale_t cloc = newlocale(LC_MONETARY_MASK, "C", (locale_t)0);
  locale_t german = newlocale(LC_MONETARY_MASK, "de_DE.UTF-8", (locale_t)0);
  CHECK(cloc && german);
  locale_t old = uselocale(cloc);
  CHECK(old);
  struct lconv *current = localeconv();
  CHECK(current && !*current->currency_symbol);
  CHECK(strfmon_l(buf, sizeof buf, german, "%i", 12.0) == 9);
  CHECK(!strcmp(buf, "12,00 EUR"));
  CHECK(uselocale((locale_t)0) == cloc && !*current->currency_symbol);
  errno = 0;
  CHECK(strfmon_l(buf, 2, german, "%n", -2.0) == -1 && errno == E2BIG);
  MONEY("12.00", "%n", 12.0);
  CHECK(uselocale(german) == cloc);
  CHECK(strfmon_l(buf, sizeof buf, cloc, "%n", 12.0) == 5);
  CHECK(!strcmp(buf, "12.00"));
  MONEY("12,00 €", "%n", 12.0);
  CHECK(uselocale(old) == german);
  freelocale(cloc);
  freelocale(german);

  CHECK(setlocale(LC_ALL, "C"));
  char wide[1800];
  CHECK(strfmon(wide, sizeof wide, "%.1500n", 0.5) == 1502);
  CHECK(!memcmp(wide, "0.5", 3) && strspn(wide + 3, "0") == 1499);
  CHECK(strfmon(wide, sizeof wide, "%.0n", DBL_MAX) == 309);
  CHECK(!strncmp(wide, "17976931348623157", 17));
  CHECK(strfmon(wide, sizeof wide, "%.0Ln", LDBL_MAX) == -1 && errno == E2BIG);
  static const char *const invalid[] = {"%", "%x", "%=", "%#i", "%.n", "%+(n", "%10%", "%Lnz%"};
  for (size_t i = 0; i < sizeof invalid / sizeof *invalid; i++) {
    errno = 0;
    CHECK(strfmon(buf, sizeof buf, invalid[i], 0.0L) == -1 && errno == EINVAL);
  }
  static const char *const huge[] = {
    "%999999999999999n", "%#2147483647i", "%.2147483647n", "%#999999999999n", "%.999999999999n"
  };
  for (size_t i = 0; i < sizeof huge / sizeof *huge; i++) {
    errno = 0;
    CHECK(strfmon(buf, sizeof buf, huge[i], 1.25) == -1 && errno == E2BIG);
  }
  return 0;
}
