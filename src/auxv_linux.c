/* The initial stack retains auxv even when setenv replaces environ. */
#include <errno.h>
#include <stdlib.h>
#include <sys/auxv.h>
#include <unistd.h>
#include "sys/auxv_linux.h"

static const nelibc_auxv_t *initial_auxv;
static int secure = 1;
/* Keep the first matching entry for the common Linux keys. A pointer
 * distinguishes a present zero from a missing key without extra flags. */
static const nelibc_auxv_t *common[AT_EXECFN + 1];
static unsigned long last_type;

/* Keep the caller-selected name even when it differs from AT_EXECFN.
 * The initial stack owns both strings for the lifetime of the program. */
char *program_invocation_name;
char *program_invocation_short_name;

void nelibc_init_process(const nelibc_auxv_t *vector, char *argv0)
{
  program_invocation_name = program_invocation_short_name = argv0;
  if (argv0)
    for (char *p = argv0; *p; ++p)
      if (*p == '/') program_invocation_short_name = p + 1;
  nelibc_init_auxv(vector);
}

/* Run once before constructors. On x86-64 this also precedes TLS setup,
 * so do not touch errno or call functions that depend on libc startup. */
void nelibc_init_auxv(const nelibc_auxv_t *vector)
{
  unsigned long uid = 0, euid = 0, gid = 0, egid = 0, flag = 0;
  if (initial_auxv)
    for (unsigned int i = 0; i <= AT_EXECFN; ++i) common[i] = NULL;
  initial_auxv = vector;
  last_type = 0;
  for (const nelibc_auxv_t *p = vector; p->a_type != AT_NULL; ++p) {
    if (p->a_type > last_type) last_type = p->a_type;
    if (p->a_type <= AT_EXECFN && !common[p->a_type]) common[p->a_type] = p;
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
  if (type <= AT_EXECFN) return common[type];
  if (type > last_type) return NULL;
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
