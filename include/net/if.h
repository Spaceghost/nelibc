#ifndef NELIBC_NET_IF_WRAPPER_H
#define NELIBC_NET_IF_WRAPPER_H

#ifdef NELIBC_STANDALONE

#include <linux/if.h>

#define IF_NAMESIZE IFNAMSIZ

#ifdef __cplusplus
extern "C" {
#endif

unsigned int if_nametoindex(const char *name);
char *if_indextoname(unsigned int index, char *name);

#ifdef __cplusplus
}
#endif

#else

#include_next <net/if.h>

#endif

#endif
