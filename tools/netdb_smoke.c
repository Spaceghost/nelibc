#include <arpa/inet.h>
#include <errno.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <netdb.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

FILE *__real_fopen(const char *, const char *);
int __real_connect(int, const struct sockaddr *, socklen_t);

int __real_getifaddrs(struct ifaddrs **);
void __real_freeifaddrs(struct ifaddrs *);

/* Negative values select the real snapshot or an injected error. The
 * nonnegative values choose IPv4 (1), IPv6 (2), both (3), or neither (0). */
static int configured = -1, snapshots;
static struct ifaddrs interfaces[5];

int __wrap_getifaddrs(struct ifaddrs **out)
{
  if (configured == -1) return __real_getifaddrs(out);
  if (configured < 0) {
    errno = -configured;
    return -1;
  }
  static struct sockaddr_in local = {.sin_family = AF_INET};
  static struct sockaddr_in6 loop = {.sin6_family = AF_INET6, .sin6_addr = IN6ADDR_LOOPBACK_INIT};
  static struct sockaddr_in v4 = {.sin_family = AF_INET};
  static struct sockaddr_in6 v6 = {.sin6_family = AF_INET6};
  local.sin_addr.s_addr = htonl(INADDR_LOOPBACK);
  v4.sin_addr.s_addr = configured & 1 ? htonl(0xc0000201) : 0;
  v6.sin6_addr.s6_addr[0] = configured & 2 ? 0x20 : 0;
  interfaces[0] = (struct ifaddrs){.ifa_next = &interfaces[1]};
  interfaces[1] = (struct ifaddrs){.ifa_next = &interfaces[2], .ifa_flags = IFF_UP | IFF_LOOPBACK,
                                   .ifa_addr = (struct sockaddr *)&local};
  interfaces[2] = (struct ifaddrs){.ifa_next = &interfaces[3], .ifa_flags = IFF_UP,
                                   .ifa_addr = (struct sockaddr *)&loop};
  interfaces[3] = (struct ifaddrs){.ifa_next = &interfaces[4], .ifa_flags = IFF_UP,
                                   .ifa_addr = (struct sockaddr *)&v4};
  interfaces[4] = (struct ifaddrs){.ifa_flags = IFF_UP, .ifa_addr = (struct sockaddr *)&v6};
  *out = interfaces;
  ++snapshots;
  return 0;
}

void __wrap_freeifaddrs(struct ifaddrs *list)
{
  if (list == interfaces) --snapshots;
  else __real_freeifaddrs(list);
}

FILE *__wrap_fopen(const char *path, const char *mode)
{
  if (!strcmp(path, "/etc/resolv.conf")) path = getenv("NELIBC_TEST_RESOLV");
  if (!strcmp(path, "/etc/hosts")) path = getenv("NELIBC_TEST_HOSTS");
  if (!strcmp(path, "/etc/protocols")) path = getenv("NELIBC_TEST_PROTOCOLS");
  if (!strcmp(path, "/etc/networks")) path = getenv("NELIBC_TEST_NETWORKS");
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
  if (h_errno) return (void *)1;
  h_errno = TRY_AGAIN;
  char buf[128];
  struct servent entry, *result;
  for (int i = 0; i < 20; ++i) {
    if (getservbyname_r("alt", i % 2 ? "tcp" : "udp", &entry, buf, sizeof buf, &result) ||
        result != &entry || entry.s_port != htons(i % 2 ? 1234 : 4321)) return (void *)1;
  }
  struct hostent host, *answer;
  int error;
  if (gethostbyname_r("many", &host, buf, sizeof buf, &answer, &error) ||
      answer != &host || error || !host.h_addr_list[1] || h_errno != TRY_AGAIN) return (void *)1;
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
  char text[64], expected[64];
  snprintf(expected, sizeof expected, "fe80::1%%%u", index);
  if (getnameinfo(result->ai_addr, result->ai_addrlen, text, sizeof text, NULL, 0,
                  NI_NUMERICHOST | NI_NUMERICSCOPE) || strcmp(text, expected)) match = 0;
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
  if (getnameinfo((struct sockaddr *)&address, sizeof address, host, sizeof host,
                  NULL, 0, NI_NAMEREQD | NI_NOFQDN) || strcmp(host, "hosts")) return 0;
  inet_pton(AF_INET, "192.0.2.10", &address.sin_addr);
  if (getnameinfo((struct sockaddr *)&address, sizeof address, host, sizeof host,
                  service, sizeof service, NI_NAMEREQD | NI_NUMERICSERV) ||
      strcmp(host, "short.fixture.test") || strcmp(service, "1234")) return 0;
  if (getnameinfo((struct sockaddr *)&address, sizeof address, host, sizeof host,
                  NULL, 0, NI_NAMEREQD | NI_NOFQDN) || strcmp(host, "short")) return 0;
  if (getnameinfo((struct sockaddr *)&address, sizeof address, host, 4,
                  NULL, 0, NI_NUMERICHOST) != EAI_OVERFLOW) return 0;
  return 1;
}

#define CHECK(expr) do { if (!(expr)) { \
  fprintf(stderr, "netdb check failed at line %d\n", __LINE__); return 0; \
} } while (0)

static int expect_configured(void)
{
  const int flags = AI_ADDRCONFIG;
  const char *dual = "dual.fixture.test.";
  configured = 0;
  CHECK(expect_error("127.0.0.1", AF_UNSPEC, flags, EAI_NONAME));
  CHECK(expect_error("offline.fixture.test.", AF_INET6, flags | AI_V4MAPPED, EAI_NONAME));
  CHECK(expect_host("127.0.0.1", "7", AF_UNSPEC, 0, "127.0.0.1", 7, NULL));
  configured = 1;
  CHECK(expect_host("v4only.fixture.test.", "80", AF_UNSPEC, flags, "192.0.2.20", 80, NULL));
  CHECK(expect_host(NULL, "7", AF_UNSPEC, flags | AI_PASSIVE, "0.0.0.0", 7, NULL));
  CHECK(expect_error("::1", AF_INET6, flags, EAI_NONAME));
  CHECK(expect_host("v4only.fixture.test.", "80", AF_INET6, flags | AI_V4MAPPED,
                    "::ffff:192.0.2.20", 80, NULL));
  configured = 2;
  CHECK(expect_host("v6only.fixture.test.", "80", AF_UNSPEC, flags, "2001:db8::20", 80, NULL));
  CHECK(expect_host(NULL, "7", AF_UNSPEC, flags, "::1", 7, NULL));
  CHECK(expect_error("192.0.2.1", AF_INET6, flags | AI_V4MAPPED, EAI_NONAME));
  CHECK(expect_error("local-alias", AF_UNSPEC, flags, EAI_NONAME));
  configured = 3;
  CHECK(expect_host(dual, "80", AF_INET6, flags | AI_V4MAPPED,
                    "2001:db8::20", 80, NULL));
  struct addrinfo hints = {.ai_family = AF_INET6, .ai_socktype = SOCK_STREAM,
                           .ai_flags = AI_ADDRCONFIG | AI_V4MAPPED | AI_ALL};
  struct addrinfo *result;
  CHECK(!getaddrinfo(dual, "80", &hints, &result));
  CHECK(address_matches(result, "::ffff:192.0.2.20", 80));
  CHECK(address_matches(result->ai_next, "2001:db8::20", 80) && !result->ai_next->ai_next);
  freeaddrinfo(result);
  configured = -EIO;
  CHECK(expect_error(dual, AF_UNSPEC, flags, EAI_SYSTEM) && errno == EIO);
  configured = -ENOMEM;
  CHECK(expect_error(dual, AF_UNSPEC, flags, EAI_MEMORY));
  configured = -1;
  CHECK(!snapshots);
  return 1;
}

static int expect_services(void)
{
  struct servent entry, *result;
  char buf[256];
  memset(buf, '!', sizeof buf);
  errno = EDOM;
  CHECK(getservbyname_r("fixture-alias", "tcp", &entry, buf+1, 2, &result) == ERANGE);
  CHECK(!result && errno == EDOM && buf[1] == '!' && buf[2] == '!');
  CHECK(!getservbyname_r("alt", "tcp", &entry, buf+1, sizeof buf-2, &result));
  CHECK(result == &entry && entry.s_port == htons(1234) && !strcmp(entry.s_name, "fixture"));
  CHECK(!((uintptr_t)entry.s_aliases % _Alignof(char *)) && !strcmp(entry.s_proto, "tcp"));
  CHECK(!strcmp(entry.s_aliases[0], "fixture-alias") && !strcmp(entry.s_aliases[1], "alt"));
  CHECK(!entry.s_aliases[2] && buf[0] == '!' && buf[sizeof buf-1] == '!');
  CHECK(getservbyname_r("bad", NULL, &entry, buf, sizeof buf, &result) == ENOENT && !result);
  CHECK(getservbyport_r(htons(4321), "tcp", &entry, buf, sizeof buf, &result) == ENOENT);
  CHECK(!result && !getservbyport_r(htons(1234), "udp", &entry, buf, sizeof buf, &result));
  CHECK(result == &entry && !strcmp(entry.s_name, "datagram"));
  result = getservbyname("alt", NULL);
  CHECK(result && !strcmp(result->s_proto, "tcp"));
  result = getservbyport(htons(65535), NULL);
  CHECK(result && !strcmp(result->s_proto, "sctp") && !result->s_aliases[0]);
  CHECK(!getservbyname("fixture", "sctp") && errno == ENOENT);

  setservent(1);
  CHECK(getservent_r(&entry, buf, 1, &result) == ERANGE && !result);
  CHECK(!getservent_r(&entry, buf, sizeof buf, &result) && !strcmp(entry.s_name, "fixture"));
  result = getservent();
  CHECK(result && !strcmp(result->s_name, "datagram"));
  CHECK(getservent() && getservent() && !getservent() && !getservent());
  CHECK(getservbyport(htons(1234), "tcp") && getservbyname("ceiling", "sctp"));
  setservent(0);
  result = getservent();
  CHECK(result && !strcmp(result->s_name, "fixture"));
  endservent();

  struct addrinfo hints = {.ai_family = AF_INET}, *both;
  CHECK(!getaddrinfo("192.0.2.7", "alt", &hints, &both));
  CHECK(address_matches(both, "192.0.2.7", 1234) && both->ai_socktype == SOCK_STREAM);
  CHECK(address_matches(both->ai_next, "192.0.2.7", 4321) &&
        both->ai_next->ai_socktype == SOCK_DGRAM && !both->ai_next->ai_next);
  freeaddrinfo(both);
  struct sockaddr_in address = {.sin_family = AF_INET, .sin_port = htons(1234)};
  CHECK(!getnameinfo((struct sockaddr *)&address, sizeof address, NULL, 0,
                     buf, sizeof buf, NI_DGRAM) && !strcmp(buf, "datagram"));
  return 1;
}

static int expect_legacy_hosts(void)
{
  struct hostent entry, *result;
  int error;
  char buf[256];
  memset(buf, '!', sizeof buf);
  errno = EDOM;
  h_errno = TRY_AGAIN;
  CHECK(gethostbyname_r("many", &entry, buf+1, 2, &result, &error) == ERANGE);
  CHECK(!result && error == NETDB_INTERNAL && errno == EDOM && h_errno == TRY_AGAIN);
  CHECK(buf[1] == '!' && buf[2] == '!');
  CHECK(!gethostbyname_r("MANY", &entry, buf+1, sizeof buf-2, &result, &error));
  CHECK(result == &entry && !error && !strcmp(entry.h_name, "many.fixture.test"));
  CHECK(entry.h_addrtype == AF_INET && entry.h_length == 4);
  CHECK(!((uintptr_t)entry.h_aliases % _Alignof(char *)) &&
        !((uintptr_t)entry.h_addr_list % _Alignof(char *)));
  CHECK(!strcmp(entry.h_aliases[0], "many") && !strcmp(entry.h_aliases[1], "other"));
  CHECK(!entry.h_aliases[2] && !entry.h_addr_list[2] && buf[0] == '!' && buf[sizeof buf-1] == '!');
  CHECK(!memcmp(entry.h_addr, "\xc0\x00\x02\x06", 4));
  CHECK(!memcmp(entry.h_addr_list[1], "\xc0\x00\x02\x07", 4));
  struct in6_addr v6;
  CHECK(inet_pton(AF_INET6, "2001:db8::6", &v6) == 1);
  CHECK(!gethostbyname2_r("many", AF_INET6, &entry, buf, sizeof buf, &result, &error));
  CHECK(result == &entry && entry.h_length == 16 && entry.h_addrtype == AF_INET6);
  CHECK(!memcmp(entry.h_addr, &v6, 16) && !entry.h_addr_list[1]);
  CHECK(gethostbyaddr_r(&v6, 4, AF_INET6, &entry, buf, sizeof buf, &result, &error) == EINVAL);
  CHECK(!result && error == NO_RECOVERY);
  CHECK(!gethostbyaddr_r(&v6, 16, AF_INET6, &entry, buf, sizeof buf, &result, &error));
  CHECK(!strcmp(entry.h_name, "many.fixture.test") && !strcmp(entry.h_aliases[0], "many"));
  CHECK(!gethostbyname2("many", AF_UNSPEC) && h_errno == NO_RECOVERY);
  CHECK(!gethostbyname2("local-alias", AF_INET6) && h_errno == HOST_NOT_FOUND);
  result = gethostbyname("127.1");
  CHECK(result && !h_errno && !memcmp(result->h_addr, "\x7f\0\0\1", 4));
  result = gethostbyname2("::1", AF_INET6);
  CHECK(result && result->h_length == 16 && result->h_addr[15] == 1);
  result = gethostbyname("alias.fixture.test.");
  CHECK(result && !strcmp(result->h_name, "target.fixture.test"));
  CHECK(result->h_aliases[0] && !strcmp(result->h_aliases[0], "alias.fixture.test."));
  CHECK(!memcmp(result->h_addr, "\xc0\x00\x02\x0b", 4));
  struct in_addr v4 = {.s_addr = inet_addr("192.0.2.10")};
  result = gethostbyaddr(&v4, sizeof v4, AF_INET);
  CHECK(result && !strcmp(result->h_name, "short.fixture.test"));
  CHECK(!gethostbyname("missing.fixture.test.") && h_errno == HOST_NOT_FOUND);
  CHECK(!gethostbyname("empty.fixture.test.") && h_errno == NO_DATA);
  CHECK(!gethostbyname("bad.fixture.test.") && h_errno == NO_RECOVERY);
  CHECK(strcmp(hstrerror(HOST_NOT_FOUND), hstrerror(TRY_AGAIN)));
  return 1;
}

static int expect_databases(void)
{
  struct hostent host, *hp;
  struct netent network, *np;
  struct protoent protocol, *pp;
  int error;
  char buf[256];
  sethostent(1);
  setnetent(1);
  setprotoent(1);
  CHECK(gethostent_r(&host, buf, 1, &hp, &error) == ERANGE && !hp && error == NETDB_INTERNAL);
  CHECK(getnetent_r(&network, buf, 1, &np, &error) == ERANGE && !np && error == NETDB_INTERNAL);
  CHECK(getprotoent_r(&protocol, buf, 1, &pp) == ERANGE && !pp);
  CHECK(!gethostent_r(&host, buf+1, sizeof buf-1, &hp, &error) && hp == &host && !error);
  CHECK(!strcmp(host.h_name, "hosts.fixture.test") && !strcmp(host.h_aliases[0], "local-alias"));
  CHECK(!getnetent_r(&network, buf+1, sizeof buf-1, &np, &error) && np == &network && !error);
  CHECK(!strcmp(np->n_name, "fixture") && np->n_net == 0xc0000200 && np->n_addrtype == AF_INET);
  CHECK(!strcmp(np->n_aliases[0], "example") && !strcmp(np->n_aliases[1], "documentation"));
  CHECK(!np->n_aliases[2] && !((uintptr_t)np->n_aliases % _Alignof(char *)));
  CHECK(!getprotoent_r(&protocol, buf+1, sizeof buf-1, &pp) && pp == &protocol);
  CHECK(pp->p_proto == 6 && !strcmp(pp->p_name, "tcp"));
  CHECK(!strcmp(pp->p_aliases[0], "TCP") && !strcmp(pp->p_aliases[1], "stream"));
  CHECK(!pp->p_aliases[2] && !((uintptr_t)pp->p_aliases % _Alignof(char *)));
  hp = gethostent();
  np = getnetent();
  pp = getprotoent();
  CHECK(hp && !strcmp(hp->h_name, "many.fixture.test") && !hp->h_addr_list[1]);
  CHECK(np && np->n_net == 0x0a000000 && !strcmp(np->n_name, "abbreviated"));
  CHECK(pp && pp->p_proto == 17 && !strcmp(pp->p_name, "udp"));
  CHECK(gethostent() && gethostent() && !gethostent());
  CHECK(!getnetent() && !getnetent());
  CHECK(getprotoent() && !getprotoent());
  sethostent(0);
  hp = gethostent();
  CHECK(hp && !strcmp(hp->h_name, "hosts.fixture.test"));
  endhostent();
  endnetent();
  endprotoent();

  CHECK(!getnetbyname_r("example", &network, buf, sizeof buf, &np, &error));
  CHECK(np && !error && np->n_net == 0xc0000200);
  CHECK(!getnetbyaddr_r(0xc0000200, AF_INET, &network, buf, sizeof buf, &np, &error));
  CHECK(np && !error && !strcmp(np->n_name, "fixture"));
  CHECK(!getnetbyaddr(0xc0000200, AF_INET6) && h_errno == NO_RECOVERY);
  CHECK(!getnetbyname("bad") && h_errno == HOST_NOT_FOUND);
  CHECK(getnetbyaddr(0xc0000200, AF_INET) && getnetbyname("documentation"));
  CHECK(!getprotobyname_r("stream", &protocol, buf, sizeof buf, &pp) && pp->p_proto == 6);
  CHECK(!getprotobynumber_r(255, &protocol, buf, sizeof buf, &pp) && !strcmp(pp->p_name, "max"));
  CHECK(!getprotobyname("bad") && !getprotobyname("Tcp") && !getprotobynumber(-1));
  CHECK(getprotobyname("TCP") && getprotobynumber(17));
  return 1;
}

int main(void)
{
  if (!expect_configured()) return 10;
  if (!expect_services()) return 11;
  if (!expect_legacy_hosts()) return 12;
  if (!expect_databases()) return 13;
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
      !expect_host("compressed.fixture.test.", "80", AF_INET, AI_CANONNAME,
                   "192.0.2.11", 80, "target.fixture.test") ||
      !expect_host("follow.fixture.test.", "80", AF_INET, AI_CANONNAME,
                   "192.0.2.11", 80, "target.fixture.test"))
    return 2;
  if (!expect_error("missing.fixture.test.", AF_INET, 0, EAI_NONAME) ||
      !expect_error("empty.fixture.test.", AF_INET, 0, EAI_NODATA) ||
      !expect_error("bad.fixture.test.", AF_INET, 0, EAI_FAIL) ||
      !expect_error("partial.fixture.test.", AF_UNSPEC, 0, EAI_FAIL) ||
      !expect_error("short", AF_INET, AI_NUMERICHOST, EAI_NONAME) ||
      !expect_error("short", AF_INET, 0x40000000, EAI_BADFLAGS))
    return 3;

  h_errno = NO_RECOVERY;
  pthread_t threads[4];
  for (size_t i = 0; i < sizeof threads / sizeof threads[0]; ++i)
    if (pthread_create(&threads[i], NULL, thread_lookup, NULL)) return 4;
  for (size_t i = 0; i < sizeof threads / sizeof threads[0]; ++i) {
    void *result;
    if (pthread_join(threads[i], &result) || result) return 5;
  }
  if (h_errno != NO_RECOVERY) return 14;
  if (!expect_scope()) return 6;
  if (!expect_interfaces()) return 7;
  if (!expect_reverse()) return 8;
  return 0;
}
