#define _GNU_SOURCE
#include <ifaddrs.h>
#include <net/if.h>
#include <netinet/in.h>
#include <netpacket/packet.h>
#include <stdio.h>

static void print_hex(const unsigned char *bytes, unsigned count)
{
  for (unsigned i = 0; i < count; ++i) printf("%02x", bytes[i]);
}

int main(void)
{
  struct ifaddrs *first = NULL;
  if (getifaddrs(&first)) return 1;
  unsigned rows = 0;
  for (const struct ifaddrs *item = first; item; item = item->ifa_next) {
    if (!item->ifa_name || !item->ifa_addr) continue;
    int family = item->ifa_addr->sa_family;
    unsigned index = if_nametoindex(item->ifa_name);
    if (!index) { freeifaddrs(first); return 2; }
    if (family != AF_PACKET && family != AF_INET && family != AF_INET6) continue;
    printf("%s,%d,%u,%x,", item->ifa_name, family, index, item->ifa_flags);
    if (family == AF_PACKET) {
      const struct sockaddr_ll *address = (const struct sockaddr_ll *)item->ifa_addr;
      printf("%d,", address->sll_ifindex);
      unsigned length = address->sll_halen;
      if (length > sizeof address->sll_addr) length = sizeof address->sll_addr;
      print_hex(address->sll_addr, length);
    } else if (family == AF_INET) {
      const struct sockaddr_in *address = (const struct sockaddr_in *)item->ifa_addr;
      print_hex((const unsigned char *)&address->sin_addr, 4);
    } else {
      const struct sockaddr_in6 *address = (const struct sockaddr_in6 *)item->ifa_addr;
      print_hex((const unsigned char *)&address->sin6_addr, 16);
    }
    putchar(',');
    if (item->ifa_netmask && family == AF_INET)
      print_hex((const unsigned char *)&((const struct sockaddr_in *)item->ifa_netmask)->sin_addr, 4);
    if (item->ifa_netmask && family == AF_INET6)
      print_hex((const unsigned char *)&((const struct sockaddr_in6 *)item->ifa_netmask)->sin6_addr, 16);
    putchar('\n');
    ++rows;
  }
  freeifaddrs(first);
  freeifaddrs(NULL);
  return rows ? 0 : 3;
}
