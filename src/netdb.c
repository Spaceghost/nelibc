#include <arpa/inet.h>
#include <errno.h>
#include <limits.h>
#include <net/if.h>
#include <netdb.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#include "netdb_internal.h"

#define WORD_DELIMITERS " \t\r\n"

static int decimal(const char *text, unsigned long maximum, unsigned long *value)
{
  *value = 0;
  if (!*text) return 0;
  for (; *text; ++text) {
    if (*text < '0' || *text > '9') return 0;
    unsigned int digit = *text - '0';
    if (*value > maximum / 10 ||
        (*value == maximum / 10 && digit > maximum % 10)) return 0;
    *value = *value * 10 + digit;
  }
  return 1;
}

int nelibc_address_parse(const char *text, struct nelibc_address *address)
{
  *address = (struct nelibc_address){0};
  if (inet_pton(AF_INET, text, address->bytes) == 1) {
    address->family = AF_INET;
    return 1;
  }
  char unscoped[INET6_ADDRSTRLEN];
  const char *scope = strchr(text, '%');
  if (scope) {
    size_t length = scope - text;
    if (length >= sizeof unscoped) return 0;
    memcpy(unscoped, text, length);
    unscoped[length] = 0;
    text = unscoped;
  }
  if (inet_pton(AF_INET6, text, address->bytes) != 1) return 0;
  if (scope) {
    unsigned long index;
    if (decimal(scope + 1, UINT_MAX, &index)) {
      address->scope = index;
    } else {
      address->scope = if_nametoindex(scope + 1);
      if (!address->scope) return 0;
    }
  }
  address->family = AF_INET6;
  return 1;
}

int nelibc_netdb_line(FILE *stream, char *line, size_t size)
{
  while (fgets(line, size, stream)) {
    if (!strchr(line, '\n') && !feof(stream)) {
      int character;
      do character = fgetc(stream);
      while (character != EOF && character != '\n');
      if (character != EOF || strlen(line) == size - 1) continue;
    }
    char *comment = strchr(line, '#');
    if (comment) *comment = 0;
    return 1;
  }
  return 0;
}

static int lookup_hosts(const char *node, int family, struct nelibc_host_result *result)
{
  FILE *file = fopen("/etc/hosts", "r");
  if (!file) return 0;
  int found = 0;
  char line[1024];
  while (result->count < NETDB_ADDRESS_LIMIT && nelibc_netdb_line(file, line, sizeof line)) {
    char *rest;
    char *ip = strtok_r(line, WORD_DELIMITERS, &rest);
    char *canonical = strtok_r(NULL, WORD_DELIMITERS, &rest);
    if (!ip || !canonical || strlen(canonical) >= NETDB_NAME_SIZE) continue;
    char *name = canonical;
    while (name && strcasecmp(node, name)) name = strtok_r(NULL, WORD_DELIMITERS, &rest);
    if (!name) continue;

    struct nelibc_address address;
    if (!nelibc_address_parse(ip, &address)) continue;
    found = 1;
    if (family != AF_UNSPEC && family != address.family) continue;
    if (!result->count) strcpy(result->canonical, canonical);
    result->addresses[result->count++] = address;
  }
  fclose(file);
  return found;
}

struct netdb_service {
  int type;
  int protocol;
  unsigned short port;
};

static int lookup_services(const char *name, struct netdb_service services[2],
                           int type, int protocol, int flags)
{
  static const struct netdb_service defaults[] = {
    {SOCK_STREAM, IPPROTO_TCP, 0},
    {SOCK_DGRAM, IPPROTO_UDP, 0},
  };
  unsigned long port = 0;
  int numeric = !name || decimal(name, 65535, &port);
  if (!numeric && (flags & AI_NUMERICSERV)) return EAI_NONAME;
  if (type && type != SOCK_STREAM && type != SOCK_DGRAM && type != SOCK_RAW)
    return EAI_SOCKTYPE;
  if (type == SOCK_RAW) {
    if (name) return EAI_SERVICE;
    services[0] = (struct netdb_service){type, protocol, 0};
    return 1;
  }

  int count = 0;
  for (size_t i = 0; i < sizeof defaults / sizeof defaults[0]; ++i) {
    if ((type && type != defaults[i].type) || (protocol && protocol != defaults[i].protocol))
      continue;
    services[count] = defaults[i];
    if (numeric) services[count].port = htons(port);
    ++count;
  }
  if (!count || numeric) return count ? count : EAI_SERVICE;

  FILE *file = fopen("/etc/services", "r");
  if (!file) return EAI_SERVICE;
  int matched = 0;
  char line[1024];
  while (matched != (1 << count) - 1 && nelibc_netdb_line(file, line, sizeof line)) {
    char *rest;
    char *entry = strtok_r(line, WORD_DELIMITERS, &rest);
    char *spec = strtok_r(NULL, WORD_DELIMITERS, &rest);
    if (!entry || !spec) continue;
    while (entry && strcmp(entry, name)) entry = strtok_r(NULL, WORD_DELIMITERS, &rest);
    if (!entry) continue;
    char *separator = strchr(spec, '/');
    if (!separator) continue;
    *separator++ = 0;
    if (!decimal(spec, 65535, &port)) continue;
    for (int i = 0; i < count; ++i) {
      const char *transport = services[i].type == SOCK_STREAM ? "tcp" : "udp";
      if (!(matched & (1 << i)) && !strcmp(separator, transport)) {
        services[i].port = htons(port);
        matched |= 1 << i;
      }
    }
  }
  fclose(file);
  int used = 0;
  for (int i = 0; i < count; ++i) {
    if (matched & (1 << i)) services[used++] = services[i];
  }
  return used ? used : EAI_SERVICE;
}

static int lookup_addresses(const char *node, int family, int flags,
                            struct nelibc_host_result *result)
{
  int mapped = family == AF_INET6 && (flags & AI_V4MAPPED);
  int lookup_family = mapped && node ? AF_UNSPEC : family;
  struct nelibc_address address;
  if (!node) {
    if (family != AF_INET) {
      result->addresses[result->count++] = (struct nelibc_address){
        .family = AF_INET6, .bytes = {[15] = !(flags & AI_PASSIVE)}
      };
    }
    if (family != AF_INET6) {
      result->addresses[result->count++] = (struct nelibc_address){
        .family = AF_INET, .bytes = {(flags & AI_PASSIVE) ? 0 : 127, 0, 0,
                                     !(flags & AI_PASSIVE)}
      };
    }
    return 0;
  }

  size_t length = strnlen(node, NETDB_NAME_SIZE);
  if (!length || length == NETDB_NAME_SIZE) return EAI_NONAME;
  memcpy(result->canonical, node, length + 1);
  if (nelibc_address_parse(node, &address)) {
    if (lookup_family != AF_UNSPEC && lookup_family != address.family) return EAI_NONAME;
    result->addresses[result->count++] = address;
  } else if ((flags & AI_NUMERICHOST) || strchr(node, ':')) {
    return EAI_NONAME;
  } else if (!lookup_hosts(node, lookup_family, result)) {
    int error = nelibc_dns_lookup(node, lookup_family, result);
    if (error) return error;
  }

  if (mapped) {
    int have_v6 = 0;
    for (size_t i = 0; i < result->count; ++i)
      if (result->addresses[i].family == AF_INET6) have_v6 = 1;
    size_t used = 0;
    for (size_t i = 0; i < result->count; ++i) {
      address = result->addresses[i];
      if (address.family == AF_INET) {
        if (have_v6 && !(flags & AI_ALL)) continue;
        memmove(address.bytes + 12, address.bytes, 4);
        memset(address.bytes, 0, 10);
        address.bytes[10] = address.bytes[11] = 255;
        address.family = AF_INET6;
      }
      result->addresses[used++] = address;
    }
    result->count = used;
  }
  return result->count ? 0 : EAI_NONAME;
}

struct addrinfo_entry {
  struct addrinfo info;
  union {
    struct sockaddr_in ipv4;
    struct sockaddr_in6 ipv6;
  } address;
  char canonical[];
};

void freeaddrinfo(struct addrinfo *result)
{
  while (result) {
    struct addrinfo *next = result->ai_next;
    free(result);
    result = next;
  }
}

static struct addrinfo *make_entry(const struct nelibc_address *address,
                                  const struct netdb_service *service, const char *canonical)
{
  size_t length = canonical ? strlen(canonical) + 1 : 0;
  struct addrinfo_entry *entry = calloc(1, sizeof *entry + length);
  if (!entry) return NULL;

  struct addrinfo *info = &entry->info;
  info->ai_family = address->family;
  info->ai_socktype = service->type;
  info->ai_protocol = service->protocol;
  info->ai_addr = (struct sockaddr *)&entry->address;
  if (address->family == AF_INET) {
    entry->address.ipv4.sin_family = AF_INET;
    entry->address.ipv4.sin_port = service->port;
    memcpy(&entry->address.ipv4.sin_addr, address->bytes, 4);
    info->ai_addrlen = sizeof entry->address.ipv4;
  } else {
    entry->address.ipv6.sin6_family = AF_INET6;
    entry->address.ipv6.sin6_port = service->port;
    entry->address.ipv6.sin6_scope_id = address->scope;
    memcpy(&entry->address.ipv6.sin6_addr, address->bytes, 16);
    info->ai_addrlen = sizeof entry->address.ipv6;
  }
  if (length) {
    memcpy(entry->canonical, canonical, length);
    info->ai_canonname = entry->canonical;
  }
  return info;
}

int getaddrinfo(const char *node, const char *service, const struct addrinfo *hints,
                struct addrinfo **result)
{
  *result = NULL;
  if (!node && !service) return EAI_NONAME;
  int family = hints ? hints->ai_family : AF_UNSPEC;
  int flags = hints ? hints->ai_flags : 0;
  const int supported_flags = AI_PASSIVE | AI_CANONNAME | AI_NUMERICHOST |
      AI_V4MAPPED | AI_ALL | AI_NUMERICSERV;
  if (flags & ~supported_flags) return EAI_BADFLAGS;
  if (family != AF_UNSPEC && family != AF_INET && family != AF_INET6)
    return EAI_FAMILY;

  struct netdb_service services[2];
  struct nelibc_host_result host = {0};
  int cancel_state;
  /* The stdio-backed tables own their streams until the lookup closes them. */
  pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &cancel_state);
  int count = lookup_services(service, services, hints ? hints->ai_socktype : 0,
                              hints ? hints->ai_protocol : 0, flags);
  int error = count < 0 ? count : lookup_addresses(node, family, flags, &host);
  int saved_errno = errno;
  pthread_setcancelstate(cancel_state, NULL);
  if (error) {
    errno = saved_errno;
    return error;
  }

  struct addrinfo **next = result;
  const char *canonical = (flags & AI_CANONNAME) && node ? host.canonical : NULL;
  for (size_t i = 0; i < host.count; ++i) {
    for (int j = 0; j < count; ++j) {
      struct addrinfo *entry = make_entry(&host.addresses[i], &services[j], canonical);
      if (!entry) {
        freeaddrinfo(*result);
        *result = NULL;
        return EAI_MEMORY;
      }
      *next = entry;
      next = &entry->ai_next;
      canonical = NULL;
    }
  }
  return 0;
}

const char *gai_strerror(int error)
{
  switch (error) {
    case 0: return "Success";
    case EAI_BADFLAGS: return "Invalid address lookup flags";
    case EAI_NONAME: return "Name or service not known";
    case EAI_AGAIN: return "Temporary failure in name resolution";
    case EAI_FAIL: return "Failure in name resolution";
    case EAI_NODATA: return "No address associated with name";
    case EAI_FAMILY: return "Address family not supported";
    case EAI_SOCKTYPE: return "Socket type not supported";
    case EAI_SERVICE: return "Service not supported for socket type";
    case EAI_MEMORY: return "Memory allocation failure";
    case EAI_SYSTEM: return "System error";
    case EAI_OVERFLOW: return "Argument buffer overflow";
    default: return "Unknown address lookup error";
  }
}

static void reverse_query_name(const struct nelibc_address *address, char query[80])
{
  const unsigned char *bytes = address->bytes;
  static const unsigned char mapped_prefix[12] = {0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255};
  if (address->family == AF_INET6 && !memcmp(bytes, mapped_prefix, sizeof mapped_prefix)) {
    bytes += 12;
  } else if (address->family == AF_INET6) {
    static const char hex[] = "0123456789abcdef";
    char *output = query;
    for (size_t i = 16; i > 0; --i) {
      *output++ = hex[bytes[i - 1] & 15];
      *output++ = '.';
      *output++ = hex[bytes[i - 1] >> 4];
      *output++ = '.';
    }
    strcpy(output, "ip6.arpa");
    return;
  }
  snprintf(query, 80, "%u.%u.%u.%u.in-addr.arpa", (unsigned)bytes[3],
           (unsigned)bytes[2], (unsigned)bytes[1], (unsigned)bytes[0]);
}

static int reverse_hosts(const struct nelibc_address *address, char result[NETDB_NAME_SIZE])
{
  FILE *file = fopen("/etc/hosts", "r");
  if (!file) return 0;
  char line[1024];
  int found = 0;
  while (nelibc_netdb_line(file, line, sizeof line)) {
    char *rest;
    char *ip = strtok_r(line, WORD_DELIMITERS, &rest);
    char *name = strtok_r(NULL, WORD_DELIMITERS, &rest);
    if (!ip || !name || strlen(name) >= NETDB_NAME_SIZE) continue;
    struct nelibc_address parsed;
    if (nelibc_address_parse(ip, &parsed) && parsed.family == address->family &&
        !memcmp(parsed.bytes, address->bytes, address->family == AF_INET ? 4 : 16) &&
        (!parsed.scope || parsed.scope == address->scope)) {
      strcpy(result, name);
      found = 1;
      break;
    }
  }
  fclose(file);
  return found;
}

static void reverse_service(unsigned int port, int flags, char output[NI_MAXSERV])
{
  const char *transport = flags & NI_DGRAM ? "udp" : "tcp";
  FILE *file = flags & NI_NUMERICSERV ? NULL : fopen("/etc/services", "r");
  if (file) {
    char line[1024];
    while (nelibc_netdb_line(file, line, sizeof line)) {
      char *rest;
      char *name = strtok_r(line, WORD_DELIMITERS, &rest);
      char *spec = strtok_r(NULL, WORD_DELIMITERS, &rest);
      if (!name || !spec || strlen(name) >= NI_MAXSERV) continue;
      char *separator = strchr(spec, '/');
      if (!separator) continue;
      *separator++ = 0;
      unsigned long value;
      if (!strcmp(separator, transport) && decimal(spec, 65535, &value) && value == port) {
        strcpy(output, name);
        fclose(file);
        return;
      }
    }
    fclose(file);
  }
  snprintf(output, NI_MAXSERV, "%u", port);
}

static int public_hostname(const struct nelibc_address *address, int flags,
                           char output[NETDB_NAME_SIZE])
{
  if ((flags & (NI_NUMERICHOST | NI_NAMEREQD)) == (NI_NUMERICHOST | NI_NAMEREQD))
    return EAI_NONAME;
  if (!(flags & NI_NUMERICHOST)) {
    if (reverse_hosts(address, output)) {
      if (flags & NI_NOFQDN) {
        char *suffix = strchr(output, '.');
        if (suffix) *suffix = 0;
      }
      return 0;
    }
    char query[80];
    reverse_query_name(address, query);
    int error = nelibc_dns_reverse(query, output);
    if (error == EAI_NODATA) error = EAI_NONAME;
    if (!error || (flags & NI_NAMEREQD)) return error;
  }

  if (!inet_ntop(address->family, address->bytes, output, NETDB_NAME_SIZE)) return EAI_SYSTEM;
  if (address->family == AF_INET6 && address->scope) {
    size_t length = strlen(output);
    char interface[IF_NAMESIZE];
    if (if_indextoname(address->scope, interface)) {
      snprintf(output + length, NETDB_NAME_SIZE - length, "%%%s", interface);
    } else {
      snprintf(output + length, NETDB_NAME_SIZE - length, "%%%u", address->scope);
    }
  }
  return 0;
}

int getnameinfo(const struct sockaddr *peer, socklen_t length,
                char *host, socklen_t host_length, char *service,
                socklen_t service_length, int flags)
{
  int supported = NI_NUMERICHOST | NI_NUMERICSERV | NI_NOFQDN | NI_NAMEREQD | NI_DGRAM;
  if (flags & ~supported) return EAI_BADFLAGS;
  if (!peer || length < sizeof peer->sa_family) return EAI_FAMILY;
  if ((!host || !host_length) && (!service || !service_length)) return EAI_NONAME;

  struct nelibc_address address = {.family = peer->sa_family};
  unsigned int port;
  if (address.family == AF_INET && length >= sizeof(struct sockaddr_in)) {
    const struct sockaddr_in *ipv4 = (const struct sockaddr_in *)peer;
    memcpy(address.bytes, &ipv4->sin_addr, 4);
    port = ntohs(ipv4->sin_port);
  } else if (address.family == AF_INET6 && length >= sizeof(struct sockaddr_in6)) {
    const struct sockaddr_in6 *ipv6 = (const struct sockaddr_in6 *)peer;
    memcpy(address.bytes, &ipv6->sin6_addr, 16);
    address.scope = ipv6->sin6_scope_id;
    port = ntohs(ipv6->sin6_port);
  } else {
    return EAI_FAMILY;
  }

  char hostname[NETDB_NAME_SIZE], servicename[NI_MAXSERV];
  int error = 0;
  int state;
  pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &state);
  if (host && host_length) error = public_hostname(&address, flags, hostname);
  if (!error && service && service_length) reverse_service(port, flags, servicename);
  int saved = errno;
  pthread_setcancelstate(state, NULL);
  if (error) {
    errno = saved;
    return error;
  }
  if ((host && host_length && strlen(hostname) >= host_length) ||
      (service && service_length && strlen(servicename) >= service_length)) return EAI_OVERFLOW;
  if (host && host_length) strcpy(host, hostname);
  if (service && service_length) strcpy(service, servicename);
  return 0;
}
