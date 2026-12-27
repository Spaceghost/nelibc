#define _GNU_SOURCE
#include <errno.h>
#include <stdio.h>
#include <stdio_ext.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <wchar.h>

#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)

static int output(void)
{
  char storage[256];
  FILE *full = tmpfile(), *line = tmpfile();
  CHECK(full && line && !setvbuf(line, storage, _IOLBF, sizeof storage));
  CHECK(__freadable(full) && __fwritable(full) && !__flbf(full));
  CHECK(__flbf(line) && __fbufsize(line) > 0);
  CHECK(fputc('x', full) == 'x' && fputc('y', line) == 'y');
  CHECK(__fwriting(full) && !__freading(full));
  CHECK(__fpending(full) == 1 && __fpending(line) == 1);
  _flushlbf();
  CHECK(!__fpending(line));
#if defined(NELIBC_STANDALONE) || defined(__GLIBC__)
  CHECK(__fpending(full) == 1);
#else
  /* musl implements _flushlbf via fflush(NULL), flushing both streams. */
  CHECK(!__fpending(full));
  CHECK(fputc('z', full) == 'z' && __fpending(full) == 1);
#endif
  __fpurge(full);
  CHECK(!__fpending(full));
  rewind(full);
#if !defined(NELIBC_STANDALONE) && !defined(__GLIBC__)
  CHECK(fgetc(full) == 'x');
#endif
  CHECK(fgetc(full) == EOF && feof(full) && !ferror(full));
  rewind(line);
  CHECK(fgetc(line) == 'y' && __freading(line) && !__fwriting(line));
  CHECK(!fclose(full) && !fclose(line));
  return 0;
}

static int input(void)
{
  int pair[2];
  CHECK(!pipe(pair) && write(pair[1], "abcde", 5) == 5 && !close(pair[1]));
  FILE *stream = fdopen(pair[0], "r");
  CHECK(stream && __freadable(stream) && !__fwritable(stream));
  CHECK(fgetc(stream) == 'a');
#ifdef NELIBC_STANDALONE
  FILE *file = tmpfile();
  CHECK(file && fputs("abc", file) >= 0 && !fseek(file, 0, SEEK_SET));
  CHECK(fgetc(file) == 'a' && __freadahead(file) == 2);
  CHECK(ungetc('Z', stream) == 'Z');
  errno = EDOM;
  CHECK(!fflush(NULL) && errno == EDOM && !ferror(stream));
  CHECK(!__freadahead(file) && lseek(fileno(file), 0, SEEK_CUR) == 1);
  CHECK(fgetc(file) == 'b' && !fclose(file) && fgetc(stream) == 'Z');
#else
  CHECK(!fflush(NULL) && !ferror(stream));
#endif
  CHECK(fgetc(stream) == 'b');
  __fpurge(stream);
  CHECK(fgetc(stream) == EOF && !ferror(stream) && !fclose(stream));
  return 0;
}

#ifdef NELIBC_STANDALONE
static int spans(void)
{
  char storage[4];
  FILE *f = tmpfile();
  CHECK(f && !setvbuf(f, storage, _IOFBF, sizeof storage) && __fbufsize(f) == 4);
  CHECK(fwrite("abcdef", 1, 6, f) == 6 && !fseek(f, 0, SEEK_SET));
  size_t n = 88;
  CHECK(!__freadptr(f, &n) && !n && !__freadahead(f));
  CHECK(fgetc(f) == 'a' && __freadahead(f) == 3);
  const char *ptr = __freadptr(f, &n);
  CHECK(n == 3 && ptr == storage + 1 && !memcmp(ptr, "bcd", n));
  __freadptrinc(f, n+1);
  CHECK(__freadahead(f) == 3);
  __freadptrinc(f, 1);
  CHECK(__freadahead(f) == 2 && ftell(f) == 2);
  CHECK(ungetc(255, f) == 255 && ungetc('y', f) == 'y' && ungetc('x', f) == 'x');
  ptr = __freadptr(f, &n);
  CHECK(n == 2 && !memcmp(ptr, "xy", 2) && __freadahead(f) == 5);
  __freadptrinc(f, 1);
  CHECK(fgetc(f) == 'y' && __freadahead(f) == 3);
  ptr = __freadptr(f, &n);
  CHECK(n == 1 && (unsigned char)*ptr == 255);
  __freadptrinc(f, 1);
  CHECK(__freadahead(f) == 2 && *__freadptr(f, &n) == 'c');
  CHECK(!__fpurge(f) && !__freadahead(f) && ftell(f) == 4);
  CHECK(fgetc(f) == 'e' && fgetc(f) == 'f' && !__freadptr(f, &n) && !n);
  CHECK(fgetc(f) == EOF && feof(f) && !ferror(f));
  __fseterr(f);
  CHECK(ferror(f) && !__fpurge(f) && feof(f) && ferror(f));
  clearerr(f);
  CHECK(!ferror(f) && !feof(f) && !fclose(f));

  f = fmemopen("abc", 3, "r");
  CHECK(f && fgetc(f) == 'a' && __freadahead(f) == 2);
  ptr = __freadptr(f, &n);
  CHECK(n == 2 && !memcmp(ptr, "bc", 2));
  __freadptrinc(f, 2);
  CHECK(fgetc(f) == EOF && !fclose(f));
  f = tmpfile();
  CHECK(f && fwide(f, 1) > 0 && ungetwc('X', f) == 'X');
  CHECK(!__freadahead(f) && !__freadptr(f, &n) && !n);
  CHECK(!__fpurge(f) && fgetwc(f) == WEOF && !fclose(f));
  return 0;
}
#endif

int main(void)
{
  int rc = output();
  if (!rc) rc = input();
#ifdef NELIBC_STANDALONE
  if (!rc) rc = spans();
#endif
  return rc;
}
