/* The same consumer checks ILP32 and LP64 Linux archives and Cosmopolitan. */
#include <errno.h>
#include <inttypes.h>
#include <limits.h>
#include <stdlib.h>

/* Generate value + carry in the requested base, including 2^64, without
 * overflowing the reference type. Leave a sentinel for endptr checks. */
static char *boundary(char buf[68], unsigned long long value, int carry, int base)
{
  char *p = buf + 68;
  *--p = 0;
  *--p = '!';
  do {
    int digit = (int)(value % base) + carry;
    value /= base;
    carry = digit == base;
    *--p = "0123456789abcdefghijklmnopqrstuvwxyz"[carry ? 0 : digit];
  } while (value || carry);
  return p;
}

static int check_integers(void)
{
#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)
  char *end;
  errno = EDOM;
#if LONG_MAX == LLONG_MAX
  CHECK(strtol("  -0x8000000000000000!", &end, 0) == LONG_MIN && *end == '!');
  CHECK(strtoul("18446744073709551615#", &end, 10) == ULONG_MAX && *end == '#');
  CHECK(atol("4294967296") == 4294967296L);
#else
  CHECK(strtol("  -0x80000000!", &end, 0) == LONG_MIN && *end == '!');
  CHECK(strtoul("4294967295#", &end, 10) == ULONG_MAX && *end == '#');
  CHECK(atol("2147483647") == 2147483647L);
  CHECK(strtoll("4294967296", &end, 10) == 4294967296LL && !*end);
#endif
  CHECK(strtoll("+9223372036854775807x", &end, 10) == LLONG_MAX && *end == 'x');
  CHECK(strtoull("-1?", &end, 0) == ULLONG_MAX && *end == '?');
  CHECK(strtoimax("-1000000000000;", &end, 10) == -1000000000000LL && *end == ';');
  CHECK(strtoumax("ffffffffffffffff ", &end, 16) == UINTMAX_MAX && *end == ' ');
  CHECK(atoi("-123x") == -123);
  CHECK(atoll(" -4294967297") == -4294967297LL && errno == EDOM);

  errno = 0;
  CHECK(strtol("9223372036854775808!", &end, 10) == LONG_MAX);
  CHECK(*end == '!' && errno == ERANGE);
  errno = 0;
  CHECK(strtoll("-922337203685477580900?", &end, 10) == LLONG_MIN);
  CHECK(*end == '?' && errno == ERANGE);
  errno = 0;
  CHECK(strtoul("-18446744073709551616.", &end, 0) == ULONG_MAX);
  CHECK(*end == '.' && errno == ERANGE);
  errno = 0;
  CHECK(strtoull("0x10000000000000000Fz", &end, 0) == ULLONG_MAX);
  CHECK(*end == 'z' && errno == ERANGE);

  const char *none = " \t+xyz";
  errno = 0;
  CHECK(!strtol(none, &end, 10) && end == none && !errno);
  CHECK(!strtoul("0xg", &end, 0) && *end == 'x' && !errno);
  CHECK(strtoll("0778", &end, 0) == 63 && *end == '8');
  CHECK(strtoumax("Zz!", &end, 36) == 1295 && *end == '!');
  CHECK(!strtol(none, &end, 1) && end == none && errno == EINVAL);
  errno = 0;
  CHECK(!strtoull(none, NULL, 37) && errno == EINVAL);

  for (int base = 2; base <= 36; ++base) {
    char digits[68], *start;
    errno = 0;
    start = boundary(digits, LONG_MAX, 0, base);
    CHECK(strtol(start, &end, base) == LONG_MAX && *end == '!' && !errno);
    start = boundary(digits, LONG_MAX, 1, base);
    CHECK(strtol(start, &end, base) == LONG_MAX && *end == '!' && errno == ERANGE);
    errno = 0;
    *--start = '-';
    CHECK(strtol(start, &end, base) == LONG_MIN && *end == '!' && !errno);
    start = boundary(digits, (unsigned long long)LONG_MAX + 1, 1, base);
    *--start = '-';
    CHECK(strtol(start, &end, base) == LONG_MIN && *end == '!' && errno == ERANGE);
    errno = 0;
    start = boundary(digits, INTMAX_MAX, 1, base);
    *--start = '-';
    CHECK(strtoimax(start, &end, base) == INTMAX_MIN && *end == '!' && !errno);
    start = boundary(digits, (unsigned long long)LLONG_MAX + 1, 1, base);
    *--start = '-';
    CHECK(strtoll(start, &end, base) == LLONG_MIN && *end == '!' && errno == ERANGE);
    errno = 0;
    start = boundary(digits, ULONG_MAX, 0, base);
    CHECK(strtoul(start, &end, base) == ULONG_MAX && *end == '!' && !errno);
    *--start = '-';
    CHECK(strtoul(start, &end, base) == 1 && *end == '!' && !errno);
    start = boundary(digits, ULONG_MAX, 1, base);
    CHECK(strtoul(start, &end, base) == ULONG_MAX && *end == '!' && errno == ERANGE);
    *--start = '-';
    errno = 0;
    CHECK(strtoul(start, &end, base) == ULONG_MAX && *end == '!' && errno == ERANGE);
    errno = 0;
    start = boundary(digits, ULLONG_MAX, 0, base);
    CHECK(strtoull(start, &end, base) == ULLONG_MAX && *end == '!' && !errno);
    *--start = '-';
    CHECK(strtoumax(start, &end, base) == 1 && *end == '!' && !errno);
    start = boundary(digits, ULLONG_MAX, 1, base);
    CHECK(strtoumax(start, &end, base) == UINTMAX_MAX && *end == '!' && errno == ERANGE);
    errno = 0;
    *--start = '-';
    CHECK(strtoull(start, &end, base) == ULLONG_MAX && *end == '!' && errno == ERANGE);
  }

#ifdef NELIBC_STANDALONE
  errno = 0;
  CHECK(__isoc23_strtol("0b101!", &end, 0) == 5 && *end == '!');
  CHECK(__isoc23_strtoull("0B101!", &end, 2) == 5 && *end == '!');
  CHECK(__isoc23_strtoimax("-0x8000000000000000", &end, 0) == INTMAX_MIN && !*end);
  CHECK(__isoc23_strtoumax("0xffffffffffffffff", &end, 0) == UINTMAX_MAX && !*end && !errno);
#endif

  /* Only a digit or A-F/a-f may extend the value. Include control bytes
   * and punctuation which can alias digits under a premature case fold. */
  for (int c = 0; c <= UCHAR_MAX; ++c) {
    char input[] = {'f', (char)c, '!', 0};
    int digit = (c >= '0' && c <= '9') ? c - '0' :
                (c >= 'a' && c <= 'f') ? c - 'a' + 10 :
                (c >= 'A' && c <= 'F') ? c - 'A' + 10 : -1;
    unsigned long value = digit < 0 ? 15 : 240 + digit;
    errno = 0;
    CHECK(strtoul(input, &end, 16) == value);
    CHECK(end == input + (digit < 0 ? 1 : 2) && !errno);
  }
#undef CHECK
  return 0;
}
