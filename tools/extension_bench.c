/* Each case emits raw elapsed time plus a checked result. Run the same
 * consumer against each archive and its system reference, pinned by Python. */
#define _GNU_SOURCE
#include <arpa/inet.h>
#include <locale.h>
#include <netdb.h>
#include <pty.h>
#include <resolv.h>
#include <stdio.h>
#include <stdio_ext.h>
#include <stdlib.h>
#include <string.h>
#include <sys/auxv.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#if defined(NELIBC_STANDALONE) || defined(NELIBC_REFERENCE)
#include <uchar.h>
#endif

static unsigned long long now_ns(void)
{
  struct timespec t;
  if (clock_gettime(CLOCK_MONOTONIC, &t)) return 0;
  return (unsigned long long)t.tv_sec * 1000000000 + t.tv_nsec;
}

#define MEASURE(name, count, call, expected) do {                             \
  unsigned long long sum = 0, start = now_ns();                              \
  for (int i = 0; i < (count); ++i) sum += (call);                          \
  unsigned long long end = now_ns();                                         \
  if (!start || end <= start || sum != (unsigned long long)(count) * (expected)) \
    return __LINE__;                                                        \
  printf("%s,%d,%llu,%llu\n", name, count, end - start, sum);               \
} while (0)

#if defined(NELIBC_STANDALONE) || defined(NELIBC_REFERENCE)
static int lookup_protocol(void)
{
  struct protoent *proto = getprotobyname("tcp");
  return proto ? proto->p_proto : -1;
}

static int numeric_host(void)
{
  struct hostent entry, *result;
  int error;
  char buf[1024];
  int rc = gethostbyname_r("192.0.2.1", &entry, buf, sizeof buf, &result, &error);
  return !rc && result && result->h_addrtype == AF_INET && result->h_length == 4 &&
         !memcmp(result->h_addr, "\xc0\x00\x02\x01", 4);
}

static int lookup_service(int reverse)
{
  struct servent entry, *result;
  char buf[1024];
  int rc = reverse ? getservbyport_r(htons(53), "udp", &entry, buf, sizeof buf, &result)
                   : getservbyname_r("http", "tcp", &entry, buf, sizeof buf, &result);
  return rc || !result ? 0 : ntohs(result->s_port);
}
#endif

static int temporary(void)
{
  FILE *stream = tmpfile();
  return stream && !fclose(stream);
}

static int terminal_session(void)
{
  int master, status;
  pid_t child = forkpty(&master, NULL, NULL, NULL);
  if (child < 0) return 0;
  if (!child) _exit(tcgetsid(0) != getpid() || !isatty(1) || !isatty(2));
  int ok = waitpid(child, &status, 0) == child && status == 0;
  return !close(master) && ok;
}

int main(void)
{
  static const unsigned char msg[] = {
    7,'e','x','a','m','p','l','e',3,'c','o','m',0,3,'w','w','w',0xc0,0
  };
  char name[256];
  const unsigned char *end = msg + sizeof msg;
  MEASURE("dn_expand", 500000, dn_expand(msg, end, msg+13, name, sizeof name), 6);
  if (strcmp(name, "www.example.com")) return 1;
  MEASURE("dn_skipname", 2000000, dn_skipname(msg+13, end), 6);

  unsigned char longest[255];
  memset(longest, 'x', sizeof longest);
  longest[0] = longest[64] = longest[128] = 63;
  longest[192] = 61;
  longest[254] = 0;
  MEASURE("dn_expand_long", 250000,
          dn_expand(longest, longest + sizeof longest, longest, name, sizeof name), 255);
  if (strlen(name) != 253 || name[191] != '.') return 1;

  int sock = socket(AF_INET, SOCK_STREAM, 0);
  if (sock < 0) return 8;
  MEASURE("tmpfile_close", 512, temporary(), 1);
  MEASURE("sockatmark", 100000, sockatmark(sock), 0);
  if (close(sock)) return 9;

  int master, slave;
  if (openpty(&master, &slave, name, NULL, NULL)) return 6;
  MEASURE("ttyname", 5000, ttyname(slave) != NULL, 1);
  if (strcmp(name, ttyname(slave)) || close(slave) || close(master)) return 7;
  MEASURE("forkpty_wait", 64, terminal_session(), 1);

#if defined(NELIBC_STANDALONE) || defined(NELIBC_REFERENCE)
  MEASURE("gethostbyname_r_numeric", 50000, numeric_host(), 1);
  MEASURE("getprotobyname", 2000, lookup_protocol(), IPPROTO_TCP);
  MEASURE("getservbyname_r", 2000, lookup_service(0), 80);
  MEASURE("getservbyport_r", 2000, lookup_service(1), 53);
  unsigned long page = getauxval(AT_PAGESZ);
  if (!page) return 2;
  MEASURE("getauxval", 1000000, getauxval(AT_PAGESZ), page);
  MEASURE("getauxval_execfn", 1000000, getauxval(AT_EXECFN) != 0, 1);
  MEASURE("getauxval_missing", 1000000, getauxval(~0UL) == 0, 1);
  enum { BYTES = 262144 };
  static char data[BYTES];
  FILE *f = tmpfile();
  if (!f) return 3;
  MEASURE("fputc", BYTES, fputc('a', f), 'a');
  rewind(f);
  MEASURE("fgetc", BYTES, fgetc(f), 'a');
  rewind(f);
  flockfile(f);
  MEASURE("fputc_unlocked", BYTES, fputc_unlocked('b', f), 'b');
  rewind(f);
  MEASURE("fgetc_unlocked", BYTES, fgetc_unlocked(f), 'b');
  rewind(f);
  memset(data, 'x', sizeof data);
  MEASURE("fwrite_unlocked_32", BYTES / 32, fwrite_unlocked(data, 1, 32, f), 32);
  rewind(f);
  memset(data, 0, sizeof data);
  MEASURE("fread_unlocked_32", BYTES / 32, fread_unlocked(data + 32*i, 1, 32, f), 32);
  rewind(f);
  char line[65];
  MEASURE("fgets_64", BYTES / 64, fgets(line, sizeof line, f) == line && line[63] == 'x', 1);
  funlockfile(f);
#if defined(NELIBC_STANDALONE) || defined(__GLIBC__)
  if (__fsetlocking(f, FSETLOCKING_BYCALLER) != FSETLOCKING_INTERNAL) return 10;
  rewind(f);
  MEASURE("fputc_bycaller", BYTES, fputc('d', f), 'd');
  rewind(f);
  MEASURE("fgetc_bycaller", BYTES, fgetc(f), 'd');
  if (__fsetlocking(f, FSETLOCKING_INTERNAL) != FSETLOCKING_BYCALLER) return 11;
#endif
  if (ferror(f) || fclose(f)) return 4;
  for (size_t i = 0; i < sizeof data; ++i) if (data[i] != 'x') return 5;

  if (!setlocale(LC_CTYPE, "C.UTF-8")) return 12;
  mbstate_t state = {0};
  char bytes[8];
  char32_t scalar;
  char16_t unit;
  MEASURE("mbrtoc32_ascii", 500000, mbrtoc32(&scalar, "a", 1, &state) == 1 && scalar == 'a', 1);
  MEASURE("mbrtoc32_utf8", 500000,
      mbrtoc32(&scalar, "\xf0\x9f\x8c\x8d", 4, &state) == 4 && scalar == 0x1f30d, 1);
  MEASURE("c32rtomb_utf8", 500000, c32rtomb(bytes, 0x1f30d, &state), 4);
  if (memcmp(bytes, "\xf0\x9f\x8c\x8d", 4)) return 13;
  MEASURE("mbrtoc16_pair", 500000,
      mbrtoc16(&unit, "\xf0\x9f\x8c\x8d", 4, &state) == 4 && unit == 0xd83c &&
      mbrtoc16(&unit, "", 1, &state) == (size_t)-3 && unit == 0xdf0d, 1);
  MEASURE("c16rtomb_pair", 500000,
      c16rtomb(bytes, 0xd83c, &state) == 0 && c16rtomb(bytes, 0xdf0d, &state) == 4, 1);
  if (memcmp(bytes, "\xf0\x9f\x8c\x8d", 4)) return 14;

  /* Use a fixed vector so the lookup cost is independent of the launcher. */
  char *env[] = {"LANG=C", "USER=build", "SHELL=/bin/sh", "TIME_STYLE=iso", "TZ=UTC", NULL};
  char **saved = environ;
  environ = env;
  MEASURE("getenv", 1000000, getenv("TZ") == env[4] + 3, 1);
  MEASURE("secure_getenv", 1000000, secure_getenv("TZ") == env[4] + 3, 1);
  environ = saved;
#endif
  return 0;
}
