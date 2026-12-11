#ifndef NELIBC_NETINET_ETHER_WRAPPER_H
#define NELIBC_NETINET_ETHER_WRAPPER_H

#ifdef NELIBC_STANDALONE

#include <net/ethernet.h>

/* The standalone profile currently provides the text-conversion subset. */
#ifdef __cplusplus
extern "C" {
#endif

char *ether_ntoa(const struct ether_addr *);
char *ether_ntoa_r(const struct ether_addr *, char *);
struct ether_addr *ether_aton(const char *);
struct ether_addr *ether_aton_r(const char *, struct ether_addr *);

#ifdef __cplusplus
}
#endif

#else

#include_next <netinet/ether.h>

#endif

#endif
