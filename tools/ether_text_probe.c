#define _GNU_SOURCE
#include <netinet/ether.h>
#include <stdio.h>
#include <string.h>

static const unsigned char expected[6] = {0, 1, 10, 188, 222, 255};

static int probe_address(const char *label, const char *source, int valid)
{
  struct ether_addr address;
  memset(&address, 0xa5, sizeof address);
  struct ether_addr *result = ether_aton_r(source, &address);
  int matched = result == &address && memcmp(&address, expected, 6) == 0;
  int untouched = 1;
  const unsigned char *bytes = (const unsigned char *)&address;
  for (int i = 0; i < 6; ++i) if (bytes[i] != 0xa5) untouched = 0;
  printf("%s,%d,%d,%d,%02x:%02x:%02x:%02x:%02x:%02x\n", label,
         result != NULL, matched, untouched,
         bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5]);
  if (valid < 0) return 0;
  return valid ? !matched : result != NULL;
}

int main(void)
{
  int errors = 0;
  errors += probe_address("full", "00:01:0a:BC:de:fF", 1);
  errors += probe_address("short", "0:1:a:bc:de:ff", 1);
  errors += probe_address("missing", "00:01:0a:bc:de", 0);
  errors += probe_address("overflow", "00:01:0a:bc:de:100", -1);
  errors += probe_address("bad-hex", "gg:01:0a:bc:de:ff", 0);
  errors += probe_address("extra", "00:01:0a:bc:de:ff:00", -1);
  errors += probe_address("prefix", "0x00:0X01:0x0a:0xbc:0xde:0xff", -1);
  errors += probe_address("space", " 00: 01: 0a: bc: de: ff", -1);
  errors += probe_address("leading-zero", "0000:0001:000a:00bc:00de:00ff", -1);
  errors += probe_address("plus", "+0:+1:+a:+bc:+de:+ff", -1);
  errors += probe_address("negative-zero", "-0:1:a:bc:de:ff", -1);
  errors += probe_address("negative-one", "-1:1:a:bc:de:ff", -1);
  errors += probe_address("empty-middle", "00:01:0a:bc::ff", -1);
  errors += probe_address("empty-final", "00:01:0a:bc:de:", -1);
  errors += probe_address("trailing-char", "00:01:0a:bc:de:ffx", -1);
  errors += probe_address("trailing-space", "00:01:0a:bc:de:ff ", -1);
  if (errors) return 1;

  struct ether_addr address = {{0x0a, 0xbc, 0xde, 0x01, 0x23, 0xff}};
  char buffer[20];
  memset(buffer, 0xa5, sizeof buffer);
  char *result = ether_ntoa_r(&address, buffer);
  int guard_ok = (unsigned char)buffer[18] == 0xa5 && (unsigned char)buffer[19] == 0xa5;
  printf("ntoa-r,%d,%s,%d\n", result == buffer, buffer, guard_ok);
  if (result != buffer || !guard_ok) return 7;

  result = ether_ntoa(&address);
  printf("ntoa,%d,%s\n", result != NULL, result ? result : "");
  if (result == NULL || strcmp(result, buffer) != 0) return 8;

  struct ether_addr *first = ether_aton("00:01:0a:bc:de:ff");
  int first_ok = first != NULL && memcmp(first, expected, 6) == 0;
  struct ether_addr *second = ether_aton("0:1:a:bc:de:ff");
  int static_ok = first_ok && second == first && memcmp(second, expected, 6) == 0;
  printf("aton-static,%d\n", static_ok);
  if (!static_ok) return 9;

  int all_octets_ok = 1;
  for (unsigned value = 0; value < 256; ++value) {
    struct ether_addr input = {{value, value, value, value, value, value}};
    struct ether_addr parsed;
    char text[20];
    if (ether_ntoa_r(&input, text) != text ||
        ether_aton_r(text, &parsed) != &parsed ||
        memcmp(&input, &parsed, 6) != 0) all_octets_ok = 0;
  }
  printf("all-octets,%d\n", all_octets_ok);
  return all_octets_ok ? 0 : 10;
}
