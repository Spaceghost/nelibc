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
