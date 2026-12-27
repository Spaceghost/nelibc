/* The ordinary cases run unchanged against glibc, musl and each archive. */
#define _DEFAULT_SOURCE 1
#include <arpa/nameser.h>
#include <errno.h>
#include <resolv.h>
#include <stddef.h>
#include <string.h>

#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)

_Static_assert(offsetof(ns_rr, rdata) == 1040, "ns_rr data offset");
_Static_assert(sizeof(ns_msg) == (sizeof(void *) == 4 ? 48 : 80), "ns_msg size");

#include "dns_packet_fixture.h"

static int records(void)
{
  const unsigned char *end = answer + sizeof answer;
  ns_msg m;
  ns_rr r;
  char name[NS_MAXDNAME];
  CHECK(ns_initparse(answer, sizeof answer, &m) == 0);
  CHECK(ns_msg_base(m) == answer && ns_msg_end(m) == end && ns_msg_size(m) == 97);
  CHECK(ns_msg_id(m) == 0x4321 && ns_msg_count(m, ns_s_an) == 2);
  CHECK(ns_msg_getflag(m, ns_f_qr) && ns_msg_getflag(m, ns_f_aa));
  CHECK(ns_msg_getflag(m, ns_f_ad) && ns_msg_getflag(m, ns_f_cd));
  CHECK(ns_msg_getflag(m, ns_f_rd) && ns_msg_getflag(m, ns_f_ra));
  CHECK(!ns_msg_getflag(m, ns_f_tc) && !ns_msg_getflag(m, ns_f_z));
  CHECK(ns_msg_getflag(m, ns_f_opcode) == ns_o_query);
  CHECK(ns_msg_getflag(m, ns_f_rcode) == ns_r_noerror);
#ifndef NELIBC_REFERENCE
  int (*flag_value)(ns_msg, int) = ns_msg_getflag;
  for (int i = 0; i < ns_f_max; ++i)
    CHECK(flag_value(m, i) == ns_msg_getflag(m, i));
  CHECK(!flag_value(m, ns_f_max) && !flag_value(m, -1));
#endif
  CHECK(ns_skiprr(answer+12, end, ns_s_qd, 1) == 21);
  CHECK(ns_skiprr(answer+33, end, ns_s_an, 2) == 36);
  CHECK(ns_skiprr(end, end, ns_s_an, 0) == 0);
  CHECK(ns_parserr(&m, ns_s_qd, -1, &r) == 0);
  CHECK(!strcmp(ns_rr_name(r), "www.example.org"));
  CHECK(ns_rr_type(r) == ns_t_a && ns_rr_class(r) == ns_c_in);
  CHECK(ns_rr_ttl(r) == 0 && !ns_rr_rdlen(r) && !ns_rr_rdata(r));
  CHECK(ns_parserr(&m, ns_s_an, -1, &r) == 0);
  CHECK(ns_rr_type(r) == ns_t_cname && ns_rr_ttl(r) == 0x81234567U);
  CHECK(ns_rr_rdlen(r) == 8 && ns_rr_rdata(r) == answer+45);
  CHECK(ns_name_uncompress(answer, end, ns_rr_rdata(r), name, sizeof name) == 8);
  CHECK(!strcmp(name, "alias.example.org"));
  CHECK(ns_parserr(&m, ns_s_an, -1, &r) == 0);
  CHECK(!strcmp(ns_rr_name(r), name) && ns_rr_type(r) == ns_t_a);
  CHECK(ns_rr_rdlen(r) == 4 && !memcmp(ns_rr_rdata(r), "\xc0\x00\x02\x01", 4));
  errno = 0;
  CHECK(ns_parserr(&m, ns_s_an, -1, &r) == -1 && errno == ENODEV);
  CHECK(ns_parserr(&m, ns_s_ns, 0, &r) == 0 && ns_rr_type(r) == ns_t_ns);
  CHECK(ns_parserr(&m, ns_s_ar, 0, &r) == 0 && ns_rr_type(r) == ns_t_opt);
  CHECK(!strcmp(ns_rr_name(r), ".") && ns_rr_rdlen(r) == 0);
  CHECK(ns_parserr(&m, ns_s_an, 1, &r) == 0 && ns_rr_ttl(r) == 60);
  CHECK(ns_parserr(&m, ns_s_an, 0, &r) == 0 && ns_rr_rdlen(r) == 8);
  CHECK(ns_parserr(&m, ns_s_max, 0, &r) == -1 && errno == ENODEV);
  CHECK(ns_parserr(&m, ns_s_an, -2, &r) == -1 && errno == ENODEV);

  unsigned char bad[sizeof answer + 1];
  memcpy(bad, answer, sizeof answer);
  bad[sizeof answer] = 0;
  for (int i = 0; i < (int)sizeof answer; ++i) {
    errno = 0;
    CHECK(ns_initparse(bad, i, &m) == -1 && errno == EMSGSIZE);
  }
  CHECK(ns_initparse(bad, sizeof bad, &m) == -1 && errno == EMSGSIZE);
  memcpy(bad+1, answer, sizeof answer);
  CHECK(!ns_initparse(bad+1, sizeof answer, &m));
  CHECK(!ns_parserr(&m, ns_s_an, 1, &r) && ns_rr_rdata(r) == bad+66);
  memcpy(bad, answer, sizeof answer);
  bad[43] = 0xff;
  CHECK(ns_initparse(bad, sizeof answer, &m) == -1 && errno == EMSGSIZE);
  bad[43] = 0;
  bad[34] = 33;
  CHECK(ns_initparse(bad, sizeof answer, &m) == 0);
  CHECK(ns_parserr(&m, ns_s_an, 0, &r) == -1 && errno == EMSGSIZE);
  CHECK(ns_name_uncompress(answer, end, answer+12, name, 4) == -1 && errno == EMSGSIZE);
  memset(bad, 0, 12);
  bad[2] = 0x28;
  bad[3] = 3;
  CHECK(!ns_initparse(bad, 12, &m));
  CHECK(ns_msg_getflag(m, ns_f_opcode) == ns_o_update);
  CHECK(ns_msg_getflag(m, ns_f_rcode) == ns_r_nxdomain);
  CHECK(ns_parserr(&m, ns_s_qd, 0, &r) == -1 && errno == ENODEV);
  return 0;
}

static int compression(void)
{
  unsigned char msg[512] = {0};
  unsigned char *list[6] = {msg};
  char out[NS_MAXDNAME];
  unsigned char *p = msg+12;
  CHECK(dn_comp("", msg, 1, NULL, NULL) == 1 && !msg[0]);
  CHECK(dn_comp(".", msg, 1, NULL, NULL) == 1 && !msg[0]);
  CHECK(dn_comp("example.org.", p, 13, list, list+6) == 13);
  CHECK(list[1] == p && !list[2]);
  p += 13;
  unsigned char *mixed[] = {msg, msg+12, NULL};
#if defined(__GLIBC__) && !defined(NELIBC_STANDALONE)
  const char *spelling = "mail.example.org";
  int encoded = 7;
#else
  const char *spelling = "mail.Example.ORG";
  int encoded = 18;
#endif
  CHECK(dn_comp("mail.Example.ORG", p, 18, mixed, mixed+3) == encoded);
  CHECK(dn_expand(msg, p+encoded, p, out, sizeof out) == encoded && !strcmp(out, spelling));
  CHECK(dn_comp("www.example.org", p, 6, list, list+6) == 6);
  CHECK(!memcmp(p, "\003www\300\014", 6) && list[2] == p && !list[3]);
  p += 6;
  CHECK(dn_comp("mail.www.example.org", p, 7, list, list+6) == 7);
  CHECK(p[5] == 0xc0 && p[6] == 25);
  CHECK(dn_expand(msg, p+7, p, out, sizeof out) == 7);
  CHECK(!strcmp(out, "mail.www.example.org"));
  p += 7;
  CHECK(dn_comp("www.example.org", p, 2, list, list+6) == 2);
  CHECK(p[0] == 0xc0 && p[1] == 25);
  p += 2;
  CHECK(dn_comp("a..b", p, 100, NULL, NULL) == -1);
  CHECK(dn_comp(".a", p, 100, NULL, NULL) == -1);
  CHECK(dn_comp("a", p, 2, NULL, NULL) == -1);
  CHECK(dn_comp("a", p, 0, NULL, NULL) == -1);
  char longest[257];
  memset(longest, 'x', sizeof longest);
  longest[63] = longest[127] = longest[191] = '.';
  longest[253] = 0;
  CHECK(dn_comp(longest, p, 255, NULL, NULL) == 255);
  CHECK(dn_expand(msg, p+255, p, out, sizeof out) == 255 && !strcmp(out, longest));
  longest[253] = 'x';
  longest[254] = 0;
  CHECK(dn_comp(longest, p, 256, NULL, NULL) == -1);
  longest[253] = '.';
  longest[254] = 'x';
  longest[255] = 0;
  CHECK(dn_comp(longest, p, 256, NULL, NULL) == -1);
  for (int i = 0; i < 253; ++i) longest[i] = i % 2 ? '.' : 'z';
  longest[253] = 0;
  CHECK(dn_comp(longest, p, 255, NULL, NULL) == 255);
  CHECK(dn_expand(msg, p+255, p, out, sizeof out) == 255 && !strcmp(out, longest));
  longest[253] = '.';
  longest[254] = 'x';
  longest[255] = 0;
  CHECK(dn_comp(longest, p, 256, NULL, NULL) == -1);
  memset(longest, 'x', 64);
  longest[64] = 0;
  CHECK(dn_comp(longest, p, 256, NULL, NULL) == -1);
#if defined(__GLIBC__) && !defined(NELIBC_STANDALONE)
  CHECK(dn_comp("a\\.b.\\000\\255", p, 8, NULL, NULL) == 8);
  CHECK(!memcmp(p, "\003a.b\002\000\377\000", 8));
  CHECK(dn_comp("a\\256", p, 8, NULL, NULL) == -1);
  CHECK(dn_comp("a\\12", p, 8, NULL, NULL) == -1);
  CHECK(dn_comp("a\\", p, 8, NULL, NULL) == -1);
#else
  CHECK(dn_comp("a\\b", p, 5, NULL, NULL) == 5 && p[2] == '\\');
#endif
#ifndef NELIBC_REFERENCE
  unsigned char *small[3] = {msg, NULL, msg+1};
  CHECK(dn_comp("org", p, 5, small, small+2) == 5);
  CHECK(!small[1] && small[2] == msg+1);
  memset(p, '!', 16);
  CHECK(dn_comp("abc.example.org", p, 5, list, list+6) == -1);
  CHECK(p[0] == '!' && p[5] == '!' && list[4] == NULL);
  CHECK(dn_comp("www.example.org", p, 2, list, NULL) == 2);
  CHECK(p[0] == 0xc0 && p[1] == 25 && list[4] == NULL);
  /* Skip obsolete dictionary entries without chasing cycles or reading
   * beyond the end of a bounded, unterminated list. */
  msg[0] = 0xc0;
  unsigned char *stale[] = {msg, msg, p-1, p+1};
  CHECK(dn_comp("org", p, 5, stale, stale+4) == 5 && p[0] == 3);
  /* A reference can start at offset 16383 even if its label extends past
   * that offset. Offset 16384 itself no longer fits a DNS pointer. */
  static unsigned char high[16400];
  unsigned char *edge[] = {high, high+16383, NULL};
  p = high+16390;
  CHECK(dn_comp("xy", edge[1], 4, NULL, NULL) == 4);
  CHECK(dn_comp("xy", p, 4, edge, edge+3) == 2 && p[0] == 255 && p[1] == 255);
  CHECK(dn_expand(high, p+2, p, out, sizeof out) == 2 && !strcmp(out, "xy"));
  edge[1]++;
  CHECK(dn_comp("xy", edge[1], 4, NULL, NULL) == 4);
  CHECK(dn_comp("xy", p, 4, edge, edge+3) == 4 && !memcmp(p, edge[1], 4));
#endif
  return 0;
}

int main(void)
{
  int rc = records();
  return rc ? rc : compression();
}
