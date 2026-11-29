#ifndef NELIBC_NET_ETHERNET_WRAPPER_H
#define NELIBC_NET_ETHERNET_WRAPPER_H

#ifdef NELIBC_STANDALONE

#include <linux/if_ether.h>
#include <stdint.h>

struct ether_addr {
  uint8_t ether_addr_octet[ETH_ALEN];
};

struct __attribute__((__packed__)) ether_header {
  uint8_t ether_dhost[ETH_ALEN];
  uint8_t ether_shost[ETH_ALEN];
  uint16_t ether_type;
};

#define ETHER_ADDR_LEN ETH_ALEN
#define ETHER_TYPE_LEN 2
#define ETHER_CRC_LEN ETH_FCS_LEN
#define ETHER_HDR_LEN ETH_HLEN
#define ETHER_MIN_LEN (ETH_ZLEN + ETH_FCS_LEN)
#define ETHER_MAX_LEN (ETH_FRAME_LEN + ETH_FCS_LEN)
#define ETHERMTU ETH_DATA_LEN
#define ETHERTYPE_IP ETH_P_IP
#define ETHERTYPE_ARP ETH_P_ARP
#define ETHERTYPE_IPV6 ETH_P_IPV6

#else

#include_next <net/ethernet.h>

#endif

#endif
