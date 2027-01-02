# Using Nelibc with FTLC

[FTLC](https://github.com/rysana-os/ftlc) can compile the C that Nelua
generates and link a static Linux executable. Use this profile to try
Nelibc's memory, string, character, integer, decimal and IP address
functions in an FTLC program. FTLC still supplies startup, the heap,
streams, threads, the resolver and math.

This is an optional **x86-64 Linux hybrid**. The default build stays
Cosmopolitan. The [January 2 run](integration-gate-20270102.md#paired-runtime-tests)
used [Spaceghost's Nelua fork](https://github.com/Spaceghost/nelua/commit/3c6ac0956149655597f67ecad17348a1ae6a1618)
and FTLC 0.4.26. That compiler targets Haswell by default. See
[older CPUs](#older-cpus) if your processor lacks AVX2.

## Load a shared object

FTLC 0.6.2 on x86-64 Linux supports experimental runtime loading via
`-fdlopen`. Upgrade an existing FTLC installation and try the example
with Nelua, GCC, glibc, GNU Make and binutils installed.

```sh
ftlc upgrade
make smoke-ftlc-dlopen
```

The target builds two files separately.

* `build/libnelibc-int.so` contains Nelibc's integer conversions and
  host errno adapter. Nelua generates C and GCC compiles position-independent
  code and links the shared object.
* `build/ftlc/dlopen` is an FTLC executable using glibc's loader. It opens
  the library with local visibility, resolves `__isoc23_strtol`, parses
  `0b101010!` as 42, checks the end pointer and closes the handle.

Run the [example](../examples/ftlc_dlopen.nelua) again with
`build/ftlc/dlopen ./build/libnelibc-int.so`. Use a trusted path.
The smoke checks the ELF interpreter and exported parser before running.
The shared object uses glibc's errno. Keep ownership of allocations and
runtime state on the side that created them.

FTLC 0.6.2 rejects both `-shared` and a direct `.so` link input.
This example loads the integer module only. The regular FTLC archive and
the static checks below remain independent of the loader.

## Build and check

Install Nelua, FTLC, Make, Python 3 and GNU binutils. With `nelua` and
`ftlc` on your path, run these commands from the Nelibc checkout.

```sh
make dogfood-ftlc
make smoke-ftlc
```

The first target builds `build/libnelibc-ftlc.a`. It links and runs a C
program twice, from source and from a separately compiled object. It
checks for a static executable, inspects FTLC's decoded program and
verifies that `strtok` advances Nelibc's thread-local cursor. The smoke
also checks memory operations at guard pages and runs the comparison
consumer's correctness checks.

To build only the archive, use `make lib-ftlc`. You can set
`FTLC=/path/to/ftlc` and `NELUA=/path/to/nelua`. Use a fresh `OUT`
directory when changing toolchains or flags.

## Link a C program

Save this as `app.c`. Use FTLC's own headers and driver for the entire
build. Each member in the archive contains an FTLC translation unit.
GCC and Zig cannot link it as an ordinary native object.

```c
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    char *end;
    long count = strtol("42 requests", &end, 10);
    printf("%ld%s\n", count, end);
    return count != 42;
}
```

```sh
ftlc app.c build/libnelibc-ftlc.a -o app
./app

ftlc -c app.c -o app.o
ftlc app.o -Lbuild -lnelibc-ftlc -o app
./app
```

Both programs print `42 requests`.

FTLC records source paths in its objects, and Nelua puts the compiler
command and its hash in a comment in the generated C. Changing the build
directory or compiler path can change the archive checksum even when the
final executable is identical. You can move the archive and link it
without the original build directory.

## Call Nelibc from Nelua

Use `--cc ftlc` to choose the C compiler. Pass the archive separately
to link Nelibc. The explicit `nelibc_strcasecmp` symbol makes the
dependency easy to check. The example prints zero because the strings
are equal when case is ignored.

```sh
make lib-ftlc
cat > example.nelua <<'EOF'
local function nelibc_strcasecmp(a: cstring, b: cstring): cint <cimport> end
print(nelibc_strcasecmp('NElibc', 'nelibc'))
EOF
nelua -r --cc ftlc --ldflags=build/libnelibc-ftlc.a -o example example.nelua
./example
```

## Older CPUs

The default FTLC runtime checks for AVX2 on startup. Set the baseline
on **both** the library and the consumer. Reusing objects built for
Haswell can leave the AVX2 requirement in place.

```sh
make smoke-ftlc OUT=build/x86 FTLCFLAGS="-O3 -march=x86-64"
ftlc -march=x86-64 app.c build/x86/libnelibc-ftlc.a -o app
./app
```

The baseline build passed under QEMU's Nehalem CPU model. The FTLC target
omits AVX-512. With FTLC 0.6.2 the Makefile compiles
[the x86-64 routines](../src/memory_x86_64.S) as a separate archive
member. The archive reader checks the assembly source and a vector symbol
before excluding this member from the public Nelua export count.

FTLC 0.4.26 cannot resolve a separate assembly member when the caller
is already a `.o` file. For the 0.4 series the build selects the portable
Nelua memory and string paths instead. Earlier measurements that embedded
the assembly in a generated C unit describe the older build. When changing
compiler versions use a new `OUT` directory to avoid reusing objects.

Keep the same flags when you run the benchmarks. This command builds
both the FTLC-only program and the Nelibc program for baseline x86-64.

```sh
make shootout-ftlc OUT=build/x86 FTLCFLAGS="-O3 -march=x86-64"
```

## Coverage

The [measured archive](https://nelua.tech/assets/ftlc-20270102/coverage.json)
supplied 145 of the 1,502 names in the musl 1.2.5 reference list. The
[reader](../benchmarks/comparison/ftlc.py) checks both a `NELUA_CEXPORT`
declaration in the embedded C and a matching definition in the same
FTLC version 1 unit. A name outside the archive can still come from FTLC.
This count excludes FTLC's runtime and says nothing about test outcomes.

The adapter uses C-locale byte collation, a decimal point and FTLC's
`errno`. Nelibc's real and complex math modules are excluded. FTLC 0.4.26
rejected the `long double` argument in the assembly interface for
`nelibc_sqrtl_hw`. The consumer's sine and square-root calls use FTLC.

## Runtime measurements

```sh
make shootout-ftlc
```

The integer suite checks six parsers on mixed inputs and saves
`build/int-shootout-ftlc.csv`. The comparison suite runs 57 cases with
and without the archive. Its raw pairs, summaries, checks and archive
census go in `build/ftlc/comparison/`. Set `FTLC_BENCH_CPU` to pin the
two suites to another allowed CPU. FTLC keeps its builtins enabled, so
the results apply to the two complete programs.

On January 2, 2027, both FTLC builds passed 290 of 343 libc-test cases
on bak. Every case that passed on the reference also passed with the
archive. See the [test outcomes](https://nelua.tech/assets/ftlc-20270102/conformance.json)
and [paired measurements](https://nelua.tech/nelibc/#ftlc).

## Compiler builds

The [build comparison](https://nelua.tech/nelibc/#ftlc)
measures how long it takes to compile and link the same C program with
six prebuilt archives. The [reproduction commands](../benchmarks/comparison/README.md#ftlc-and-compiler-builds)
also cover the paired libc-test run and checking the archive without
collecting timings. The [December 27 measurements](../benchmarks/results/2026-12-27-ftlc/README.md#compiler-builds)
remain available for comparison.
