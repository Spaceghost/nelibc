#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <ftw.h>
#include <glob.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define CHECK(test) do { if (!(test)) { \
  fprintf(stderr, "paths:%d: %s (errno %d)\n", __LINE__, #test, errno); \
  return 1; \
} } while (0)

static int touch(const char *name)
{
  int fd = open(name, O_WRONLY | O_CREAT | O_EXCL, 0600);
  return fd < 0 ? -1 : close(fd);
}

static int one(const char *pattern, int flags, const char *expected)
{
  glob_t g = {0};
  CHECK(!glob(pattern, flags, NULL, &g));
  CHECK(g.gl_pathc == 1 && !strcmp(g.gl_pathv[0], expected) && !g.gl_pathv[1]);
  globfree(&g);
  return 0;
}

static int errors, stop;
static int denied(const char *path, int code)
{
  if (code == EACCES && (!strcmp(path, "locked") || !strcmp(path, "locked/")))
    ++errors;
  return stop;
}

static int patterns(void)
{
  CHECK(!mkdir("src", 0700) && !mkdir("src/foo", 0700) && !mkdir("src/bar", 0700));
  CHECK(!touch("src/foo/z.c") && !touch("src/foo/b.c") && !touch("src/foo/a.h"));
  CHECK(!touch("src/bar/y.c") && !touch("src/foo/.c") && !touch("src/foo/.hidden.c"));
  CHECK(!touch("src/star*") && !touch("src/a\\b"));
  CHECK(!symlink("foo", "src/link") && !symlink("absent", "src/dangling"));

  glob_t g = {.gl_offs = 2};
  CHECK(!glob("src/[fb]?*/*.c", GLOB_DOOFFS, NULL, &g));
  CHECK(g.gl_pathc == 3 && g.gl_offs == 2);
  CHECK(!g.gl_pathv[0] && !g.gl_pathv[1] && !g.gl_pathv[5]);
  CHECK(!strcmp(g.gl_pathv[2], "src/bar/y.c"));
  CHECK(!strcmp(g.gl_pathv[3], "src/foo/b.c"));
  CHECK(!strcmp(g.gl_pathv[4], "src/foo/z.c"));
  CHECK(!glob("src/foo/*.h", GLOB_DOOFFS | GLOB_APPEND, NULL, &g));
  CHECK(g.gl_pathc == 4 && !strcmp(g.gl_pathv[4], "src/foo/z.c"));
  CHECK(!strcmp(g.gl_pathv[5], "src/foo/a.h") && !g.gl_pathv[6]);
  CHECK(!glob("missing*", GLOB_DOOFFS | GLOB_APPEND | GLOB_NOCHECK, NULL, &g));
  CHECK(g.gl_pathc == 5 && !strcmp(g.gl_pathv[6], "missing*") && !g.gl_pathv[7]);
  globfree(&g);

  CHECK(!one("src/star\\*", 0, "src/star*"));
  CHECK(!one("src/a\\b", GLOB_NOESCAPE, "src/a\\b"));
  CHECK(!one("src/b*/y.c", GLOB_NOSORT, "src/bar/y.c"));
  CHECK(!one("src/foo/.[a-z]?*", 0, "src/foo/.hidden.c"));
  CHECK(!chmod("src/foo", 0100));
  CHECK(!one("src/foo/b.c", 0, "src/foo/b.c"));
  CHECK(!chmod("src/foo", 0700));
  CHECK(!one("src/f*/", 0, "src/foo/"));
  CHECK(!one("src/lin?", GLOB_MARK, "src/link/"));
  CHECK(!one("src/link/a.h", GLOB_MARK, "src/link/a.h"));
  CHECK(!one("src/dangling", GLOB_MARK, "src/dangling"));
  CHECK(!one("src/dang*", 0, "src/dangling"));
  CHECK(!one("src", GLOB_MARK, "src/"));
  CHECK(!one("./src/ba?/y.*", 0, "./src/bar/y.c"));

  glob_t empty = {0};
  CHECK(glob("src/bogus*", 0, NULL, &empty) == GLOB_NOMATCH && !empty.gl_pathc);
  globfree(&empty);
  CHECK(!mkdir("locked", 0000));
  CHECK(glob("locked/*", 0, denied, &empty) == GLOB_NOMATCH && errors == 1);
  globfree(&empty);
  stop = 1;
  CHECK(glob("locked/*", 0, denied, &empty) == GLOB_ABORTED && errors == 2);
  globfree(&empty);
  CHECK(glob("locked/*", GLOB_ERR, NULL, &empty) == GLOB_ABORTED);
  globfree(&empty);

#ifdef NELIBC_STANDALONE
  CHECK(!glob("src/foo/*.c", GLOB_PERIOD, NULL, &g));
  CHECK(g.gl_pathc == 4 && !strcmp(g.gl_pathv[0], "src/foo/.c"));
  CHECK(glob("locked/*", GLOB_ERR | GLOB_APPEND, NULL, &g) == GLOB_ABORTED);
  CHECK(g.gl_pathc == 4 && !g.gl_pathv[4]);
  CHECK(glob("src/not-there", GLOB_APPEND, NULL, &g) == GLOB_NOMATCH);
  CHECK(g.gl_pathc == 4 && !strcmp(g.gl_pathv[3], "src/foo/z.c"));
  globfree(&g);
  g.gl_offs = (size_t)-1;
  CHECK(glob("src", GLOB_DOOFFS, NULL, &g) == GLOB_NOSPACE && !g.gl_pathc);
  globfree(&g);
  CHECK(!one("src\\/fo?\\/a.h", 0, "src/foo/a.h"));
#endif

  CHECK(!unlink("src/foo/z.c") && !unlink("src/foo/b.c") && !unlink("src/foo/a.h"));
  CHECK(!unlink("src/foo/.hidden.c") && !unlink("src/foo/.c") && !unlink("src/bar/y.c"));
  CHECK(!unlink("src/link") && !unlink("src/dangling"));
  CHECK(!unlink("src/star*") && !unlink("src/a\\b"));
  CHECK(!rmdir("src/foo") && !rmdir("src/bar") && !rmdir("src"));
  return 0;
}

static int files, dirs, links, broken, unreadable, skipped, visits, depth, in_parent;
static int seen_root, stop_at;
static void reset(int flags)
{
  files = dirs = links = broken = unreadable = skipped = visits = seen_root = stop_at = 0;
  depth = flags & FTW_DEPTH;
  in_parent = flags & FTW_CHDIR;
}

static int inspect(const char *path, const struct stat *st, int kind, struct FTW *pos)
{
  const char *name = strrchr(path, '/');
  name = name ? name + 1 : path;
  CHECK(!strcmp(name, path + pos->base));
  int level = 0;
  for (const char *s = path; *s; ++s) level += *s == '/';
  CHECK(pos->level == level);
  CHECK(++visits < 100);
  if (!level) {
    CHECK(!depth || visits == 6);
    ++seen_root;
  } else {
    CHECK(seen_root == !depth);
  }
  if (in_parent) {
    struct stat current;
    CHECK(!lstat(name, &current));
    CHECK(current.st_dev == st->st_dev && current.st_ino == st->st_ino);
  }
  switch (kind) {
    case FTW_DP:
    case FTW_D: CHECK(S_ISDIR(st->st_mode) && (kind == FTW_DP) == !!depth); ++dirs; break;
    case FTW_F: CHECK(S_ISREG(st->st_mode)); ++files; break;
    case FTW_DNR: CHECK(S_ISDIR(st->st_mode)); ++unreadable; break;
    case FTW_SL: CHECK(S_ISLNK(st->st_mode)); ++links; break;
    case FTW_SLN: ++broken; break;
    case FTW_NS: ++skipped; break;
    default: return 1;
  }
  if (visits == stop_at) {
    errno = EBUSY;
    return 37;
  }
  return 0;
}

static int simple(const char *path, const struct stat *st, int kind)
{
  CHECK(path[0] && (kind == FTW_D || kind == FTW_F));
  if (kind == FTW_D) { CHECK(S_ISDIR(st->st_mode)); ++dirs; }
  else { CHECK(S_ISREG(st->st_mode)); ++files; }
  return 0;
}

static int root_link(const char *path, const struct stat *st, int kind, struct FTW *pos)
{
  CHECK(kind == FTW_SLN && S_ISLNK(st->st_mode));
  CHECK(pos->level == 0 && pos->base == 5 && !strcmp(path + pos->base, "bad"));
  ++visits;
  return 0;
}

static int walk(void)
{
  CHECK(!mkdir("tree", 0700) && !mkdir("tree/dir", 0700));
  CHECK(!touch("tree/leaf") && !touch("tree/dir/one") && !touch("tree/dir/two"));
#ifdef NELIBC_MUSL_REFERENCE
  const int minimum = 2;
#else
  const int minimum = 1;
#endif
  CHECK(!ftw("tree", simple, minimum));
  CHECK(dirs == 2 && files == 3);
  CHECK(!symlink("dir/one", "tree/link"));
  for (int limit = minimum; limit <= 3; ++limit) {
    reset(FTW_PHYS);
    CHECK(!nftw("tree", inspect, limit, FTW_PHYS));
    CHECK(dirs == 2 && files == 3 && links == 1);
    reset(FTW_PHYS | FTW_DEPTH);
    CHECK(!nftw("tree", inspect, limit, FTW_PHYS | FTW_DEPTH));
    CHECK(dirs == 2 && files == 3 && links == 1);
    reset(0);
    CHECK(!nftw("tree", inspect, limit, 0));
    CHECK(dirs == 2 && files == 4 && !links);
  }
  reset(0);
  stop_at = 3;
  CHECK(nftw("tree", inspect, minimum, 0) == 37 && visits == 3);
  reset(0);
  CHECK(!nftw("locked", inspect, 1, 0) && unreadable == 1);
  CHECK(!symlink("missing", "tree/bad"));
  reset(0);
  CHECK(!nftw("tree", inspect, 2, 0) && broken == 1);
  reset(0);
  CHECK(!nftw("tree/bad", root_link, 2, 0) && visits == 1);
  CHECK(!unlink("tree/bad"));
  CHECK(!symlink("..", "tree/dir/back"));
  reset(0);
  CHECK(!nftw("tree", inspect, minimum, 0) && files == 4);
  CHECK(!unlink("tree/dir/back"));

  struct stat root, outside;
  CHECK(!stat("tree", &root) && !stat("/dev/null", &outside));
  if (root.st_dev != outside.st_dev) {
    CHECK(!symlink("/dev/null", "tree/device"));
    reset(FTW_MOUNT);
    CHECK(!nftw("tree", inspect, minimum, FTW_MOUNT) && visits == 6);
    CHECK(!unlink("tree/device"));
  }

#ifdef NELIBC_STANDALONE
  char before[4096], after[4096];
  CHECK(getcwd(before, sizeof before));
  for (int limit = 1; limit <= 3; ++limit) {
    int flags = FTW_PHYS | FTW_CHDIR | FTW_DEPTH;
    reset(flags);
    CHECK(!nftw("tree/", inspect, limit, flags) && visits == 6);
    reset(flags);
    stop_at = 2;
    CHECK(nftw("tree", inspect, limit, flags) == 37 && errno == EBUSY);
    CHECK(getcwd(after, sizeof after) && !strcmp(before, after));
  }
  CHECK(!chmod("tree/dir", 0400));
  reset(0);
  CHECK(!nftw("tree", inspect, minimum, 0) && skipped >= 2);
  CHECK(!chmod("tree/dir", 0700));
  CHECK(nftw("missing", inspect, 1, FTW_PHYS) == -1 && errno == ENOENT);
  CHECK(nftw("tree", inspect, 0, 0) == -1 && errno == EINVAL);
  CHECK(nftw("tree/leaf/", inspect, 1, 0) == -1 && errno == ENOTDIR);
#endif

  CHECK(!unlink("tree/dir/one") && !unlink("tree/dir/two") && !unlink("tree/leaf"));
  CHECK(!unlink("tree/link") && !rmdir("tree/dir") && !rmdir("tree"));
  CHECK(!rmdir("locked"));
  return 0;
}

int main(void)
{
  char trial[] = "/tmp/nelibc-paths-XXXXXX";
  CHECK(mkdtemp(trial) && !chdir(trial));
  CHECK(!patterns());
  CHECK(!walk());
  CHECK(!chdir("/") && !rmdir(trial));
  return 0;
}
