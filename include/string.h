#ifndef NELIBC_STRING_H
#define NELIBC_STRING_H

#ifndef NELIBC_STANDALONE
#include <features.h>
#endif
#include <stddef.h>
#include "nelibc_attributes.h"

size_t strlen(const char *s) NELIBC_PURE;
size_t strnlen(const char *s, size_t maxlen) NELIBC_PURE;
char *strdup(const char *s);
char *strndup(const char *s, size_t n);
int strcmp(const char *a, const char *b) NELIBC_PURE;
int strverscmp(const char *left, const char *right) NELIBC_PURE;
int strcasecmp(const char *a, const char *b) NELIBC_PURE;
int strcoll(const char *a, const char *b);
int strncmp(const char *a, const char *b, size_t n) NELIBC_PURE;
int strncasecmp(const char *a, const char *b, size_t n) NELIBC_PURE;
size_t strxfrm(char *__restrict dest, const char *__restrict src, size_t n);
char *strcpy(char *__restrict dest, const char *__restrict src);
size_t strlcpy(char *__restrict dest, const char *__restrict src, size_t dstsize);
size_t strlcat(char *__restrict dest, const char *__restrict src, size_t dstsize);
char *stpcpy(char *__restrict dest, const char *__restrict src);
char *strcat(char *__restrict dest, const char *__restrict src);
char *strncat(char *__restrict dest, const char *__restrict src, size_t n);
char *strncpy(char *__restrict dest, const char *__restrict src, size_t n);
char *stpncpy(char *__restrict dest, const char *__restrict src, size_t n);
char *strchr(const char *s, int c) NELIBC_PURE;
char *strchrnul(const char *s, int c) NELIBC_PURE;
char *strrchr(const char *s, int c) NELIBC_PURE;
char *strstr(const char *haystack, const char *needle) NELIBC_PURE;
char *strcasestr(const char *haystack, const char *needle) NELIBC_PURE;
size_t strspn(const char *s, const char *accept) NELIBC_PURE;
size_t strcspn(const char *s, const char *reject) NELIBC_PURE;
char *strpbrk(const char *s, const char *accept) NELIBC_PURE;
char *strtok(char *__restrict s, const char *__restrict delim);
char *strtok_r(char *__restrict s, const char *__restrict delim, char **__restrict saveptr);
char *strsep(char **__restrict stringp, const char *__restrict delim);
char *strerror(int errnum);
int nelibc_strerror_r(int errnum, char *buf, size_t buflen);
char *nelibc_gnu_strerror_r(int errnum, char *buf, size_t buflen);
/* Select GNU or XSI declarations by feature mode; hybrid GNU stays on host. */
#if defined(_GNU_SOURCE) && defined(NELIBC_STANDALONE)
#define strerror_r nelibc_gnu_strerror_r
#elif defined(_GNU_SOURCE) && defined(__GLIBC__)
char *strerror_r(int errnum, char *buf, size_t buflen);
#else
#define strerror_r nelibc_strerror_r
#endif
void *memcpy(void *__restrict dest, const void *__restrict src, size_t n);
void *mempcpy(void *__restrict dest, const void *__restrict src, size_t n);
void *memmove(void *dest, const void *src, size_t n);
void *memccpy(void *__restrict dest, const void *__restrict src, int c, size_t n);
void *memset(void *dest, int value, size_t n);
void explicit_bzero(void *dest, size_t n);
int memcmp(const void *a, const void *b, size_t n) NELIBC_PURE;
void *memchr(const void *s, int c, size_t n) NELIBC_PURE;
void *memrchr(const void *s, int c, size_t n) NELIBC_PURE;
void *memmem(const void *haystack, size_t haystack_len, const void *needle, size_t needle_len) NELIBC_PURE;

/* POSIX.1-2008 locale-object and signal-description entry points. */
#if defined(_GNU_SOURCE) || defined(NELIBC_STANDALONE) || \
    (defined(_POSIX_C_SOURCE) && _POSIX_C_SOURCE >= 200809L) || \
    (defined(_XOPEN_SOURCE) && _XOPEN_SOURCE >= 700)
#include <locale.h>
int strcoll_l(const char *a, const char *b, locale_t locale);
size_t strxfrm_l(char *__restrict dest, const char *__restrict src, size_t n, locale_t locale);
char *strerror_l(int errnum, locale_t locale);
char *strsignal(int signal);
#endif

#endif
