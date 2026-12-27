#include <uchar.h>
#include <errno.h>
#include <locale.h>
#include <string.h>
#include <wchar.h>
#ifdef NELIBC_STANDALONE
#include <threads.h>
#endif

_Static_assert(sizeof(char16_t) == 2 && sizeof(char32_t) == 4, "UTF code units");
#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)
#define ERROR ((size_t)-1)
#define MORE ((size_t)-2)
#define TRAIL ((size_t)-3)

static int split(const char *s, size_t len, char32_t value)
{
  char16_t high = value < 0x10000 ? value : 0xd800 + ((value - 0x10000) >> 10);
  char16_t low = 0xdc00 + (value & 1023);
  for (size_t i = 0; i < len; ++i) {
    mbstate_t a = {0}, b = {0};
    char16_t x = 13;
    char32_t y = 14;
    CHECK(mbrtoc16(&x, s, i, &a) == MORE && x == 13);
    CHECK(mbrtoc32(&y, s, i, &b) == MORE && y == 14);
    CHECK(!!mbsinit(&a) == !i && !!mbsinit(&b) == !i);
    CHECK(mbrtoc16(&x, s + i, len - i, &a) == len - i && x == high);
    CHECK(mbrtoc32(&y, s + i, len - i, &b) == len - i && y == value);
    if (value >= 0x10000) {
      CHECK(!mbsinit(&a));
      mbstate_t copy = a;
      CHECK(mbrtoc16(&x, "!", 0, &a) == TRAIL && x == low);
      CHECK(mbrtoc16(&x, "!", 1, &copy) == TRAIL && x == low && mbsinit(&copy));
      CHECK(mbrtoc16(&x, "!", 1, &a) == 1 && x == '!');
    }
    CHECK(mbsinit(&a) && mbsinit(&b));
  }
  char buf[8];
  mbstate_t state = {0};
  CHECK(c32rtomb(buf, value, &state) == len && !memcmp(buf, s, len));
  memset(buf, 13, sizeof buf);
  if (value >= 0x10000) {
    CHECK(!c16rtomb(buf, high, &state) && !mbsinit(&state) && buf[0] == 13);
    high = low;
  }
  CHECK(c16rtomb(buf, high, &state) == len && !memcmp(buf, s, len));
  CHECK(mbsinit(&state) && buf[len] == 13);
  return 0;
}

static int errors(void)
{
  static const char *const bad[] = {
    "\x80", "\xc1\xbf", "\xe0\x80\x80", "\xed\xa0\x80", "\xff"
  };
  char buf[8];
  for (size_t i = 0; i < sizeof bad / sizeof bad[0]; ++i) {
    mbstate_t a = {0}, b = {0};
    errno = 0;
    CHECK(mbrtoc16(NULL, bad[i], strlen(bad[i]), &a) == ERROR && errno == EILSEQ);
    errno = 0;
    CHECK(mbrtoc32(NULL, bad[i], strlen(bad[i]), &b) == ERROR && errno == EILSEQ);
  }
  mbstate_t state = {0};
  errno = 0;
  CHECK(c16rtomb(buf, 0xdc00, &state) == ERROR && errno == EILSEQ);
  state = (mbstate_t){0};
  CHECK(c16rtomb(buf, 0xdbff, &state) == 0);
  errno = 0;
  CHECK(c16rtomb(buf, 'A', &state) == ERROR && errno == EILSEQ);
#ifndef __GLIBC__
  /* The musl profile treats a reset after a lone high surrogate as
   * encoding a NUL, which cannot complete the pending pair. */
  state = (mbstate_t){0};
  CHECK(c16rtomb(buf, 0xd800, &state) == 0);
  errno = 0;
  CHECK(c16rtomb(NULL, 0xdc00, &state) == ERROR && errno == EILSEQ);
#endif
#ifdef NELIBC_STANDALONE
  CHECK(mbsinit(&state));
  CHECK(c32rtomb(buf, 0x110000, &state) == ERROR && errno == EILSEQ);
  CHECK(mbrtoc32(NULL, "\xf4\x90\x80\x80", 4, &state) == ERROR && errno == EILSEQ);
  CHECK(mbrtoc16(NULL, "\xf0\x90\x80\x80", 4, &state) == 4);
  CHECK(mbrtoc16(NULL, "!", 1, &state) == TRAIL && mbsinit(&state));
  CHECK(mbrtoc16(NULL, "\xf0", 1, &state) == MORE);
  CHECK(mbrtoc16(NULL, NULL, 0, &state) == ERROR && errno == EILSEQ);
  CHECK(mbsinit(&state));
#endif
  return 0;
}

#ifdef NELIBC_STANDALONE
static int all_pairs(void)
{
  mbstate_t a = {0}, b = {0};
  for (char32_t c = 0x10000; c <= 0x10ffff; ++c) {
    char buf[4];
    char16_t high = 0xd800 + ((c - 0x10000) >> 10);
    char16_t low = 0xdc00 + (c & 1023);
    char16_t x;
    char32_t y;
    CHECK(c16rtomb(buf, high, &a) == 0 && c16rtomb(buf, low, &a) == 4);
    CHECK(mbrtoc32(&y, buf, 4, &b) == 4 && y == c);
    CHECK(c32rtomb(buf, c, &b) == 4);
    CHECK(mbrtoc16(&x, buf, 4, &a) == 4 && x == high);
    CHECK(mbrtoc16(&x, "", 1, &a) == TRAIL && x == low);
  }
  return 0;
}

static int worker(void *arg)
{
  (void)arg;
  char16_t x;
  char32_t y;
  char buf[4];
  CHECK(mbrtoc16(&x, "a", 1, NULL) == 1 && x == 'a');
  CHECK(mbrtoc32(&y, "b", 1, NULL) == 1 && y == 'b');
  CHECK(c16rtomb(buf, 'c', NULL) == 1 && buf[0] == 'c');
  return 0;
}

static int implicit_states(void)
{
  thrd_t id;
  int rc;
  char16_t x;
  char32_t y;
  char buf[4];
  CHECK(mbrtoc16(NULL, "\xf0\x90\x80\x80", 4, NULL) == 4);
  CHECK(mbrtoc32(NULL, "\xe2", 1, NULL) == MORE);
  CHECK(c16rtomb(buf, 0xdbff, NULL) == 0 && c32rtomb(buf, 'A', NULL) == 1);
  CHECK(thrd_create(&id, worker, NULL) == thrd_success);
  CHECK(thrd_join(id, &rc) == thrd_success && !rc);
  CHECK(mbrtoc16(&x, "", 1, NULL) == TRAIL && x == 0xdc00);
  CHECK(mbrtoc32(&y, "\x82\xac", 2, NULL) == 2 && y == 0x20ac);
  CHECK(c16rtomb(buf, 0xdfff, NULL) == 4 && !memcmp(buf, "\xf4\x8f\xbf\xbf", 4));
  return 0;
}
#endif

int main(void)
{
  CHECK(setlocale(LC_CTYPE, "C.UTF-8"));
  const struct { const char *text; char32_t scalar; } cases[] = {
    {"A", 65}, {"\x7f", 127}, {"\xc2\x80", 128}, {"\xdf\xbf", 0x7ff},
    {"\xe0\xa0\x80", 0x800}, {"\xed\x9f\xbf", 0xd7ff}, {"\xee\x80\x80", 0xe000},
    {"\xef\xbf\xbf", 0xffff}, {"\xf0\x90\x80\x80", 0x10000},
    {"\xf0\x9f\x8c\x8d", 0x1f30d}, {"\xf4\x8f\xbf\xbf", 0x10ffff}
  };
  for (size_t i = 0; i < sizeof cases / sizeof cases[0]; ++i) {
    int rc = split(cases[i].text, strlen(cases[i].text), cases[i].scalar);
    if (rc) return rc;
  }
  char16_t x = 13;
  char32_t y = 14;
  mbstate_t state = {0};
  CHECK(!mbrtoc16(&x, NULL, 0, &state) && x == 13);
  CHECK(!mbrtoc32(&y, NULL, 0, &state) && y == 14);
  CHECK(!mbrtoc16(&x, "", 1, &state) && !x);
  CHECK(!mbrtoc32(&y, "", 1, &state) && !y);
  CHECK(c16rtomb(NULL, 0xd800, &state) == 1 && c32rtomb(NULL, 0x10000, &state) == 1);
  int rc = errors();
  if (rc) return rc;
#ifdef NELIBC_STANDALONE
  rc = all_pairs();
  if (rc) return rc;
  rc = implicit_states();
  if (rc) return rc;
  CHECK(setlocale(LC_CTYPE, "C"));
  char s[4];
  CHECK(mbrtoc16(&x, "\xff", 1, &state) == 1 && x == 0xdfff);
  CHECK(c16rtomb(s, x, &state) == 1 && (unsigned char)s[0] == 255);
  CHECK(mbrtoc32(&y, "\x80", 1, &state) == 1 && y == 0xdf80);
  CHECK(c32rtomb(s, y, &state) == 1 && (unsigned char)s[0] == 128);
#endif
  return 0;
}
