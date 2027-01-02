#ifndef NELIBC_ERR_WRAPPER_H
#define NELIBC_ERR_WRAPPER_H

#ifdef NELIBC_STANDALONE
#include <stdarg.h>

#ifdef __cplusplus
extern "C" {
#endif

void warn(const char *format, ...);
void warnx(const char *format, ...);
void vwarn(const char *format, va_list args);
void vwarnx(const char *format, va_list args);
void err(int status, const char *format, ...) __attribute__((__noreturn__));
void errx(int status, const char *format, ...) __attribute__((__noreturn__));
void verr(int status, const char *format, va_list args) __attribute__((__noreturn__));
void verrx(int status, const char *format, va_list args) __attribute__((__noreturn__));

#ifdef __cplusplus
}
#endif
#else
#include_next <err.h>
#endif
#endif
