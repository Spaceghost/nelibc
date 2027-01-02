# Where the implementation lives

Nelibc implements a C library in [Nelua](https://github.com/Spaceghost/nelua).
Some runtime code still lives in C and assembly. The
[review register](../tools/native-sources.tsv) gives each file a role and
records the exact version reviewed.

## Follow a call

| A C program calls | The Nelua implementation | What crosses the boundary |
| --- | --- | --- |
| `strtol` | [Integer conversion](../src/stdlib_int.nelua) | A pointer into the caller's string and a C `long` |
| `snprintf` | [Formatting](../src/stdio.nelua) and [floating-point fields](../src/long_double.nelua) | The compiler's variadic argument cursor |
| `popen` | [Process streams](../src/popen.nelua) and [spawn](../src/spawn_standalone.nelua) | Pipe descriptors, file actions and the child pid |
| `memchr` | [Memory search](../src/memory.nelua) | Some x86-64 paths use [vector instructions](../src/memory_x86_64.S) |

The Nelua compiler emits C during a build. A `cimport` gives Nelua a name
and a calling convention for a symbol. The symbol can come from another
Nelua module, the platform, the compiler or the host libc. Each build
profile selects which objects to link. The generated-C host snapshot
lets a consumer build without installing Nelua.

## What the inventory counts

Run `make source-check` to see file and physical line counts and exercise
the checks. For every file and its classification, run
`python3 -B tools/runtime_sources.py --json`.

- **Runtime** covers the complete `src/` tree across all architectures
  and profiles, including private headers. A single executable uses a
  subset. Lines include comments and blank lines. These numbers say
  nothing about API coverage or how much time a program spends in a file.
- **Public headers** in `include/` describe the ABI a C compiler sees.
  The register includes headers with inline helpers such as IPv6 predicates.
- **Consumers** in `tools/`, `examples/` and `benchmarks/` exercise C
  calling conventions, compare results and measure performance. Build
  tools, benchmark reports and compiler output are outside the runtime
  counts.

## Reviewing changes

Write new library behavior in Nelua. For an existing exception, inspect
the actual change and its callers. If it still needs native code, update
the matching SHA-256 in the register with `sha256sum path/to/file` and
keep the reason current. Remove the entry when the file goes away. The
`pending` category identifies ordinary implementation work still in C.

The check runs in the smoke matrix and Fedora CI. It rejects unlisted
native files, unreviewed changes, stale entries, source symlinks, unexpected
build artifacts in Git and direct C emission in runtime modules. It also
checks the small set of allowed compiler directives and literal includes.
This is a source review aid. It cannot prove what arbitrary metaprogramming,
external headers or a compiler will emit. The link, symbol and behavior
tests cover those boundaries separately.
