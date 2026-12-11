#include <errno.h>
#include <ifaddrs.h>
#include <limits.h>
#include <linux/if_packet.h>
#include <linux/rtnetlink.h>
#include <net/if.h>
#include <netinet/in.h>
#include <pthread.h>
#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

union interface_address {
  struct sockaddr socket;
  struct sockaddr_in ipv4;
  struct sockaddr_in6 ipv6;
  struct sockaddr_ll link;
  unsigned char link_bytes[offsetof(struct sockaddr_ll, sll_addr) + 32];
};

struct interface_chunk {
  struct interface_chunk *next;
  size_t used;
  size_t capacity;
  unsigned char data[];
};

struct interface_entry {
  struct ifaddrs public;
  unsigned int index;
  union interface_address address, mask, peer;
  char name[IF_NAMESIZE];
  struct interface_chunk *owner;
  unsigned char stats[];
};

struct interface_list {
  struct ifaddrs *first;
  struct ifaddrs **next;
  struct interface_chunk *chunks;
};

#ifndef NELIBC_IFADDRS_CHUNK_BYTES
#define NELIBC_IFADDRS_CHUNK_BYTES 4096
#endif

static void free_chunks(struct interface_chunk *chunk)
{
  while (chunk) {
    struct interface_chunk *next = chunk->next;
    free(chunk);
    chunk = next;
  }
}

void freeifaddrs(struct ifaddrs *addresses)
{
  if (addresses) free_chunks(((struct interface_entry *)addresses)->owner);
}

static struct interface_entry *allocate_entry(struct interface_list *list, size_t stats_size)
{
  const size_t alignment = sizeof(void *);
  size_t size = sizeof(struct interface_entry) + stats_size;
  size = (size + alignment - 1) & ~(alignment - 1);
  struct interface_chunk *chunk = list->chunks;
  if (!chunk || size > chunk->capacity - chunk->used) {
    size_t capacity = size > NELIBC_IFADDRS_CHUNK_BYTES ? size : NELIBC_IFADDRS_CHUNK_BYTES;
    chunk = malloc(sizeof *chunk + capacity);
    if (!chunk) return NULL;
    chunk->next = list->chunks;
    chunk->used = 0;
    chunk->capacity = capacity;
    list->chunks = chunk;
  }
  struct interface_entry *entry = (struct interface_entry *)(chunk->data + chunk->used);
  chunk->used += size;
  memset(entry, 0, size);
  return entry;
}

static void add_entry(struct interface_list *list, struct interface_entry *entry)
{
  entry->public.ifa_name = entry->name;
  *list->next = &entry->public;
  list->next = &entry->public.ifa_next;
}

static int copy_name(char name[IF_NAMESIZE], const struct rtattr *attribute)
{
  if (!attribute) return 0;
  size_t length = RTA_PAYLOAD(attribute);
  const char *source = RTA_DATA(attribute);
  if (!length || length > IF_NAMESIZE || source[length - 1] || !*source) return 0;
  memcpy(name, source, length);
  return 1;
}

static struct sockaddr *link_address(union interface_address *address,
                                     const struct rtattr *attribute, const struct ifinfomsg *link)
{
  if (!attribute) return NULL;
  size_t size = RTA_PAYLOAD(attribute);
  size_t offset = offsetof(struct sockaddr_ll, sll_addr);
  if (size > sizeof address->link_bytes - offset) return NULL;
  address->link.sll_family = AF_PACKET;
  address->link.sll_ifindex = link->ifi_index;
  address->link.sll_hatype = link->ifi_type;
  address->link.sll_halen = size;
  memcpy(address->link_bytes + offset, RTA_DATA(attribute), size);
  return &address->socket;
}

static int add_link(const struct nlmsghdr *message, struct interface_list *list)
{
  if (message->nlmsg_len < NLMSG_LENGTH(sizeof(struct ifinfomsg))) return 0;
  const struct ifinfomsg *link = NLMSG_DATA(message);
  int length = IFLA_PAYLOAD(message);
  const struct rtattr *name = NULL, *address = NULL, *broadcast = NULL, *stats = NULL;
  for (const struct rtattr *item = IFLA_RTA(link); RTA_OK(item, length);
       item = RTA_NEXT(item, length)) {
    switch (item->rta_type) {
      case IFLA_IFNAME: name = item; break;
      case IFLA_ADDRESS: address = item; break;
      case IFLA_BROADCAST: broadcast = item; break;
      case IFLA_STATS: stats = item; break;
    }
  }
  char device[IF_NAMESIZE] = "";
  if (link->ifi_index <= 0 || !copy_name(device, name)) return 0;
  size_t stats_size = stats ? RTA_PAYLOAD(stats) : 0;
  struct interface_entry *entry = allocate_entry(list, stats_size);
  if (!entry) return -1;

  memcpy(entry->name, device, sizeof device);
  entry->index = link->ifi_index;
  entry->public.ifa_flags = link->ifi_flags;
  entry->public.ifa_addr = link_address(&entry->address, address, link);
  if (link->ifi_flags & IFF_BROADCAST)
    entry->public.ifa_broadaddr = link_address(&entry->peer, broadcast, link);
  if (stats_size) {
    memcpy(entry->stats, RTA_DATA(stats), stats_size);
    entry->public.ifa_data = entry->stats;
  }
  add_entry(list, entry);
  return 0;
}

static struct sockaddr *ip_address(union interface_address *address,
                                   const void *bytes, int family, unsigned int index)
{
  if (family == AF_INET) {
    address->ipv4.sin_family = AF_INET;
    memcpy(&address->ipv4.sin_addr, bytes, 4);
  } else {
    const unsigned char *ip = bytes;
    address->ipv6.sin6_family = AF_INET6;
    memcpy(&address->ipv6.sin6_addr, ip, 16);
    if ((ip[0] == 0xfe && (ip[1] & 0xc0) == 0x80) ||
        (ip[0] == 0xff && (ip[1] & 0x0f) == 2))
      address->ipv6.sin6_scope_id = index;
  }
  return &address->socket;
}

static int add_address(const struct nlmsghdr *message, struct interface_list *list)
{
  if (message->nlmsg_len < NLMSG_LENGTH(sizeof(struct ifaddrmsg))) return 0;
  const struct ifaddrmsg *ip = NLMSG_DATA(message);
  if (ip->ifa_family != AF_INET && ip->ifa_family != AF_INET6) return 0;
  size_t ip_size = ip->ifa_family == AF_INET ? 4 : 16;
  if (ip->ifa_prefixlen > ip_size * 8) return 0;

  struct interface_entry *link = NULL;
  for (struct ifaddrs *item = list->first; item; item = item->ifa_next) {
    struct interface_entry *entry = (struct interface_entry *)item;
    if (!entry->index) break;
    if (entry->index == ip->ifa_index) {
      link = entry;
      break;
    }
  }
  if (!link) return 0;

  const void *address = NULL, *local = NULL, *broadcast = NULL;
  const struct rtattr *label = NULL;
  int length = IFA_PAYLOAD(message);
  for (const struct rtattr *item = IFA_RTA(ip); RTA_OK(item, length);
       item = RTA_NEXT(item, length)) {
    if (item->rta_type == IFA_LABEL) label = item;
    if (RTA_PAYLOAD(item) != ip_size) continue;
    switch (item->rta_type) {
      case IFA_ADDRESS: address = RTA_DATA(item); break;
      case IFA_LOCAL: local = RTA_DATA(item); break;
      case IFA_BROADCAST: broadcast = RTA_DATA(item); break;
    }
  }
  if (!address && !local) return 0;
  struct interface_entry *entry = allocate_entry(list, 0);
  if (!entry) return -1;
  if (!copy_name(entry->name, label)) memcpy(entry->name, link->name, sizeof entry->name);
  entry->public.ifa_flags = link->public.ifa_flags;
  entry->public.ifa_addr = ip_address(&entry->address, local ? local : address,
                                     ip->ifa_family, ip->ifa_index);

  unsigned char mask[16] = {0};
  memset(mask, 255, ip->ifa_prefixlen / 8);
  if (ip->ifa_prefixlen % 8)
    mask[ip->ifa_prefixlen / 8] = 255u << (8 - ip->ifa_prefixlen % 8);
  entry->public.ifa_netmask = ip_address(&entry->mask, mask, ip->ifa_family, 0);
  if ((entry->public.ifa_flags & IFF_POINTOPOINT) && address && local)
    entry->public.ifa_dstaddr = ip_address(&entry->peer, address, ip->ifa_family, ip->ifa_index);
  else if ((entry->public.ifa_flags & IFF_BROADCAST) && broadcast)
    entry->public.ifa_broadaddr = ip_address(&entry->peer, broadcast, ip->ifa_family, ip->ifa_index);

  add_entry(list, entry);
  return 0;
}

static ssize_t receive_dump(int fd, unsigned char **buffer, size_t *capacity)
{
  struct sockaddr_nl sender;
  socklen_t length;
  ssize_t size;
  for (;;) {
    do size = recv(fd, *buffer, *capacity, MSG_PEEK | MSG_TRUNC);
    while (size < 0 && errno == EINTR);
    if (size <= 0) break;
    if (size > INT_MAX) {
      errno = EMSGSIZE;
      return -1;
    }
    if ((size_t)size > *capacity) {
      unsigned char *larger = realloc(*buffer, size);
      if (!larger) return -1;
      *buffer = larger;
      *capacity = size;
    }
    do {
      length = sizeof sender;
      size = recvfrom(fd, *buffer, *capacity, MSG_TRUNC, (struct sockaddr *)&sender, &length);
    } while (size < 0 && errno == EINTR);
    if (size <= 0) break;
    if ((size_t)size > *capacity) {
      errno = EMSGSIZE;
      return -1;
    }
    if (length == sizeof sender && sender.nl_family == AF_NETLINK && sender.nl_pid == 0)
      return size;
  }
  if (!size) errno = EIO;
  return -1;
}

static int load_dump(int fd, unsigned short type, unsigned int sequence,
                     unsigned char **buffer, size_t *capacity, struct interface_list *list)
{
  struct {
    struct nlmsghdr header;
    struct rtgenmsg generator;
  } request = {
    .header = {.nlmsg_len = NLMSG_LENGTH(sizeof(struct rtgenmsg)), .nlmsg_type = type,
               .nlmsg_flags = NLM_F_REQUEST | NLM_F_DUMP, .nlmsg_seq = sequence},
    .generator = {.rtgen_family = AF_UNSPEC}
  };
  struct sockaddr_nl kernel = {.nl_family = AF_NETLINK};
  ssize_t sent;
  do sent = sendto(fd, &request, request.header.nlmsg_len, 0,
                   (const struct sockaddr *)&kernel, sizeof kernel);
  while (sent < 0 && errno == EINTR);
  if (sent < 0) return -1;
  if (sent != request.header.nlmsg_len) {
    errno = EIO;
    return -1;
  }

  for (;;) {
    ssize_t size = receive_dump(fd, buffer, capacity);
    if (size < 0) return -1;
    const unsigned char *cursor = *buffer;
    size_t remaining = size;
    while (remaining >= NLMSG_HDRLEN) {
      const struct nlmsghdr *message = (const struct nlmsghdr *)cursor;
      size_t length = message->nlmsg_len;
      if (length < NLMSG_HDRLEN || length > remaining) break;
      size_t consumed = NLMSG_ALIGN(length);
      if (consumed > remaining) consumed = remaining;
      cursor += consumed;
      remaining -= consumed;
      if (message->nlmsg_seq != sequence) continue;
      if (message->nlmsg_flags & NLM_F_DUMP_INTR) {
        errno = EAGAIN;
        return -1;
      }
      if (message->nlmsg_type == NLMSG_DONE || message->nlmsg_type == NLMSG_ERROR) {
        int error = 0;
        if (message->nlmsg_len >= NLMSG_LENGTH(sizeof error))
          memcpy(&error, NLMSG_DATA(message), sizeof error);
        if (error < 0) {
          errno = -error;
          return -1;
        }
        if (message->nlmsg_type == NLMSG_DONE) return 0;
        errno = EIO;
        return -1;
      }
      if (type == RTM_GETLINK && message->nlmsg_type == RTM_NEWLINK && add_link(message, list))
        return -1;
      if (type == RTM_GETADDR && message->nlmsg_type == RTM_NEWADDR && add_address(message, list))
        return -1;
    }
    if (remaining > 0) {
      errno = EIO;
      return -1;
    }
  }
}

static int load_interfaces(struct interface_list *list, int include_addresses)
{
  int fd = socket(AF_NETLINK, SOCK_RAW | SOCK_CLOEXEC, NETLINK_ROUTE);
  if (fd < 0) return -1;
  size_t capacity = 8192;
  unsigned char *buffer = malloc(capacity);
  int status = -1;
  if (buffer) {
    status = load_dump(fd, RTM_GETLINK, 1, &buffer, &capacity, list);
    if (!status && include_addresses)
      status = load_dump(fd, RTM_GETADDR, 2, &buffer, &capacity, list);
  }
  int error = errno;
  free(buffer);
  close(fd);
  if (status) errno = error;
  return status;
}

int getifaddrs(struct ifaddrs **addresses)
{
  *addresses = NULL;
  int previous;
  pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &previous);
  int status = -1;
  int error = 0;
  for (unsigned attempt = 0; attempt < 3; ++attempt) {
    struct interface_list list = {.first = NULL, .next = &list.first, .chunks = NULL};
    status = load_interfaces(&list, 1);
    if (!status) {
      if (list.first)
        ((struct interface_entry *)list.first)->owner = list.chunks;
      else
        free_chunks(list.chunks);
      *addresses = list.first;
      break;
    }
    error = errno;
    free_chunks(list.chunks);
    if (error != EAGAIN) break;
  }
  pthread_setcancelstate(previous, NULL);
  if (status) errno = error;
  return status;
}

void if_freenameindex(struct if_nameindex *list)
{
  free(list);
}

struct if_nameindex *if_nameindex(void)
{
  int previous;
  pthread_setcancelstate(PTHREAD_CANCEL_DISABLE, &previous);
  int error = 0;
  for (unsigned attempt = 0; attempt < 3; ++attempt) {
    struct interface_list list = {.first = NULL, .next = &list.first, .chunks = NULL};
    if (load_interfaces(&list, 0)) {
      error = errno;
      free_chunks(list.chunks);
      if (error == EAGAIN) continue;
      break;
    }

    error = 0;
    size_t count = 0, names_size = 0;
    for (const struct ifaddrs *item = list.first; item; item = item->ifa_next) {
      const struct interface_entry *entry = (const struct interface_entry *)item;
      size_t length = strlen(entry->name) + 1;
      if (count >= (SIZE_MAX / sizeof(struct if_nameindex)) - 1 ||
          names_size > SIZE_MAX - length) {
        error = ENOMEM;
        break;
      }
      ++count;
      names_size += length;
    }
    size_t table_size = (count + 1) * sizeof(struct if_nameindex);
    if (!error && table_size > SIZE_MAX - names_size) error = ENOMEM;
    struct if_nameindex *result = error ? NULL : malloc(table_size + names_size);
    if (!result && !error) error = errno;
    if (result) {
      char *name = (char *)(result + count + 1);
      size_t index = 0;
      for (const struct ifaddrs *item = list.first; item; item = item->ifa_next) {
        const struct interface_entry *entry = (const struct interface_entry *)item;
        size_t length = strlen(entry->name) + 1;
        result[index].if_index = entry->index;
        result[index].if_name = name;
        memcpy(name, entry->name, length);
        name += length;
        ++index;
      }
      result[count].if_index = 0;
      result[count].if_name = NULL;
    }
    free_chunks(list.chunks);
    pthread_setcancelstate(previous, NULL);
    if (result) return result;
    errno = error;
    return NULL;
  }
  pthread_setcancelstate(previous, NULL);
  errno = error;
  return NULL;
}
