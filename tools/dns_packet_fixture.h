#ifndef NELIBC_DNS_PACKET_FIXTURE_H
#define NELIBC_DNS_PACKET_FIXTURE_H

static const unsigned char answer[] = {
  0x43,0x21,0x85,0xb0, 0,1,0,2,0,1,0,1,
  /* 12, www.example.org. */
  3,'w','w','w',7,'e','x','a','m','p','l','e',3,'o','r','g',0, 0,1,0,1,
  /* 33, CNAME alias.example.org. */
  0xc0,12,0,5,0,1,0x81,0x23,0x45,0x67,0,8, 5,'a','l','i','a','s',0xc0,16,
  /* 53, A record with a second level of compression. */
  0xc0,45,0,1,0,1,0,0,0,60,0,4, 192,0,2,1,
  /* 69, authority. */
  0xc0,16,0,2,0,1,0,0,0,30,0,5, 2,'n','s',0xc0,16,
  /* 86, root owner and empty OPT data. */
  0,0,41,4,208,0,0,0,0,0,0
};

#endif
