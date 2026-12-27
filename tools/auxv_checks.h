#ifndef NELIBC_AUXV_CHECKS_H
#define NELIBC_AUXV_CHECKS_H

#include "../src/sys/auxv_linux.h"

/* Exercise the startup decisions without changing credentials. Restore
 * the kernel's vector before returning to the rest of the smoke. */
static int check_secure_env(const char *name, const nelibc_auxv_t *original)
{
  const char *value = getenv(name);
  if (!value || issetugid() || secure_getenv(name) != value) return 31;
  if (__errno_location() != &errno) return 32;
  char *entries[] = { "", "A", "ABC", "AB=prefix", "ABC=first", "ABC=second", "D=", NULL };
  char **saved = environ;
  environ = entries;
  int valid = !getenv("") && !getenv("=") && !getenv("A") && !getenv("ABC=f") &&
              !getenv("ABC=") && getenv("AB") == entries[3] + 3 &&
              getenv("ABC") == entries[4] + 4 && secure_getenv("D") == entries[6] + 2;
  environ = saved;
  if (!valid) return 40;
  nelibc_auxv_t vector[] = {
    { AT_UID, { 101 } }, { AT_EUID, { 101 } },
    { AT_GID, { 102 } }, { AT_EGID, { 102 } },
    { AT_SECURE, { 0 } }, { AT_BASE, { 0 } }, { AT_BASE, { 1 } },
    { 127, { 43 } }, { AT_NULL, { 0 } }
  };
  int rc = 0;
  for (int i = 0; i < 6; ++i) {
    errno = EINVAL;
    if (i < 5) ++vector[i].a_un.a_val;
    nelibc_init_auxv(vector);
    if (i < 5) --vector[i].a_un.a_val;
    if (getauxval(AT_BASE) || getauxval(127) != 43 || errno != EINVAL ||
        getauxval(126) || errno != ENOENT || getauxval(AT_NULL) ||
        getauxval(AT_PHDR) || errno != ENOENT) {
      rc = 39;
      break;
    }
    errno = EINVAL;
    if (issetugid() != (i < 5) || secure_getenv(name) != (i < 5 ? NULL : value) ||
        getenv(name) != value || errno != EINVAL) {
      rc = 33 + i;
      break;
    }
  }
  nelibc_init_auxv(original);
  return rc;
}

static const nelibc_auxv_t *initial_vector(char **envp)
{
  while (*envp) ++envp;
  return (const nelibc_auxv_t *)(envp + 1);
}
#endif
