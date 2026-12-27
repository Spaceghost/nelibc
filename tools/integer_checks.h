/* The same consumer checks the LP64 Linux archives and Cosmopolitan. */
#include <errno.h>
#include <inttypes.h>
#include <limits.h>
#include <stdlib.h>

static int check_integers(void)
{
#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)
  char *end;
  errno = EDOM;
  CHECK(strtol("  -0x8000000000000000!", &end, 0) == LONG_MIN && *end == '!');
  CHECK(strtoll("+9223372036854775807x", &end, 10) == LLONG_MAX && *end == 'x');
  CHECK(strtoul("18446744073709551615#", &end, 10) == ULONG_MAX && *end == '#');
  CHECK(strtoull("-1?", &end, 0) == ULLONG_MAX && *end == '?');
  CHECK(strtoimax("-1000000000000;", &end, 10) == -1000000000000LL && *end == ';');
  CHECK(strtoumax("ffffffffffffffff ", &end, 16) == UINTMAX_MAX && *end == ' ');
  CHECK(atoi("-123x") == -123 && atol("4294967296") == 4294967296L);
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
