/* Standalone /etc/services. Keep the canonical name, protocol and packed
 * aliases together until the consumer copies them into its own storage. */
#include <arpa/inet.h>
#include <errno.h>
#include <netdb.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

#include "netdb_internal.h"

enum { SERVICE_LINE = 1024 };
struct service_record {
  char text[SERVICE_LINE];
  char *name, *protocol, *aliases;
  size_t alias_count, alias_bytes;
  unsigned short port; /* network order */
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

static int next_service(FILE *file, struct service_record *record)
{
  while (nelibc_netdb_line(file, record->text, sizeof record->text)) {
    char *rest = record->text;
    char *name = word(&rest);
    char *spec = word(&rest);
    if (!name || !spec) continue;
    char *protocol = strchr(spec, '/');
    if (!protocol || !protocol[1] || strchr(protocol + 1, '/')) continue;
    *protocol++ = 0;
    unsigned long port;
    if (!nelibc_netdb_decimal(spec, 65535, &port)) continue;

    record->name = name;
    record->port = htons(port);
    record->protocol = protocol;
    record->aliases = protocol + strlen(protocol) + 1;
    record->alias_count = record->alias_bytes = 0;
    for (char *alias = word(&rest); alias; alias = word(&rest)) {
      size_t n = strlen(alias) + 1;
      char *dest = record->aliases + record->alias_bytes;
      if (alias != dest) memmove(dest, alias, n);
      record->alias_bytes += n;
      ++record->alias_count;
    }
    return 1;
  }
  return 0;
}

static int matches_name(const struct service_record *record, const char *name)
{
  if (!strcmp(record->name, name)) return 1;
  for (size_t i = 0; i < record->alias_bytes; ) {
    const char *alias = record->aliases + i;
    if (!strcmp(alias, name)) return 1;
    i += strlen(alias) + 1;
  }
  return 0;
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
  struct service_record record;
  int matched = 0;
  while (matched != (1 << count) - 1 && next_service(file, &record)) {
    if (!matches_name(&record, name)) continue;
    for (int i = 0; i < count; ++i) {
      const char *transport = services[i].type == SOCK_STREAM ? "tcp" : "udp";
      if (!(matched & (1 << i)) && !strcmp(record.protocol, transport)) {
        services[i].port = record.port;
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
    struct service_record record;
    unsigned short net_port = htons(port);
    while (next_service(file, &record)) {
      if (record.port == net_port && !strcmp(record.protocol, transport) &&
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

static int copy_service(const struct service_record *record, struct servent *entry,
                        char *buffer, size_t size)
{
  size_t pad = -(uintptr_t)buffer % _Alignof(char *);
  size_t pointers = (record->alias_count + 1) * sizeof(char *);
  size_t name_size = strlen(record->name) + 1;
  size_t proto_size = strlen(record->protocol) + 1;
  if (size < pad + pointers + name_size + proto_size + record->alias_bytes)
    return ERANGE;
  char **aliases = (char **)(buffer + pad);
  char *name = buffer + pad + pointers;
  char *protocol = name + name_size;
  char *alias = protocol + proto_size;
  memcpy(name, record->name, name_size);
  memcpy(protocol, record->protocol, proto_size);
  if (record->alias_bytes) memcpy(alias, record->aliases, record->alias_bytes);
  for (size_t i = 0; i < record->alias_count; ++i) {
    aliases[i] = alias;
    alias += strlen(alias) + 1;
  }
  aliases[record->alias_count] = NULL;
  *entry = (struct servent){name, aliases, record->port, protocol};
  return 0;
}

/* The enumeration cursor also backs setservent(1) lookups. Hold the lock
 * across a complete read and retain a short-buffer record for a retry. */
static pthread_mutex_t cursor_lock = PTHREAD_MUTEX_INITIALIZER;
static FILE *cursor;
static struct service_record current;
static int stay_open, pending;

static void reset_cursor(int keep)
{
  int state;
  pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &state);
  pthread_mutex_lock(&cursor_lock);
  if (cursor) fclose(cursor);
  cursor = keep < 0 ? NULL : fopen("/etc/services", "re");
  stay_open = keep > 0;
  pending = 0;
  pthread_mutex_unlock(&cursor_lock);
  pthread_setcancelstate(state, NULL);
}

void setservent(int stayopen) { reset_cursor(stayopen != 0); }
void endservent(void) { reset_cursor(-1); }

enum service_query { NEXT, BY_NAME, BY_PORT };

static int find_service(enum service_query query, const char *name, int port,
                        const char *proto, struct servent *entry, char *buffer,
                        size_t size, struct servent **result)
{
  *result = NULL;
  int saved = errno, state, error = ENOENT;
  pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &state);
  pthread_mutex_lock(&cursor_lock);
  if (!cursor) cursor = fopen("/etc/services", "re");
  else if (query != NEXT) {
    rewind(cursor);
    pending = 0;
  }
  if (!cursor) error = errno;
  else {
    while (pending || next_service(cursor, &current)) {
      pending = 0;
      if (proto && strcmp(proto, current.protocol)) continue;
      if (query == BY_NAME && !matches_name(&current, name)) continue;
      if (query == BY_PORT && current.port != port) continue;
      error = copy_service(&current, entry, buffer, size);
      if (!error) *result = entry;
      else if (query == NEXT) pending = 1;
      break;
    }
    if (error == ENOENT && ferror(cursor)) error = errno ? errno : EIO;
    if (query != NEXT && !stay_open) {
      fclose(cursor);
      cursor = NULL;
    }
  }
  pthread_mutex_unlock(&cursor_lock);
  pthread_setcancelstate(state, NULL);
  errno = saved;
  return error;
}

int getservbyname_r(const char *name, const char *proto, struct servent *entry,
                    char *buffer, size_t size, struct servent **result)
{
  return find_service(BY_NAME, name, 0, proto, entry, buffer, size, result);
}

int getservbyport_r(int port, const char *proto, struct servent *entry,
                    char *buffer, size_t size, struct servent **result)
{
  return find_service(BY_PORT, NULL, port, proto, entry, buffer, size, result);
}

int getservent_r(struct servent *entry, char *buffer, size_t size, struct servent **result)
{
  return find_service(NEXT, NULL, 0, NULL, entry, buffer, size, result);
}

/* A one-character alias needs at least two bytes in the input. Reserve a
 * pointer for each possible alias, a terminator, and alignment padding. */
static struct servent *static_service(enum service_query query, const char *name,
                                      int port, const char *proto)
{
  static struct servent entry;
  static char buffer[SERVICE_LINE + (SERVICE_LINE/2 + 2) * sizeof(char *)];
  struct servent *result;
  int error = find_service(query, name, port, proto, &entry, buffer, sizeof buffer, &result);
  if (error) errno = error;
  return result;
}

struct servent *getservbyname(const char *name, const char *proto)
{
  return static_service(BY_NAME, name, 0, proto);
}

struct servent *getservbyport(int port, const char *proto)
{
  return static_service(BY_PORT, NULL, port, proto);
}

struct servent *getservent(void)
{
  return static_service(NEXT, NULL, 0, NULL);
}
