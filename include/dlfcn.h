#ifndef NELIBC_DLFCN_WRAPPER_H
#define NELIBC_DLFCN_WRAPPER_H

#ifdef NELIBC_STANDALONE

#define RTLD_LAZY 1
#define RTLD_NOW 2
#define RTLD_NOLOAD 4
#define RTLD_DEEPBIND 8
#define RTLD_GLOBAL 0x100
#define RTLD_LOCAL 0
#define RTLD_NODELETE 0x1000
#define RTLD_DEFAULT ((void *)0)
#define RTLD_NEXT ((void *)-1)

#ifdef __cplusplus
extern "C" {
#endif

int dlclose(void *handle);
char *dlerror(void);
void *dlopen(const char *filename, int flags);
void *dlsym(void *handle, const char *name);

#ifdef __cplusplus
}
#endif

#else

#include_next <dlfcn.h>

#endif

#endif
