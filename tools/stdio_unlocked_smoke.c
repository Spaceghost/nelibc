#define _GNU_SOURCE
#include <errno.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdio_ext.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#include <wchar.h>

#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)

static int counting, locks;
void __real_nelibc_stdio_lock(int *, int *, int *);
void __wrap_nelibc_stdio_lock(int *word, int *owner, int *depth)
{
  if (counting) ++locks;
  __real_nelibc_stdio_lock(word, owner, depth);
}

enum { WORKERS = 6, REPEATS = 1000 };
static FILE *shared;
static void *writer(void *arg)
{
  const char *letter = arg;
  for (int i = 0; i < REPEATS; i++) {
    flockfile(shared);
    int a = fputc_unlocked(*letter, shared);
    int b = fputc(*letter, shared); /* recursive acquisition */
    funlockfile(shared);
    if (a != *letter || b != *letter) return arg;
  }
  return NULL;
}

int main(void)
{
  char data[16] = "abcde", out[8] = {0};
  FILE *s = fmemopen(data, 5, "r");
  CHECK(s && fwide(s, 0) == 0);
  CHECK(fread_unlocked(out, 0, 1, s) == 0 && fwide(s, 0) == 0);
  flockfile(s);
  counting = 1;
  CHECK(fread_unlocked(out, 2, 3, s) == 2 && !memcmp(out, data, 5));
  CHECK(feof_unlocked(s) && !ferror_unlocked(s) && fgetc_unlocked(s) == EOF);
  CHECK(fputc_unlocked('x', s) == EOF && ferror_unlocked(s) && errno == EBADF);
  clearerr_unlocked(s);
  CHECK(!feof_unlocked(s) && !ferror_unlocked(s));
  CHECK(fileno_unlocked(s) == -1 && errno == EBADF);
  CHECK(fread_unlocked(out, SIZE_MAX, 2, s) == 0 && errno == EOVERFLOW);
  CHECK(ferror_unlocked(s));
  counting = 0;
  CHECK(!locks && fwide(s, 0) < 0);
  funlockfile(s);
  CHECK(!fclose(s));

  s = fmemopen(data, 5, "w");
  CHECK(s && fwrite_unlocked(data, 1, 0, s) == 0 && fwide(s, 0) == 0);
  CHECK(fwrite_unlocked("abcdef", 2, 3, s) == 2 && ferror_unlocked(s));
  CHECK(!memcmp(data, "abcde", 5) && fwide(s, 0) < 0);
  clearerr_unlocked(s);
  CHECK(fwrite_unlocked(data, 2, SIZE_MAX, s) == 0 && errno == EOVERFLOW);
  CHECK(ferror_unlocked(s) && !fclose(s));

  s = tmpfile();
  CHECK(s && fwide(s, 1) > 0);
  CHECK(fputc_unlocked('X', s) == EOF && !fwrite_unlocked("Z", 1, 1, s));
  CHECK(fgetc_unlocked(s) == EOF && !fread_unlocked(out, 1, 1, s));
  CHECK(fwide(s, 0) > 0 && ftell(s) == 0 && !fclose(s));

  char *published = NULL;
  size_t length = 0;
  s = open_memstream(&published, &length);
  CHECK(s && fwrite_unlocked("abc", 1, 3, s) == 3 && !fflush_unlocked(NULL));
  CHECK(length == 3 && !strcmp(published, "abc") && !fclose(s));
  free(published);

  s = fopen("/dev/full", "w");
  CHECK(s && !setvbuf(s, data, _IOLBF, sizeof data));
  CHECK(fputc_unlocked('a', s) == 'a');
  CHECK(fputc_unlocked('\n', s) == EOF && ferror_unlocked(s));
  CHECK(fflush_unlocked(s) == EOF);
  (void)fclose(s);

  /* The newline can fall at either side of a refill or in pushback.
   * Embedded NULs are bytes, and a short destination leaves unread data. */
  s = tmpfile();
  CHECK(s && !setvbuf(s, data, _IOFBF, 4));
  CHECK(fwrite("abc\nd\nz\0w\nlast", 1, 14, s) == 14 && !fseek(s, 0, SEEK_SET));
  CHECK(fgets_unlocked(out, 1, s) == out && !out[0] && !ftell(s));
  CHECK(fgets_unlocked(out, 3, s) == out && !strcmp(out, "ab"));
  CHECK(fgets_unlocked(out, sizeof out, s) == out && !strcmp(out, "c\n"));
  CHECK(ungetc('\n', s) == '\n');
  CHECK(fgets_unlocked(out, sizeof out, s) == out && !strcmp(out, "\n"));
  CHECK(fgets(out, sizeof out, s) == out && !strcmp(out, "d\n"));
  CHECK(fgets_unlocked(out, sizeof out, s) == out && !memcmp(out, "z\0w\n", 5));
  CHECK(fgets_unlocked(out, sizeof out, s) == out && !strcmp(out, "last"));
  CHECK(feof_unlocked(s) && !fgets_unlocked(out, sizeof out, s) && !fclose(s));

  s = tmpfile();
  CHECK(s && __fsetlocking(s, FSETLOCKING_QUERY) == FSETLOCKING_INTERNAL);
  CHECK(__fsetlocking(s, FSETLOCKING_BYCALLER) == FSETLOCKING_INTERNAL);
  CHECK(__fsetlocking(s, FSETLOCKING_QUERY) == FSETLOCKING_BYCALLER);
  counting = 1;
  flockfile(s);
  CHECK(locks == 1 && s->lock_depth == 1 && !ftrylockfile(s));
  CHECK(fputc('x', s) == 'x' && !fflush(s) && !fseek(s, 0, SEEK_SET));
  CHECK(fgetc(s) == 'x' && locks == 1 && s->lock_depth == 2);
  counting = 0;
  CHECK(freopen("/dev/null", "w", s) == s && s->lock_depth == 2);
  CHECK(__fsetlocking(s, FSETLOCKING_INTERNAL) == FSETLOCKING_BYCALLER);
  funlockfile(s);
  funlockfile(s);
  CHECK(s->lock_depth == 0);
  counting = 1;
  CHECK(fputc('y', s) == 'y' && locks == 2);
  counting = 0;
  CHECK(!fclose(s));
  locks = 0;

  shared = tmpfile();
  CHECK(shared && !setvbuf(shared, data, _IOFBF, sizeof data));
  flockfile(shared);
  CHECK(shared->lock_owner == gettid());
  counting = 1;
  CHECK(fileno_unlocked(shared) >= 0);
  CHECK(fputc_unlocked(0x1ff, shared) == 255);
  CHECK(fwrite_unlocked("bc", 1, 2, shared) == 2 && !fflush_unlocked(shared));
  counting = 0;
  CHECK(!locks && !fseek(shared, 0, SEEK_SET));
  CHECK(fgetc_unlocked(shared) == 255 && ungetc('a', shared) == 'a');
  CHECK(fgetc_unlocked(shared) == 'a' && !fflush_unlocked(shared));
  CHECK(fgetc_unlocked(shared) == 'b' && fgetc_unlocked(shared) == 'c');
  funlockfile(shared);
  CHECK(!fseek(shared, 0, SEEK_SET));

  /* Neither a held parent lock nor a cached parent TID can survive fork. */
  flockfile(shared);
  pid_t child = fork();
  CHECK(child >= 0);
  if (!child) {
    if (ftrylockfile(shared) || shared->lock_owner != gettid()) _exit(1);
    funlockfile(shared);
    _exit(0);
  }
  funlockfile(shared);
  int status;
  CHECK(waitpid(child, &status, 0) == child && status == 0);

  alarm(30);
  pthread_t workers[WORKERS];
  char labels[] = "abcdef";
  for (int i = 0; i < WORKERS; i++)
    CHECK(!pthread_create(&workers[i], NULL, writer, labels + i));
  for (int i = 0; i < WORKERS; i++) {
    void *result;
    CHECK(!pthread_join(workers[i], &result) && !result);
  }
  CHECK(!fseek(shared, 0, SEEK_SET));
  int counts[WORKERS] = {0};
  for (int i = 0; i < WORKERS * REPEATS; ++i) {
    int a = fgetc_unlocked(shared);
    CHECK(a >= 'a' && a < 'a' + WORKERS && a == fgetc_unlocked(shared));
    ++counts[a-'a'];
  }
  for (int i = 0; i < WORKERS; ++i) CHECK(counts[i] == REPEATS);
  CHECK(fgetc_unlocked(shared) == EOF && feof_unlocked(shared));
  CHECK(!fclose(shared));
  return 0;
}
