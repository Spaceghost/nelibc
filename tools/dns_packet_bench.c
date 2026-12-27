/* Use the same offline reply as dns_packet_smoke.c. */
#define _DEFAULT_SOURCE 1
#include <arpa/nameser.h>
#include <resolv.h>
#include <string.h>

#include "dns_packet_fixture.h"
#include "profile_bench.h"

int main(void)
{
  enum { N = 250000 };
  const unsigned char *end = answer + sizeof answer;
  unsigned char msg[NS_PACKETSZ] = {0};
  char name[NS_MAXDNAME];
  ns_msg m;
  ns_rr r;
  MEASURE("dn_comp", N, dn_comp("www.example.org", msg, sizeof msg, NULL, NULL), 17);
  if (memcmp(msg, answer+12, 17)) return 1;
  unsigned char *dict[] = {msg, msg, NULL};
  MEASURE("dn_comp_suffix", N,
          dn_comp("mail.example.org", msg+17, 7, dict, dict+3), 7);
  if (memcmp(msg+17, "\004mail\300\004", 7)) return 2;
  MEASURE("ns_name_uncompress", N,
          ns_name_uncompress(answer, end, answer+53, name, sizeof name), 2);
  if (strcmp(name, "alias.example.org")) return 3;
  MEASURE("ns_skiprr_pair", N, ns_skiprr(answer+33, end, ns_s_an, 2), 36);
  SAMPLE("ns_initparse", N, ns_initparse(answer, sizeof answer, &m) == 0);
  if (ns_msg_id(m) != 0x4321 || ns_msg_count(m, ns_s_an) != 2) return 4;
  SAMPLE("ns_parserr_index", N, ns_parserr(&m, ns_s_an, 1, &r) == 0);
  SAMPLE("ns_parserr_pair", N, !ns_parserr(&m, ns_s_an, 0, &r) &&
                              !ns_parserr(&m, ns_s_an, -1, &r));
  if (ns_rr_ttl(r) != 60 || ns_rr_rdata(r) != answer+65) return 5;
  return 0;
}
