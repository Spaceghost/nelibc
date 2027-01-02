#define _GNU_SOURCE
#include <errno.h>
#include <limits.h>
#include <locale.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
#include <unistd.h>
#include <wchar.h>

#define CHECK(expr) do { if (!(expr)) { \
  printf("format bounds line %d: %s (errno %d)\n", __LINE__, #expr, errno); \
  return 1; \
} } while (0)

static int utf8(void)
{
  static const wchar_t text[] = { 0xe9, 0x732b, '!', 0 };
  static const char expected[] = "  \xc3\xa9\xe7\x8c\xab|\xc3\xa9  |!";
  char buf[64];
  int count = -1;
  CHECK(setlocale(LC_CTYPE, "C.UTF-8"));
  /* Byte-oriented formatting counts encoded bytes, even with l. */
  CHECK(snprintf(buf, sizeof buf, "%7.5ls|%-4lc|%lc%n", text,
                 (wint_t)0xe9, (wint_t)'!', &count) == (int)sizeof expected - 1);
  CHECK(!strcmp(buf, expected) && count == (int)sizeof expected - 1);
  CHECK(snprintf(buf, sizeof buf, "%.1ls|%.2ls|%.4ls|%ls", text, text, text, text) == 13);
  CHECK(!strcmp(buf, "|\xc3\xa9|\xc3\xa9|\xc3\xa9\xe7\x8c\xab!"));
  CHECK(snprintf(buf, sizeof buf, "%lcX", (wint_t)0) == 2);
  CHECK(!memcmp(buf, "\0X", 3));
  CHECK(snprintf(NULL, 0, "%ls", text) == 6);

  /* The character after the exact byte boundary cannot be inspected. */
  const wchar_t invalid[] = {0xe9, 0xd800, 0};
  CHECK(snprintf(buf, sizeof buf, "%.2ls", invalid) == 2);
  CHECK(!strcmp(buf, "\xc3\xa9"));
  errno = 0;
  CHECK(snprintf(buf, sizeof buf, "%ls", invalid) < 0 && errno == EILSEQ);
  errno = 0;
  CHECK(snprintf(buf, sizeof buf, "%lc", (wint_t)0xd800) < 0 && errno == EILSEQ);
  wchar_t wide[16];
  CHECK(swprintf(wide, 16, L"%4.2ls", text) == 4);
  CHECK(!wcscmp(wide, L"  \u00e9\u732b"));

  /* Cross both the stack buffer and a heap growth boundary, including
   * a character that would straddle the byte limit. */
  wchar_t many[401];
  for (int i = 0; i < 400; ++i) many[i] = 0x732b;
  many[400] = 0;
  char large[1201];
  CHECK(snprintf(large, sizeof large, "%ls", many) == 1200 && !large[1200]);
  for (int i = 0; i < 400; ++i) CHECK(!memcmp(large + 3*i, "\xe7\x8c\xab", 3));
  many[399] = 0xd800;
  CHECK(snprintf(NULL, 0, "%.1197ls", many) == 1197);
  CHECK(snprintf(NULL, 0, "%.512ls", many) == 510);
  errno = 0;
  CHECK(snprintf(NULL, 0, "%ls", many) < 0 && errno == EILSEQ);
  return 0;
}

/* Precision limits encoded bytes for snprintf and characters for swprintf.
 * Use known boundaries for one-, two-, three- and four-byte characters. */
static int fields(void)
{
  static const wchar_t text[] = { 'Q', 0xe9, 0x4e16, 0x1f333, 0 };
  static const char bytes[] = "Q\xc3\xa9\xe4\xb8\x96\xf0\x9f\x8c\xb3";
  static const int ends[] = { 1, 3, 6, 10 };
  for (int width = -19; width <= 19; width++) {
    int column = width < 0 ? -width : width;
    for (int precision = -1; precision <= 13; precision++) {
      int length = 0;
      for (int i = 0; i < 4; i++) {
        if (precision < 0 || ends[i] <= precision) length = ends[i];
      }
      int size = column > length ? column : length;
      char expected[32], out[32];
      memset(expected, ' ', size);
      memcpy(expected + (width > 0 ? size - length : 0), bytes, length);
      for (int cap = 0; cap <= 28; cap++) {
        int seen = -1;
        memset(out, '!', sizeof out);
        CHECK(snprintf(out, cap, "%*.*ls%n", width, precision, text, &seen) == size);
        CHECK(seen == size && out[cap] == '!');
        if (!cap) continue;
        int used = size < cap ? size : cap - 1;
        CHECK(!memcmp(out, expected, used) && out[used] == 0);
      }

      int chars = precision < 0 || precision > 4 ? 4 : precision;
      size = column > chars ? column : chars;
      wchar_t want[32], wide[32];
      for (int i = 0; i < size; i++) want[i] = ' ';
      for (int i = 0; i < chars; i++) want[(width > 0 ? size - chars : 0) + i] = text[i];
      want[size] = 0;
      int seen = -1;
      CHECK(swprintf(wide, 32, L"%*.*ls%n", width, precision, text, &seen) == size);
      CHECK(seen == size && !wcscmp(wide, want));
      seen = -1;
      CHECK(swprintf(wide, 32, L"%*.*s%n", width, precision, bytes, &seen) == size);
      CHECK(seen == size && !wcscmp(wide, want));
    }
  }
  return 0;
}

static int bounded(void)
{
  size_t page = getpagesize();
  char *base = mmap(NULL, 2 * page, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
  CHECK(base != MAP_FAILED && !mprotect(base, page, PROT_READ | PROT_WRITE));
  char *end = base + page;
  wchar_t *input = (wchar_t *)end - 1;
  *input = 0xe9;
  char buf[32];
  CHECK(snprintf(buf, sizeof buf, "%.2ls", input) == 2 && !strcmp(buf, "\xc3\xa9"));
  CHECK(snprintf(buf, sizeof buf, "%.0ls", (wchar_t *)end) == 0 && !buf[0]);
#ifdef NELIBC_STANDALONE
  /* Hybrid builds leave swprintf to the underlying runtime. */
  wchar_t wide[4];
  CHECK(swprintf(wide, 4, L"%.1ls", input) == 1 && wide[0] == *input && wide[1] == 0);
#endif
  memcpy(end - 4, "abcd", 4);
  CHECK(snprintf(buf, sizeof buf, "%.*s", 4, end - 4) == 4 && !strcmp(buf, "abcd"));
  for (int limit = 1; limit <= 16; limit++) {
    char *out = end - limit;
    out[-1] = '!';
    int n = -1;
    CHECK(snprintf(out, limit, "%-8s%05d%n", "ok", 13, &n) == 13);
    CHECK(n == 13 && out[-1] == '!');
    CHECK(!memcmp(out, "ok      00013", limit <= 13 ? limit - 1 : 13));
    CHECK(out[limit <= 13 ? limit - 1 : 13] == 0);
  }
  CHECK(!munmap(base, 2 * page));
  return 0;
}

int main(void)
{
  CHECK(!utf8());
  CHECK(!fields());
  CHECK(!bounded());
  /* Count discarded padding without spending time proportional to width. */
  char buf[4];
  int n = -1;
  CHECK(snprintf(buf, sizeof buf, "%*s%n", INT_MAX, "x", &n) == INT_MAX);
  CHECK(n == INT_MAX && !strcmp(buf, "   "));
  errno = 0;
  CHECK(snprintf(NULL, 0, "%*s!", INT_MAX, "") == -1 && errno == EOVERFLOW);
  return 0;
}
