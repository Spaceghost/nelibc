#ifndef NELIBC_ARPA_NAMESER_WRAPPER_H
#define NELIBC_ARPA_NAMESER_WRAPPER_H

#ifdef NELIBC_STANDALONE

/* The standalone profile currently provides the integer-field subset. */
#ifdef __cplusplus
extern "C" {
#endif

unsigned int ns_get16(const unsigned char *);
unsigned long ns_get32(const unsigned char *);
void ns_put16(unsigned int, unsigned char *);
void ns_put32(unsigned long, unsigned char *);

#ifdef __cplusplus
}
#endif

#define NS_GET16(value, cursor) ((void)((value) = ns_get16(((cursor) += 2) - 2)))
#define NS_GET32(value, cursor) ((void)((value) = ns_get32(((cursor) += 4) - 4)))
#define NS_PUT16(value, cursor) ns_put16((value), ((cursor) += 2) - 2)
#define NS_PUT32(value, cursor) ns_put32((value), ((cursor) += 4) - 4)

#else

#include_next <arpa/nameser.h>

#endif

#endif
