#ifndef NELIBC_NETPACKET_PACKET_WRAPPER_H
#define NELIBC_NETPACKET_PACKET_WRAPPER_H

#ifdef NELIBC_STANDALONE
#include <linux/if_packet.h>
#else
#include_next <netpacket/packet.h>
#endif

#endif
