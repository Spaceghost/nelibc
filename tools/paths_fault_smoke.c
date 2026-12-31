#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <ftw.h>
#include <glob.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

/* Fail every allocation in turn. Count only the active operation, including
 * the memory allocated by opendir and any partial result freed by globfree. */
static int active, round_no, allocations, live, streams, high_water;
static int inject_read, returned, calls, onerror;
#define CHECK(x) do { if (!(x)) { \
  fprintf(stderr, "paths fault:%d round %d: %s (errno %d, live %d, dirs %d)\n", \
          __LINE__, round_no, #x, errno, live, streams); return 1; \
} } while (0)

void *__real_malloc(size_t);
void *__real_calloc(size_t, size_t);
void *__real_realloc(void *, size_t);
void __real_free(void *);
DIR *__real_opendir(const char *);
int __real_closedir(DIR *);
struct dirent *__real_readdir(DIR *);

static int fail_now(void)
{
  if (active && ++allocations == round_no) {
    errno = ENOMEM;
    return 1;
  }
  return 0;
}

void *__wrap_malloc(size_t n)
{
  if (fail_now()) return NULL;
  void *p = __real_malloc(n);
  if (active && p) ++live;
  return p;
}

void *__wrap_calloc(size_t n, size_t size)
{
  if (fail_now()) return NULL;
  /* When the linker redirects the public malloc alias, standalone calloc
   * delegates to it. Count the outer request once with either linker. */
  int tracking = active;
  active = 0;
  void *p = __real_calloc(n, size);
  active = tracking;
  if (active && p) ++live;
  return p;
}

void *__wrap_realloc(void *old, size_t n)
{
  if (fail_now()) return NULL;
  int fresh = !old;
  void *p = __real_realloc(old, n);
  if (active && fresh && p) ++live;
  return p;
}

void __wrap_free(void *p)
{
  if (active && p) --live;
  __real_free(p);
}

DIR *__wrap_opendir(const char *s)
{
  DIR *d = __real_opendir(s);
  if (active && d && ++streams > high_water) high_water = streams;
  return d;
}

int __wrap_closedir(DIR *d)
{
  if (active) --streams;
  return __real_closedir(d);
}

struct dirent *__wrap_readdir(DIR *d)
{
  if (inject_read && returned == inject_read) {
    inject_read = 0;
    errno = EIO;
    return NULL;
  }
  struct dirent *e = __real_readdir(d);
  if (e && e->d_name[0] != '.') ++returned;
  return e;
}

static int report(const char *s, int code)
{
  if (code == EIO && !strncmp(s, "tree/dir", 8)) ++onerror;
  return 1;
}

static int visit(const char *s, const struct stat *st, int kind, struct FTW *pos)
{
  (void)s; (void)st; (void)kind; (void)pos;
  ++calls;
  return 0;
}

static int try_failures(int walking)
{
  for (round_no = 1; round_no < 100; ++round_no) {
    high_water = returned = allocations = calls = 0;
    active = 1;
    int rc, code, ok;
    if (walking) {
      rc = nftw("tree", visit, 1, FTW_PHYS | FTW_CHDIR);
      code = errno;
      ok = rc == 0 && calls == 26;
    } else {
      glob_t g = {.gl_offs = 2};
      rc = glob("tree/d*/*", GLOB_DOOFFS, NULL, &g);
      code = errno;
      ok = rc == 0 && g.gl_pathc == 24;
      if (g.gl_pathv) {
        CHECK(!g.gl_pathv[0] && !g.gl_pathv[1] && !g.gl_pathv[g.gl_pathc + 2]);
        for (size_t i = 0; i < g.gl_pathc; ++i) CHECK(g.gl_pathv[i + 2] != NULL);
      }
      globfree(&g);
    }
    active = 0;
    CHECK(live == 0 && streams == 0 && high_water <= 1);
    if (allocations < round_no) {
      CHECK(ok && high_water == 1);
      return 0;
    }
    CHECK(rc == (walking ? -1 : GLOB_NOSPACE) && code == ENOMEM);
  }
  return 1;
}

int main(void)
{
  char tmp[] = "/tmp/nelibc-path-errors-XXXXXX", name[] = "tree/dir/a";
  CHECK(mkdtemp(tmp) && !chdir(tmp) && !mkdir("tree", 0700) && !mkdir("tree/dir", 0700));
  for (int i = 0; i < 24; ++i) {
    name[9] = 'a' + i;
    int fd = open(name, O_CREAT | O_WRONLY | O_EXCL, 0600);
    CHECK(fd != -1 && !close(fd));
  }
  CHECK(!try_failures(0));
  CHECK(!try_failures(1));

  /* Abort after two real entries. A successful earlier call and both
   * matches from the interrupted call must remain valid and releasable. */
  round_no = 0;
  active = 1;
  glob_t g = {0};
  CHECK(!glob("tree", 0, NULL, &g));
  returned = 0;
  inject_read = 2;
  CHECK(glob("tree/dir/*", GLOB_APPEND, report, &g) == GLOB_ABORTED);
  CHECK(errno == EIO && onerror == 1 && g.gl_pathc == 3 && !g.gl_pathv[3]);
  CHECK(!strcmp(g.gl_pathv[0], "tree") && strcmp(g.gl_pathv[1], g.gl_pathv[2]) < 0);
  globfree(&g);
  returned = 0;
  inject_read = 3;
  CHECK(nftw("tree", visit, 1, FTW_PHYS) == -1 && errno == EIO);
  active = 0;
  CHECK(!live && !streams);

  for (int i = 0; i < 24; ++i) {
    name[9] = 'a' + i;
    CHECK(!unlink(name));
  }
  CHECK(!rmdir("tree/dir") && !rmdir("tree") && !chdir("/") && !rmdir(tmp));
  return 0;
}
