#ifndef NELIBC_STDLIB_EXTENSIONS_H
#define NELIBC_STDLIB_EXTENSIONS_H

#include <stddef.h>
#include "nelibc_attributes.h"

#if defined(_GNU_SOURCE) || defined(NELIBC_STANDALONE)
#include <locale.h>
#endif

/* C11 declares these _Noreturn; the GNU attribute says the same in every
 * dialect GCC, clang and TinyCC accept, and matches glibc's declarations. */
#ifndef NELIBC_NORETURN
#if defined(__GNUC__) || defined(__clang__) || defined(__TINYC__)
#define NELIBC_NORETURN __attribute__((__noreturn__))
#else
#define NELIBC_NORETURN
#endif
#endif

NELIBC_NORETURN void exit(int status);
NELIBC_NORETURN void _Exit(int status);
int atexit(void (*function)(void));
NELIBC_NORETURN void abort(void);
int system(const char *command);
int getsubopt(char **optionp, char *const *tokens, char **valuep);
int mblen(const char *text, size_t size);
int mbtowc(wchar_t *__restrict wide, const char *__restrict text, size_t size);
int wctomb(char *output, wchar_t wide);
size_t mbstowcs(wchar_t *__restrict output, const char *__restrict text, size_t limit);
size_t wcstombs(char *__restrict output, const wchar_t *__restrict wide_text, size_t limit);

/* Nelua checks overflow, then delegates to this build's matching realloc. */
void *reallocarray(void *ptr, size_t count, size_t size);

#if defined(_GNU_SOURCE) || defined(NELIBC_STANDALONE)
/* GNU context-aware sort. */
void qsort_r(void *base, size_t count, size_t width,
             int (*compare)(const void *, const void *, void *), void *context);
#endif

/* Hybrid archives keep these on the host allocator; standalone uses Nelibc. */
void *aligned_alloc(size_t alignment, size_t size);
int posix_memalign(void **memptr, size_t alignment, size_t size);

char *getenv(const char *name);
int clearenv(void);
int setenv(const char *name, const char *value, int overwrite);
int unsetenv(const char *name);
int putenv(char *string);
char *realpath(const char *__restrict path, char *__restrict resolved_path);
float strtof(const char *__restrict text, char **__restrict end_text);
double strtod(const char *__restrict text, char **__restrict end_text);
long double strtold(const char *__restrict text, char **__restrict end_text);
#if defined(_GNU_SOURCE) || defined(NELIBC_STANDALONE)
float strtof_l(const char *__restrict text, char **__restrict end_text, locale_t locale);
double strtod_l(const char *__restrict text, char **__restrict end_text, locale_t locale);
long double strtold_l(const char *__restrict text, char **__restrict end_text, locale_t locale);
long strtol_l(const char *__restrict text, char **__restrict end_text, int base, locale_t locale);
unsigned long strtoul_l(const char *__restrict text, char **__restrict end_text, int base, locale_t locale);
long long strtoll_l(const char *__restrict text, char **__restrict end_text, int base, locale_t locale);
unsigned long long strtoull_l(const char *__restrict text, char **__restrict end_text, int base, locale_t locale);
long __isoc23_strtol_l(const char *__restrict text, char **__restrict end_text, int base, locale_t locale);
unsigned long __isoc23_strtoul_l(const char *__restrict text, char **__restrict end_text, int base, locale_t locale);
long long __isoc23_strtoll_l(const char *__restrict text, char **__restrict end_text, int base, locale_t locale);
unsigned long long __isoc23_strtoull_l(const char *__restrict text, char **__restrict end_text, int base, locale_t locale);
#endif
long strtol(const char *__restrict text, char **__restrict end_text, int base);
unsigned long strtoul(const char *__restrict text, char **__restrict end_text, int base);
long long strtoll(const char *__restrict text, char **__restrict end_text, int base);
unsigned long long strtoull(const char *__restrict text, char **__restrict end_text, int base);
long __isoc23_strtol(const char *__restrict text, char **__restrict end_text, int base);
unsigned long __isoc23_strtoul(const char *__restrict text, char **__restrict end_text, int base);
long long __isoc23_strtoll(const char *__restrict text, char **__restrict end_text, int base);
unsigned long long __isoc23_strtoull(const char *__restrict text, char **__restrict end_text, int base);
int atoi(const char *text);
long atol(const char *text);
long long atoll(const char *text);
double atof(const char *text);
int abs(int value) NELIBC_CONST;
long labs(long value) NELIBC_CONST;
long long llabs(long long value) NELIBC_CONST;
int rand(void);
int rand_r(unsigned int *seed);
void srand(unsigned int seed);
int mkstemp(char *pattern);
int mkstemps(char *pattern, int suffix_length);
int mkostemp(char *pattern, int flags);
int mkostemps(char *pattern, int suffix_length, int flags);
char *mkdtemp(char *pattern);
void qsort(void *base, size_t count, size_t width,
           int (*compare)(const void *, const void *));
void *bsearch(const void *key, const void *base, size_t count,
              size_t width, int (*compare)(const void *, const void *));

#endif
