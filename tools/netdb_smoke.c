#include <arpa/inet.h>
#include <errno.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netdb.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

FILE *__real_fopen(const char *, const char *);
int __real_connect(int, const struct sockaddr *, socklen_t);

FILE *__wrap_fopen(const char *path, const char *mode)
{
  if (!strcmp(path, "/etc/resolv.conf")) path = getenv("NELIBC_TEST_RESOLV");
  if (!strcmp(path, "/etc/hosts")) path = getenv("NELIBC_TEST_HOSTS");
  if (!strcmp(path, "/etc/services")) path = getenv("NELIBC_TEST_SERVICES");
  return __real_fopen(path, mode);
}

int __wrap_connect(int fd, const struct sockaddr *address, socklen_t length)
{
  if (address->sa_family == AF_INET && length == sizeof(struct sockaddr_in)) {
    struct sockaddr_in target = *(const struct sockaddr_in *)address;
    if (target.sin_addr.s_addr == htonl(INADDR_LOOPBACK) && target.sin_port == htons(53)) {
      target.sin_port = htons(strtoul(getenv("NELIBC_TEST_DNS_PORT"), NULL, 10));
      return __real_connect(fd, (const struct sockaddr *)&target, length);
    }
  }
  return __real_connect(fd, address, length);
}

static int address_matches(const struct addrinfo *result, const char *address, unsigned port)
{
  unsigned char expected[16];
  if (!result || inet_pton(result->ai_family, address, expected) != 1) return 0;
  if (result->ai_family == AF_INET) {
    const struct sockaddr_in *value = (const struct sockaddr_in *)result->ai_addr;
    return result->ai_addrlen == sizeof *value && value->sin_family == AF_INET &&
        value->sin_port == htons(port) && !memcmp(&value->sin_addr, expected, 4);
  }
  const struct sockaddr_in6 *value = (const struct sockaddr_in6 *)result->ai_addr;
  return result->ai_addrlen == sizeof *value && value->sin6_family == AF_INET6 &&
      value->sin6_port == htons(port) && !memcmp(&value->sin6_addr, expected, 16);
}

static int expect_host(const char *name, const char *service, int family, int flags,
                       const char *address, unsigned port, const char *canonical)
{
  struct addrinfo hints = {.ai_family = family, .ai_flags = flags, .ai_socktype = SOCK_STREAM};
  struct addrinfo *result;
  int error = getaddrinfo(name, service, &hints, &result);
  int match = !error && address_matches(result, address, port) &&
      !result->ai_next && result->ai_protocol == IPPROTO_TCP;
  if (match && canonical) match = result->ai_canonname && !strcmp(canonical, result->ai_canonname);
  if (!match) fprintf(stderr, "lookup failed for %s: %s\n", name ? name : "(null)", gai_strerror(error));
  freeaddrinfo(result);
  return match;
}

static int expect_error(const char *name, int family, int flags, int expected)
{
  struct addrinfo hints = {.ai_family = family, .ai_flags = flags};
  struct addrinfo *result = (void *)1;
  int error = getaddrinfo(name, NULL, &hints, &result);
  if (error != expected || result) {
    fprintf(stderr, "lookup for %s returned %d, expected %d\n", name, error, expected);
    return 0;
  }
  return 1;
}

static void *thread_lookup(void *unused)
{
  (void)unused;
  return expect_host("alias.fixture.test.", "443", AF_INET, AI_CANONNAME,
                     "192.0.2.11", 443, "target.fixture.test") ? NULL : (void *)1;
}

static int expect_scope(void)
{
  unsigned int index = if_nametoindex("lo");
  char name[IF_NAMESIZE];
  if (!index || if_indextoname(index, name) != name || strcmp(name, "lo")) return 0;
  if (if_indextoname(0, name) || errno != ENXIO ||
      if_nametoindex("missing-interface") || errno != ENODEV ||
      if_nametoindex("no-if-test-4242") || errno != ENODEV) return 0;

  struct addrinfo hints = {.ai_family = AF_INET6, .ai_socktype = SOCK_STREAM};
  struct addrinfo *result;
  if (getaddrinfo("fe80::1%lo", NULL, &hints, &result)) return 0;
  int match = address_matches(result, "fe80::1", 0) &&
      ((const struct sockaddr_in6 *)result->ai_addr)->sin6_scope_id == index;
  freeaddrinfo(result);
  return match;
}

static int expect_interfaces(void)
{
  struct ifaddrs *addresses;
  if (getifaddrs(&addresses)) {
    perror("getifaddrs");
    return 0;
  }
  int link = 0, loopback = 0;
  for (const struct ifaddrs *entry = addresses; entry; entry = entry->ifa_next) {
    if (strcmp(entry->ifa_name, "lo") || !(entry->ifa_flags & IFF_LOOPBACK) ||
        !entry->ifa_addr) continue;
    if (entry->ifa_addr->sa_family == AF_PACKET) link = 1;
    if (entry->ifa_addr->sa_family == AF_INET && entry->ifa_netmask &&
        entry->ifa_netmask->sa_family == AF_INET) {
      const struct sockaddr_in *address = (const struct sockaddr_in *)entry->ifa_addr;
      const struct sockaddr_in *mask = (const struct sockaddr_in *)entry->ifa_netmask;
      if (address->sin_addr.s_addr == htonl(INADDR_LOOPBACK) &&
          mask->sin_addr.s_addr == htonl(0xff000000)) loopback = 1;
    }
  }
  freeifaddrs(addresses);
  return link && loopback;
}

static int expect_reverse(void)
{
  struct sockaddr_in address = {.sin_family = AF_INET, .sin_port = htons(1234)};
  char host[NI_MAXHOST], service[NI_MAXSERV];
  inet_pton(AF_INET, "192.0.2.5", &address.sin_addr);
  if (getnameinfo((struct sockaddr *)&address, sizeof address, host, sizeof host,
                  service, sizeof service, NI_NAMEREQD) ||
      strcmp(host, "hosts.fixture.test") || strcmp(service, "fixture")) return 0;
  inet_pton(AF_INET, "192.0.2.10", &address.sin_addr);
  if (getnameinfo((struct sockaddr *)&address, sizeof address, host, sizeof host,
                  service, sizeof service, NI_NAMEREQD | NI_NUMERICSERV) ||
      strcmp(host, "short.fixture.test") || strcmp(service, "1234")) return 0;
  if (getnameinfo((struct sockaddr *)&address, sizeof address, host, 4,
                  NULL, 0, NI_NUMERICHOST) != EAI_OVERFLOW) return 0;
  return 1;
}

int main(void)
{
  struct in_addr classful = inet_makeaddr(0xc00002, 7);
  if (classful.s_addr != inet_addr("192.0.2.7") ||
      inet_netof(classful) != 0xc00002 || inet_lnaof(classful) != 7 ||
      inet_network("192.0.2.7") != 0xc0000207) return 9;
  if (!expect_host("192.0.2.1", "443", AF_INET, AI_NUMERICHOST, "192.0.2.1", 443, NULL) ||
      !expect_host("2001:db8::1", "443", AF_INET6, AI_NUMERICHOST, "2001:db8::1", 443, NULL) ||
      !expect_host("192.0.2.1", "443", AF_INET6, AI_V4MAPPED, "::ffff:192.0.2.1", 443, NULL) ||
      !expect_host(NULL, "443", AF_INET, AI_PASSIVE, "0.0.0.0", 443, NULL) ||
      !expect_host("LOCAL-ALIAS", "fixture-alias", AF_INET, AI_CANONNAME,
                   "192.0.2.5", 1234, "hosts.fixture.test"))
    return 1;
  if (!expect_host("short", "80", AF_INET, AI_CANONNAME,
                   "192.0.2.10", 80, "short.fixture.test") ||
      !expect_host("v6.fixture.test.", "80", AF_INET6, 0, "2001:db8::10", 80, NULL) ||
      !expect_host("tcp.fixture.test.", "80", AF_INET, 0, "192.0.2.12", 80, NULL) ||
      !expect_host("follow.fixture.test.", "80", AF_INET, AI_CANONNAME,
                   "192.0.2.11", 80, "target.fixture.test"))
    return 2;
  if (!expect_error("missing.fixture.test.", AF_INET, 0, EAI_NONAME) ||
      !expect_error("empty.fixture.test.", AF_INET, 0, EAI_NODATA) ||
      !expect_error("bad.fixture.test.", AF_INET, 0, EAI_FAIL) ||
      !expect_error("short", AF_INET, AI_NUMERICHOST, EAI_NONAME) ||
      !expect_error("short", AF_INET, 0x40000000, EAI_BADFLAGS))
    return 3;

  pthread_t threads[4];
  for (size_t i = 0; i < sizeof threads / sizeof threads[0]; ++i)
    if (pthread_create(&threads[i], NULL, thread_lookup, NULL)) return 4;
  for (size_t i = 0; i < sizeof threads / sizeof threads[0]; ++i) {
    void *result;
    if (pthread_join(threads[i], &result) || result) return 5;
  }
  if (!expect_scope()) return 6;
  if (!expect_interfaces()) return 7;
  if (!expect_reverse()) return 8;
  return 0;
}
