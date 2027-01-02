#define _GNU_SOURCE
#include <nl_types.h>
#include <langinfo.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <locale.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/auxv.h>
#include <unistd.h>

#ifdef NELIBC_STANDALONE
#include "../src/sys/auxv_linux.h"
#endif

#define CHECK(test) do { if (!(test)) { \
  fprintf(stderr, "catalog:%d: %s (errno %d)\n", __LINE__, #test, errno); \
  return 1; \
} } while (0)
#define BAD ((nl_catd)-1)

static int generated(const char *file)
{
  nl_catd cat = catopen(file, NL_CAT_LOCALE);
  CHECK(cat != BAD);
  CHECK(!strcmp(catgets(cat, NL_SETD, 1, "-"), "one"));
  CHECK(!strcmp(catgets(cat, 1, 2, "-"), "two"));
  CHECK(!strcmp(catgets(cat, 1, 9, "-"), "nine"));
  CHECK(!strcmp(catgets(cat, 3, 1, "-"), "alpha"));
  CHECK(!strcmp(catgets(cat, 3, 7, "-"), "beta"));
  CHECK(!strcmp(catgets(cat, 15, 5, "-"), "fifteen five"));
  CHECK(!strcmp(catgets(cat, 15, 1, "-"), "-"));
  CHECK(!catclose(cat));
  return 0;
}

#ifdef NELIBC_STANDALONE
/* A small GNU catalog with a collision in column zero. The fixture keeps
 * the normal smoke independent of the host's catalog-generation tools. */
struct fixture {
  unsigned magic, width, depth, little[12], big[12];
  char pool[16];
};

static int put(const char *name, const struct fixture *data, size_t size)
{
  int fd = open(name, O_WRONLY | O_CREAT | O_TRUNC, 0600);
  CHECK(fd >= 0);
  CHECK(write(fd, data, size) == (ssize_t)size);
  CHECK(!close(fd));
  return 0;
}

static int rejected(const struct fixture *data, size_t size)
{
  CHECK(!put("bad.cat", data, size));
  errno = 0;
  CHECK(catopen("./bad.cat", 0) == BAD && errno == EINVAL);
  return 0;
}

static void *shared_lookup(void *catalog)
{
  for (int i = 0; i < 1000; ++i) {
    errno = EBUSY;
    if (strcmp(catgets(catalog, 3, 1, "-"), "third") || errno != EBUSY)
      return catalog;
    if (strcmp(catgets(catalog, 2, 1, "-"), "-") || errno != ENOMSG)
      return catalog;
  }
  return NULL;
}

struct lang_case {
  const char *locale, *yes, *message;
};

static void *localized_lookup(void *arg)
{
  const struct lang_case *item = arg;
  locale_t loc = newlocale(LC_MESSAGES_MASK, item->locale, (locale_t)0);
  if (!loc || uselocale(loc) != LC_GLOBAL_LOCALE) return arg;
  for (int i = 0; i < 32; i++) {
    nl_catd local = catopen("demo", NL_CAT_LOCALE);
    if (local == BAD || strcmp(catgets(local, 1, 2, "-"), item->message) ||
        strcmp(nl_langinfo(YESSTR), item->yes) ||
        strcmp(setlocale(LC_MESSAGES, NULL), "C") || catclose(local)) return arg;
    /* With flag zero, LANG still selects the catalog. */
    nl_catd env = catopen("demo", 0);
    if (env == BAD || strcmp(catgets(env, 1, 2, "-"), "one") || catclose(env))
      return arg;
  }
  if (uselocale(LC_GLOBAL_LOCALE) != loc || strcmp(nl_langinfo(YESSTR), "yes")) return arg;
  freelocale(loc);
  return NULL;
}

static int locale_checks(struct fixture data)
{
  memcpy(data.pool, "ein", 3);
  CHECK(!put("de_DE.UTF-8.demo", &data, sizeof data));
  memcpy(data.pool, "utf", 3);
  CHECK(!put("C.UTF-8.demo", &data, sizeof data));
  CHECK(!setenv("LANG", "C", 1));
  CHECK(setlocale(LC_MESSAGES, "de_DE"));
  nl_catd saved = catopen("demo", NL_CAT_LOCALE);
  CHECK(saved != BAD && setlocale(LC_MESSAGES, "C"));
  CHECK(!strcmp(catgets(saved, 1, 2, "-"), "ein") && !catclose(saved));

  struct lang_case cases[] = {
    {"de_DE.UTF-8", "ja", "ein"}, {"C.UTF-8", "yes", "utf"}, {"C", "yes", "one"}
  };
  pthread_t readers[3];
  for (int i = 0; i < 3; ++i)
    CHECK(!pthread_create(&readers[i], NULL, localized_lookup, &cases[i]));
  for (int i = 0; i < 3; ++i) {
    void *result;
    CHECK(!pthread_join(readers[i], &result) && !result);
  }
  CHECK(!unlink("de_DE.UTF-8.demo") && !unlink("C.UTF-8.demo"));
  return 0;
}

static int catalog_checks(const nelibc_auxv_t *initial)
{
  struct fixture data = {0x960408de, 2, 2,
    {2,2,0, 3,3,4, 4,1,10, 0,0,0}, {0}, "one\0other\0third"};
  for (int i = 0; i < 12; ++i) data.big[i] = __builtin_bswap32(data.little[i]);
  CHECK(!put("de-AT-UTF-8-%.demo", &data, sizeof data));
  CHECK(!setenv("LANG", "de_AT.UTF-8@euro", 1));
  CHECK(!setenv("NLSPATH", "missing/%N:%l-%t-%c-%%.%N", 1));
  errno = EDOM;
  nl_catd cat = catopen("demo", 0);
  CHECK(cat != BAD && errno == EDOM);
  char *first = catgets(cat, NL_SETD, 2, "-");
  CHECK(!strcmp(first, "one") && errno == EDOM);
  CHECK(!strcmp(catgets(cat, 2, 3, "-"), "other"));
  CHECK(!strcmp(catgets(cat, 3, 1, "-"), "third"));
  static const char fallback[] = "untranslated";
  CHECK(catgets(cat, 3, 2, fallback) == fallback && errno == ENOMSG);
  CHECK(catgets(cat, INT_MAX, INT_MAX, fallback) == fallback && errno == ENOMSG);
  CHECK(catgets(cat, -1, -1, fallback) == fallback && errno == ENOMSG);
  CHECK(catgets(BAD, 1, 2, fallback) == fallback && errno == EBADF);
  CHECK(catclose(BAD) == -1 && errno == EBADF);
  CHECK(catopen("", 0) == BAD && errno == ENOENT);
  CHECK(catopen("demo", 2) == BAD && errno == EINVAL);

  /* Simulate AT_SECURE, then restore the original vector. An explicit
   * pathname still works, but NLSPATH and LANG are no longer consulted. */
  nelibc_auxv_t secure[] = {{AT_SECURE, {1}}, {AT_NULL, {0}}};
  nelibc_init_auxv(secure);
  CHECK(catopen("demo", 0) == BAD && errno == ENOENT);
  nl_catd absolute = catopen("./de-AT-UTF-8-%.demo", NL_CAT_LOCALE);
  nelibc_init_auxv(initial);
  CHECK(absolute != BAD && !catclose(absolute));

  CHECK(!rename("de-AT-UTF-8-%.demo", "de_AT.UTF-8@euro.demo"));
  CHECK(!setenv("NLSPATH", "%L.%N", 1));
  nl_catd full = catopen("demo", 0);
  CHECK(full != BAD && !catclose(full));
  CHECK(!strcmp(setlocale(LC_MESSAGES, NULL), "C"));
  CHECK(!rename("de_AT.UTF-8@euro.demo", "C.demo"));
  nl_catd local = catopen("demo", NL_CAT_LOCALE);
  CHECK(local != BAD && !catclose(local));
  CHECK(!locale_checks(data));
  CHECK(!rename("C.demo", "demo"));
  char paths[4200];
  memset(paths, 'x', sizeof paths - 2);
  paths[sizeof paths - 2] = ':';
  paths[sizeof paths - 1] = '\0';
  CHECK(!setenv("NLSPATH", paths, 1));
  nl_catd direct = catopen("demo", 0);
  CHECK(direct != BAD);
  CHECK(!put("demo", &data, 0) && !unlink("demo"));
  pthread_t readers[2];
  errno = EDOM;
  for (int i = 0; i < 2; ++i)
    CHECK(!pthread_create(&readers[i], NULL, shared_lookup, cat));
  for (int i = 0; i < 2; ++i) {
    void *result;
    CHECK(!pthread_join(readers[i], &result) && !result);
  }
  CHECK(errno == EDOM);
  CHECK(!strcmp(first, "one") && !catclose(cat));
  CHECK(!strcmp(catgets(direct, 3, 1, "-"), "third") && !catclose(direct));

  CHECK(!rejected(&data, 0));
  CHECK(!rejected(&data, sizeof data - 1));
  data.magic = 0;
  CHECK(!rejected(&data, sizeof data));
  data.magic = 0x960408de;
  data.depth = data.width = UINT_MAX;
  CHECK(!rejected(&data, sizeof data));
  data.width = data.depth = 2;
  data.little[2] = sizeof data.pool;
  CHECK(!rejected(&data, sizeof data));
  data.little[2] = 0;
  data.pool[sizeof data.pool - 1] = '!';
  CHECK(!rejected(&data, sizeof data));
  CHECK(!unlink("bad.cat"));
  return 0;
}
#endif

int main(int argc, char **argv)
{
  if (argc == 2) return generated(argv[1]);
#ifdef NELIBC_STANDALONE
  char **end = environ;
  while (*end) ++end;
  char root[] = "/tmp/nelibc-catalog-XXXXXX";
  CHECK(mkdtemp(root) && !chdir(root));
  CHECK(!catalog_checks((const nelibc_auxv_t *)(end + 1)));
  CHECK(!chdir("/") && !rmdir(root));
#else
  CHECK(argc == 2);
#endif
  return 0;
}
