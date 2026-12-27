#include <arpa/inet.h>
#include <ctype.h>
#include <errno.h>
#include <inttypes.h>
#include <netinet/in.h>
#include <limits.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <sys/auxv.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <time.h>
#include <unistd.h>
#include "auxv_checks.h"

_Static_assert(sizeof(void *) == 4 && sizeof(long) == 4, "ARM ILP32");
_Static_assert(LONG_BIT == 32, "ARM long width");
_Static_assert(LONG_MAX == 2147483647L && ULONG_MAX == 4294967295UL, "ARM limits");
_Static_assert(sizeof(struct sockaddr_storage) == 128, "Linux storage size");
_Static_assert(sizeof(struct sockaddr_in) == 16 && sizeof(struct sockaddr_in6) == 28, "IP addresses");
_Static_assert(sizeof(struct sockaddr_un) == 110, "Linux Unix-domain address");

static _Thread_local volatile uint32_t seed __attribute__((aligned(64))) = 123;
static _Thread_local volatile uint32_t counter;

int main(int argc, char **argv, char **envp) {
  if (argc != 2 || strcmp(argv[1], "probe") || environ != envp) return 1;
  if (seed != 123 || counter || ((uintptr_t)&seed & 63)) return 2;
  counter = seed + 1;
  if (!getauxval(AT_PHDR) || !getauxval(AT_PAGESZ)) return 3;
  errno = EINVAL;
  if (getauxval(AT_BASE) || errno != EINVAL) return 4;
  if (getauxval(~0UL) || errno != ENOENT) return 5;
  const char *probe = getenv("NELIBC_ARMV7_PROBE");
  if (!probe || strcmp(probe, "visible") || getenv("") ||
      getenv("NELIBC_ARMV7_PROBE=")) return 6;
  int rc = check_secure_env("NELIBC_ARMV7_PROBE", initial_vector(envp));
  if (rc) return rc;
  char buf[96];
  memset(buf, 'x', sizeof buf);
  strcpy(buf + 1, probe);
  if (strlen(buf) != 8) return 7;
  memcpy(buf + 12, buf + 1, 8);
  memmove(buf + 13, buf + 12, 8);
  if (memcmp(buf + 13, probe, 8)) return 8;
  errno = 0;
  if (read(-1, buf, 1) != -1 || errno != EBADF) return 9;
  struct timespec now;
  if (clock_gettime(CLOCK_MONOTONIC, &now) || now.tv_nsec < 0 ||
      now.tv_nsec >= 1000000000) return 10;
  int pair[2];
  if (socketpair(AF_UNIX, SOCK_STREAM | SOCK_CLOEXEC, 0, pair)) return 11;
  if (send(pair[0], probe, 8, MSG_NOSIGNAL) != 8 ||
      read(pair[1], buf, sizeof buf) != 8 || strcmp(buf, probe)) return 12;
  if (write(pair[1], "ok", 3) != 3 || recv(pair[0], buf, sizeof buf, 0) != 3 ||
      strcmp(buf, "ok")) return 13;
  if (close(pair[0]) || close(pair[1])) return 14;
  if (seed != 123 || counter != 124) return 15;
  if (!isdigit('1') || !isalpha('z') || isalnum(-1) || tolower('A') != 'a' ||
      toupper('b') != 'B' || !isspace(9)) return 16;
  if (strcmp(PRId64, "lld") || strcmp(SCNx64, "llx") || strcmp(PRIuPTR, "u") ||
      strcmp(SCNdFAST32, "d") || strcmp(PRIuMAX, "llu")) return 17;
  struct in_addr v4;
  if (inet_aton("4294967296", &v4) || inet_aton("0x100000000", &v4) ||
      !inet_aton("0xffffffff", &v4) || v4.s_addr != INADDR_BROADCAST) return 18;
  v4 = inet_makeaddr(0xc00002, 7);
  if (v4.s_addr != htonl(0xc0000207) || inet_netof(v4) != 0xc00002 ||
      inet_lnaof(v4) != 7 || strcmp(inet_ntoa(v4), "192.0.2.7")) return 19;
  struct in6_addr v6;
  if (!IN6_IS_ADDR_LOOPBACK(&in6addr_loopback) ||
      inet_pton(AF_INET6, "2001:db8::7", &v6) != 1 ||
      inet_ntop(AF_INET6, &v6, buf, sizeof buf) != buf || strcmp(buf, "2001:db8::7")) return 20;
  errno = 0;
  if (inet_ntop(AF_INET6, &v6, buf, 2) || errno != ENOSPC) return 21;
  return 0;
}
