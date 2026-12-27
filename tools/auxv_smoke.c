#include <errno.h>
#include <stdlib.h>
#include <sys/auxv.h>
#include <unistd.h>
#include "auxv_checks.h"

/* A static process has a valid zero AT_BASE. The initial vector must
 * survive replacement of the environment by the libc allocator. */
int main(void) {
  if (!getauxval(AT_PHDR) || !getauxval(AT_PHNUM) || !getauxval(AT_PAGESZ)) return 1;
  errno = EINVAL;
  if (getauxval(AT_BASE) || errno != EINVAL) return 2;
  if (getauxval(~0UL) || errno != ENOENT) return 3;
  const nelibc_auxv_t *original = initial_vector(environ);
  if (setenv("NELIBC_AUXV_PROBE", "1", 1)) return 4;
  errno = EINVAL;
  if (getauxval(AT_UID) != getuid() || errno != EINVAL) return 5;
  return check_secure_env("NELIBC_AUXV_PROBE", original);
}
