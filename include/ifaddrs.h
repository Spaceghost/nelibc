#ifndef NELIBC_IFADDRS_WRAPPER_H
#define NELIBC_IFADDRS_WRAPPER_H

#ifdef NELIBC_STANDALONE

#include <sys/socket.h>

#ifdef __cplusplus
extern "C" {
#endif

struct ifaddrs {
  struct ifaddrs *ifa_next;
  char *ifa_name;
  unsigned int ifa_flags;
  struct sockaddr *ifa_addr;
  struct sockaddr *ifa_netmask;
  union {
    struct sockaddr *ifu_broadaddr;
    struct sockaddr *ifu_dstaddr;
  } ifa_ifu;
  void *ifa_data;
};

#define ifa_broadaddr ifa_ifu.ifu_broadaddr
#define ifa_dstaddr ifa_ifu.ifu_dstaddr

int getifaddrs(struct ifaddrs **addresses);
void freeifaddrs(struct ifaddrs *addresses);

#ifdef __cplusplus
}
#endif

#else

#include_next <ifaddrs.h>

#endif

#endif
