# API coverage manifest

Run `make api-coverage` to refresh `build/api-coverage.csv` from the public
headers and current archive exports. It compares Zig/glibc, GCC/glibc,
Zig/musl, TinyCC/glibc, and standalone Zig, GCC, and TinyCC archives. When
TinyCC is unavailable, `make api-coverage-available` refreshes
`build/api-coverage-available.csv` for Zig/glibc, GCC/glibc, and Zig/musl.
When all four hybrid toolchains are available, `make api-coverage-hybrid`
also includes TinyCC/glibc in `build/api-coverage-hybrid.csv`.

[FTLC coverage](ftlc.md#coverage) uses the same musl reference names in
a separate comparison. Its translation units carry compiler definitions
and embedded source in place of a conventional ELF symbol table.

The manifest records declarations, source locations, per-profile exports and
files that mention each API in a smoke, differential test, probe or shared
test header. Use the references to locate tests and inspect what they cover.
`missing-standalone-export` is an implementation gap. A function omitted by a
hybrid archive is marked `implemented;host-delegated:<profile>` only when the
build intentionally relies on the selected libc for that symbol. Other
unexplained hybrid omissions are marked `standalone-export;unexported:<profile>`
so they remain visible as gaps. `malloc` is marked `implemented` in all seven
archive profiles. Static musl links Nelua's public `malloc`; its `free` and
`realloc` calls remain routed through ownership-aware wrappers so host-owned
allocations from libc paths remain valid.

The static musl hybrid routes `ungetc`, `freopen`, `fread`, `fwrite`, `fflush`,
`fileno`, `feof`, `ferror`, `clearerr`, `fgetpos`, `fsetpos`, `fseek`, and
`ftell`, `fseeko`, `ftello`, `setvbuf`, `flockfile`, `ftrylockfile`,
`funlockfile`, `fclose`, `localeconv`, `setlocale`, `atexit`, `exit`, `free`, and
`realloc` through exported
`__wrap_*` entry points. The coverage scanner counts those as the standard APIs for that profile;
consumers must link with the matching `-Wl,--wrap` flags (provided by the
Makefile variable `MUSL_STDIO_WRAP_FLAGS`). The musl archive exports Nelua
`malloc` and uses the ownership-aware `free`/`realloc` wrappers to support
allocations from both Nelibc and musl paths.

The scanner extracts source locations in a single pass per file. It skips
balanced GNU attributes such as `__attribute__((aligned(sizeof(size_t))))`
on the control-message header so the attribute never counts as an API.
It handles the C declaration forms currently used by these headers. Review
new or unusual declaration syntax when extending the header set. Source
locations come from Nelua symbols and assembly labels. The archive symbol
table determines whether each name is present, including functions whose
names are generated at compile time.

## Find the implementation

The full target also writes `build/api-sources.json`. Look up a name in
`files` to find its export sites across the tree. For example, `strtol`
points to its Nelua export and `memcpy` has both Nelua and assembly entries.
The CSV keeps plain filenames. Use its profile columns to check availability.
An index entry alone does not say which variant a particular binary uses.

The scanner keeps the line of each literal Nelua export and assembly label.
For generated complex functions, credential adapters and weak allocator
aliases it reads the defining archive member from `nm` and links the entire
module. It omits compiler helpers without a Nelibc definition, such as
TinyCC's `alloca.o`. The revision is null outside a Git checkout or when
`src/` or `include/` has uncommitted changes. For reproducible links,
build fresh archives in a clean checkout.

## Pinned musl API comparison

`docs/musl-1.2.5-api-coverage.csv` is a checked-in comparison against musl
1.2.5, built from the upstream release archive
`https://musl.libc.org/releases/musl-1.2.5.tar.gz` (SHA-256
`a9a118bbe84d8764da0ea0d28b3ab3fae8477fc7e4085d90102b8596fc7c75e4`). The
CSV keeps one row for every function declaration recognized in the release
headers and present as a global text/weak symbol in its `libc.a` or `libm.a`.
The audit intersects declarations and exports so function-like header macros
and parser false positives do not become supposed libc functions.

First build and install that pinned release, then build the eight x86-64
archives with `make api-coverage lib-cosmo`. Regenerate the comparison with

```sh
python3 tools/musl_api_audit.py \
  --musl-include /path/to/musl-install/include \
  --musl-archive /path/to/musl-build/lib/libc.a \
  --musl-archive /path/to/musl-build/lib/libm.a \
  --nelibc-profile zig_glibc=build/libnelibc-zig.a \
  --nelibc-profile gcc_glibc=build/libnelibc-gcc.a \
  --nelibc-profile zig_musl=build/libnelibc-zig-musl.a \
  --nelibc-profile tcc_glibc=build/libnelibc-tcc.a \
  --nelibc-profile zig_standalone=build/libnelibc-standalone-zig.a \
  --nelibc-profile gcc_standalone=build/libnelibc-standalone-gcc.a \
  --nelibc-profile tcc_standalone=build/libnelibc-standalone-tcc.a \
  --nelibc-profile cosmo=build/libnelibc-cosmo.a \
  --output docs/musl-1.2.5-api-coverage.csv
```

The [December 27 audit](integration-gate-20261227.md) retains all 1,471
previous rows and recognizes 31 more musl functions. The scanner now handles
linkage blocks, declaration attributes and functions returning pointers.
It found the 25 functions in `<threads.h>`, `pthread_self`, `__errno_location`,
`__h_errno_location`, `bsd_signal`, `signal` and `sigset`.
`make api-scanner-check` exercises the parser and checks wrapper names against
the link flags.

The [December 31 run](integration-gate-20261231.md) adds `glob`, `globfree`,
`ftw`, `nftw` and the twelve remaining `signal.h` names to each standalone
archive. The hybrid profiles continue to use their host for these names.

The [first January 2 run](integration-gate-20270102.md) adds eight functions
from `<err.h>`, five from `<syslog.h>` and three from `<nl_types.h>`. The
[locale run](integration-gate-20270102-locales.md) adds `strfmon` and
`strfmon_l`, bringing standalone coverage to **92.9%**. The four glibc and
musl hybrids delegate these two functions to the host.
See [the receipt example](quickstart.md#print-a-receipt-in-two-languages)
and the [interactive inventory](https://nelua.tech/nelibc/#coverage).

| Profile | Direct exports | Linker wrappers | Total of 1,502 |
| --- | ---: | ---: | ---: |
| Cosmopolitan | 420 | 0 | 420 |
| Zig/glibc | 925 | 0 | 925 |
| GCC/glibc | 925 | 0 | 925 |
| TinyCC/glibc | 925 | 0 | 925 |
| Zig/musl | 899 | 26 | 925 |
| Zig standalone | 1,396 | 0 | 1,396 |
| GCC standalone | 1,396 | 0 | 1,396 |
| TinyCC standalone | 1,396 | 0 | 1,396 |

`nelibc_exports` lists direct definitions. `nelibc_wrappers` records the
static musl linker routes and `host_delegated` lists intentional host choices
by profile. These columns can overlap on the same row across profiles.
`status` groups the baseline into 925 functions supplied in at least one
hybrid profile (`implemented`), 471 additional standalone functions
(`standalone-only`) and 106 undeclared names (`not-declared`).
For example, standalone `fork` and `pthread_atfork` are implemented in Nelibc,
while the glibc and musl hybrids use their host's fork handlers.

The separate `build/api-coverage.csv` includes names outside the pinned
baseline. Of its 1,480 rows, one is an internal export (`__execvpe`).
All 1,479 declarations have standalone exports. There are still 132 rows
with a hybrid omission that has no recorded delegation in at least one
profile. They remain visible for review. The largest undeclared groups
in the musl comparison are `unistd.h` (12), `libintl.h` (9) and
`shadow.h` (9). All pinned names from `monetary.h`, `err.h`, `syslog.h`, `nl_types.h`,
`signal.h`, `glob.h`, `ftw.h`,
`netdb.h` and real-valued `math.h` have standalone exports.

## Consumer checks and earlier measurements

The table above uses the patched TinyCC 0.9.28rc build. The December 11
comparisons below cover their original profiles. See the linked reports for
the machines and toolchains used in those measurements.

`cfmakeraw`, `cfgetispeed`, `cfgetospeed`, `cfsetispeed`, `cfsetospeed`,
`cfsetspeed`, `tcgetattr`, `tcsetattr`, `tcflow`, `tcflush`, `tcsendbreak`,
`tcgetsid`, `tcgetpgrp`, `tcsetpgrp`, `tcgetwinsize`, and `tcsetwinsize` are
shared terminal functions in `src/unistd.nelua`. Their GCC/glibc and Zig/musl
comparison probes cover baud-rate edge cases, user/kernel layout differences,
raw-mode fields, invalid descriptors, and a pseudo-terminal. The standalone
GCC and Zig profiles match musl in the termios attribute probe.

The glibc hybrids read the target header's definition of `B9600`. With
numeric speeds, the input and output fields can differ and Linux
`TCGETS2` and `TCSETS2` carry custom rates. With encoded speeds, only
`cfsetspeed` accepts a decimal equivalent of a named speed in addition
to its selector. Run `make termios-speed-diff` to compare one Nelua
caller against glibc and the GCC, Zig and TinyCC hybrid archives.
The caller checks 42 rates and takes a custom rate through a pseudo-terminal
when the host supports one.

The pinned CPU measurements and raw samples for the seven new functions are
in `docs/termios-attr-shootout-20261211.md` and its companion CSV.

`epoll_create` and the four inotify functions now live in the shared
`src/unistd.nelua` syscall layer. The six-profile probe compares invalid
arguments, descriptor flags, watch lifecycle, and delivered events against
glibc or musl. Their pinned CPU timings and reverse-order check are in
`docs/inotify-epoll-shootout-20261211.md` and its CSV files.

`statfs`, `fstatfs`, and `sysinfo` now live in the shared Nelua syscall layer.
The six-profile differential probe checks error paths, stable `/proc` fields,
and the `sysinfo` ABI; the kernel writes 112 bytes while musl's public struct
adds a 256-byte reserved tail that stays untouched. Timings and raw samples
are in `docs/statfs-sysinfo-shootout-20261211.md` and its CSV.

`get_nprocs`, `get_nprocs_conf`, `get_phys_pages`, `get_avphys_pages`, and
`getloadavg` moved from the standalone C adapter to the shared Nelua layer.
The six-profile probe checks these against each profile's `sysconf` selectors,
load-average bounds, and zero/negative count behavior. For a negative count,
glibc returns zero while musl and Nelibc return minus one. On standalone
x86-64, `sched_getcpu` resolves Linux's vDSO once from the initial auxiliary vector
and falls back to the syscall when unavailable; the hybrid profiles retain
their host libc's vDSO implementation. Pinned CPU timings and raw samples are
in `docs/cpu-info-shootout-20261211.md` and its CSV.

Standalone Linux exposes `getauxval` through `<sys/auxv.h>`. It reads the
initial auxiliary vector even after the environment changes. A missing key
returns zero and sets `errno` to `ENOENT`. A present key with value zero
leaves `errno` unchanged. Hybrid profiles use the host implementation.

Standalone x86-64, AArch64 and ARMv7 share `src/auxv_linux.nelua`. Before user
code runs, the library records Linux's [`AT_SECURE` flag](https://man7.org/linux/man-pages/man3/getenv.3.html)
and checks whether the real and effective user or group IDs differ. Either
condition makes `issetugid()` return one and `secure_getenv` return null.
The checks use synthetic vectors and run without privilege changes. Ordinary
`getenv` remains available. The standalone `<errno.h>` declares
`__errno_location` for consumers that need the address of `errno`.

`process_vm_readv` and `process_vm_writev` are shared six-argument Linux
syscall wrappers declared by `<sys/uio.h>`. The six-profile probe compares
self-process scatter/gather, real parent-to-child transfers, invalid flags
and PIDs, empty vectors, and partial transfers against glibc and musl. The
pinned 64 B, 4 KiB, and 64 KiB timings and raw samples are in
`docs/process-vm-shootout-20261211.md` and its CSV.
The host callback profile does not implement these two Linux operations and
returns `ENOSYS` for them.

Hybrid archives now export `lfind`, `lsearch`, `insque`, and `remque` from a
small Nelua module matching their existing standalone implementations. The
six-profile probe checks lookups, append and hit cases, and queue links
against glibc and musl. The pinned timings and raw samples are in
`docs/search-linear-shootout-20261211.md` and its CSV.

`ns_get16`, `ns_get32`, `ns_put16`, and `ns_put32` are shared DNS integer-field
helpers in `src/inet.nelua`. The [packet reader](quickstart.md#read-an-existing-dns-reply)
shares the unaligned field readers in `src/dns_fields.nelua`. The public
DNS helpers now cover `dn_comp`, `dn_expand`, `dn_skipname`,
`ns_name_uncompress`, `ns_initparse`, `ns_skiprr` and `ns_parserr`.
`ns_msg_getflag` is also callable by address. The pinned musl header
provides a macro for this accessor, so it falls outside the symbol count.
The earlier six-profile integer probe compares unaligned reads,
high-bit truncation, guarded writes, and cursor movement with glibc's
`libresolv` and musl. Timings and raw samples are in
`docs/nameser-integer-shootout-20261211.md` and its CSV.

`ether_aton`, `ether_aton_r`, `ether_ntoa`, and `ether_ntoa_r` now convert
Ethernet addresses in `src/inet.nelua`. glibc hybrid profiles follow glibc's
unpadded lowercase text and two-digit-per-octet parsing, including partial
writes on failure; musl and standalone profiles follow musl's padded uppercase
text and atomic parsing. The six-profile probe compares 18 valid, malformed,
and edge-case inputs, static-buffer behavior, and all 256 octet values in a
format-and-parse roundtrip. Timings and raw samples are
in `docs/ether-text-shootout-20261211.md` and its CSV. The three `/etc/ethers`
lookup and line-parsing functions remain undeclared.

`if_nametoindex` and `if_indextoname` now use the standalone interface ioctl
implementation in hybrid archives too. The differential probe checks loopback,
missing and invalid interfaces, and `errno` against glibc and musl. The
shootout in `docs/netif-name-shootout-20261211.md` records the current
roughly 10% hybrid slowdown for these syscall-bound calls.

`if_nameindex` and `if_freenameindex` now enumerate interfaces through the
netlink link dump and use one allocation for the returned table and names.
The six-profile probe compares the sorted index/name pairs with glibc and musl,
checks roundtrips and the terminating entry, and forces a multi-chunk arena.
The per-function timings and raw samples are in
`docs/if-nameindex-shootout-20261211.md` and its CSV.

`getifaddrs` and `freeifaddrs` now use the standalone netlink snapshot
implementation in hybrid archives. Interface entries share an arena so common
snapshots need one allocation and one free. The normalized probe compares
names, indexes, flags, addresses, and masks with glibc and musl and also
forces a multi-chunk arena. Timings and raw samples are in
`docs/ifaddrs-shootout-20261211.md` and its CSV.

`posix_openpt`, `grantpt`, `unlockpt`, `ptsname_r`, and `ptsname` now use the
Nelua pseudo-terminal module in hybrid archives as well as standalone builds.
The glibc profile validates `grantpt` descriptors and reports `ptsname_r`
errors through `errno`; musl and standalone profiles preserve musl's no-op
`grantpt` and `ptsname_r` error behavior. A six-profile probe covers valid
masters, invalid and ordinary descriptors, and short buffers. The shootout
in `docs/pty-helper-shootout-20261211.md` includes all five functions and raw
samples.

`src/pty_standalone.nelua` supplies `openpty` and `ttyname_r` for standalone
and hybrid archives. The glibc profile sets `errno` on a short `ttyname_r` buffer.
The musl and standalone profiles expose the truncated path prefix. The six-profile
probe also checks a live slave, invalid and ordinary descriptors, and window
size setup. The pinned two-function timings and raw samples are in
`docs/pty-bridge-shootout-20261211.md` and its CSV.

Standalone `fnmatch` matches literals, `?`, `*` backtracking, bracket ranges,
and all twelve POSIX named character classes by decoded character in the C and
UTF-8 locales. It also supports escaping and `FNM_PATHNAME`, `FNM_NOESCAPE`,
`FNM_PERIOD`, `FNM_LEADING_DIR`, and `FNM_CASEFOLD`. Zig, GCC, and TinyCC
standalone syscall smokes cover these cases. Stateful multibyte encodings
remain incomplete; hybrid archives use the active host multibyte decoder.

Standalone `<regex.h>` (`regcomp`, `regexec`, `regerror`, `regfree`) is a
byte-wise Pike VM with leftmost-longest matching and musl's syntax, flags,
error codes and messages; BRE back-references, `REG_ICASE`, `REG_NOSUB`,
`REG_NEWLINE`, `REG_NOTBOL` and `REG_NOTEOL` are supported, `REG_STARTEND`
is not, and multibyte characters are handled only as described in
`docs/libc-test.md`. The standalone syscall smoke exercises the regex
implementation. Hybrid archives use the host's regex.

Standalone `<pwd.h>` and `<grp.h>` (`getpwnam`, `getpwuid`, their `_r`
forms, `getpwent` and kin, `fgetpwent`, `putpwent`, and the `<grp.h>`
counterparts plus `getgrouplist` and `initgroups`) read `/etc/passwd` and
`/etc/group` after musl 1.2.5's parser, with the differences listed in
`docs/libc-test.md`. There is no NSS or nscd. The standalone syscall
smokes use fixture files. Hybrid archives use the host's functions.

Standalone stdio now implements `fwide`, wide-character stream and string I/O,
the corresponding unlocked calls, `getwc`/`putwc` aliases, and one-character
`ungetwc` pushback. Its stream state tracks orientation and multibyte conversion
state. Zig, GCC, and TinyCC standalone smoke runs cover UTF-8 reads/writes,
wide pushback, line reads, and stream orientation. Hybrid archives delegate
these functions to the selected host libc.

Standalone `fwscanf`, `vfwscanf`, `wscanf`, `vwscanf`, `swscanf`, and
`vswscanf` support literals and whitespace, suppression, field widths, `%n`,
character/string/scanset conversions, integer conversions, and decimal or
hexadecimal floating conversions. Narrow output conversions transcode wide
input through the active multibyte locale; `l` conversions store `wchar_t`.
The Zig, GCC, and TinyCC standalone smoke covers UTF-8 input, scansets, integer
base detection, decimal and hexadecimal floats, `%n`, wide string input, and
empty-string EOF behavior. Hybrid archives delegate the six APIs to host libc.
This is a tested conversion slice, not a complete scanf conformance claim.

Standalone narrow `fscanf`, `vfscanf`, `scanf`, `vscanf`, `sscanf`, and
`vsscanf` support literals and whitespace, suppression, field widths, `%n`,
`%c`/`%s`/scansets, integer bases, and decimal/hexadecimal floating input.
`%lc`, `%ls`, and `%l[` decode through the active multibyte state. Wide scanset
literals and ranges work with multibyte format strings, and the stream restores
the exact input bytes after a wide conversion stops. Narrow `%mc`, `%ms`, and
`%m[` allocate their result with Nelibc's allocator. Fully positional narrow
and wide formats can reorder pointer arguments; mixing positional with
sequential arguments is unspecified. Wide `%ms`, `%m[`, and `%mc` allocate
multibyte results; `%mls`, `%ml[`, and `%mlc` allocate wide-character results
with Nelibc's allocator. The C consumer smoke covers allocated strings,
scansets and character fields,
narrow and wide positional reordering, ordinary string and stream input,
ASCII and Unicode scansets, multi-byte whitespace pushback, integer base
detection, decimal/hexadecimal floats, `%n`, and UTF-8 `%lc`/`%ls`. Hybrid
builds leave the narrow family to host libc.

Standalone `swprintf` and `vswprintf` now reuse the Nelua narrow formatter,
transcoding wide literals and strings through the active multibyte locale.
They support integer and double conversions, `%s`/`%c` wide arguments,
wide-character `%n` counts, and report `E2BIG` on truncation. `%L` long-double
conversions are rejected with `EINVAL` until the formatter supports them.
Hybrid archives delegate both functions to the selected host libc.

Standalone `fwprintf`, `vfwprintf`, `wprintf`, and `vwprintf` share the wide
formatter and write the resulting wide characters through the stream's wide
orientation and multibyte state. `%n` receives the wide-character count once.
Hybrid archives keep the selected host libc's wide stdio functions.

Standalone `open_wmemstream` stores `wchar_t` elements in a growable buffer,
publishes the buffer and wide-character count on flush/close, and supports
seeking and overwriting. Closing transfers buffer ownership to the caller.
Hybrid profiles delegate it to the host libc.

`wcscasecmp_l` and `wcsncasecmp_l` apply the supplied locale's wide lowercase
mapping while comparing, including bounded comparisons. The consumer matrix
checks ASCII folding, UTF-8 Greek and German case pairs, the C locale's
non-ASCII behavior, and zero/short bounds across hybrid and standalone builds.

`wcsftime` and `wcsftime_l` convert the wide format through Nelibc's active
multibyte locale, use Nelibc's `strftime` implementation, then convert the
result back to wide characters. The consumer checks German UTF-8 and C-locale
output, locale restoration, and bounded output in all seven profiles.

Nelua implements `wcstof`, `wcstod`, and `wcstold` in all four hybrid
profiles and the standalone profiles. They convert through the active
multibyte locale, call Nelibc's floating parser, and map the byte end position
back to the original wide string. Consumer checks cover all three precisions,
end pointers, and input with no conversion.

`clearenv` is implemented in Nelua alongside the environment mutation
functions. It clears `environ`, releases Nelibc-owned entries, and permits
subsequent `setenv` calls to build a fresh vector. The seven-profile consumer
matrix checks empty-environment behavior and inheritance by a new process.

The GNU `get_current_dir_name` extension is implemented in Nelua by growing an
allocated `getcwd` buffer on `ERANGE`. The seven-profile consumer matrix checks
that it returns the same current directory as `getcwd`.

The POSIX `swab` byte-pair routine is implemented in Nelua. The consumer matrix
checks pair order, odd-length handling, and nonpositive counts.

`execv`, `execvp`, and GNU `execvpe` are implemented in Nelua on top of
`execve`. PATH search preserves `EACCES` precedence, and `execvp`/`execvpe`
fall back to `/bin/sh` for executable text files that return `ENOEXEC`.
Consumer checks cover inherited and explicit environments, PATH lookup, and
the shell fallback across all seven profiles.

POSIX `fexecve` is implemented in Nelua through Linux `execveat` with
`AT_EMPTY_PATH`. The consumer matrix executes itself through an `O_CLOEXEC`
descriptor and checks that the supplied environment reaches the new image.

GNU `getdtablesize` returns the current soft `RLIMIT_NOFILE` limit through
Nelibc's `getrlimit`, with the Linux `OPEN_MAX` fallback if the query fails.
The consumer matrix compares it with the active resource limit.

The obsolete GNU/BSD `usleep` interface is implemented over Nelibc's
`nanosleep`. It accepts intervals below one second and reports `EINVAL` at or
above one second; the consumer matrix checks both a successful delay and the
invalid boundary.

Linux `getitimer` and `setitimer` are implemented directly over the x86_64
kernel syscalls. GNU/BSD `ualarm` uses `setitimer(ITIMER_REAL)` and returns the
previous timer's remaining microseconds. The consumer matrix checks setting,
reading, and disarming the real-time interval timer.

GNU `ppoll` is implemented over the Linux x86_64 syscall with the kernel's
8-byte signal-mask ABI. It filters Nelibc's reserved cancellation signal and
copies the timeout so the caller's timespec remains unchanged. The consumer
matrix checks readiness on a pipe and timeout preservation.

`clock_settime` and `clock_getcpuclockid` are exported from Nelua through the
Linux x86_64 syscall ABI. The process CPU clock helper probes the encoded
kernel clock before returning it and follows POSIX's direct error-number return
without changing `errno`. Smoke checks validate the current process CPU clock,
invalid arguments, and `clock_settime`'s invalid-clock error without changing
the system clock.

XSI `getdate` reads format lines from the regular file named by `DATEMSK`,
parses them with Nelibc `strptime`, validates normalized calendar fields with
`mktime`, and reports the POSIX error classes through `getdate_err`. The
consumer covers successful parsing, invalid dates, unmatched input, and
missing/unset template paths in hybrid and standalone profiles.

BSD/POSIX `utimes` converts timeval microseconds to the native `utimensat`
timespec ABI, validates each microsecond field, and supports `NULL` for current
timestamps. Consumer checks verify exact stored microseconds and invalid input
across hybrid and standalone profiles.

`futimes` shares the timeval conversion and updates an open descriptor through
`futimens`. Consumer checks cover exact timestamp precision, invalid
microseconds, `NULL`, and invalid descriptors across hybrid and standalone
profiles.

The legacy `futimesat` interface applies the same conversion through
`utimensat`, preserving directory-relative paths and `NULL` semantics. Consumer
checks cover relative lookup, stored precision, invalid microseconds, `NULL`,
and invalid directory descriptors.

`lutimes` sets timestamps on a symlink itself with `AT_SYMLINK_NOFOLLOW`.
Consumer checks compare link and target timestamps to ensure the target remains
unchanged, and cover invalid microseconds and `NULL`.

`utime` provides the seconds-resolution `struct utimbuf` interface through
`utimensat`, preserving exact seconds and zero nanoseconds. Consumer checks
cover supplied timestamps and `NULL` for current time in hybrid and standalone
profiles.

POSIX `pselect` uses Linux `pselect6` with its kernel signal-mask descriptor.
It applies the same reserved-signal filtering and timeout copy as `ppoll`.
The consumer matrix checks readiness, signal-mask use, and unchanged timeout
across hybrid and standalone profiles.

Linux `timerfd_create`, `timerfd_settime`, and `timerfd_gettime` are implemented
over the x86_64 timerfd syscalls. Standalone headers provide `itimerspec` and
the timerfd flags. The consumer checks nonblocking and close-on-exec creation,
arming, reading the remaining time, and disarming.

Linux `signalfd` creates or updates a descriptor for blocked signals using the
kernel's 8-byte signal-mask ABI. It filters Nelibc's reserved cancellation
signal. The consumer blocks `SIGUSR1`, queues it on the calling thread, reads
its `signalfd_siginfo` record, and restores the original signal mask.

POSIX `timer_create`, `timer_delete`, `timer_getoverrun`, `timer_gettime`, and
`timer_settime` use Linux x86_64 timer syscalls. [The environment module](../src/environment_adapter.nelua)
stores the kernel timer ID using the selected libc's public `timer_t` width.
The Nelua wrappers translate it back for each syscall. The standalone headers
provide the Linux x86_64 `sigevent` layout. The consumer covers creation with
`SIGEV_NONE`, arm/read/overrun, and deletion. The kernel supports signal and
no-notification timers; libc-style `SIGEV_THREAD` callback emulation is not
implemented.

The temporary-file family (`mkstemp`, `mkstemps`, `mkostemp`, `mkostemps`, and
`mkdtemp`) is implemented in Nelua for hybrid and standalone profiles. It uses
Linux `getrandom` for names, creates files with mode 0600 and directories with
mode 0700, retries collisions, and restores the `XXXXXX` template if creation
fails. The seven-profile consumer matrix exercises creation, suffix handling,
open flags, permissions, and malformed templates.

Standalone `wcwidth`, `towlower`, `towupper`, and the twelve standard `isw*`
classification functions use generated Unicode 16.0.0 data for the supported
`C` and `C.UTF-8` locales. Run `make check-wcwidth-data` to verify the generated
Nelua tables and case maps;
`python3 tools/gen_wcwidth_data.py` regenerates them when Python provides the
matching Unicode database version. Case conversion uses simple one-codepoint
mappings. Classification follows Unicode letter/number categories, casing,
whitespace, and printability properties, with ASCII-only classes in `C`;
`wctype`/`iswctype`, their `_l` forms, all wide classifier `_l` forms, and
`towlower_l`/`towupper_l` use explicit locale handles.

Standalone `newlocale` selects one of 96 category combinations. Character
handling selects C or UTF-8. Collation selects C, C.UTF-8 or de_DE.UTF-8.
Numbers, money, time and messages each select C or German conventions.
`uselocale` switches all six categories for the calling thread.
`setlocale(LC_ALL, NULL)` returns a restorable description of the global
settings and `duplocale(LC_GLOBAL_LOCALE)` snapshots them. Empty names
consult `LC_ALL`, the category variable and `LANG` in order.

Floating parsing and formatting, grouping, `strcoll`, `strxfrm`,
`strftime`/`strptime` and [`strfmon`](implementation-catalog.md#monetary-formatting)
use the selected categories. Their `_l` forms accept explicit handles and
leave the caller's previous locale in place. `catopen` with `NL_CAT_LOCALE`
uses the calling thread's `LC_MESSAGES`. `localeconv` results are kept in
per-thread storage.

German time data currently covers localized weekday/month names and `%c`/`%x`
formats. German collation assigns base-letter primary weights and accent
secondary weights to Latin-1 and precomposed, canonically decomposable Latin
Extended-A letters, alongside the existing ASCII, umlaut, and sharp-s behavior.
The Extended-A table is generated from Unicode 16.0.0 by
`tools/gen_german_collation_data.py`. The supported combining marks are ordered
by canonical combining class, with input order preserved within a class. The
generated table covers 934 Unicode 16.0 marks across all code points that have
one or two canonical components with nonzero combining classes. A second table
covers 58 category-M source marks with CCC zero whose canonical decompositions
contain two or three components. Consumer checks cover wide and narrow
comparisons and transform keys for all 58, including mixed-class components.
The consumer also tests all 55 Unicode 16.0 combining classes across 1,485
pairwise canonical-order comparisons and transform keys. The data remains a
limited project-specific subset and does not implement the broader Unicode
Collation Algorithm.
This is a small project-specific subset, not full Unicode or glibc/musl
locale-data parity.
Non-C collation and additional time locales remain incomplete.

`scalb` and `scalbf` scale by integral exponents and report invalid fractional
exponents; `significand` and `significandf` normalize finite nonzero inputs so
the absolute result lies in [1, 2), preserving the input sign.
`lgammal` shifts positive inputs to a Stirling expansion with exact rational
correction coefficients; negative inputs use the reflection formula, with a
small-argument path that avoids subnormal sine loss. `tgammal` exponentiates the
logarithmic result. Differential checks use a relative bound of 4,096 binary80
epsilons for this composed calculation; correct rounding is not claimed.
`erfl` uses a power series near zero and `erfcl` uses a continued fraction in
the positive tail; the long-double functions are differentially checked but are
not claimed to be correctly rounded.
`fmal` is implemented with an exact binary80 significand accumulator and a
single final rounding step. Its accumulator uses 1,026 64-bit limbs to cover
the full binary80 product/addend exponent range, so this correctness-focused
software path is not optimized for speed. The x86-64 implementation also
updates x87 and SSE exception flags.
`exp10l` and its GNU-compatible `pow10l` alias reuse `powl` for ordinary and
special values. Near the binary80 underflow boundary they split `log2(10)` and
scale the fractional exponent separately, preserving representable subnormal
results; differential checks cover values from `10^-4930` through the
underflow boundary across the hybrid profiles. This is a targeted range fix,
not a claim of correct rounding for every long-double input.
The `__fpclassify*` and `__signbit*` compatibility symbols classify the
binary32, binary64, and binary80 layouts directly from their representations.

The report uses the same bounded declaration scanner as the project API
inventory and requires the headers and archives from the same musl release.
Review scanner changes against representative prototypes before refreshing the
snapshot.
Standalone pthread implementations, including barriers and read-write locks,
are classified as host-delegated in hybrid profiles because
`include/pthread.h` forwards to the selected host header there.
