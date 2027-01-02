/* FTLC -fdlopen uses the host loader. Keep all allocations in their
 * original runtime and only pass a borrowed string across the boundary. */
#include <dlfcn.h>
#include <stdio.h>

typedef long (*parse_fn)(const char *, char **, int);

int main(int argc, char **argv) {
    if (argc != 2) {
        fprintf(stderr, "usage: %s ./libnelibc-int.so\n", argv[0]);
        return 2;
    }
    void *lib = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    if (!lib) {
        fprintf(stderr, "dlopen: %s\n", dlerror());
        return 1;
    }
    parse_fn parse = (parse_fn)dlsym(lib, "__isoc23_strtol");
    if (!parse) {
        fprintf(stderr, "dlsym: %s\n", dlerror());
        dlclose(lib);
        return 1;
    }
    const char *input = "0b101010!";
    char *end = NULL;
    long value = parse(input, &end, 0);
    if (dlclose(lib) != 0) {
        fprintf(stderr, "dlclose: %s\n", dlerror());
        return 1;
    }
    if (value != 42 || end != input + 8) {
        fputs("unexpected binary conversion\n", stderr);
        return 1;
    }
    printf("Nelibc shared parser: %ld, suffix %s\n", value, end);
    return 0;
}
