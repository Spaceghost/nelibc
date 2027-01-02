#define _GNU_SOURCE
#include <string.h>
#include "profile_bench.h"

/* Keep the same two formatting cases runnable against pre-syslog archives. */
#ifndef NELIBC_FORMAT_ONLY
#include <errno.h>
#include <syslog.h>

static int filtered(int sequence)
{
  int touched = -1;
  syslog(LOG_DEBUG, "request %d%n", sequence, &touched);
  return touched == -1;
}
#endif

int main(void)
{
  char line[80];
#ifndef NELIBC_FORMAT_ONLY
  int previous = setlogmask(LOG_UPTO(LOG_NOTICE));
  if (setlogmask(0) != LOG_UPTO(LOG_NOTICE)) return 1;
  /* No record goes to the host. A masked call must not process %n. */
  SAMPLE("mask-query", 500000, setlogmask(0) == LOG_UPTO(LOG_NOTICE));
  SAMPLE("filtered-debug", 500000, filtered(i));
  setlogmask(previous);
#endif
  SAMPLE("format-number", 80000,
         snprintf(line, sizeof line, "request %03d", 7) == 11 && !strcmp(line, "request 007"));
  SAMPLE("padded-field", 4000,
         snprintf(line, 8, "%1024s", "ok") == 1024 && !memcmp(line, "       ", 8));
#ifndef NELIBC_FORMAT_ONLY
  static const char expected[] = "open file: Invalid argument (22)";
  errno = EINVAL;
  SAMPLE("format-errno", 80000,
         snprintf(line, sizeof line, "open %s: %m (%d)", "file", EINVAL) == (int)sizeof expected - 1 &&
         !memcmp(line, expected, sizeof expected));
#endif
  return 0;
}
