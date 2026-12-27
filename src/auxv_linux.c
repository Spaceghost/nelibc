/* The initial stack retains auxv even when setenv replaces environ. */
#include <errno.h>
#include <stdlib.h>
#include <sys/auxv.h>
#include <unistd.h>
#include "sys/auxv_linux.h"

static const nelibc_auxv_t *initial_auxv;
static int secure = 1;

/* Run once before constructors. On x86-64 this also precedes TLS setup,
 * so do not touch errno or call functions that depend on libc startup. */
void nelibc_init_auxv(const nelibc_auxv_t *vector)
{
  unsigned long uid = 0, euid = 0, gid = 0, egid = 0, flag = 0;
  initial_auxv = vector;
  for (const nelibc_auxv_t *p = vector; p->a_type != AT_NULL; ++p) {
    switch (p->a_type) {
      case AT_UID: uid = p->a_un.a_val; break;
      case AT_EUID: euid = p->a_un.a_val; break;
      case AT_GID: gid = p->a_un.a_val; break;
      case AT_EGID: egid = p->a_un.a_val; break;
      case AT_SECURE: flag = p->a_un.a_val; break;
    }
  }
  secure = flag || uid != euid || gid != egid;
}

const nelibc_auxv_t *nelibc_find_auxv(unsigned long type)
{
  if (initial_auxv)
    for (const nelibc_auxv_t *p = initial_auxv; p->a_type != AT_NULL; ++p)
      if (p->a_type == type) return p;
  return NULL;
}

unsigned long getauxval(unsigned long type)
{
  const nelibc_auxv_t *entry = nelibc_find_auxv(type);
  if (entry) return entry->a_un.a_val;
  errno = ENOENT;
  return 0;
}

int issetugid(void)
{
  return secure;
}

char *secure_getenv(const char *name)
{
  return secure ? NULL : getenv(name);
}
