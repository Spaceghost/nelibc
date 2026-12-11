#ifndef NELIBC_LIBGEN_WRAPPER_H
#define NELIBC_LIBGEN_WRAPPER_H

/* Both profiles provide the POSIX basename and dirname implementations in
 * src/unistd.nelua; both may modify their argument. */
#ifdef NELIBC_STANDALONE

#ifdef __cplusplus
extern "C" {
#endif

char *dirname(char *);
char *basename(char *);

#ifdef __cplusplus
}
#endif

#else

#include_next <libgen.h>
/* glibc maps basename to __xpg_basename here. Use Nelibc's POSIX symbol. */
#ifdef basename
#undef basename
#endif
#ifdef __cplusplus
extern "C" {
#endif
char *dirname(char *);
char *basename(char *);
#ifdef __cplusplus
}
#endif

#endif

#endif
