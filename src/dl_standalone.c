#include <dlfcn.h>
#include <stddef.h>

/* Fixed-address standalone executables have no dynamic symbol table or loader. */
static _Thread_local unsigned int dl_failed;
static char no_loader[] = "Dynamic loading is unavailable in standalone Nelibc";

void *dlopen(const char *filename, int flags)
{
  (void)filename;
  (void)flags;
  dl_failed = 1;
  return NULL;
}

void *dlsym(void *handle, const char *name)
{
  (void)handle;
  (void)name;
  dl_failed = 1;
  return NULL;
}

int dlclose(void *handle)
{
  (void)handle;
  dl_failed = 1;
  return -1;
}

char *dlerror(void)
{
  if (!dl_failed) return NULL;
  dl_failed = 0;
  return no_loader;
}
