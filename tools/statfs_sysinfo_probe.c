#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stddef.h>
#include <stdio.h>
#include <string.h>
#include <sys/statfs.h>
#include <sys/sysinfo.h>
#include <unistd.h>

_Static_assert(sizeof(struct statfs) == 120, "Linux statfs ABI changed");
_Static_assert(sizeof(struct sysinfo) >= 112, "Linux sysinfo ABI changed");
_Static_assert(offsetof(struct sysinfo, mem_unit) == 104,
               "Linux sysinfo field layout changed");

static void report(const char *name, int result)
{
  printf("%s,%d,%d\n", name, result, errno);
}

int main(void)
{
  struct statfs by_path, by_fd;
  struct sysinfo system;
  errno = 0;
  report("statfs-null-path", statfs(0, &by_path));
  errno = 0;
  report("statfs-missing", statfs("/nelibc-statfs-missing", &by_path));
  errno = 0;
  report("fstatfs-bad-fd", fstatfs(-1, &by_fd));
  errno = 0;
  report("sysinfo-null", sysinfo(0));

  errno = 0;
  int rc = statfs("/proc", &by_path);
  report("statfs-proc", rc);
  if (rc) return 1;
  int fd = open("/proc", O_RDONLY | O_DIRECTORY);
  if (fd < 0) return 2;
  errno = 0;
  rc = fstatfs(fd, &by_fd);
  report("fstatfs-proc", rc);
  if (rc || close(fd)) return 3;
  printf("statfs-fields,%ld,%ld,%ld,%ld,%ld,%d\n",
         (long)by_path.f_type, (long)by_path.f_bsize,
         (long)by_path.f_namelen, (long)by_path.f_frsize,
         (long)by_path.f_flags,
         by_path.f_type == by_fd.f_type && by_path.f_bsize == by_fd.f_bsize &&
         by_path.f_namelen == by_fd.f_namelen &&
         by_path.f_frsize == by_fd.f_frsize && by_path.f_flags == by_fd.f_flags);

  errno = 0;
  memset(&system, 0xa5, sizeof system);
  rc = sysinfo(&system);
  report("sysinfo", rc);
  if (rc) return 4;
  printf("sysinfo-invariants,%d,%d,%d,%d\n",
         system.uptime > 0, system.mem_unit > 0,
         system.totalram >= system.freeram, system.procs > 0);
  int tail_unchanged = 1;
  for (size_t i = 112; i < sizeof system; i++)
    if (((const unsigned char *)&system)[i] != 0xa5) tail_unchanged = 0;
  printf("sysinfo-public-tail-unchanged,%d\n", tail_unchanged);
  return 0;
}
