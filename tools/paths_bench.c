#define _GNU_SOURCE
#include <fcntl.h>
#include <ftw.h>
#include <glob.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include "profile_bench.h"

/* Eight directories, each with eight .c and two .h files. All measurements
 * include result disposal. Return a checked count, independent of readdir order. */
static int matches(const char *pattern, int flags)
{
  glob_t list = {0};
  int rc = glob(pattern, flags, NULL, &list);
  int n = rc ? 0 : (int)list.gl_pathc;
  if (!rc && list.gl_pathv[n]) n = 0;
  globfree(&list);
  return n;
}

static int leaves, branches;
static int visit(const char *path, const struct stat *st, int kind, struct FTW *pos)
{
  if (!path[pos->base]) return 1;
  if (kind == FTW_F && S_ISREG(st->st_mode) && pos->level == 2) ++leaves;
  else if ((kind == FTW_D || kind == FTW_DP) && S_ISDIR(st->st_mode)) ++branches;
  else return 1;
  return 0;
}

static int walk(int budget)
{
  leaves = branches = 0;
  if (nftw(".", visit, budget, FTW_PHYS) || branches != 9) return 0;
  return leaves;
}

static int fixture(int remove_files)
{
  char dir[] = "d0", file[] = "d0/f0.c";
  for (int d = 0; d < 8; ++d) {
    dir[1] = file[1] = '0' + d;
    if (!remove_files && mkdir(dir, 0700)) return 1;
    for (int i = 0; i < 10; ++i) {
      file[4] = '0' + i;
      file[6] = i < 8 ? 'c' : 'h';
      if (remove_files) {
        if (unlink(file)) return 1;
      } else {
        int fd = open(file, O_CREAT | O_EXCL | O_WRONLY, 0600);
        if (fd < 0 || close(fd)) return 1;
      }
    }
    if (remove_files && rmdir(dir)) return 1;
  }
  return 0;
}

static int measure(void)
{
  MEASURE("literal", 8000, matches("d1/f0.c", 0), 1);
  MEASURE("glob-single", 2000, matches("d2/*.c", 0), 8);
  MEASURE("glob-nested", 300, matches("d?/*.c", 0), 64);
  MEASURE("glob-unsorted", 300, matches("d?/*.c", GLOB_NOSORT), 64);
#ifndef NELIBC_MUSL_REFERENCE
  MEASURE("nftw-one-fd", 200, walk(1), 80);
#endif
  MEASURE("nftw-eight-fds", 200, walk(8), 80);
  return 0;
}

int main(void)
{
  char dir[] = "/tmp/nelibc-tree-XXXXXX";
  if (!mkdtemp(dir) || chdir(dir) || fixture(0)) return 1;
  int status = measure();
  if (fixture(1) || chdir("/") || rmdir(dir)) return 1;
  return status;
}
