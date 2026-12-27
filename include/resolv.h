#ifndef NELIBC_RESOLV_WRAPPER_H
#define NELIBC_RESOLV_WRAPPER_H

/* Standalone hostname lookup is exposed through <netdb.h>. This header
 * exposes allocation-free DNS name and packet helpers. */
#ifdef NELIBC_STANDALONE

#include <arpa/nameser.h>

#ifdef __cplusplus
extern "C" {
#endif

int dn_comp(const char *, unsigned char *, int, unsigned char **, unsigned char **);
int dn_expand(const unsigned char *, const unsigned char *, const unsigned char *, char *, int);
int dn_skipname(const unsigned char *, const unsigned char *);

#ifdef __cplusplus
}
#endif

#else

#include_next <resolv.h>

#endif

#endif
