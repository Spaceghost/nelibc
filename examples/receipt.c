/* Use the environment's currency and message language for one receipt. */
#include <err.h>
#include <locale.h>
#include <monetary.h>
#include <nl_types.h>
#include <stdio.h>

int main(void)
{
    locale_t local = newlocale(LC_MESSAGES_MASK | LC_MONETARY_MASK, "", (locale_t)0);
    if (!local) errx(1, "Choose C, C.UTF-8 or de_DE.UTF-8");

    char amount[64];
    if (strfmon_l(amount, sizeof amount, local, "%n", 1234.50) < 0)
        err(1, "strfmon_l");

    locale_t previous = uselocale(local);
    if (!previous) err(1, "uselocale");
    nl_catd catalog = catopen("receipt", NL_CAT_LOCALE);
    const char *label = catgets(catalog, NL_SETD, 1, "Total");
    if (printf("%s %s\n", label, amount) < 0) err(1, "printf");
    if (catalog != (nl_catd)-1 && catclose(catalog)) err(1, "catclose");
    if (!uselocale(previous)) err(1, "uselocale");
    freelocale(local);
    return 0;
}
