#include <arpa/inet.h>
#include <errno.h>
#include <netdb.h>
#include <netinet/in.h>
#include <poll.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#include "netdb_internal.h"

enum {
  DNS_HEADER = 12,
  DNS_PORT = 53,
  DNS_A = 1,
  DNS_CNAME = 5,
  DNS_PTR = 12,
  DNS_AAAA = 28,
  DNS_IN = 1,
  DNS_SERVER_LIMIT = 3,
  DNS_ALIAS_LIMIT = 8,
  DNS_UDP_SIZE = 512
};

struct dns_config {
  struct nelibc_address servers[DNS_SERVER_LIMIT];
  size_t count;
  unsigned timeout, attempts, ndots;
  char search[256];
};

static void read_config(struct dns_config *config)
{
  *config = (struct dns_config){.timeout = 5, .attempts = 2, .ndots = 1};
  FILE *file = fopen("/etc/resolv.conf", "r");
  if (file) {
    char line[1024];
    while (nelibc_netdb_line(file, line, sizeof line)) {
      char *rest;
      char *key = strtok_r(line, " \t\r\n", &rest);
      if (!key) continue;
      if (!strcmp(key, "nameserver") && config->count < DNS_SERVER_LIMIT) {
        char *ip = strtok_r(NULL, " \t\r\n", &rest);
        if (ip && nelibc_address_parse(ip, &config->servers[config->count]))
          ++config->count;
      } else if (!strcmp(key, "search") || !strcmp(key, "domain")) {
        if (!rest) {
          config->search[0] = 0;
          continue;
        }
        rest += strspn(rest, " \t");
        size_t length = strcspn(rest, "\r\n");
        if (length >= sizeof config->search) continue;
        memcpy(config->search, rest, length);
        config->search[length] = 0;
        if (!strcmp(key, "domain")) config->search[strcspn(config->search, " \t")] = 0;
      } else if (!strcmp(key, "options")) {
        for (char *option = strtok_r(NULL, " \t\r\n", &rest); option;
             option = strtok_r(NULL, " \t\r\n", &rest)) {
          char *separator = strchr(option, ':');
          if (!separator || separator[1] < '0' || separator[1] > '9') continue;
          *separator++ = 0;
          char *end;
          unsigned long value = strtoul(separator, &end, 10);
          if (*end) continue;
          if (!strcmp(option, "ndots")) config->ndots = value > 15 ? 15 : value;
          if (!strcmp(option, "timeout") && value) config->timeout = value > 30 ? 30 : value;
          if (!strcmp(option, "attempts") && value) config->attempts = value > 5 ? 5 : value;
        }
      }
    }
    fclose(file);
  }
  if (!config->count) {
    nelibc_address_parse("127.0.0.1", &config->servers[0]);
    config->count = 1;
  }
}

static unsigned dns_word(const unsigned char *data)
{
  return ((unsigned)data[0] << 8) | data[1];
}

/* Compression references point backward. Preserve the consumed length so a
 * compressed owner name cannot move the record cursor into another record. */
static int expand_name(const unsigned char *packet, const unsigned char *end,
                       const unsigned char *encoded, char name[NETDB_NAME_SIZE])
{
  const unsigned char *cursor = encoded;
  int consumed = 0;
  size_t length = 0;
  while (cursor < end) {
    unsigned label = *cursor++;
    if (!label) {
      name[length] = 0;
      return consumed ? consumed : (int)(cursor - encoded);
    }
    if ((label & 0xc0) == 0xc0) {
      if (cursor == end) return -1;
      size_t offset = ((label & 0x3f) << 8) | *cursor++;
      if (offset < DNS_HEADER || offset >= (size_t)(cursor - packet - 2)) return -1;
      if (!consumed) consumed = cursor - encoded;
      /* References can lead to labels followed by another reference. Restrict
       * each traversal to the bytes preceding its own compression pointer. */
      end = cursor - 2;
      cursor = packet + offset;
      continue;
    }
    if (label > 63 || (size_t)(end - cursor) < label ||
        length + (length != 0) + label >= NETDB_NAME_SIZE) return -1;
    if (length) name[length++] = '.';
    for (unsigned i = 0; i < label; ++i) {
      unsigned char character = *cursor++;
      if (character <= ' ' || character >= 127 || character == '.') return -1;
      name[length++] = character;
    }
  }
  return -1;
}

/* The caller supplies a buffer of DNS_HEADER + NETDB_NAME_SIZE + 6 bytes. */
static int make_query(const char *name, unsigned type, unsigned char *query)
{
  memset(query, 0, DNS_HEADER);
  if (getentropy(query, 2) != 0) return EAI_SYSTEM;
  query[2] = 1; /* Recursion desired */
  query[5] = 1; /* One question */

  size_t offset = DNS_HEADER;
  while (*name) {
    size_t length = strcspn(name, ".");
    if (!length || length > 63 || offset + length + 1 >= DNS_HEADER + 255)
      return EAI_NONAME;
    query[offset++] = length;
    for (size_t i = 0; i < length; ++i) {
      unsigned char c = name[i];
      if (c <= ' ' || c >= 127) return EAI_NONAME;
      query[offset++] = c;
    }
    name += length;
    if (*name) ++name;
  }
  query[offset++] = 0;
  query[offset++] = 0;
  query[offset++] = type;
  query[offset++] = 0;
  query[offset++] = DNS_IN;
  return (int)offset;
}

static int64_t clock_ms(void)
{
  struct timespec now;
  if (clock_gettime(CLOCK_MONOTONIC, &now) != 0) return -1;
  return (int64_t)now.tv_sec * 1000 + now.tv_nsec / 1000000;
}

static int wait_for(int fd, short events, int64_t deadline)
{
  struct pollfd descriptor = {.fd = fd, .events = events};
  for (;;) {
    int64_t now = clock_ms();
    if (now < 0 || now >= deadline) return 0;
    int ready = poll(&descriptor, 1, deadline - now);
    if (ready >= 0) return ready;
    if (errno != EINTR) return 0;
  }
}

static int open_server(const struct nelibc_address *server, int type, int64_t deadline)
{
  struct sockaddr_in v4 = {.sin_family = AF_INET, .sin_port = htons(DNS_PORT)};
  struct sockaddr_in6 v6 = {
    .sin6_family = AF_INET6, .sin6_port = htons(DNS_PORT), .sin6_scope_id = server->scope
  };
  struct sockaddr *address = (struct sockaddr *)&v4;
  socklen_t length = sizeof v4;
  if (server->family == AF_INET) {
    memcpy(&v4.sin_addr, server->bytes, 4);
  } else {
    memcpy(&v6.sin6_addr, server->bytes, 16);
    address = (struct sockaddr *)&v6;
    length = sizeof v6;
  }

  int fd = socket(server->family, type | SOCK_CLOEXEC | SOCK_NONBLOCK, 0);
  if (fd < 0) return -1;
  if (!connect(fd, address, length)) return fd;
  if (errno == EINPROGRESS && wait_for(fd, POLLOUT, deadline)) {
    int error;
    socklen_t size = sizeof error;
    if (!getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &size) && !error) return fd;
  }
  close(fd);
  return -1;
}

static int transfer(int fd, unsigned char *data, size_t size, int sending, int64_t deadline)
{
  while (size && wait_for(fd, sending ? POLLOUT : POLLIN, deadline)) {
    ssize_t amount = sending ? send(fd, data, size, MSG_NOSIGNAL) : recv(fd, data, size, 0);
    if (amount < 0 && (errno == EINTR || errno == EAGAIN)) continue;
    if (amount <= 0) return 0;
    data += amount;
    size -= amount;
  }
  return size == 0;
}

static int question_end(const unsigned char *packet, size_t size,
                        const unsigned char *query, size_t query_size)
{
  if (size < DNS_HEADER || dns_word(packet) != dns_word(query) ||
      (packet[2] & 0xf8) != 0x80 || dns_word(packet + 4) != 1) return 0;

  char observed[NETDB_NAME_SIZE], expected[NETDB_NAME_SIZE];
  int used = expand_name(packet, packet + size, packet + DNS_HEADER, observed);
  if (used <= 0 || (size_t)used + DNS_HEADER + 4 > size) return 0;
  if (expand_name(query, query + query_size, query + DNS_HEADER, expected) < 0 ||
      strcasecmp(observed, expected)) return 0;
  size_t end = DNS_HEADER + used + 4;
  if (memcmp(packet + end - 4, query + query_size - 4, 4)) return 0;
  return end;
}

static int read_answers(const unsigned char *packet, size_t size, size_t answers,
                        unsigned type, char *name, struct nelibc_host_result *result)
{
  unsigned code = packet[3] & 15;
  if (code == 3) return EAI_NONAME;
  if (code == 2) return EAI_AGAIN;
  if (code != 0 || (packet[2] & 2)) return EAI_FAIL;

  for (unsigned alias = 0; alias < DNS_ALIAS_LIMIT; ++alias) {
    const unsigned char *record = packet + answers;
    const unsigned char *end = packet + size;
    size_t before = result->count;
    char canonical[NETDB_NAME_SIZE] = "";
    char pointer[NETDB_NAME_SIZE] = "";
    for (unsigned count = dns_word(packet + 6); count; --count) {
      char owner[NETDB_NAME_SIZE];
      int used = expand_name(packet, end, record, owner);
      if (used <= 0 || end - record < used + 10) {
        result->count = before;
        return EAI_FAIL;
      }
      record += used;
      unsigned rrtype = dns_word(record);
      unsigned rrclass = dns_word(record + 2);
      unsigned length = dns_word(record + 8);
      record += 10;
      if (end - record < (ptrdiff_t)length) {
        result->count = before;
        return EAI_FAIL;
      }
      if (rrclass == DNS_IN && !strcasecmp(name, owner)) {
        if (rrtype == DNS_CNAME) {
          int expanded = expand_name(packet, end, record, canonical);
          if (expanded <= 0 || (unsigned)expanded != length || !*canonical) {
            result->count = before;
            return EAI_FAIL;
          }
        } else if (rrtype == type && type == DNS_PTR) {
          int expanded = expand_name(packet, end, record, pointer);
          if (expanded <= 0 || (unsigned)expanded != length || !*pointer) return EAI_FAIL;
        } else if (rrtype == type) {
          if (length != (type == DNS_A ? 4u : 16u)) {
            result->count = before;
            return EAI_FAIL;
          }
          if (result->count < NETDB_ADDRESS_LIMIT) {
            struct nelibc_address *address = &result->addresses[result->count++];
            *address = (struct nelibc_address){.family = type == DNS_A ? AF_INET : AF_INET6};
            memcpy(address->bytes, record, length);
          }
        }
      }
      record += length;
    }
    if (*pointer) {
      strcpy(result->canonical, pointer);
      return 0;
    }
    if (result->count != before) return 0;
    if (!*canonical) return EAI_NODATA;
    if (!strcasecmp(name, canonical)) return EAI_FAIL;
    strcpy(name, canonical);
  }
  return EAI_FAIL;
}

static int tcp_query(const struct nelibc_address *server, unsigned char *query,
                     size_t query_size, int64_t deadline, unsigned type, char *name,
                     struct nelibc_host_result *result)
{
  int fd = open_server(server, SOCK_STREAM, deadline);
  if (fd < 0) return EAI_AGAIN;
  unsigned char prefix[2] = {query_size >> 8, query_size & 255};
  int status = EAI_AGAIN;
  if (transfer(fd, prefix, sizeof prefix, 1, deadline) &&
      transfer(fd, query, query_size, 1, deadline) &&
      transfer(fd, prefix, sizeof prefix, 0, deadline)) {
    size_t size = dns_word(prefix);
    unsigned char *packet = size >= DNS_HEADER ? malloc(size) : NULL;
    if (!packet) {
      status = size >= DNS_HEADER ? EAI_MEMORY : EAI_FAIL;
    } else {
      if (transfer(fd, packet, size, 0, deadline)) {
        int start = question_end(packet, size, query, query_size);
        status = start ? read_answers(packet, size, start, type, name, result) : EAI_FAIL;
      }
      free(packet);
    }
  }
  close(fd);
  return status;
}

static int udp_query(const struct nelibc_address *server, unsigned char *query,
                     size_t query_size, int64_t deadline, unsigned type, char *name,
                     struct nelibc_host_result *result)
{
  int fd = open_server(server, SOCK_DGRAM, deadline);
  if (fd < 0) return EAI_AGAIN;
  unsigned char packet[DNS_UDP_SIZE];
  int status = EAI_AGAIN;
  ssize_t sent;
  do sent = send(fd, query, query_size, MSG_NOSIGNAL);
  while (sent < 0 && errno == EINTR);
  if (sent == (ssize_t)query_size) {
    while (wait_for(fd, POLLIN, deadline)) {
      ssize_t size = recv(fd, packet, sizeof packet, MSG_TRUNC);
      if (size < 0 && (errno == EINTR || errno == EAGAIN)) continue;
      if (size <= 0) break;
      size_t available = (size_t)size > sizeof packet ? sizeof packet : (size_t)size;
      int start = question_end(packet, available, query, query_size);
      if (!start) continue;
      if ((packet[2] & 2) || (size_t)size > sizeof packet) {
        close(fd);
        return tcp_query(server, query, query_size, deadline, type, name, result);
      }
      status = read_answers(packet, available, start, type, name, result);
      break;
    }
  }
  close(fd);
  return status;
}

static int lookup_type(const struct dns_config *config, const char *full_name, unsigned type,
                       struct nelibc_host_result *result)
{
  char name[NETDB_NAME_SIZE];
  strcpy(name, full_name);
  for (unsigned alias = 0; alias < DNS_ALIAS_LIMIT; ++alias) {
    unsigned char query[DNS_HEADER + NETDB_NAME_SIZE + 6];
    int length = make_query(name, type, query);
    if (length < 0) return length;
    char initial[NETDB_NAME_SIZE];
    strcpy(initial, name);
    int status = EAI_AGAIN;
    for (unsigned attempt = 0; attempt < config->attempts; ++attempt) {
      int64_t now = clock_ms();
      if (now < 0) return EAI_SYSTEM;
      int64_t deadline = now + config->timeout * 1000;
      for (size_t i = 0; i < config->count; ++i) {
        int64_t server_deadline = now + (deadline - now) * (i + 1) / config->count;
        status = udp_query(&config->servers[i], query, length, server_deadline, type, name, result);
        if (status != EAI_AGAIN) break;
      }
      if (status != EAI_AGAIN) break;
    }
    if (!status) {
      if (type != DNS_PTR) strcpy(result->canonical, name);
      return 0;
    }
    if (status != EAI_NODATA || !strcasecmp(initial, name)) return status;
  }
  return EAI_FAIL;
}

static int lookup_name(const struct dns_config *config, const char *name, int family,
                       struct nelibc_host_result *result)
{
  int ipv4 = family == AF_INET6 ? EAI_NODATA : lookup_type(config, name, DNS_A, result);
  int ipv6 = family == AF_INET ? EAI_NODATA : lookup_type(config, name, DNS_AAAA, result);
  if (result->count) return 0;
  /* Keep the selected family's error, or let a transient failure win over NODATA. */
  if (family == AF_INET) return ipv4;
  if (family == AF_INET6) return ipv6;
  return ipv4 == EAI_NODATA || ipv4 == EAI_NONAME ? ipv6 : ipv4;
}

int nelibc_dns_lookup(const char *name, int family, struct nelibc_host_result *result)
{
  struct dns_config config;
  read_config(&config);

  size_t length = strlen(name);
  int absolute = name[length - 1] == '.';
  char full_name[NETDB_NAME_SIZE];
  if (absolute) --length;
  if (!length || name[length - 1] == '.') return EAI_NONAME;
  memcpy(full_name, name, length);
  full_name[length] = 0;

  unsigned dots = 0;
  for (size_t i = 0; i < length; ++i) dots += name[i] == '.';
  int absolute_first = absolute || dots >= config.ndots;
  int status = EAI_NONAME;
  if (absolute_first) {
    status = lookup_name(&config, full_name, family, result);
    if (absolute || (status != EAI_NONAME && status != EAI_NODATA)) return status;
  }

  char *rest;
  for (char *suffix = strtok_r(config.search, " \t", &rest); suffix;
       suffix = strtok_r(NULL, " \t", &rest)) {
    size_t size = strlen(suffix);
    if (size && suffix[size - 1] == '.') --size;
    if (!size || length + size + 1 >= sizeof full_name) continue;
    full_name[length] = '.';
    memcpy(full_name + length + 1, suffix, size);
    full_name[length + 1 + size] = 0;
    status = lookup_name(&config, full_name, family, result);
    if (status != EAI_NONAME && status != EAI_NODATA) return status;
  }
  full_name[length] = 0;
  return absolute_first ? status : lookup_name(&config, full_name, family, result);
}

int nelibc_dns_reverse(const char *name, char canonical[NETDB_NAME_SIZE])
{
  struct dns_config config;
  struct nelibc_host_result result = {0};
  read_config(&config);
  int status = lookup_type(&config, name, DNS_PTR, &result);
  if (!status) strcpy(canonical, result.canonical);
  return status;
}
