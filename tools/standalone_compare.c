/* Compare standalone APIs shared by the ARMv7 merge and later commits.
 * Compile this consumer unchanged with each revision's own public headers. */
#define _GNU_SOURCE
#include <locale.h>
#include <pthread.h>
#include <resolv.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/auxv.h>
#include <time.h>
#include <unistd.h>
#include <wchar.h>

static unsigned long long now_ns(void)
{
  struct timespec t;
  if (clock_gettime(CLOCK_MONOTONIC, &t)) return 0;
  return (unsigned long long)t.tv_sec * 1000000000 + t.tv_nsec;
}

#define SAMPLE(name, count, test) do {                                        \
  int sum = 0;                                                               \
  unsigned long long start = now_ns();                                       \
  for (int i = 0; i < (count); ++i) sum += !!(test);                         \
  unsigned long long end = now_ns();                                         \
  if (sum != (count) || !start || end <= start) return __LINE__;             \
  printf("%s,%d,%llu,%d\n", name, count, end - start, sum);                  \
} while (0)

static int temporary(void)
{
  FILE *file = tmpfile();
  return file && !fclose(file);
}

int main(void)
{
  enum { N = 250000, BYTES = 262144 };
  static const unsigned char msg[] = {
    7,'e','x','a','m','p','l','e',3,'c','o','m',0,3,'w','w','w',0xc0,0
  };
  const unsigned char *end = msg + sizeof msg;
  char label[256];
  SAMPLE("dn_expand", 2*N, dn_expand(msg, end, msg + 13, label, sizeof label) == 6);
  if (strcmp(label, "www.example.com")) return 1;
  SAMPLE("dn_skipname", 8*N, dn_skipname(msg + 13, end) == 6);

  unsigned char longest[255];
  memset(longest, 'x', sizeof longest);
  longest[0] = longest[64] = longest[128] = 63;
  longest[192] = 61;
  longest[254] = 0;
  SAMPLE("dn_expand_long", 250000,
          dn_expand(longest, longest + sizeof longest, longest, label, sizeof label) == 255);
  if (strlen(label) != 253 || label[191] != '.') return 1;

  unsigned long (*volatile aux)(unsigned long) = getauxval;
  unsigned long page = aux(AT_PAGESZ);
  if (!page) return 2;
  SAMPLE("getauxval_pagesz", 4*N, aux(AT_PAGESZ) == page);
  SAMPLE("getauxval_execfn", 4*N, aux(AT_EXECFN) != 0);
  SAMPLE("getauxval_missing", 4*N, aux(~0UL) == 0);
  char *env[] = {"LANG=C", "USER=build", "SHELL=/bin/sh", "TIME_STYLE=iso", "TZ=UTC", NULL};
  char **saved = environ;
  environ = env;
  SAMPLE("getenv", 4*N, getenv("TZ") == env[4] + 3);
  environ = saved;

  char *tail;
  SAMPLE("strtol_decimal", 4*N,
         strtol("-98765432101234!", &tail, 10) == -98765432101234L && *tail == '!');
  SAMPLE("strtoul_hex", 4*N,
         strtoul("0x123456789abcdef.", &tail, 0) == 0x123456789abcdefUL && *tail == '.');
  if (!setlocale(LC_CTYPE, "C.UTF-8")) return 3;
  mbstate_t state = {0};
  char encoded[8];
  SAMPLE("wcrtomb_utf8", 2*N, wcrtomb(encoded, 0x1f30d, &state) == 4);
  if (memcmp(encoded, "\xf0\x9f\x8c\x8d", 4)) return 4;

  pthread_t (*volatile self)(void) = pthread_self;
  pthread_t id = self();
  SAMPLE("pthread_self_equal", N, pthread_equal(id, self()));
  pthread_mutex_t mutex;
  if (pthread_mutex_init(&mutex, NULL)) return 5;
  SAMPLE("pthread_mutex_lock_unlock", N,
         !pthread_mutex_lock(&mutex) && !pthread_mutex_unlock(&mutex));
  if (pthread_mutex_destroy(&mutex)) return 6;
  pthread_key_t key;
  if (pthread_key_create(&key, NULL) || pthread_setspecific(key, &id)) return 7;
  SAMPLE("pthread_getspecific", N, pthread_getspecific(key) == &id);
  if (pthread_key_delete(key)) return 8;

  SAMPLE("tmpfile_close", 512, temporary());
  FILE *f = tmpfile();
  if (!f) return 9;
  SAMPLE("fputc", BYTES, fputc('a', f) == 'a');
  rewind(f);
  SAMPLE("fgetc", BYTES, fgetc(f) == 'a');
  rewind(f);
  flockfile(f);
  SAMPLE("putc_unlocked", BYTES, putc_unlocked('b', f) == 'b');
  rewind(f);
  SAMPLE("getc_unlocked", BYTES, getc_unlocked(f) == 'b');
  funlockfile(f);
  rewind(f);
  char line[65];
  SAMPLE("fgets_64", BYTES / 64, fgets(line, sizeof line, f) == line && line[63] == 'b');
  if (ferror(f) || fclose(f)) return 10;
  return 0;
}
