#define _DEFAULT_SOURCE 1
#include <resolv.h>
#include <string.h>

#define CHECK(expr) do { if (!(expr)) return __LINE__; } while (0)

int main(void)
{
  static const unsigned char root[] = {0};
  static const unsigned char fwd[] = {2,'p','q',0xc0,5,0};
  static const unsigned char msg[] = {3,'c','o','m',0,1,'a',0xc0,0,0xc0,5};
  static const unsigned char special[] = {5,'.','\\',' ','$',255,0};
  static const unsigned char cycle[] = {0xc0,2,0xc0,0};
  static const unsigned char loop[] = {1,'a',0xc0,0};
  static const unsigned char reserved[] = {0x40,0,0x80,0};
  static const unsigned char badptr[] = {0xc0,2};
  char out[1024];
  memset(out, '!', sizeof out);
  CHECK(dn_expand(root, root+1, root, out, 0) == -1 && out[0] == '!');
  CHECK(dn_expand(root, root+1, root, out, 1) == 1 && !out[0] && out[1] == '!');
  CHECK(dn_expand(fwd, fwd+6, fwd+3, out, 1) == 2 && !out[0]);
  CHECK(dn_expand(fwd, fwd+6, fwd, out, 3) == 5 && !strcmp(out, "pq"));
  CHECK(dn_skipname(fwd, fwd+6) == 5 && dn_skipname(fwd+3, fwd+6) == 2);
  CHECK(dn_expand(msg, msg+11, msg+5, out, 6) == 4 && !strcmp(out, "a.com"));
  CHECK(dn_expand(msg, msg+11, msg+9, out, 6) == 2 && !strcmp(out, "a.com"));
  CHECK(dn_skipname(msg, msg+11) == 5 && dn_skipname(msg+5, msg+11) == 4);
  out[5] = '!';
  CHECK(dn_expand(msg, msg+11, msg+5, out, 5) == -1 && out[5] == '!');
  CHECK(dn_expand(msg, msg+4, msg, out, sizeof out) == -1);
  CHECK(dn_expand(msg, msg+8, msg+5, out, sizeof out) == -1);
  CHECK(dn_expand(msg, msg+11, msg+11, out, sizeof out) == -1);
  CHECK(dn_skipname(msg, msg+4) == -1 && dn_skipname(msg+5, msg+8) == -1);
  CHECK(dn_expand(cycle, cycle+4, cycle, out, sizeof out) == -1);
  CHECK(dn_expand(loop, loop+4, loop, out, sizeof out) == -1);
  CHECK(dn_expand(badptr, badptr+2, badptr, out, sizeof out) == -1);
  CHECK(dn_skipname(badptr, badptr+2) == 2); /* No pointer traversal. */
  for (int i = 0; i <= 2; i += 2) {
    CHECK(dn_expand(reserved, reserved+4, reserved+i, out, sizeof out) == -1);
    CHECK(dn_skipname(reserved+i, reserved+4) == -1);
  }
#if defined(__GLIBC__) && !defined(NELIBC_STANDALONE)
  const char expected[] = "\\.\\\\\\032\\$\\255";
#else
  const char expected[] = ".\\ $\xff";
#endif
  CHECK(dn_expand(special, special+7, special, out, sizeof expected) == 7);
  CHECK(!strcmp(out, expected));
  out[sizeof expected-1] = '!';
  CHECK(dn_expand(special, special+7, special, out, sizeof expected-1) == -1);
  CHECK(out[sizeof expected-1] == '!');
  for (int len = 1; len <= 63; ++len) {
    unsigned char label[65];
    label[0] = len;
    memset(label+1, 'a', len);
    label[len+1] = 0;
    const unsigned char *end = label+len+2;
    out[len+1] = '!';
    CHECK(dn_expand(label, end, label, out, len+1) == len+2);
    CHECK(!memcmp(out, label+1, len+1) && out[len+1] == '!');
    CHECK(dn_skipname(label, end) == len+2);
    out[len] = '!';
    CHECK(dn_expand(label, end, label, out, len) == -1 && out[len] == '!');
    for (int n = 0; n < len+2; ++n) {
      CHECK(dn_expand(label, label+n, label, out, len+1) == -1);
      CHECK(dn_skipname(label, label+n) == -1);
    }
  }
  unsigned char longest[256];
  memset(longest, 'x', sizeof longest);
  longest[0] = longest[64] = longest[128] = 63;
  longest[192] = 61;
  longest[254] = 0;
  CHECK(dn_expand(longest, longest+255, longest, out, 254) == 255);
  CHECK(strlen(out) == 253);
  CHECK(out[63] == '.' && out[127] == '.' && out[191] == '.');
  longest[192] = 62;
  longest[254] = 'x';
  longest[255] = 0;
  CHECK(dn_expand(longest, longest+256, longest, out, sizeof out) == -1);
  return 0;
}
