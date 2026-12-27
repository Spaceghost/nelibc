#ifndef NELIBC_STDIO_EXT_H
#define NELIBC_STDIO_EXT_H

#ifndef NELIBC_STANDALONE
#include_next <stdio_ext.h>
#else
#include <stdio.h>

#ifdef __cplusplus
extern "C" {
#endif

#define FSETLOCKING_QUERY 0
#define FSETLOCKING_INTERNAL 1
#define FSETLOCKING_BYCALLER 2

void _flushlbf(void);
int __fsetlocking(FILE *stream, int type);
int __freading(FILE *stream);
int __fwriting(FILE *stream);
int __freadable(FILE *stream);
int __fwritable(FILE *stream);
int __flbf(FILE *stream);
size_t __fbufsize(FILE *stream);
size_t __fpending(FILE *stream);
int __fpurge(FILE *stream);
void __fseterr(FILE *stream);

/* A pointer is valid only until the next operation on the stream. Hold the
 * stream lock across inspection and consumption if the stream is shared. */
size_t __freadahead(FILE *stream);
const char *__freadptr(FILE *stream, size_t *available);
void __freadptrinc(FILE *stream, size_t count);

#ifdef __cplusplus
}
#endif
#endif
#endif
