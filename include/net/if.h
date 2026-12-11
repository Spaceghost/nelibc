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
struct if_nameindex {
  unsigned int if_index;
  char *if_name;
};
struct if_nameindex *if_nameindex(void);
void if_freenameindex(struct if_nameindex *list);

#ifdef __cplusplus
}
#endif

#else

#include_next <net/if.h>

#endif

#endif
