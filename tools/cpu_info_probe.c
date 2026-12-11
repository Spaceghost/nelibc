#define _GNU_SOURCE
#include <errno.h>
#include <sched.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/sysinfo.h>
#include <unistd.h>

int main(void)
{
  int ok = 1;
  int n = get_nprocs();
  int configured = get_nprocs_conf();
  long pages = get_phys_pages();
  long free_pages = get_avphys_pages();
  long free_pages_sysconf = sysconf(_SC_AVPHYS_PAGES);
  if (setenv("NELIBC_CPU_INFO_VDSO", "1", 1)) return 2;
  int cpu = sched_getcpu();
  int checks[] = {
    n > 0 && n == sysconf(_SC_NPROCESSORS_ONLN),
    configured > 0 && configured == sysconf(_SC_NPROCESSORS_CONF),
    pages > 0 && pages == sysconf(_SC_PHYS_PAGES),
    free_pages > 0 && free_pages_sysconf > 0 && free_pages_sysconf <= pages,
    free_pages <= pages,
    cpu == 0
  };
  const char *names[] = {
    "online-cpus", "configured-cpus", "physical-pages", "available-pages",
    "free-below-total", "pinned-cpu"
  };
  for (unsigned i = 0; i < sizeof checks / sizeof checks[0]; ++i) {
    printf("%s,%d\n", names[i], checks[i]);
    if (!checks[i]) ok = 0;
  }

  double loads[4] = {-7, -7, -7, -7};
  errno = EDOM;
  int negative = getloadavg(loads, -1);
  /* glibc returns 0 here; musl returns -1. Both leave the buffer alone. */
  int negative_ok = (negative == -1 || negative == 0) && loads[0] == -7;
  printf("load-negative,%d\n", negative_ok);
  if (!negative_ok) ok = 0;
  int zero_ok = getloadavg(NULL, 0) == 0 && loads[0] == -7;
  printf("load-zero,%d\n", zero_ok);
  if (!zero_ok) ok = 0;
  int count = getloadavg(loads, 4);
  int loads_ok = count == 3 && loads[0] >= 0 && loads[1] >= 0 &&
                 loads[2] >= 0 && loads[3] == -7;
  printf("load-three,%d\n", loads_ok);
  if (!loads_ok) ok = 0;
  return ok ? 0 : 1;
}
