#ifndef NELIBC_GLOB_WRAPPER_H
#define NELIBC_GLOB_WRAPPER_H

#ifdef NELIBC_STANDALONE
#include <stddef.h>

#ifdef __cplusplus
extern "C" {
#endif

/* Keep the standalone layout compatible with musl, including its reserved
 * space. Applications own gl_offs when requesting GLOB_DOOFFS. */
typedef struct {
  size_t gl_pathc;
  char **gl_pathv;
  size_t gl_offs;
  int __reserved;
  void *__padding[5];
} glob_t;

#define GLOB_ERR      0x01
#define GLOB_MARK     0x02
#define GLOB_NOSORT   0x04
#define GLOB_DOOFFS   0x08
#define GLOB_NOCHECK  0x10
#define GLOB_APPEND   0x20
#define GLOB_NOESCAPE 0x40
#define GLOB_PERIOD   0x80

#define GLOB_NOSPACE 1
#define GLOB_ABORTED 2
#define GLOB_NOMATCH 3

int glob(const char *__restrict pattern, int flags,
         int (*errfunc)(const char *, int), glob_t *__restrict result);
void globfree(glob_t *result);

#ifdef _LARGEFILE64_SOURCE
#define glob64 glob
#define globfree64 globfree
#define glob64_t glob_t
#endif

#ifdef __cplusplus
}
#endif
#else
#include_next <glob.h>
#endif
#endif
