/* Public DNS wire names, after musl 1.2.5 src/network/dn_{expand,skipname}.c.
 * These helpers allow forward references. The resolver's packet parser has
 * stricter rules about where compression pointers may point. */
#define _DEFAULT_SOURCE 1
#include <arpa/nameser.h>
#include <errno.h>
#include <resolv.h>
#include <stddef.h>
#include <string.h>

#if defined(__GLIBC__) && !defined(NELIBC_STANDALONE)
#define DNS_ESCAPE_LABELS 1
#else
#define DNS_ESCAPE_LABELS 0
#endif

static int bad_name(void)
{
#if DNS_ESCAPE_LABELS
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
#if DNS_ESCAPE_LABELS
  unsigned wire = 1; /* Escapes can make the text longer than the wire name. */
#else
  /* The literal form drops the first length and replaces the rest with
   * dots. Its 254 bytes including NUL enforce the 255-byte wire limit. */
  if (space > 254) space = 254;
#endif
  size_t size = end - base;
  unsigned hops = size < 16384 ? (unsigned)size : 16384;
  for (;;) {
    unsigned len = *p++;
    if (len == 0) {
      *out = '\0';
      return consumed ? consumed : (int)(p - src);
    }
    if (len >= 192) {
      if (p == end) return bad_name();
      unsigned offset = ((len & 63) << 8) | *p++;
      /* A repeated 14-bit destination would form a loop. */
      if (offset >= size || hops == 0) return bad_name();
      --hops;
      if (!consumed) consumed = (int)(p - src);
      p = base + offset;
      continue;
    }
    /* Leave a byte to read on the next iteration, even for the root. */
    if (len > 63 || len >= (size_t)(end - p)) return bad_name();
    int sep = out != dest;
    space -= (int)len + sep;
    if (space <= 0) return bad_name();
    if (sep) *out++ = '.';
#if DNS_ESCAPE_LABELS
    if ((wire += len + 1) > 255) return bad_name();
    do {
      unsigned c = *p++;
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
      *out++ = (char)c;
    } while (--len);
#else
    if (len < 8) {
      do *out++ = (char)*p++; while (--len);
    } else {
      memcpy(out, p, len);
      out += len;
      p += len;
    }
#endif
  }
}

int dn_skipname(const unsigned char *src, const unsigned char *end)
{
  const unsigned char *p = src;
  if (p >= end) return bad_name();
  for (;;) {
    unsigned len = *p;
    if (!len) return (int)(p - src) + 1;
    if (len > 63) {
      if (len >= 192 && end - p >= 2) return (int)(p - src) + 2;
      return bad_name();
    }
    if (len + 1 >= (size_t)(end - p)) return bad_name();
    p += len + 1;
  }
}

int ns_name_uncompress(const unsigned char *base, const unsigned char *end,
                       const unsigned char *src, char *dest, size_t space)
{
  /* Even if every byte required a decimal escape, 1025 bytes would suffice. */
  int n = dn_expand(base, end, src, dest, space < NS_MAXDNAME ? (int)space : NS_MAXDNAME);
#if DNS_ESCAPE_LABELS
  if (n > 0 && !dest[0]) {
    if (space < 2) n = -1;
    else { dest[0] = '.'; dest[1] = 0; }
  }
#endif
  if (n < 0) errno = EMSGSIZE;
  return n;
}

/* musl's macro references this table in the same archive member as its
 * ns_parserr. Supply the table here so the linker needs only one parser. */
#ifdef ns_msg_getflag
#undef ns_msg_getflag
#define DNS_FLAGS _ns_flagdata
const struct _ns_flagdata _ns_flagdata[16] = {
#else
#define DNS_FLAGS dns_flags
static const struct { int mask, shift; } dns_flags[] = {
#endif
  {0x8000, 15}, {0x7800, 11}, {0x0400, 10}, {0x0200, 9}, {0x0100, 8},
  {0x0080, 7}, {0x0040, 6}, {0x0020, 5}, {0x0010, 4}, {0x000f, 0}
};

int ns_msg_getflag(ns_msg msg, int flag)
{
  if ((unsigned)flag >= ns_f_max) return 0;
  return (msg._flags & DNS_FLAGS[flag].mask) >> DNS_FLAGS[flag].shift;
}
