/* Legacy host lookup uses the same numeric, hosts and DNS paths as addrinfo. */
#include <arpa/inet.h>
#include <errno.h>
#include <netdb.h>
#include <pthread.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <strings.h>

#include "netdb_internal.h"

const char *hstrerror(int error)
{
  switch (error) {
    case HOST_NOT_FOUND: return "Host not found";
    case TRY_AGAIN: return "Try again";
    case NO_RECOVERY: return "Non-recoverable error";
    case NO_DATA: return "Address not available";
    default: return "Unknown error";
  }
}

void herror(const char *prefix)
{
  int saved = errno;
  const char *message = hstrerror(h_errno);
  if (prefix && *prefix) fprintf(stderr, "%s: %s\n", prefix, message);
  else fprintf(stderr, "%s\n", message);
  errno = saved;
}

/* Lay out both pointer vectors before the binary addresses, then strings.
 * Compute the full requirement before modifying any caller-owned bytes. */
int nelibc_copy_host(struct hostent *entry, char *buffer, size_t size, const char *name,
                     const struct nelibc_aliases *aliases,
                     const struct nelibc_address *addresses, size_t count)
{
  int width = addresses[0].family == AF_INET ? 4 : 16;
  size_t pad = -(uintptr_t)buffer % _Alignof(char *);
  size_t pointers = (count + aliases->count + 2) * sizeof(char *);
  size_t length = strlen(name) + 1;
  if (size < pad + pointers + count * width + length + aliases->bytes) return ERANGE;

  char **list = (char **)(buffer + pad);
  char **names = list + count + 1;
  char *out = buffer + pad + pointers;
  for (size_t i = 0; i < count; ++i) {
    list[i] = out;
    memcpy(out, addresses[i].bytes, width);
    out += width;
  }
  list[count] = NULL;
  char *canonical = out;
  memcpy(out, name, length);
  out += length;
  memcpy(out, aliases->data, aliases->bytes);
  for (size_t i = 0; i < aliases->count; ++i) {
    names[i] = out;
    out += strlen(out) + 1;
  }
  names[aliases->count] = NULL;
  *entry = (struct hostent){canonical, names, addresses[0].family, width, list};
  return 0;
}

static int resolver_error(int code, int *error)
{
  switch (code) {
    case EAI_NONAME: *error = HOST_NOT_FOUND; return ENOENT;
    case EAI_NODATA: *error = NO_DATA; return ENOENT;
    case EAI_AGAIN: *error = TRY_AGAIN; return EAGAIN;
    case EAI_MEMORY: *error = NETDB_INTERNAL; return ENOMEM;
    case EAI_SYSTEM: *error = NETDB_INTERNAL; return errno ? errno : EIO;
    case EAI_FAMILY: *error = NO_RECOVERY; return EAFNOSUPPORT;
    default: *error = NO_RECOVERY; return EBADMSG;
  }
}

static int lookup(const char *name, const void *addr, socklen_t length, int family,
                  struct hostent *entry, char *buffer, size_t size,
                  struct hostent **result, int *error)
{
  *result = NULL;
  if (family != AF_INET && family != AF_INET6) return resolver_error(EAI_FAMILY, error);
  if (!name && (!addr || length != (family == AF_INET ? 4 : 16))) {
    *error = NO_RECOVERY;
    return EINVAL;
  }

  int state, saved = errno;
  struct nelibc_host_result host = {0};
  struct nelibc_aliases aliases;
  aliases.bytes = aliases.count = 0;
  pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &state);
  int code;
  if (name) {
    struct in_addr ipv4;
    if (family == AF_INET && inet_aton(name, &ipv4) && strlen(name) < NETDB_NAME_SIZE) {
      host.count = 1;
      host.addresses[0].family = AF_INET;
      memcpy(host.addresses[0].bytes, &ipv4, sizeof ipv4);
      strcpy(host.canonical, name);
      code = 0;
    } else {
      code = nelibc_lookup_addresses(name, family, 0, &host, &aliases);
    }
    if (!code && !aliases.count && strcasecmp(name, host.canonical)) {
      aliases.count = 1;
      aliases.bytes = strlen(name) + 1;
      memcpy(aliases.data, name, aliases.bytes);
    }
  } else {
    host.count = 1;
    host.addresses[0].family = family;
    memcpy(host.addresses[0].bytes, addr, length);
    code = nelibc_public_hostname(host.addresses, NI_NAMEREQD, host.canonical, &aliases);
  }
  int rc = code ? resolver_error(code, error) :
      nelibc_copy_host(entry, buffer, size, host.canonical, &aliases, host.addresses, host.count);
  pthread_setcancelstate(state, NULL);
  if (!rc) *result = entry;
  if (!code) *error = rc ? NETDB_INTERNAL : NETDB_SUCCESS;
  errno = saved;
  return rc;
}

int gethostbyname2_r(const char *name, int family, struct hostent *entry,
                     char *buffer, size_t size, struct hostent **result, int *error)
{
  return lookup(name, NULL, 0, family, entry, buffer, size, result, error);
}

int gethostbyname_r(const char *name, struct hostent *entry, char *buffer,
                    size_t size, struct hostent **result, int *error)
{
  return gethostbyname2_r(name, AF_INET, entry, buffer, size, result, error);
}

int gethostbyaddr_r(const void *addr, socklen_t length, int family,
                    struct hostent *entry, char *buffer, size_t size,
                    struct hostent **result, int *error)
{
  return lookup(NULL, addr, length, family, entry, buffer, size, result, error);
}

/* At most half a line of one-byte aliases, one pointer per address,
 * both NULL terminators and alignment padding. */
static struct hostent host;
static char storage[NETDB_NAME_SIZE + NETDB_LINE + NETDB_ADDRESS_LIMIT * 16 +
                    (NETDB_LINE / 2 + NETDB_ADDRESS_LIMIT + 3) * sizeof(char *)];

struct hostent *gethostbyname2(const char *name, int family)
{
  struct hostent *result;
  int rc = gethostbyname2_r(name, family, &host, storage, sizeof storage, &result, &h_errno);
  if (rc) errno = rc;
  return result;
}

struct hostent *gethostbyname(const char *name)
{
  return gethostbyname2(name, AF_INET);
}

struct hostent *gethostbyaddr(const void *addr, socklen_t length, int family)
{
  struct hostent *result;
  int rc = gethostbyaddr_r(addr, length, family, &host, storage, sizeof storage, &result, &h_errno);
  if (rc) errno = rc;
  return result;
}

struct hostent *gethostent(void)
{
  struct hostent *result;
  int rc = gethostent_r(&host, storage, sizeof storage, &result, &h_errno);
  if (rc) errno = rc;
  return result;
}
