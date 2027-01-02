#define _GNU_SOURCE
#include <arpa/inet.h>
#include <dirent.h>
#include <errno.h>
#include <locale.h>
#include <netinet/in.h>
#include <sched.h>
#include <sys/select.h>
#include <sys/time.h>
#include <stdio.h>
#include <string.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <wctype.h>
#include "nelibc_sys.h"

#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)

/* These predicates must also work as integer constants in C99 probes. */
#if !S_ISREG(S_IFREG | 0644) || S_ISLNK(S_IFDIR) || !WIFSIGNALED(9) || WIFSIGNALED(0x7f)
#error "incorrect file type or wait status predicate"
#endif

static int predicates(void)
{
  mode_t modes[] = {S_IFDIR, S_IFREG, S_IFLNK, S_IFCHR, S_IFBLK, S_IFIFO, S_IFSOCK};
  mode_t *mode = modes;
  CHECK(S_ISDIR(*mode++) && mode == modes + 1);
  CHECK(S_ISREG(*mode++) && S_ISLNK(*mode++) && S_ISCHR(*mode++));
  CHECK(S_ISBLK(*mode++) && S_ISFIFO(*mode++) && S_ISSOCK(*mode++));
  CHECK(mode == modes + 7);
  for (int raw = 0; raw <= 0xffff; ++raw) {
    int sig = raw & 0x7f;
    int status = raw;
    CHECK(WIFSIGNALED(status++) == (sig != 0 && sig != 0x7f) && status == raw + 1);
    CHECK(WIFEXITED(raw) == (sig == 0));
    CHECK(WIFSTOPPED(raw) == ((raw & 0xff) == 0x7f));
    CHECK(WIFCONTINUED(raw) == (raw == 0xffff));
  }
  return 0;
}

long __real_nelibc_sys3(unsigned long, unsigned long, unsigned long, unsigned long);
long __wrap_nelibc_sys3(unsigned long op, unsigned long a, unsigned long b, unsigned long c)
{
  if (op == NELIBC_SYS_GETPRIORITY || op == NELIBC_SYS_SETPRIORITY) {
    if (a != PRIO_USER || b != 0x80000001UL) return -EINVAL;
    if (op == NELIBC_SYS_GETPRIORITY) return 17; /* nice value 3 */
    return c == 3 ? 0 : -EINVAL;
  }
  return __real_nelibc_sys3(op, a, b, c);
}

static int sets_and_timers(void)
{
  cpu_set_t masks[2], *mask = masks;
  size_t bit = CPU_SETSIZE - 1;
  CPU_ZERO(mask++);
  CHECK(mask == masks + 1 && CPU_COUNT(masks) == 0);
  CPU_SET(bit++, masks);
  CHECK(bit == CPU_SETSIZE && CPU_COUNT(masks) == 1);
  CHECK(CPU_ISSET(--bit, masks) && bit == CPU_SETSIZE - 1);
  CPU_SET(CPU_SETSIZE, masks);
  CPU_CLR(bit, masks);
  CHECK(!CPU_COUNT(masks));

  /* Use a partial word and keep sentinels on both sides. */
  unsigned char small[] = {0x7f, 0xff, 0xff, 0xff, 0x42};
  size_t bytes = 2;
  CPU_ZERO_S(++bytes, small + 1);
  CHECK(bytes == 3 && CPU_COUNT_S(bytes, small + 1) == 0);
  CPU_SET_S(23, bytes, small + 1);
  CPU_SET_S(24, bytes, small + 1);
  CHECK(CPU_ISSET_S(23, bytes, small + 1) && !CPU_ISSET_S(24, bytes, small + 1));
  CHECK(CPU_COUNT_S(bytes, small + 1) == 1);
  CPU_CLR_S(23, bytes, small + 1);
  CHECK(!CPU_COUNT_S(bytes, small + 1) && small[0] == 0x7f && small[4] == 0x42);

  fd_set readable[2], *set = readable;
  int fd = FD_SETSIZE - 1;
  FD_ZERO(set++);
  CHECK(set == readable + 1 && !FD_ISSET(fd, readable));
  FD_SET(fd++, readable);
  CHECK(fd == FD_SETSIZE && FD_ISSET(--fd, readable));
  CHECK(fd == FD_SETSIZE - 1);
  FD_CLR(fd, readable);
  CHECK(!FD_ISSET(fd, readable));

  struct timeval times[] = {{1, 900000}, {0, 120000}};
  struct timeval *delta = times + 1;
  timeradd(times, delta++, times);
  CHECK(delta == times + 2 && times[0].tv_sec == 2 && times[0].tv_usec == 20000);
  timersub(times, times + 1, times + 1);
  CHECK(times[1].tv_sec == 1 && times[1].tv_usec == 900000);
  return 0;
}

int main(void)
{
  CHECK(!predicates());
  CHECK(!sets_and_timers());
  CHECK(getpriority(PRIO_USER, (id_t)0x80000001) == 3);
  CHECK(setpriority(PRIO_USER, (id_t)0x80000001, 3) == 0);
  struct in6_addr list[] = {IN6ADDR_ANY_INIT, IN6ADDR_LOOPBACK_INIT};
  const struct in6_addr *p = list;
  CHECK(IN6_IS_ADDR_UNSPECIFIED(p++) && p == list + 1);
  CHECK(IN6_IS_ADDR_LOOPBACK(p++) && p == list + 2);
  CHECK(!IN6_IS_ADDR_V4COMPAT(list) && !IN6_IS_ADDR_V4COMPAT(list+1));
  struct in6_addr v = IN6ADDR_ANY_INIT;
  v.s6_addr[15] = 2;
  CHECK(IN6_IS_ADDR_V4COMPAT(&v) && !IN6_IS_ADDR_V4MAPPED(&v));
  v.s6_addr[10] = v.s6_addr[11] = 255;
  CHECK(IN6_IS_ADDR_V4MAPPED(&v) && !IN6_IS_ADDR_V4COMPAT(&v));
  v.s6_addr[0] = 0xfe;
  v.s6_addr[1] = 0xbf;
  CHECK(IN6_IS_ADDR_LINKLOCAL(&v) && !IN6_IS_ADDR_SITELOCAL(&v));
  v.s6_addr[1]++;
  CHECK(!IN6_IS_ADDR_LINKLOCAL(&v) && IN6_IS_ADDR_SITELOCAL(&v));
  for (int i = 0; i < 16; i++) {
    v.s6_addr[0] = 0xff;
    v.s6_addr[1] = 0x30 | i;
    CHECK(IN6_IS_ADDR_MULTICAST(&v));
    CHECK(IN6_IS_ADDR_MC_NODELOCAL(&v) == (i == 1));
    CHECK(IN6_IS_ADDR_MC_LINKLOCAL(&v) == (i == 2));
    CHECK(IN6_IS_ADDR_MC_SITELOCAL(&v) == (i == 5));
    CHECK(IN6_IS_ADDR_MC_ORGLOCAL(&v) == (i == 8));
    CHECK(IN6_IS_ADDR_MC_GLOBAL(&v) == (i == 14));
    v.s6_addr[0] = 0;
    CHECK(!IN6_IS_ADDR_MULTICAST(&v) && !IN6_IS_ADDR_MC_GLOBAL(&v));
  }

  CHECK(setlocale(LC_CTYPE, "C"));
  wctrans_t lower = wctrans("tolower");
  CHECK(lower && !wctrans("lower") && towctrans('Q', lower) == 'q');
  CHECK(towctrans(WEOF, lower) == WEOF && towctrans(0xc4, lower) == 0xc4);
  locale_t utf8 = newlocale(LC_CTYPE_MASK, "C.UTF-8", (locale_t)0);
  CHECK(utf8);
  wctrans_t upper = wctrans_l("toupper", utf8);
  CHECK(upper && !wctrans_l("upper", utf8));
  CHECK(towctrans_l(0xe4, upper, utf8) == 0xc4);
  CHECK(towctrans_l(0xc4, lower, utf8) == 0xe4);
  freelocale(utf8);

  DIR *dir = opendir(".");
  CHECK(dir);
  struct dirent entry, *out;
  int found_dot = 0;
  for (;;) {
    errno = EDOM;
    CHECK(readdir_r(dir, &entry, &out) == 0 && errno == EDOM);
    if (!out) break;
    CHECK(out == &entry && memchr(entry.d_name, 0, sizeof entry.d_name));
    if (!strcmp(entry.d_name, ".")) found_dot++;
  }
  CHECK(found_dot == 1 && !closedir(dir));
  return 0;
}
