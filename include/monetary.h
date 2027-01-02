#ifndef NELIBC_MONETARY_WRAPPER_H
#define NELIBC_MONETARY_WRAPPER_H

#ifdef NELIBC_STANDALONE

#include <locale.h>
#include <stddef.h>
#include <sys/types.h>

#ifdef __cplusplus
extern "C" {
#endif

ssize_t strfmon(char *s, size_t size, const char *format, ...);
ssize_t strfmon_l(char *s, size_t size, locale_t locale, const char *format, ...);

#ifdef __cplusplus
}
#endif

#else
#include_next <monetary.h>
#endif
#endif
