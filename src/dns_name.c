/* Public DNS wire names, after musl 1.2.5 src/network/dn_{expand,skipname}.c.
 * These helpers allow forward references. The resolver's packet parser has
 * stricter rules about where compression pointers may point. */
#define _DEFAULT_SOURCE 1
#include <errno.h>
#include <resolv.h>
#include <stddef.h>

static int bad_name(void)
{
#if defined(__GLIBC__) && !defined(NELIBC_STANDALONE)
  errno = EMSGSIZE;
#endif
  return -1;
}

int dn_expand(const unsigned char *base, const unsigned char *end,
              const unsigned char *src, char *dest, int space)
{
  if (src < base || src >= end || space <= 0) return bad_name();
  const unsigned char *p = src;
  char *out = dest;
  int consumed = 0;
  unsigned wire = 1; /* Include the terminating root in the 255-byte limit. */
  size_t hops = 0;
  while (p < end) {
    unsigned len = *p++;
    if (len == 0) {
      *out = '\0';
      return consumed ? consumed : (int)(p - src);
    }
    if (len >= 192) {
      if (p == end) return bad_name();
      unsigned offset = ((len & 63) << 8) | *p++;
      /* Each pointer starts at a distinct 14-bit offset or forms a loop. */
      if (offset >= (size_t)(end - base) || ++hops > (size_t)(end - base) ||
          hops > 16384) return bad_name();
      if (!consumed) consumed = (int)(p - src);
      p = base + offset;
      continue;
    }
    if (len > 63 || len >= (size_t)(end - p) || (wire += len + 1) > 255)
      return bad_name();
    int sep = out != dest;
    if (space <= (int)len + sep) return bad_name();
    space -= (int)len + sep;
    if (sep) *out++ = '.';
    while (len--) {
      unsigned c = *p++;
#if defined(__GLIBC__) && !defined(NELIBC_STANDALONE)
      /* Match libresolv's presentation format for binary and special bytes. */
      if (c < 33 || c > 126) {
        if (space <= 3) return bad_name();
        space -= 3;
        *out++ = '\\';
        *out++ = '0' + c / 100;
        *out++ = '0' + c / 10 % 10;
        c = '0' + c % 10;
      } else if (c == '.' || c == '\\' || c == '"' || c == '$' ||
                 c == '(' || c == ')' || c == ';' || c == '@') {
        if (--space <= 0) return bad_name();
        *out++ = '\\';
      }
#endif
      *out++ = (char)c;
    }
  }
  return bad_name();
}

int dn_skipname(const unsigned char *src, const unsigned char *end)
{
  const unsigned char *p = src;
  while (p < end) {
    unsigned len = *p++;
    if (!len) return (int)(p - src);
    if (len >= 192) return p < end ? (int)(p - src) + 1 : bad_name();
    if (len > 63 || len >= (size_t)(end - p)) break;
    p += len;
  }
  return bad_name();
}
