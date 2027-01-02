/* With no catalog, print the built-in English message. */
#include <err.h>
#include <nl_types.h>

int main(int argc, char **argv)
{
    if (argc > 2) errx(2, "usage: report [catalog]");
    nl_catd catalog = argc == 2 ? catopen(argv[1], NL_CAT_LOCALE) : (nl_catd)-1;
    const char *text = catgets(catalog, NL_SETD, 1, "No input files");
    warnx("%s", text);
    if (catalog != (nl_catd)-1 && catclose(catalog)) err(1, "catclose");
    return 0;
}
