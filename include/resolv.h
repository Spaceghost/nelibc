#ifndef NELIBC_RESOLV_WRAPPER_H
#define NELIBC_RESOLV_WRAPPER_H

/* Standalone hostname lookup is exposed through <netdb.h>. This header
 * exposes the DNS name helpers implemented in src/stdio_extras_adapter.c. */
#ifdef NELIBC_STANDALONE

#ifdef __cplusplus
extern "C" {
#endif

int dn_expand(const unsigned char *, const unsigned char *, const unsigned char *, char *, int);
int dn_skipname(const unsigned char *, const unsigned char *);

#ifdef __cplusplus
}
#endif

#else

#include_next <resolv.h>

#endif

#endif
