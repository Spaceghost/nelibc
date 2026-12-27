/* Compile with the target runtime's own headers, errno and TLS. */
#include <errno.h>
#include <stddef.h>
#include <string.h>
#if defined(NELIBC_FTLC)
#if !defined(__FTLC__) || !defined(__x86_64__) || !defined(__linux__)
#error "libnelibc-ftlc requires FTLC targeting x86-64 Linux"
#endif
#elif !defined(__COSMOPOLITAN__)
#error "libnelibc-cosmo requires Cosmopolitan"
#endif

int *nelibc_errno_location(void) { return &errno; }
int nelibc_radix_character(void) { return '.'; }
static _Thread_local char *strtok_cursor;
static _Thread_local char signal_buffer[128];
char **nelibc_strtok_state(void) { return &strtok_cursor; }
char *nelibc_strsignal_buffer(void) { return signal_buffer; }
/* Byte collation and a decimal point in both C-locale profiles. In
 * Cosmopolitan the _l functions alias the public symbols we supply. */
int nelibc_locale_strcoll(const char *a, const char *b) {
  return strcmp(a, b);
}
size_t nelibc_locale_strxfrm(char *out, const char *in, size_t n) {
  size_t length = strlen(in);
  if (n) {
    size_t count = length < n ? length : n - 1;
    memcpy(out, in, count);
    out[count] = 0;
  }
  return length;
}
