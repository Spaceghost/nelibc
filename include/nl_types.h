#ifndef NELIBC_NL_TYPES_WRAPPER_H
#define NELIBC_NL_TYPES_WRAPPER_H

#ifdef NELIBC_STANDALONE

#define NL_SETD 1
#define NL_CAT_LOCALE 1

typedef void *nl_catd;
typedef int nl_item;

#ifdef __cplusplus
extern "C" {
#endif

nl_catd catopen(const char *name, int flag);
char *catgets(nl_catd catalog, int set, int message, const char *fallback);
int catclose(nl_catd catalog);

#ifdef __cplusplus
}
#endif

#else
#include_next <nl_types.h>
#endif
#endif
