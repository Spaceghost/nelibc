#define _GNU_SOURCE
#include <arpa/nameser.h>
#include <stdio.h>

int main(void)
{
  unsigned char wire[8] = {0xee, 0x12, 0x34, 0x56, 0x78, 0x9a, 0xbc, 0xff};
  unsigned get16 = ns_get16(wire + 1);
  unsigned long get32 = ns_get32(wire + 3);
  printf("get16,%x\nget32,%lx\n", get16, get32);
  if (get16 != 0x1234 || get32 != 0x56789abcUL) return 1;

  ns_put16(0x123abcdU, wire + 1);
  printf("put16,%02x,%02x,%02x,%02x\n", wire[0], wire[1], wire[2], wire[3]);
  if (wire[0] != 0xee || wire[1] != 0xab || wire[2] != 0xcd || wire[3] != 0x56)
    return 2;

  ns_put32(0x1a1b2c3d4UL, wire + 2);
  printf("put32,%02x,%02x,%02x,%02x,%02x,%02x\n",
         wire[1], wire[2], wire[3], wire[4], wire[5], wire[6]);
  if (wire[1] != 0xab || wire[2] != 0xa1 || wire[3] != 0xb2 ||
      wire[4] != 0xc3 || wire[5] != 0xd4 || wire[6] != 0xbc) return 3;

  unsigned char fields[8] = {0xee, 0x12, 0x34, 0x56, 0x78, 0x9a, 0xbc, 0xff};
  unsigned char *cursor = fields + 1;
  unsigned short_value = 0;
  unsigned long long_value = 0;
  NS_GET16(short_value, cursor);
  NS_GET32(long_value, cursor);
  printf("macro-get,%x,%lx,%ld\n", short_value, long_value, (long)(cursor - fields));
  if (short_value != 0x1234 || long_value != 0x56789abcUL || cursor != fields + 7)
    return 4;

  cursor = fields + 1;
  NS_PUT16(0x23456U, cursor);
  NS_PUT32(0x1abcdef12UL, cursor);
  printf("macro-put,%02x,%02x,%02x,%02x,%02x,%02x,%ld\n",
         fields[1], fields[2], fields[3], fields[4], fields[5], fields[6],
         (long)(cursor - fields));
  if (fields[1] != 0x34 || fields[2] != 0x56 || fields[3] != 0xab ||
      fields[4] != 0xcd || fields[5] != 0xef || fields[6] != 0x12 ||
      cursor != fields + 7) return 5;
  return 0;
}
