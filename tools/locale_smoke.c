#define _GNU_SOURCE
#include <errno.h>
#include <langinfo.h>
#include <locale.h>
#include <monetary.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

#define CHECK(test) do { if (!(test)) { \
  fprintf(stderr, "locale:%d: %s (errno %d)\n", __LINE__, #test, errno); return 1; \
} } while (0)

static const int categories[] = {
  LC_CTYPE, LC_NUMERIC, LC_TIME, LC_COLLATE, LC_MONETARY, LC_MESSAGES
};

static const char *selected(unsigned state, int category)
{
  if (category == LC_MESSAGES && (state & 64)) return "C.UTF-8";
  if (!(state & (1u << category))) return "C";
  return category == LC_CTYPE ? "C.UTF-8" : "de_DE.UTF-8";
}

static int round_trip(unsigned state)
{
  /* Build one locale category by category and another by duplicating the
   * global selection. Check both while the global locale is back in C. */
  locale_t loc = (locale_t)0;
  for (int i = 0; i < 6; ++i) {
    const char *name = selected(state, categories[i]);
    CHECK(setlocale(categories[i], name));
    loc = newlocale(1 << categories[i], name, loc);
    CHECK(loc);
  }
  locale_t snapshot = duplocale(LC_GLOBAL_LOCALE);
  CHECK(snapshot);
  char text[192];
  const char *all = setlocale(LC_ALL, NULL);
  CHECK(all && strlen(all) < sizeof text);
  strcpy(text, all);
  CHECK(setlocale(LC_ALL, "C"));
  CHECK(uselocale(loc) == LC_GLOBAL_LOCALE);
  CHECK(!strcmp(setlocale(LC_MESSAGES, NULL), "C"));
  CHECK(!strcmp(nl_langinfo(CODESET), state & 1 ? "UTF-8" : "ASCII"));
  mbstate_t shift = {0};
  wchar_t wc;
  char utf8[8];
  if (state & 1) {
    CHECK(mbrtowc(&wc, "é", 2, &shift) == 2 && wc == 0xe9);
    CHECK(wcrtomb(utf8, wc, &shift) == 2 && !memcmp(utf8, "é", 2));
  } else {
    /* C maps each byte to a reversible code unit, as in musl. */
    CHECK(mbrtowc(&wc, "é", 2, &shift) == 1 && wc == 0xdfc3);
    CHECK(wcrtomb(utf8, wc, &shift) == 1 && (unsigned char)utf8[0] == 0xc3);
    CHECK(wcrtomb(utf8, 0xe9, &shift) == (size_t)-1 && errno == EILSEQ);
  }
  CHECK(!strcmp(nl_langinfo(RADIXCHAR), state & 2 ? "," : "."));
  CHECK(!strcmp(nl_langinfo(MON_1), state & 4 ? "Januar" : "January"));
  CHECK(!strcmp(nl_langinfo(YESSTR), state & 32 ? "ja" : "yes"));
  CHECK(!strcmp(nl_langinfo_l(NOSTR, snapshot), state & 32 ? "nein" : "no"));
  CHECK(!strcmp(nl_langinfo_l(YESEXPR, snapshot), state & 32 ? "^[+1jJyY]" : "^[yY]"));
  CHECK(!strcmp(nl_langinfo_l(NOEXPR, snapshot), state & 32 ? "^[-0nN]" : "^[nN]"));
  char money[32];
  CHECK(strfmon(money, sizeof money, "%n", -1234.5) > 0);
  CHECK(!strcmp(money, state & 16 ? "-1.234,50 €" : "-1234.50"));
  CHECK(uselocale(snapshot) == loc);
  CHECK(!strcmp(nl_langinfo(YESSTR), state & 32 ? "ja" : "yes"));
  CHECK(uselocale(LC_GLOBAL_LOCALE) == snapshot);
  CHECK(setlocale(LC_ALL, text));
  CHECK(!strcmp(setlocale(LC_ALL, NULL), text));
  for (int i = 0; i < 6; ++i)
    CHECK(!strcmp(setlocale(categories[i], NULL), selected(state, categories[i])));
  CHECK(!strcmp(nl_langinfo(YESSTR), state & 32 ? "ja" : "yes"));
  freelocale(snapshot);
  freelocale(loc);
  return 0;
}

int main(void)
{
  for (unsigned i = 0; i < 96; ++i) CHECK(round_trip(i) == 0);
  CHECK(setlocale(LC_ALL, "C"));
  CHECK(!unsetenv("LC_ALL") && !unsetenv("LC_MESSAGES"));
  CHECK(!setenv("LANG", "de_DE.utf8", 1));
  CHECK(!strcmp(setlocale(LC_MESSAGES, ""), "de_DE.UTF-8"));
  CHECK(!setenv("LC_MESSAGES", "C.utf8", 1));
  CHECK(!strcmp(setlocale(LC_MESSAGES, ""), "C.UTF-8"));
  CHECK(!setenv("LC_ALL", "POSIX", 1));
  CHECK(!strcmp(setlocale(LC_MESSAGES, ""), "C"));
  CHECK(!unsetenv("LC_ALL") && !setenv("LC_MESSAGES", "de_DE", 1));
  locale_t env = newlocale(LC_MESSAGES_MASK, "", (locale_t)0);
  CHECK(env && !strcmp(nl_langinfo_l(YESSTR, env), "ja"));
  CHECK(!setenv("LANG", "C", 1) && !setenv("LC_NUMERIC", "de_DE", 1));
  CHECK(!setenv("LC_MESSAGES", "unknown", 1));
  CHECK(!setlocale(LC_ALL, "") && !strcmp(setlocale(LC_ALL, NULL), "C"));
  CHECK(!setlocale(LC_MESSAGES, "../unknown") && !strcmp(setlocale(LC_MESSAGES, NULL), "C"));
  CHECK(!newlocale(LC_MESSAGES_MASK, "", env) && errno == EINVAL);
  CHECK(!strcmp(nl_langinfo_l(YESSTR, env), "ja"));
  freelocale(env);
  return 0;
}
