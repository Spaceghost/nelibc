# Nelibc quickstart

Nelibc replaces selected C library functions with implementations compiled
from Nelua. The default x86-64 build links the rest from
[Cosmopolitan](cosmopolitan.md). The other hybrid builds use glibc, musl
or [FTLC's bundled runtime](ftlc.md).
Standalone Linux uses Nelibc's own headers and startup code. It covers
x86-64 and parts of AArch64, with a [smaller ARMv7 subset](linux-armv7.md).

## Requirements

- Nelua. The [December 31 gate](integration-gate-20261231.md) uses
  [Spaceghost's fork](https://github.com/Spaceghost/nelua).
- Cosmopolitan's `x86_64-unknown-cosmo-cc` wrapper for the default build
- Zig for the Zig profiles and final linking of TinyCC objects
- GCC for the GCC comparison profile
- FTLC for the optional x86-64 Linux profile, plus Python 3 and GNU binutils
- TinyCC and its `libtcc1.a` for the TinyCC profile; the profile needs the
  current mob branch (0.9.28 development). The 0.9.27 release packaged by
  Debian 12 lacks `__thread` and rejects `INFINITY`/`NAN` in static
  initializers, so it cannot build the profile.

The 2026-11-17 integration run pins mob commit
`32d1c0a5614b9979768b3711726db3d601750ed3` with the
[x87 argument-pop fix and regression](../tools/toolchains/README.md).
Use that compiler's matching `libtcc1.a`; the unpatched snapshot raises
spurious floating-point exceptions when passing long-double arguments.

Zig builds default to `-mcpu=x86_64`, so binaries run on baseline x86-64
machines. Override this with `make ZIGFLAGS='-mcpu=x86_64_v3'` when you
intentionally want a newer CPU baseline.

## Build with FTLC

On x86-64 Linux with Nelua and FTLC on your path, run the following from
the repository root. FTLC 0.4.26 targets Haswell by default.

```sh
make dogfood-ftlc
make smoke-ftlc
```

This profile builds a static executable with Nelibc's memory, string,
character, numeric and address routines. FTLC supplies the remaining
runtime. See [the FTLC guide](ftlc.md) for older CPUs, link commands,
the functions included and the measured tradeoffs.

## Build and run a real C consumer

From the repository root:

```sh
make dogfood-zig
```

This builds `build/libnelibc-zig.a`, compiles
[`examples/incremental.c`](../examples/incremental.c) with `zig cc`, runs it,
and checks that the executable contains Nelibc's `memcpy`, `strlen`, `strchr`,
and `strtol` symbols. Expected output:

```text
Nelua allocator + memory/string/strtol/math: nelua-libc:42 -> 42 (13 bytes, sqrt=9 cbrt=3 cbrtf=-0.5 fmod=-1 remainder=-1 min=2 max=5 fdim=5 fdimf=5 modf=9.0+0.5 frexp=0.5*2^4 ldexp=12 scalbnf=-12 scalbln=12 rint=2 rintf=2 nearbyint=-2 nearbyintf=-2 exp=2.71828183 expf=2.71828175 expm1=0.648721271 log=0.693147181 logf=0.693147182 log1p=0.405465108 log2=3 log10=2 exp10=100 pow=1024 powf=1024 hypot=5 hypotf=5 sin=0.841470985 cos=0.540302306 sinf=0.841470957 cosf=0.540302277 tan=1.55740772 tanf=1.55740774 sinh=1.17520119 sinhf=1.17520118 cosh=1.54308063 coshf=1.54308069 tanh=0.761594156 tanhf=0.761594176 asinh=0.881373587 asinhf=0.881373584 acosh=1.3169579 acoshf=1.31695795 atanh=0.549306144 atanhf=0.549306154 atan=0.785398163 atanf=0.785398185 atan2=2.35619449 atan2f=2.3561945 nextafter=1.0000000000000002 nexttoward=1.0000000000000002 nexttowardf=1.00000012 ilogb=3 logb=3)
```

The example allocates through `nelibc_malloc` and uses standard memory, string,
integer conversion, and math functions, including long-double `hypotl`, `nextafterl`,
`atan2l`, `asinl`, `logl`, `log1pl`, `expl`, `exp2l`, `expm1l`, `sinl`, `cosl`,
`tanl`, `tanhl`, `sinhl`, `coshl`, `asinhl`, `acoshl`, `atanhl`, `powl`,
`fminl`, `fmaxl`, `fdiml`, and `cbrtl`, plus
long-double scaling and rounding. It also uses GNU's
`exp10` extension from the archive, and prints through the host's `printf`.
This is the incremental replacement model: each archive
contributes the symbols it owns; the host runtime supplies the rest.

The archive also exports the six `<inttypes.h>` helpers `imaxabs`, `imaxdiv`,
`strtoimax`, `strtoumax`, `wcstoimax`, and `wcstoumax`, plus locale-specific
`strtof_l`, `strtod_l`, and `strtold_l` conversions. GNU builds also provide
`strtol_l`, `strtoul_l`, `strtoll_l`, `strtoull_l`, and their wide-character
counterparts. All profiles now export Nelua implementations of `wcstof`,
`wcstod`, and `wcstold`, including wide end-pointer reporting. GNU builds also
export the narrow byte classification and case
conversion `_l` functions (`isalnum_l` through `toupper_l`). In the current
locale data, byte results are shared by `C` and `C.UTF-8`; locale-sensitive
wide-character operations use the selected locale's Unicode data in standalone
mode. Standalone archives provide `wcscoll`, `wcscoll_l`, `wcsxfrm`, and
`wcsxfrm_l` with code-point ordering in `C`/`C.UTF-8` and limited German
ordering in `de_DE.UTF-8` locale handles. German weights cover ASCII, Latin-1,
and precomposed Latin Extended-A accents, including umlauts and sharp-s, using
base-letter, accent, and case levels. Generated Unicode 16.0 data covers 934
nonzero-class combining marks with one or two canonical components, plus 58
CCC-zero source marks that decompose into two or three components. Combining
marks are ordered by canonical combining class, preserving input order within
each class. Consumer checks cover wide and narrow comparisons and transform
keys for all 58 source-mark decompositions. They also exercise all 55 Unicode
16.0 combining classes across 1,485 pairwise reorderings. Full Unicode collation
remains unsupported.
These weights also apply to narrow `strcoll`/`strxfrm` when that thread locale
is selected.
Hybrid links use the host libc implementations.

Standalone stdio also provides `fwide`, `fgetwc`, `fputwc`, `fgetws`, `fputws`,
their unlocked variants, `getwc`/`putwc` aliases, and `ungetwc`. Streams track
wide orientation and UTF-8 conversion state. Standalone `swprintf` and
`vswprintf` handle wide literals and strings, integer and double conversions,
wide `%s`/`%c`, `%n`, bounded output, and `%La`/`%Le`/`%Lf`/`%Lg` of long doubles
(exact, from the x87 bits).
Standalone `fwprintf`/`vfwprintf` and `wprintf`/`vwprintf` use the same
formatter and wide stream conversion state. Hybrid builds use the selected
host libc's wide formatted I/O.
Standalone `open_wmemstream` grows and publishes a wide-character buffer on
flush and close; the caller owns the final buffer. Hybrid builds delegate it
to the host libc.
Standalone `<stdio_ext.h>` exposes buffer sizes, direction, pending output
and readable byte spans. Hold `flockfile` across `__freadptr` and
`__freadptrinc` on a shared stream. Advance only by the reported span.
`__freadahead` counts all unread bytes including pushback. Wide-oriented
streams expose no byte spans. `__fpurge` discards buffered data without
seeking or clearing error indicators. Memory streams write directly into
their backing store, so purging cannot undo those writes.

`fflush(NULL)` flushes output streams. `_flushlbf` limits that operation to
line-buffered output. Set `__fsetlocking(stream, FSETLOCKING_BYCALLER)`
under exclusive access to disable implicit locking on one stream.
Explicit `flockfile`, `ftrylockfile` and `funlockfile` remain available.
Run `make smoke-stdio-ext smoke-stdio-unlocked` for the buffer and locking
checks. Hybrid builds use the selected host's `<stdio_ext.h>`.

To link your own program against the default glibc hybrid archive:

```sh
make lib-zig
zig cc -Iinclude -fno-builtin your_program.c build/libnelibc-zig.a -o your_program
./your_program
```

Use `-fno-builtin` so compiler-generated builtin calls do not bypass the
library symbols being evaluated. `nelibc_malloc` and related prefixed calls
are declared in `include/nelibc_alloc.h` and avoid changing the host allocator
for unrelated host-owned objects.

### Find source files without starting a shell

Use `glob` when you know the pattern. Use `nftw` when you want to
inspect every entry, including files in subdirectories. Save this as
`sources.c` in the repository root. It counts matches directly under
`src`, then counts regular Nelua files in the entire tree.
`FTW_PHYS` leaves symbolic links alone. The walk uses at most two
open directory descriptors.

```c
#define _XOPEN_SOURCE 700
#include <ftw.h>
#include <glob.h>
#include <stdio.h>
#include <string.h>

static size_t modules;

static int count(const char *path, const struct stat *st, int kind,
                 struct FTW *position)
{
    if (kind == FTW_NS || kind == FTW_DNR) return 1;
    if (kind == FTW_F && S_ISREG(st->st_mode)) {
        const char *suffix = strrchr(path + position->base, '.');
        if (suffix && !strcmp(suffix, ".nelua")) ++modules;
    }
    return 0;
}

int main(void)
{
    glob_t names = {0};
    int status = glob("src/*.nelua", GLOB_ERR, NULL, &names);
    size_t direct = names.gl_pathc;
    globfree(&names);
    if (status && status != GLOB_NOMATCH) return 1;
    if (nftw("src", count, 2, FTW_PHYS)) return 1;
    printf("%zu direct matches, %zu regular files in the tree\n", direct, modules);
    return 0;
}
```

Build this example on Linux x86-64 with the standalone GCC archive.

```sh
make lib-standalone-gcc
gcc -O2 -DNELIBC_STANDALONE -Iinclude -ffreestanding -fno-builtin \
  -fno-stack-protector -fno-pie -nostdlib -static -no-pie -Wl,-e,_start \
  sources.c build/libnelibc-standalone-gcc.a -o build/sources
./build/sources
```

Call `globfree` even if a read error interrupted the search. The result
can contain partial matches. See [tree walks and glob flags](implementation-catalog.md#pathname-expansion-and-tree-walks)
for the descriptor and working-directory rules.

### Send a queued signal with a value

A single-threaded program can block a realtime signal, send a value to
itself, then receive the value synchronously. Save this as `queued.c` and
use the same link command with `queued.c` and `build/queued`. A zero
timeout makes the example fail promptly if no signal is pending.

```c
#define _POSIX_C_SOURCE 200809L
#include <signal.h>
#include <stdio.h>
#include <time.h>
#include <unistd.h>

int main(void)
{
    int signo = SIGRTMIN;
    sigset_t chosen, previous;
    siginfo_t info;
    struct timespec poll = {0, 0};
    union sigval value = {.sival_int = 42};
    if (sigemptyset(&chosen) || sigaddset(&chosen, signo) ||
        sigprocmask(SIG_BLOCK, &chosen, &previous)) return 1;
    int ok = !sigqueue(getpid(), signo, value) &&
             sigtimedwait(&chosen, &info, &poll) == signo &&
             info.si_code == SI_QUEUE && info.si_value.sival_int == 42;
    if (sigprocmask(SIG_SETMASK, &previous, NULL) || !ok) return 1;
    printf("Received %d\n", info.si_value.sival_int);
    return 0;
}
```

In a multithreaded program, arrange for every thread to block the signal
before using a dedicated waiter. See [signal delivery](implementation-catalog.md#signal-delivery)
for the Linux profiles and the callback-based host limitation.

### Print a message in another language

[report.c](../examples/report.c) prints a warning on standard error. Run it
once with the built-in English message and once with a German translation.
Use Linux x86-64 with Nelua and GCC. Only the second run needs a catalog,
which you can make with GNU `gencat`.

```sh
make lib-standalone-gcc
gcc -O2 -DNELIBC_STANDALONE -Iinclude -ffreestanding -fno-builtin \
  -fno-stack-protector -fno-pie -nostdlib -static -no-pie \
  -Wl,-e,_start,-z,noexecstack examples/report.c \
  build/libnelibc-standalone-gcc.a -o build/report
./build/report
printf '1 Keine Eingabedateien\n' | gencat --new build/de.cat -
./build/report ./build/de.cat
```

Both commands exit successfully. The output is

```text
report: No input files
report: Keine Eingabedateien
```

`catopen` opens the file named on the command line. `catgets` looks up
message 1 in the default set. It returns the English fallback if the
catalog couldn't be opened or the message is missing. `warnx("%s", text)`
adds the program name and a newline, treating the translation as plain
text. Print or copy the message before calling `catclose`.

For file errors, use `warn("open %s", path)` to include the reason from
`errno`, or `err(1, "open %s", path)` to exit after printing it. See
[diagnostics and message catalogs](implementation-catalog.md#diagnostics-and-message-catalogs)
for system logging, catalog lookup by name and the supported file format.

### Print a receipt in two languages

Use one static Linux x86-64 executable to print a price. The same amount
appears as `Total 1234.50` in the C locale and `Summe 1.234,50 €` in German.
The [example](../examples/receipt.c) needs Nelua and GCC to build. GNU
`gencat` creates the German translation. The standalone runtime supplies
the currency and number conventions.

```sh
make lib-standalone-gcc
gcc -O2 -DNELIBC_STANDALONE -Iinclude -ffreestanding -fno-builtin \
    -fno-stack-protector -fno-pie -nostdlib -static -no-pie \
    -Wl,-e,_start,-z,noexecstack examples/receipt.c \
    build/libnelibc-standalone-gcc.a -o build/receipt
printf '1 Summe\n' | gencat --new build/de_DE.UTF-8.cat -
LC_ALL=C NLSPATH='./build/%L.cat' ./build/receipt
LC_ALL=de_DE.UTF-8 NLSPATH='./build/%L.cat' ./build/receipt
```

`newlocale` asks for just two categories. `strfmon_l` uses `LC_MONETARY`
to format the amount. `uselocale` selects the language for the calling
thread, so `catopen("receipt", NL_CAT_LOCALE)` can use `LC_MESSAGES` to
replace `%L` in the search path. Missing translations fall back to
`Total`. You can also choose the language and the number format separately.

```sh
env -u LC_ALL LC_MESSAGES=de_DE.UTF-8 LC_MONETARY=C \
    NLSPATH='./build/%L.cat' ./build/receipt
# Summe 1234.50
```

`%n` uses the local symbol and `%i` uses the international code. Check for
a negative return before printing the buffer. `E2BIG` means the formatted
bytes and their terminating NUL would not fit. A euro sign takes three
UTF-8 bytes. See [supported locales and formats](implementation-catalog.md#monetary-formatting).

### Start a child with `posix_spawnp`

The standalone Nelibc implementation supports direct execution and PATH search.
It reports child exec failures synchronously as the returned error number.
Standalone file-action lists support `addclose`, `adddup2`, `addopen`,
`addchdir_np`, and `addfchdir_np` in registration order. Hybrid archives leave
spawn APIs to the host libc, preserving glibc/musl's native spawn-attribute
ABI; check the returned error number rather than assuming a particular `errno`
behavior.

Standalone `posix_spawnattr_t` supports flags, process groups, signal masks and
defaults, scheduler policy/parameters, and the `RESETIDS` operation. Set the
attribute flags to select which stored values apply to the child. Attribute
setup failures are returned synchronously just like file-action and exec
failures.

```c
#include <spawn.h>
#include <sys/wait.h>

extern char **environ;

int main(void) {
  char *arguments[] = {"true", 0};
  pid_t child;
  int error = posix_spawnp(&child, "true", 0, 0, arguments, environ);
  if (error != 0) return error;
  int status;
  if (waitpid(child, &status, 0) != child) return 1;
  return !WIFEXITED(status) || WEXITSTATUS(status) != 0;
}
```

The standalone smoke covers direct execution, PATH search, close/dup2/open and
chdir/fchdir actions, action ordering, process-group and signal attributes,
scheduler and reset-ID attributes, and synchronous setup/exec errors with
Zig, GCC, and TinyCC builds. It also launches direct and PATH-searching spawns
concurrently from four Nelibc worker threads; the spawn smoke passed five
repeat runs per compiler profile. Signal checks verify parent/child signal-state
isolation. A pending deferred cancellation remains pending through spawn and
is acted on at a following `pthread_testcancel` call. Another smoke interrupts
the parent's error-pipe read with `SIGUSR2` and verifies spawn completes after
the child is released from a FIFO open, with the caller's `errno` preserved.
`make spawn-smoke-resetids-userns` additionally checks a real/effective UID
mismatch in a rootless user namespace; it skips when subordinate ID mapping or
user namespaces are unavailable. The standalone spawn matrix includes this
check.

Run the shared-behavior hybrid smoke against host `posix_spawn` with:

```sh
make spawn-hybrid-smoke-matrix
```

It links each hybrid archive and exercises PATH search, an open file action,
working-directory changes, and synchronous child setup errors on Zig/glibc,
GCC/glibc, Zig/musl, and TinyCC/glibc. It avoids standalone validation details
that differ between host libcs.

### Use C11 threads

Standalone x86-64 and AArch64 provide `<threads.h>` over the existing
pthread runtime. A C11 start function takes a `void *` and returns an
`int`. `thrd_join` also returns values passed to `thrd_exit` through its
result pointer. Mutexes, conditions, once flags and thread-specific storage
share the underlying pthread implementation. Use C11 result codes such
as `thrd_busy` and `thrd_timedout`. Hybrid programs use the host's C11 API.

Run `make smoke-threads` on x86-64 or `make smoke-threads-aarch64-gcc`
on AArch64. Both cover timed waits, signal interruption, recursive locks,
thread identity, detachment and destructor iteration. `make threads-shootout`
measures uncontended lock pairs, completed once flags, key reads and
create/join cycles on x86-64.

### Convert UTF-8 in standalone programs

With `setlocale(LC_CTYPE, "C.UTF-8")` and a zeroed `mbstate_t`, use
`mbrtoc32` and `c32rtomb` from `<uchar.h>` for Unicode scalar values.
For UTF-16, `mbrtoc16` returns the high surrogate first. The next call
writes the low surrogate and returns `(size_t)-3` without consuming input.
`c16rtomb` returns zero after a high surrogate and writes the bytes when
the matching low surrogate arrives. A null state selects a separate
thread-local state for each function.

`make smoke-uchar` checks split input, invalid sequences and all 1,048,576
surrogate pairs on the three x86-64 standalone profiles. Use
`make smoke-uchar-aarch64-gcc` on AArch64.

### Flush output and finish a process

For a temporary update stream, `tmpfile` first requests an unnamed Linux
file in `/tmp`. The fallback creates a private file exclusively and removes
its directory entry. Both paths set close-on-exec. `make smoke-tmpfile`
also tests error handling on the standalone profiles.

Standalone `exit` runs `atexit` callbacks, static destructors and the stdio
flush. `quick_exit` runs only `at_quick_exit` callbacks. `_Exit` skips
both lists. Each list holds 32 callbacks in reverse registration order.
`make smoke-quick-exit` checks output, exit status and registration from
multiple threads.

### Run a child on a pseudo-terminal

Use `openpty` or `forkpty` from `<pty.h>` on Linux. In the parent, `forkpty`
returns the child PID and writes the master descriptor. The child returns
zero with the slave as its controlling terminal on descriptors 0, 1 and 2.
Nelibc waits for child setup before returning success. Setup failure returns
`-1` in the parent with the failing `errno`, without publishing a master or
slave name. Hybrid profiles call the host's `fork` and run its atfork handlers.

`login_tty` from `<utmp.h>` attaches an existing slave to a session.
Standalone `<utmp.h>` provides this helper only. `ttyname` returns a path
in static storage. Use `ttyname_r` for caller-owned storage. Both rely on
`/proc/self/fd` and verify that the path names the open terminal.

Run `make smoke-pty-session pty-helper-diff pty-bridge-diff` for session
setup, failure cleanup and host comparisons. `make extension-shootout`
measures `ttyname` and a `forkpty` cycle including child checks and reaping.

### Resolve a hostname with standalone Nelibc

`make smoke-socket` runs the same TCP and UDP loopback consumer on the
seven x86-64 profiles. It checks urgent data with `sockatmark`, both
`accept` variants, socket options and message batches. Use
`make smoke-socket-aarch64-gcc` or `make smoke-standalone-armv7-gcc` for
the corresponding static ARM binaries.

Use `getaddrinfo`, `freeaddrinfo`, `getnameinfo`, and `gai_strerror` from `<netdb.h>`.
Standalone builds handle numeric IPv4 and IPv6 addresses, consult
`/etc/hosts` and `/etc/services`, and use the servers and search domains in
`/etc/resolv.conf` for DNS A and AAAA queries. DNS aliases are followed and
truncated UDP responses are retried over TCP. Reverse lookups use hosts-file
entries or DNS PTR records. `AI_ADDRCONFIG` filters queries and results using
non-loopback addresses from an interface snapshot. On an IPv4-only machine
`AF_INET6` with `AI_V4MAPPED` can still return mapped IPv4 addresses.
A loopback-only snapshot yields `EAI_NONAME`. Use `NI_NUMERICSCOPE` to keep
the interface index numeric in a scoped IPv6 result.

`gethostbyname`, `gethostbyname2` and `gethostbyaddr` use the same hosts
file and DNS paths. The first matching hosts record for the requested
address family supplies the canonical name and aliases. Forward lookup
can return up to 48 matching addresses. The legacy error code `h_errno`
is thread-local.

Use `getservbyname` and `getservbyport` for `/etc/services`, `getprotobyname`
and `getprotobynumber` for `/etc/protocols`, and `getnetbyname` and
`getnetbyaddr` for IPv4 networks in `/etc/networks`. Ports are in network
byte order. Network numbers are in host byte order. Each database has its
own process-wide cursor. For example, `setservent` rewinds the services
cursor, `getservent` reads one record and `endservent` closes it. File
records must fit a 1024-byte buffer including the newline and terminator.
`gethostent` enumerates only `/etc/hosts`.

Non-reentrant calls overwrite a static record for that database. The `_r`
forms copy the result into caller storage and return `ENOENT` for a missing
record. After `ERANGE`, retry the enumeration with a larger buffer to read
the same record. Hybrid builds use the host's resolver and network databases.

Run the smoke tests with:

```sh
make smoke-netdb-standalone-gcc smoke-netdb-standalone-zig smoke-netdb-standalone-tcc
```

The tests use an unprivileged loopback DNS server and temporary configuration
files. They cover numeric and file-based results, DNS search and aliases,
TCP fallback, malformed and mismatched replies, concurrent queries, service
aliases and simulated IPv4-only, IPv6-only, dual-stack and loopback hosts.

The x86-64 glibc, musl and standalone builds support interface lookup with
`if_nametoindex` and `if_indextoname`, enumerate interfaces with
`if_nameindex` and `if_freenameindex`, and take interface address snapshots
with `getifaddrs` and `freeifaddrs`. IPv6 literals can use an interface name
as the scope, such as `fe80::1%eth0`. The same smoke checks loopback interface
names, flags, addresses, and netmasks for standalone builds. Hybrid builds
compare normalized snapshots with glibc and musl through `make ifaddrs-diff`.

### Read an existing DNS reply

Use `<arpa/nameser.h>` to inspect a DNS packet without sending a query.
The handle and the record data point into the original packet. Keep those
bytes alive and unchanged until the last use of `ns_rr_rdata`.

```c
#include <arpa/nameser.h>

int first_address(const unsigned char *packet, int length, unsigned char out[4])
{
  ns_msg message;
  ns_rr record;
  if (ns_initparse(packet, length, &message) < 0) return -1;
  for (int i = 0; i < ns_msg_count(message, ns_s_an); ++i) {
    if (ns_parserr(&message, ns_s_an, -1, &record) < 0) return -1;
    if (ns_rr_class(record) == ns_c_in && ns_rr_type(record) == ns_t_a &&
        ns_rr_rdlen(record) == 4) {
      for (int j = 0; j < 4; ++j) out[j] = ns_rr_rdata(record)[j];
      return 1;
    }
  }
  return 0;
}
```

`ns_initparse` checks section sizes. `ns_parserr` follows compression
pointers when reading a record. Use an explicit record index to seek
within a section, or `-1` to read its next record. Use `ns_name_uncompress`
for compressed names inside record data.

`<resolv.h>` supplies `dn_comp`, `dn_expand` and `dn_skipname`. For
[DNS compression](https://www.rfc-editor.org/rfc/rfc1035#section-4.1.4)
initialize the pointer list with the message base followed by a null
pointer. Pass its one-past-the-end address as the final argument to
[`dn_comp`](https://man7.org/linux/man-pages/man3/resolver.3.html).
Pass two null pointers for an uncompressed name. Glibc builds escape
special bytes and match suffixes ignoring ASCII case. Static musl and
standalone use literal bytes and preserve case when matching suffixes.

`make smoke-dns-name smoke-dns-packet smoke-dns-reference` checks local
fixtures with all seven x86-64 archives and three host builds.
`make dns-packet-shootout` times the same reply. These functions also
work with the ARMv7 and AArch64 standalone subsets.

### Compare batched UDP on loopback

Run `make shootout-socket-batch` for interleaved glibc and standalone Nelibc
samples with 1, 8, and 32 datagrams per syscall batch. The benchmark checks
message counts, lengths, and payloads and writes the raw samples under
`build/`. Set `SOCKET_BENCH_CPU` to a CPU number to run every sample on the
same logical CPU.

Standalone builds expose `<dlfcn.h>` so libraries can probe optional loader
features. Loader operations report a thread-local error in statically linked
Nelibc executables. Hybrid builds use the host loader.

### Use POSIX message queues

The archive includes `mqueue.h` functions for opening, sending, receiving,
configuring, and removing POSIX message queues. This small consumer links them
from the Nelibc archive:

```c
#define _GNU_SOURCE
#include <fcntl.h>
#include <mqueue.h>
#include <stdio.h>
#include <unistd.h>

int main(void) {
  char name[64];
  snprintf(name, sizeof name, "/nelibc-example-%ld", (long)getpid());
  struct mq_attr attr = { .mq_maxmsg = 4, .mq_msgsize = 128 };
  mqd_t queue = mq_open(name, O_CREAT | O_EXCL | O_RDWR, 0600, &attr);
  if (queue == (mqd_t)-1) return 1;

  const char message[] = "hello";
  if (mq_send(queue, message, sizeof message, 0) != 0) return 2;
  char buffer[128];
  ssize_t size = mq_receive(queue, buffer, sizeof buffer, NULL);
  if (size < 0) return 3;
  printf("received %.*s\n", (int)size, buffer);

  if (mq_close(queue) != 0) return 4;
  return mq_unlink(name) != 0;
}
```

Save it as `mq_example.c`, then run:

```sh
make lib-zig
zig cc -Iinclude -fno-builtin -pthread mq_example.c build/libnelibc-zig.a -o mq_example
./mq_example
```

The smoke test also covers timed waits, cancellation, queue attributes, and
`SIGEV_NONE`, `SIGEV_SIGNAL`, and `SIGEV_THREAD` notifications. Thread
notifications run the requested callback with the supplied `sigval` after a
message arrives.

The archive also provides the legacy aligned-allocation API through
`<malloc.h>`. For example, `memalign(128, 257)` returns storage aligned to
128 bytes; release it with `free`. Alignments must be powers of two. Values
smaller than pointer alignment are rounded up:

```c
#include <malloc.h>
#include <stdlib.h>

void *buffer = memalign(128, 257);
if (buffer == NULL) {
  /* handle allocation failure */
}
free(buffer);
```

### Try an existing application

For a larger check, the Spinel C compiler can itself link against Nelibc, then
compile a generated Ruby client against the same hybrid archive. This requires
a local Spinel checkout with its Prism dependency available:

```sh
NELIBC_DIR=/path/to/nelibc
SPINEL_DIR=/path/to/spinel
make -C "$NELIBC_DIR" lib-zig
NO_CCACHE=1 make -B -C "$SPINEL_DIR" bin/spinel CC='zig cc' \
  LDFLAGS="-Wl,-u,memcpy $NELIBC_DIR/build/libnelibc-zig.a -lcrypt"
"$SPINEL_DIR/bin/spinel" --cc='zig cc -Wl,-u,memcpy' \
  --link "$NELIBC_DIR/build/libnelibc-zig.a" \
  -e 'values = [3, 1, 4, 1, 5]; puts values.join(","); puts values.sort.join(",")' \
  -o /tmp/nelibc-spinel-client
/tmp/nelibc-spinel-client
nm --defined-only /tmp/nelibc-spinel-client | grep -E ' (memcpy|strlen|strtol)$'
```

Expected program output is `3,1,4,1,5` followed by `1,1,3,4,5`. The executable
retains Nelibc's `memcpy`, `strlen`, and `strtol`; glibc supplies the rest.
This is hybrid dogfooding, not a standalone-libc test.

Run the same generated client as a static musl executable with:

```sh
make dogfood-spinel-musl SPINEL_DIR=/path/to/spinel-checkout
```

This rebuilds Spinel's compiler with the glibc hybrid archive, builds a musl
version of its C runtime in a temporary directory, and links the generated
client against Nelibc's Zig/musl archive. The temporary runtime supplies
musl-compatible replacements for Spinel's optional backtrace hooks. It refreshes
Spinel's normal build outputs but does not change its tracked source files.

Compile the generated client with TinyCC and link it with Nelibc's TinyCC
archive using Zig cc:

```sh
make dogfood-spinel-tcc \
  SPINEL_DIR=/path/to/spinel-checkout \
  TCC=/path/to/tcc \
  TCC_LIBTCC1=/path/to/libtcc1.a
```

TinyCC compiles the generated C and Zig cc links its object with the TinyCC
runtime archive, Spinel runtime, and Nelibc hybrid archive. The target checks
that the executable runs and contains Nelibc's `memcpy`, `strlen`, and `strtol`.

Run both the static-musl and TinyCC application checks sequentially with:

```sh
make dogfood-spinel-matrix \
  SPINEL_DIR=/path/to/spinel-checkout \
  TCC=/path/to/tcc \
  TCC_LIBTCC1=/path/to/libtcc1.a
```

The current Nelua math slice exports binary32 and binary64 forms of `fabs`,
`copysign`, `trunc`, `floor`, `ceil`, `round`, `rint`, `finite`, `finitef`, `nan`, `nanf`, `lrint`, `lrintf`, `llrint`, `llrintf`, `lround`, `lroundf`, `llround`, `llroundf`, `nearbyint`, `exp`,
`log`, `log1p`, `log2`, `log10`, `exp2`, `exp10`, `pow10`, `pow10f`, `expm1`, `sin`, `cos`, `tan`, `sinh`, `cosh`, `tanh`, `hypot`, `sqrt`, `fmod`,
`remainder`, `drem`, `dremf`, `remquo`, `remquof`, `fmin`, `fmax`, `fdim`, `fma`, `fmaf`, `erf`, `erff`, `erfc`, `erfcf`, `tgamma`, `tgammaf`, `lgamma`, `lgammaf`, `lgamma_r`, `lgammaf_r`, `jn`, `jnf`, `yn`, `ynf`, `j0`, `j0f`, `j1`, `j1f`, `sincos`, `sincosf`, `y0`, `y0f`, `y1`, `y1f`, `cbrt`, `frexp`, `modf`, `ldexp`, `scalbn`,
`scalbln`, `pow`, `atan`, `atan2`, `asinh`, `acosh`, `atanh`, `ilogb`,
`logb`, `nextafter`, and `nexttoward`.
On x86-64, `nanl`, `fabsl`, `copysignl`, `fmal`, `sqrtl`, `fmodl`, `remainderl`, `frexpl`,
`modfl`, `hypotl`, `nextafterl`, `atanl`, `atan2l`, `asinl`, `acosl`, `logl`,
`log2l`, `log10l`, `log1pl`, `expl`, `exp2l`, `expm1l`, `sinl`, `cosl`,
`sincosl`, `tanl`, `tanhl`, `sinhl`, `coshl`, `asinhl`, `acoshl`, `atanhl`,
`powl`, `exp10l`, `pow10l`, `fminl`, `fmaxl`, `fdiml`, `cbrtl`,
`ilogbl`, `logbl`, `ldexpl`,
`scalbnl`, `scalblnl`, `truncl`,
`floorl`, `ceill`, `rintl`, `nearbyintl`, `roundl`, `lrintl`, `llrintl`,
`lroundl`, and `llroundl`
operate directly on the extended precision
`long double` representation; long-double error functions and gamma
functions remain incomplete.
`rint` and `rintl` observe the active rounding direction and may raise
`FE_INEXACT`; `nearbyint` and `nearbyintl` preserve the direction and suppress
newly raised inexact exceptions. `roundl` rounds halfway cases away from zero;
`lrintl` and `llrintl` use the active rounding direction for integer
conversion; `lroundl` and `llroundl` round halfway cases away from zero
without raising a new inexact exception. In
standalone builds, `include/math.h` also provides basic floating-point
classification macros. Run
`make math-core-diff-matrix` to compare the slice against host libm on four
hybrid profiles, or `make math-core-standalone-matrix` to run it in static
`-nostdlib` binaries built with Zig, GCC, and TinyCC.
The inverse hyperbolic functions pass edge and 100,000 generated input checks
within eight ULP on all four hybrid profiles; their domain and pole `errno`
behavior is checked as well.
The current `exp`/`log` differential sample stays within 1 ULP for `exp` and
2 ULP for `log` in double precision, and within 1 ULP for both float forms.
These are observed bounds from the current test set, not a correctly-rounded
or all-input guarantee.
The shared trigonometric reducer handles the full binary64 exponent range; the
current differential sample observed at most 1 ULP for `sin`/`cos` in all four
float/double forms, including very large finite inputs.
The math instruction backend targets x86-64, matching the current Linux
platform. Negative `sqrt` and invalid `fmod`/`remainder` domains set `EDOM`;
`exp` overflow/underflow, `log` domain/pole, and infinite `sin`/`cos` inputs
set the expected `errno`; `ldexp`/`scalbn` overflow and underflow to zero set
`ERANGE`. Standalone builds provide all standard `fenv.h` functions and
synchronize x87 and SSE exception flags and rounding modes. `FE_NOMASK_ENV`
also supports the GNU all-traps-enabled environment; smoke tests verify
`SIGFPE` delivery for each standard exception through x87 and SSE. Hybrid builds
keep the host `fenv_t` ABI and use the host fenv implementation. Less-common
environment edge cases and most of the C math API remain incomplete. Pass
`fesetenv` only a snapshot from `fegetenv`/`feholdexcept` or a defined macro
such as `FE_DFL_ENV`; `fenv_t` is opaque and arbitrary edited bytes are invalid.

`cabs*`, `creal*`, `cimag*`, `conj*`, `cproj*`, `carg*`, `csqrt*`, `cexp*`,
`clog*`, `csin*`, `ccos*`, `csinh*`, `ccosh*`, `ctan*`, `ctanh*`, `catan*`,
`catanh*`, `casin*`, `cacos*`, `casinh*`, `cacosh*`, and `cpow*` are the first C
complex-math replacements. The complex argument and
return ABI is handled in
[`src/complex_abi.nelua`](../src/complex_abi.nelua). Nelua computes magnitudes with `hypot*`, conjugates the
imaginary components, applies the projection rule for infinities, and computes
arguments with `atan2*`. Scaled formulas handle square roots, logarithms,
inverse sine and cosine, and large complex tangent inputs. Complex exponentials
and circular and hyperbolic trigonometric functions compose the real Nelibc
kernels. The inverse hyperbolic functions reuse the inverse sine and cosine
kernels through principal-branch identities; complex power composes the complex
logarithm and exponential kernels. `catan*` uses scaled quadratic expressions,
and `catanh*` reuses it through `atanh(z) = -i atan(i z)`. Run
`make complex-math-smoke-matrix` to exercise all three precisions in Zig/glibc,
GCC/glibc, Zig/musl, TinyCC-built Nelua archives, and standalone archives. The
TinyCC profile uses Zig cc for the caller and the C generated from the ABI
module because TinyCC does not parse C `_Complex`. TinyCC builds the math
kernels.

## Compare supported build profiles

```sh
make dogfood-gcc
make dogfood-zig-musl
make dogfood-tcc TCC=/path/to/tcc TCC_LIBTCC1=/path/to/libtcc1.a
```

`dogfood-zig-musl` is a static x86-64 musl executable. The project supplies its
stdio and allocator linker-wrap flags. TinyCC compiles the consumer source;
Zig cc performs the final link and adds TinyCC's runtime archive. Run all four
profiles with `make dogfood-matrix` and the same `TCC` / `TCC_LIBTCC1` values.
`make dogfood-zig` needs only Nelua and Zig; GCC and TinyCC are only
needed for their comparison profiles. `TCC` can be a wrapper command, which is
useful when TinyCC runs in a container, but `TCC_LIBTCC1` must name an archive
that the host Zig linker can read.

The four-profile dogfood matrix passed on 2026-10-23 with Zig and GCC on glibc,
Zig on musl, and TinyCC on glibc. The TinyCC dogfood target was also rerun on
2026-10-24 with TinyCC 0.9.28rc (upstream snapshot `e23dabe`); the same build
also passed TinyCC math differential, standalone fenv trap, memory/stdio, and
syscall smoke targets. The sample program checks that selected Nelibc symbols
are linked into each executable and exercises allocation, memory, strings,
integer conversion, and the current Nelua math slice.

## AArch64 memory archive

On Linux AArch64, build the portable memory implementations with GCC and
link the existing differential test against the archive:

```sh
make lib-memory-aarch64-gcc NELUA=/path/to/nelua
make memory-diff-aarch64-gcc NELUA=/path/to/nelua
```

The archive is `build/libnelibc-memory-aarch64-gcc.a`. Link it in front of
the host C library, using `-fno-builtin` when testing interposed memory
functions. The host C library supplies allocation and wide character
helpers. The full hybrid profile targets x86-64.
For an emulated build environment, see the
[Fedora Incus guide](https://nelua.tech/compiler/#linux-arm64).

## AArch64 standalone archive

Build and link with Linux AArch64 GCC and Nelua.

```sh
make lib-standalone-aarch64-gcc NELUA=/path/to/nelua
gcc -O2 -DNELIBC_STANDALONE -Iinclude -ffreestanding -fno-builtin \
    -fno-stack-protector -fno-pie -no-pie -nostdlib -static \
    -Wl,-u,_start,-e,_start,--gc-sections program.c \
    build/libnelibc-standalone-aarch64-gcc.a -lgcc -o program
```

The archive supplies process startup, TLS, system calls and the standalone
C library modules. GCC supplies compiler arithmetic helpers. Section garbage
collection is required while the architecture-specific math primitives are
being ported. Programs that use an unported primitive will fail to link.
Run `make diff-binary128-stdio-aarch64-gcc` to compare an archive-linked
stdio consumer with the system libc.

## AArch64 freestanding startup

On Linux AArch64, run `make smoke-freestanding-aarch64-gcc`. It links
two static executables without a C runtime, one with a TLS template and
one without. The TLS fixture checks initialized storage, over-aligned
zero-filled storage, and the order of preinit and init constructors. It
also starts a kernel thread with a separate stack and fresh TLS, waits for
Linux to clear its thread ID, and verifies that the worker’s TLS changes
leave the main thread’s values intact. Both variants pass argument and environment vectors through startup and use the
AArch64 platform-operation backend for file-backed mapping, pipes, polling,
descriptor duplication, file metadata, and a child process with a checked
exit status. The metadata checks cover file size and type, symlink
following, and failed lookups.

The dispatcher uses syscall numbers from Linux AArch64 headers. It adapts
legacy operations such as `open`, `poll`, `select` and `fork` to their AArch64
equivalents. Callers use AArch64 kernel flag values. File metadata
operations translate the kernel result into Nelibc’s existing `struct stat`
layout. Epoll uses the native AArch64 event layout. The smoke checks two
event records through `epoll_wait` and `epoll_pwait`, and reports when
`epoll_pwait2` returns `ENOSYS` in the test environment. The `select`
smoke checks descriptor readiness, timeout conversion and writeback, and
rejection of a negative timeout.

Run `make smoke-startup-aarch64-gcc NELUA=/path/to/nelua` to check the
standalone startup and exit path. It links the real Nelibc exit routine
and observes stdio initialization, preinit and init constructors, reverse
order atexit handlers and destructors, and the final stdio flush call.

Run `make smoke-pthread-aarch64-gcc NELUA=/path/to/nelua` to link the
standalone pthread runtime into a static test. It exercises thread creation
and join, isolated TLS and errno, thread-specific data destructors, detached
threads, deferred cancellation, and allocations from multiple threads.
The runtime uses the kernel's page size
to align stacks and guard regions.

Run `make smoke-signal-aarch64-gcc NELUA=/path/to/nelua` to link the Nelibc
signal functions and thread-local errno into a static test. It checks public
`sigaction`, `sigprocmask` and `raise`, including delivery with `SA_SIGINFO`,
return from the handler and restoration of the previous action. It also
checks the AArch64 `setjmp` family, including saved registers and jumping
out of a signal handler with and without restoring the blocked signal mask.

Run `make smoke-fenv-aarch64-gcc smoke-math-primitives-aarch64-gcc` with
AArch64 GCC. The freestanding floating-point environment test checks
rounding modes, exception flags, and saving and restoring FPCR and FPSR.
The separate hosted test compares the binary64 remainder primitive
against the system libm and exercises both hardware square-root widths.

The standalone stdio formatter and scanner share a copied argument list
through the C ABI. The mixed-argument fixture exercises narrow and wide
formatting, scanning, and allocated output. Run it with
`make smoke-stdio-cursor-standalone-gcc` on x86-64. The fixture also
passed when linked into the AArch64 prototype.

On AArch64, `make diff-binary128-stdio-aarch64-gcc NELUA=/path/to/nelua`
compares Nelibc's binary128 formatting and parsing with the system libc.
The fixture covers decimal and hexadecimal conversions, ties, range
errors, narrow and wide scanning, and decimal round trips. It links the
Nelibc runtime and GCC's compiler support library. Binary128 libm and the
full standalone archive remain in progress.

## Useful checks

- `make smoke-matrix` exercises the compiler, libc, syscall, standalone, and
  differential-test matrix.
- `make lib-consumer-matrix` runs a larger C program against the four hybrid
  archives, including `sem_clockwait`; this covers more APIs than the small
  quickstart example. It also forks and execs 32 children while a worker
  exercises allocation and host-backed temporary-file I/O, then checks that
  each child can allocate and use stdio after exec. Four `system("exit 0")`
  calls also run while the worker is active.
- `make qsort-r-smoke-matrix` dogfoods GNU `qsort_r` under Zig/glibc,
  GCC/glibc, Zig/musl, and TinyCC/glibc.
- `make pthread-standalone-matrix` exercises the standalone pthread subset with
  Zig, GCC, and TinyCC, including process-shared barriers and read-write locks.
  Its join checks include `pthread_tryjoin_np` returning `EBUSY` for a live
  thread, and `pthread_timedjoin_np` timing out without consuming the join.
  Condition-variable tests cover `pthread_cond_clockwait` with monotonic and
  realtime clocks, invalid clocks, and null deadlines.
  Read-write lock tests cover `pthread_rwlock_clockrdlock` and
  `pthread_rwlock_clockwrlock` using monotonic deadlines and invalid inputs.
  Thread-name checks cover self and remote names, the 15-byte name limit, and
  the minimum 16-byte get buffer.
  Thread-affinity checks read and reapply masks for the calling thread and a
  worker, and check the invalid zero-size case.
  `pthread_getattr_np` checks the main, Nelibc-managed, and caller supplied
  thread stack bounds and guard sizes.
  The smoke also checks that initialized and zero-filled Nelua TLS, plus
  64-byte-aligned C TLS and `errno`, are isolated between the main and worker
  threads.
  Default pthread attributes can be inspected or changed with
  `pthread_getattr_default_np` and `pthread_setattr_default_np`; the smoke test
  verifies that new threads use the updated stack and guard sizes.
- `make sem-clockwait-musl-smoke` compiles and runs a static musl consumer of
  `sem_clockwait`, including deadline, wakeup, and cancellation behavior.
- `make sem-clockwait-shootout-zig` compares Nelibc's immediate, empty-timeout,
  and blocked-wait paths against glibc and writes CSV output under `build/`.
- Link glibc applications using the hybrid `sem_clockwait` wrapper with
  `-pthread -ldl`.
- `make api-coverage` refreshes `build/api-coverage.csv`. It tracks declared
  APIs and archive exports; a listed export is not proof of full conformance.
- `make smoke-integers` exercises integer conversions on all seven x86-64
  Linux profiles. `make int-profile-shootout` adds pinned samples and
  checksum checks for the six `strto*` integer functions.
- Parallel Make runs isolate Nelua's generated C by target under
  `build/nelua-cache`. Set `NELUA_PARALLEL_CACHE` to choose another root.
  Serial runs keep the caller's cache. The Cosmopolitan build has its own
  `COSMO_NELUA_CACHE` in both modes.
- `make shootout-matrix` runs performance comparisons. The [December
  samples](../benchmarks/results/2026-12-27-bak/README.md) include
  reference libc runs and steps for comparing two standalone builds.

See [`core-roadmap.md`](core-roadmap.md) for known gaps and priorities.
