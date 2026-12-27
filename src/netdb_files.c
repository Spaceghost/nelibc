/* File-backed network databases. Parse whole records once for both
 * address resolution and the typed, caller-buffer interfaces. */
#include <arpa/inet.h>
#include <errno.h>
#include <netdb.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <strings.h>

#include "netdb_internal.h"

enum database { HOSTS, NETWORKS, PROTOCOLS, SERVICES };
enum query { NEXT, BY_NAME, BY_NUMBER };

struct record {
  char text[NETDB_LINE];
  char *name, *protocol;
  struct nelibc_aliases aliases;
  uint32_t number; /* host order except for service ports */
  struct nelibc_address address;
};

static int separator(char c)
{
  return c == ' ' || c == '\t' || c == '\n' || c == '\r';
}

/* Split in place. Every line uses the same four single-byte separators. */
static char *word(char **rest)
{
  char *p = *rest;
  while (separator(*p)) ++p;
  if (!*p) return NULL;
  char *start = p;
  while (*p && !separator(*p)) ++p;
  if (*p) *p++ = 0;
  *rest = p;
  return start;
}

static int next_record(FILE *file, enum database db, struct record *record)
{
  while (nelibc_netdb_line(file, record->text, sizeof record->text)) {
    char *rest = record->text;
    char *first = word(&rest);
    char *spec = word(&rest);
    if (!first || !spec) continue;
    record->name = first;
    record->protocol = NULL;
    if (db == HOSTS) {
      if (strlen(spec) >= NETDB_NAME_SIZE || !nelibc_address_parse(first, &record->address))
        continue;
      record->name = spec;
    } else if (db == NETWORKS) {
      struct in_addr address;
      if (!inet_aton(spec, &address)) continue;
      record->number = ntohl(address.s_addr);
    } else if (db == PROTOCOLS) {
      unsigned long number;
      if (!nelibc_netdb_decimal(spec, 255, &number)) continue;
      record->number = number;
    } else {
      char *protocol = strchr(spec, '/');
      if (!protocol || !protocol[1] || strchr(protocol + 1, '/')) continue;
      *protocol++ = 0;
      unsigned long port;
      if (!nelibc_netdb_decimal(spec, 65535, &port)) continue;
      record->number = htons(port);
      record->protocol = protocol;
    }

    /* A terminator replaces a separator, so packed aliases never need
     * more space than the original line. */
    struct nelibc_aliases *aliases = &record->aliases;
    aliases->count = aliases->bytes = 0;
    for (char *alias = word(&rest); alias; alias = word(&rest)) {
      size_t n = strlen(alias) + 1;
      memcpy(aliases->data + aliases->bytes, alias, n);
      aliases->bytes += n;
      ++aliases->count;
    }
    return 1;
  }
  return 0;
}

static int matches_name(const struct record *record, const char *name, int fold)
{
  if (!(fold ? strcasecmp(record->name, name) : strcmp(record->name, name))) return 1;
  for (size_t i = 0; i < record->aliases.bytes; ) {
    const char *alias = record->aliases.data + i;
    if (!(fold ? strcasecmp(alias, name) : strcmp(alias, name))) return 1;
    i += strlen(alias) + 1;
  }
  return 0;
}

static void copy_names(const struct record *record, char *name, struct nelibc_aliases *aliases)
{
  strcpy(name, record->name);
  if (aliases) {
    aliases->count = record->aliases.count;
    aliases->bytes = record->aliases.bytes;
    memcpy(aliases->data, record->aliases.data, aliases->bytes);
  }
}

int nelibc_lookup_hosts(const char *name, int family, struct nelibc_host_result *host,
                        struct nelibc_aliases *aliases)
{
  FILE *file = fopen("/etc/hosts", "re");
  if (!file) return 0;
  struct record record;
  int found = 0;
  while (host->count < NETDB_ADDRESS_LIMIT && next_record(file, HOSTS, &record)) {
    if (!matches_name(&record, name, 1)) continue;
    found = 1;
    if (family != AF_UNSPEC && family != record.address.family) continue;
    if (!host->count) copy_names(&record, host->canonical, aliases);
    host->addresses[host->count++] = record.address;
  }
  fclose(file);
  return found;
}

int nelibc_reverse_hosts(const struct nelibc_address *address, char name[NETDB_NAME_SIZE],
                         struct nelibc_aliases *aliases)
{
  FILE *file = fopen("/etc/hosts", "re");
  if (!file) return 0;
  struct record record;
  int found = 0;
  while (next_record(file, HOSTS, &record)) {
    const struct nelibc_address *parsed = &record.address;
    if (parsed->family == address->family && (!parsed->scope || parsed->scope == address->scope) &&
        !memcmp(parsed->bytes, address->bytes, address->family == AF_INET ? 4 : 16)) {
      copy_names(&record, name, aliases);
      found = 1;
      break;
    }
  }
  fclose(file);
  return found;
}

int nelibc_lookup_services(const char *name, struct netdb_service services[2],
                           int type, int protocol, int flags)
{
  static const struct netdb_service defaults[] = {
    {SOCK_STREAM, IPPROTO_TCP, 0},
    {SOCK_DGRAM, IPPROTO_UDP, 0},
  };
  unsigned long port = 0;
  int numeric = !name || nelibc_netdb_decimal(name, 65535, &port);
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

  FILE *file = fopen("/etc/services", "re");
  if (!file) return EAI_SERVICE;
  struct record record;
  int matched = 0;
  while (matched != (1 << count) - 1 && next_record(file, SERVICES, &record)) {
    if (!matches_name(&record, name, 0)) continue;
    for (int i = 0; i < count; ++i) {
      const char *transport = services[i].type == SOCK_STREAM ? "tcp" : "udp";
      if (!(matched & (1 << i)) && !strcmp(record.protocol, transport)) {
        services[i].port = record.number;
        matched |= 1 << i;
      }
    }
  }
  fclose(file);
  int used = 0;
  for (int i = 0; i < count; ++i)
    if (matched & (1 << i)) services[used++] = services[i];
  return used ? used : EAI_SERVICE;
}

void nelibc_reverse_service(unsigned int port, int flags, char *output)
{
  const char *transport = flags & NI_DGRAM ? "udp" : "tcp";
  FILE *file = flags & NI_NUMERICSERV ? NULL : fopen("/etc/services", "re");
  if (file) {
    struct record record;
    unsigned short net_port = htons(port);
    while (next_record(file, SERVICES, &record)) {
      if (record.number == net_port && !strcmp(record.protocol, transport) &&
          strlen(record.name) < NI_MAXSERV) {
        strcpy(output, record.name);
        fclose(file);
        return;
      }
    }
    fclose(file);
  }
  snprintf(output, NI_MAXSERV, "%u", port);
}

static int copy_record(enum database db, const struct record *record, void *entry,
                       char *buffer, size_t size)
{
  if (db == HOSTS)
    return nelibc_copy_host(entry, buffer, size, record->name, &record->aliases, &record->address, 1);

  size_t pad = -(uintptr_t)buffer % _Alignof(char *);
  size_t pointers = (record->aliases.count + 1) * sizeof(char *);
  size_t name_size = strlen(record->name) + 1;
  size_t proto_size = record->protocol ? strlen(record->protocol) + 1 : 0;
  if (size < pad + pointers + name_size + proto_size + record->aliases.bytes)
    return ERANGE;
  char **aliases = (char **)(buffer + pad);
  char *name = buffer + pad + pointers;
  char *protocol = name + name_size;
  char *alias = protocol + proto_size;
  memcpy(name, record->name, name_size);
  if (proto_size) memcpy(protocol, record->protocol, proto_size);
  memcpy(alias, record->aliases.data, record->aliases.bytes);
  for (size_t i = 0; i < record->aliases.count; ++i) {
    aliases[i] = alias;
    alias += strlen(alias) + 1;
  }
  aliases[record->aliases.count] = NULL;
  if (db == NETWORKS)
    *(struct netent *)entry = (struct netent){name, aliases, AF_INET, record->number};
  else if (db == PROTOCOLS)
    *(struct protoent *)entry = (struct protoent){name, aliases, record->number};
  else
    *(struct servent *)entry = (struct servent){name, aliases, record->number, protocol};
  return 0;
}

/* A database has one process-wide enumeration cursor. Hold its lock across
 * a complete read and retain a short-buffer record for a retry. */
static struct cursor {
  const char *path;
  pthread_mutex_t lock;
  FILE *file;
  struct record current;
  int stay_open, pending;
} cursors[] = {
  [HOSTS] = {.path = "/etc/hosts", .lock = PTHREAD_MUTEX_INITIALIZER},
  [NETWORKS] = {.path = "/etc/networks", .lock = PTHREAD_MUTEX_INITIALIZER},
  [PROTOCOLS] = {.path = "/etc/protocols", .lock = PTHREAD_MUTEX_INITIALIZER},
  [SERVICES] = {.path = "/etc/services", .lock = PTHREAD_MUTEX_INITIALIZER},
};

static void reset_cursor(enum database db, int keep)
{
  struct cursor *cursor = &cursors[db];
  int state;
  pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &state);
  pthread_mutex_lock(&cursor->lock);
  if (cursor->file) fclose(cursor->file);
  cursor->file = keep < 0 ? NULL : fopen(cursor->path, "re");
  cursor->stay_open = keep > 0;
  cursor->pending = 0;
  pthread_mutex_unlock(&cursor->lock);
  pthread_setcancelstate(state, NULL);
}

void sethostent(int stayopen) { reset_cursor(HOSTS, stayopen != 0); }
void endhostent(void) { reset_cursor(HOSTS, -1); }
void setnetent(int stayopen) { reset_cursor(NETWORKS, stayopen != 0); }
void endnetent(void) { reset_cursor(NETWORKS, -1); }
void setprotoent(int stayopen) { reset_cursor(PROTOCOLS, stayopen != 0); }
void endprotoent(void) { reset_cursor(PROTOCOLS, -1); }
void setservent(int stayopen) { reset_cursor(SERVICES, stayopen != 0); }
void endservent(void) { reset_cursor(SERVICES, -1); }

static int find_record(enum database db, enum query query, const char *name, uint32_t number,
                       const char *proto, void *entry, char *buffer, size_t size)
{
  struct cursor *cursor = &cursors[db];
  struct record *current = &cursor->current;
  int saved = errno, state, error = ENOENT;
  pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &state);
  pthread_mutex_lock(&cursor->lock);
  if (!cursor->file) cursor->file = fopen(cursor->path, "re");
  else if (query != NEXT) {
    rewind(cursor->file);
    cursor->pending = 0;
  }
  if (!cursor->file) error = errno;
  else {
    while (cursor->pending || next_record(cursor->file, db, current)) {
      cursor->pending = 0;
      if (proto && strcmp(proto, current->protocol)) continue;
      if (query == BY_NAME && !matches_name(current, name, 0)) continue;
      if (query == BY_NUMBER && current->number != number) continue;
      error = copy_record(db, current, entry, buffer, size);
      cursor->pending = error && query == NEXT;
      break;
    }
    if (error == ENOENT && ferror(cursor->file)) error = errno ? errno : EIO;
    if (query != NEXT && !cursor->stay_open) {
      fclose(cursor->file);
      cursor->file = NULL;
    }
  }
  pthread_mutex_unlock(&cursor->lock);
  pthread_setcancelstate(state, NULL);
  errno = saved;
  return error;
}

static int host_error(int rc)
{
  return rc == 0 ? NETDB_SUCCESS : rc == ENOENT ? HOST_NOT_FOUND : NETDB_INTERNAL;
}

int gethostent_r(struct hostent *entry, char *buffer, size_t size,
                 struct hostent **result, int *error)
{
  int rc = find_record(HOSTS, NEXT, NULL, 0, NULL, entry, buffer, size);
  *result = rc ? NULL : entry;
  *error = host_error(rc);
  return rc;
}

int getnetent_r(struct netent *entry, char *buffer, size_t size,
                struct netent **result, int *error)
{
  int rc = find_record(NETWORKS, NEXT, NULL, 0, NULL, entry, buffer, size);
  *result = rc ? NULL : entry;
  *error = host_error(rc);
  return rc;
}

int getnetbyname_r(const char *name, struct netent *entry, char *buffer,
                   size_t size, struct netent **result, int *error)
{
  int rc = find_record(NETWORKS, BY_NAME, name, 0, NULL, entry, buffer, size);
  *result = rc ? NULL : entry;
  *error = host_error(rc);
  return rc;
}

int getnetbyaddr_r(uint32_t net, int family, struct netent *entry, char *buffer,
                   size_t size, struct netent **result, int *error)
{
  int rc = family == AF_INET ?
      find_record(NETWORKS, BY_NUMBER, NULL, net, NULL, entry, buffer, size) : EAFNOSUPPORT;
  *result = rc ? NULL : entry;
  *error = family == AF_INET ? host_error(rc) : NO_RECOVERY;
  return rc;
}

int getprotoent_r(struct protoent *entry, char *buffer, size_t size, struct protoent **result)
{
  int rc = find_record(PROTOCOLS, NEXT, NULL, 0, NULL, entry, buffer, size);
  *result = rc ? NULL : entry;
  return rc;
}

int getprotobyname_r(const char *name, struct protoent *entry, char *buffer,
                     size_t size, struct protoent **result)
{
  int rc = find_record(PROTOCOLS, BY_NAME, name, 0, NULL, entry, buffer, size);
  *result = rc ? NULL : entry;
  return rc;
}

int getprotobynumber_r(int number, struct protoent *entry, char *buffer,
                       size_t size, struct protoent **result)
{
  int rc = find_record(PROTOCOLS, BY_NUMBER, NULL, number, NULL, entry, buffer, size);
  *result = rc ? NULL : entry;
  return rc;
}

int getservbyname_r(const char *name, const char *proto, struct servent *entry,
                    char *buffer, size_t size, struct servent **result)
{
  int rc = find_record(SERVICES, BY_NAME, name, 0, proto, entry, buffer, size);
  *result = rc ? NULL : entry;
  return rc;
}

int getservbyport_r(int port, const char *proto, struct servent *entry,
                    char *buffer, size_t size, struct servent **result)
{
  int rc = find_record(SERVICES, BY_NUMBER, NULL, port, proto, entry, buffer, size);
  *result = rc ? NULL : entry;
  return rc;
}

int getservent_r(struct servent *entry, char *buffer, size_t size, struct servent **result)
{
  int rc = find_record(SERVICES, NEXT, NULL, 0, NULL, entry, buffer, size);
  *result = rc ? NULL : entry;
  return rc;
}

/* A one-character alias needs at least two bytes in the input. Reserve a
 * pointer for each possible alias, a terminator, and alignment padding. */
enum { STORAGE = NETDB_LINE + (NETDB_LINE / 2 + 2) * sizeof(char *) };
static struct netent network;
static struct protoent protocol;
static struct servent service;
static char net_storage[STORAGE], proto_storage[STORAGE], serv_storage[STORAGE];

struct netent *getnetent(void)
{
  struct netent *result;
  int rc = getnetent_r(&network, net_storage, STORAGE, &result, &h_errno);
  if (rc) errno = rc;
  return result;
}

struct netent *getnetbyname(const char *name)
{
  struct netent *result;
  int rc = getnetbyname_r(name, &network, net_storage, STORAGE, &result, &h_errno);
  if (rc) errno = rc;
  return result;
}

struct netent *getnetbyaddr(uint32_t net, int family)
{
  struct netent *result;
  int rc = getnetbyaddr_r(net, family, &network, net_storage, STORAGE, &result, &h_errno);
  if (rc) errno = rc;
  return result;
}

struct protoent *getprotoent(void)
{
  struct protoent *result;
  int rc = getprotoent_r(&protocol, proto_storage, STORAGE, &result);
  if (rc) errno = rc;
  return result;
}

struct protoent *getprotobyname(const char *name)
{
  struct protoent *result;
  int rc = getprotobyname_r(name, &protocol, proto_storage, STORAGE, &result);
  if (rc) errno = rc;
  return result;
}

struct protoent *getprotobynumber(int number)
{
  struct protoent *result;
  int rc = getprotobynumber_r(number, &protocol, proto_storage, STORAGE, &result);
  if (rc) errno = rc;
  return result;
}

struct servent *getservbyname(const char *name, const char *proto)
{
  struct servent *result;
  int rc = getservbyname_r(name, proto, &service, serv_storage, STORAGE, &result);
  if (rc) errno = rc;
  return result;
}

struct servent *getservbyport(int port, const char *proto)
{
  struct servent *result;
  int rc = getservbyport_r(port, proto, &service, serv_storage, STORAGE, &result);
  if (rc) errno = rc;
  return result;
}

struct servent *getservent(void)
{
  struct servent *result;
  int rc = getservent_r(&service, serv_storage, STORAGE, &result);
  if (rc) errno = rc;
  return result;
}
