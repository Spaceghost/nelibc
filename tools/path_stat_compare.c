#define _GNU_SOURCE
#include <fcntl.h>
#include <stdio.h>
#include <sys/statvfs.h>
#include <unistd.h>

static int report(const char *label, const struct statvfs *value)
{
  return printf("%s,%lu,%lu,%llu,%lu,%lu,%lu\n", label,
                value->f_bsize, value->f_frsize,
                (unsigned long long)value->f_blocks, value->f_fsid,
                value->f_flag, value->f_namemax) < 0;
}

int main(void)
{
  struct statvfs value;
  if (statvfs(".", &value) != 0 || report("dot", &value)) return 1;
  int fd = open(".", O_RDONLY | O_DIRECTORY);
  if (fd < 0 || fstatvfs(fd, &value) != 0 || report("fd", &value) || close(fd) != 0)
    return 1;
  if (statvfs("/proc", &value) != 0 || report("proc", &value)) return 1;
  return 0;
}
