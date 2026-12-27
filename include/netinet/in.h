#ifndef NELIBC_NETINET_IN_WRAPPER_H
#define NELIBC_NETINET_IN_WRAPPER_H

#ifdef NELIBC_STANDALONE

#include <stdint.h>
#include <sys/socket.h>
#include <arpa/inet.h>

struct sockaddr_in {
  sa_family_t sin_family;
  in_port_t sin_port;
  struct in_addr sin_addr;
  unsigned char sin_zero[8];
};

struct in6_addr {
  union {
    uint8_t __u6_addr8[16];
    uint16_t __u6_addr16[8];
    uint32_t __u6_addr32[4];
  } __in6_u;
};
#define s6_addr __in6_u.__u6_addr8
#define s6_addr16 __in6_u.__u6_addr16
#define s6_addr32 __in6_u.__u6_addr32

struct sockaddr_in6 {
  sa_family_t sin6_family;
  in_port_t sin6_port;
  uint32_t sin6_flowinfo;
  struct in6_addr sin6_addr;
  uint32_t sin6_scope_id;
};

struct ipv6_mreq {
  struct in6_addr ipv6mr_multiaddr;
  unsigned int ipv6mr_interface;
};

struct ip_mreq {
  struct in_addr imr_multiaddr;
  struct in_addr imr_interface;
};

struct ip_mreq_source {
  struct in_addr imr_multiaddr;
  struct in_addr imr_interface;
  struct in_addr imr_sourceaddr;
};

struct group_source_req {
  uint32_t gsr_interface;
  struct sockaddr_storage gsr_group;
  struct sockaddr_storage gsr_source;
};

#define IPPORT_RESERVED 1024
#define IPPROTO_IP 0
#define IPPROTO_ICMP 1
#define IPPROTO_TCP 6
#define IPPROTO_UDP 17
#define IPPROTO_IPV6 41
#define IPPROTO_RAW 255

#define INADDR_LOOPBACK ((in_addr_t)0x7f000001)
#define IN6ADDR_ANY_INIT { { { 0 } } }
#define IN6ADDR_LOOPBACK_INIT { { { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1 } } }

#ifdef __cplusplus
extern "C" {
#endif
extern const struct in6_addr in6addr_any;
extern const struct in6_addr in6addr_loopback;
#ifdef __cplusplus
}
#endif

#define IP_TOS 1
#define IP_TTL 2
#define IP_RECVERR 11
#define IP_MULTICAST_IF 32
#define IP_MULTICAST_TTL 33
#define IP_MULTICAST_LOOP 34
#define IP_ADD_MEMBERSHIP 35
#define IP_DROP_MEMBERSHIP 36
#define IP_ADD_SOURCE_MEMBERSHIP 39
#define IP_DROP_SOURCE_MEMBERSHIP 40
#define MCAST_JOIN_SOURCE_GROUP 46
#define MCAST_LEAVE_SOURCE_GROUP 47
#define IPV6_UNICAST_HOPS 16
#define IPV6_MULTICAST_IF 17
#define IPV6_MULTICAST_HOPS 18
#define IPV6_MULTICAST_LOOP 19
#define IPV6_JOIN_GROUP 20
#define IPV6_LEAVE_GROUP 21
#define IPV6_RECVERR 25
#define IPV6_V6ONLY 26

/* Inspect network-order bytes and evaluate each public argument once. */
static inline int __nelibc_in6_prefix96_zero(const struct in6_addr *a)
{
  return !(a->s6_addr32[0] | a->s6_addr32[1] | a->s6_addr32[2]);
}

static inline int __nelibc_in6_unspecified(const struct in6_addr *a)
{
  return __nelibc_in6_prefix96_zero(a) && !a->s6_addr32[3];
}

static inline int __nelibc_in6_loopback(const struct in6_addr *a)
{
  return __nelibc_in6_prefix96_zero(a) && !a->s6_addr16[6] &&
         !a->s6_addr[14] && a->s6_addr[15] == 1;
}

static inline int __nelibc_in6_v4mapped(const struct in6_addr *a)
{
  return !(a->s6_addr32[0] | a->s6_addr32[1] | a->s6_addr16[4]) &&
         a->s6_addr16[5] == 0xffff;
}

static inline int __nelibc_in6_v4compat(const struct in6_addr *a)
{
  return __nelibc_in6_prefix96_zero(a) &&
         (a->s6_addr16[6] || a->s6_addr[14] || a->s6_addr[15] > 1);
}

static inline int __nelibc_in6_local(const struct in6_addr *a, unsigned scope)
{
  return a->s6_addr[0] == 0xfe && (a->s6_addr[1] & 0xc0) == scope;
}

static inline int __nelibc_in6_mc(const struct in6_addr *a, unsigned scope)
{
  return a->s6_addr[0] == 0xff && (a->s6_addr[1] & 15) == scope;
}

#define IN6_IS_ADDR_UNSPECIFIED(a) __nelibc_in6_unspecified(a)
#define IN6_IS_ADDR_LOOPBACK(a) __nelibc_in6_loopback(a)
#define IN6_IS_ADDR_V4MAPPED(a) __nelibc_in6_v4mapped(a)
#define IN6_IS_ADDR_V4COMPAT(a) __nelibc_in6_v4compat(a)
#define IN6_IS_ADDR_LINKLOCAL(a) __nelibc_in6_local((a), 0x80)
#define IN6_IS_ADDR_SITELOCAL(a) __nelibc_in6_local((a), 0xc0)
#define IN6_IS_ADDR_MULTICAST(a) ((a)->s6_addr[0] == 0xff)
#define IN6_IS_ADDR_MC_NODELOCAL(a) __nelibc_in6_mc((a), 1)
#define IN6_IS_ADDR_MC_LINKLOCAL(a) __nelibc_in6_mc((a), 2)
#define IN6_IS_ADDR_MC_SITELOCAL(a) __nelibc_in6_mc((a), 5)
#define IN6_IS_ADDR_MC_ORGLOCAL(a) __nelibc_in6_mc((a), 8)
#define IN6_IS_ADDR_MC_GLOBAL(a) __nelibc_in6_mc((a), 14)

#else

#include_next <netinet/in.h>

#endif

#endif
