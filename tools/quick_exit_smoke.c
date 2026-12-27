#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>
#ifdef NELIBC_STANDALONE
#include <threads.h>
#endif

static int report = -1;
static char buffer[64];

static void mark(char c)
{
  if (write(report, &c, 1) != 1) _Exit(81);
}

static void normal(void) { mark('N'); }
static void first(void) { mark('1'); }
static void extra(void) { mark('X'); }
static void second(void)
{
  mark('2');
  if (at_quick_exit(extra)) _Exit(82);
}

__attribute__((destructor)) static void fini(void)
{
  if (report >= 0) mark('D');
}

enum action { NORMAL, QUICK, IMMEDIATE, REGISTRATIONS };

#ifdef NELIBC_STANDALONE
static int add_handlers(void *arg)
{
  (void)arg;
  for (unsigned i = 0; i < 4; ++i)
    if (atexit(normal) || at_quick_exit(first)) return 1;
  return 0;
}

static void fill_stacks(void)
{
  thrd_t threads[8];
  for (unsigned i = 0; i < 8; ++i)
    if (thrd_create(&threads[i], add_handlers, NULL) != thrd_success) _Exit(83);
  for (unsigned i = 0; i < 8; ++i) {
    int status;
    if (thrd_join(threads[i], &status) != thrd_success || status) _Exit(84);
  }
  if (!atexit(normal) || !at_quick_exit(first)) _Exit(85);
}
#endif

static int run(enum action kind, const char *expected)
{
  int fds[2], status;
  if (pipe(fds)) return 1;
  pid_t child = fork();
  if (child < 0) return 2;
  if (!child) {
    close(fds[0]);
    report = fds[1];
#ifdef NELIBC_STANDALONE
    if (kind == REGISTRATIONS) {
      fill_stacks();
      quick_exit(42);
    }
#endif
    FILE *stream = fdopen(report, "w");
    if (!stream || setvbuf(stream, buffer, _IOFBF, sizeof buffer) ||
        fputc('F', stream) != 'F') _Exit(86);
    if (atexit(normal) || at_quick_exit(first) || at_quick_exit(second)) _Exit(87);
    if (kind == NORMAL) exit(42);
    if (kind == QUICK) quick_exit(42);
    _Exit(42);
  }
  close(fds[1]);
  char data[64];
  size_t used = 0;
  ssize_t n;
  while ((n = read(fds[0], data + used, sizeof data - used)) > 0)
    used += n;
  close(fds[0]);
  if (waitpid(child, &status, 0) != child || !WIFEXITED(status)) return 3;
  if (WEXITSTATUS(status) != 42) return 4;
  if (n || used != strlen(expected) || memcmp(data, expected, used)) return 5;
  return 0;
}

int main(void)
{
  int rc = run(NORMAL, "NDF");
  if (rc) return rc;
  rc = run(QUICK, "2X1");
  if (rc) return rc + 10;
  rc = run(IMMEDIATE, "");
  if (rc) return rc + 20;
#ifdef NELIBC_STANDALONE
  rc = run(REGISTRATIONS, "11111111111111111111111111111111");
  if (rc) return rc + 30;
#endif
  return 0;
}
