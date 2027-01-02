# Standalone and host libc timings on bak, 2026-12-27 UTC

The [integration run](../../../docs/integration-gate-20261227.md) used an
Intel Core i5-10400 in the `nelibc-writ` container on bak. These samples
used CPU 0. The test process had ordinary user privileges. No other
Nelibc test or build was running alongside these comparisons. The machine
was shared, so CPU and filesystem latency could still vary.

## Before and after

[One C consumer](https://github.com/Spaceghost/nelibc/blob/1e2230b1644e0702543a215a76bbafe5a33e4217/tools/standalone_compare.c) measured 19 operations
available in both `6d7ed5b` and `1e2230b`. The driver compiled it at `-O2`
with `-fno-builtin` against each tree's own headers and corresponding
standalone archive. GCC built the GCC consumers. Zig cc built the Zig and
TinyCC consumers. The reference binaries used GCC with glibc, Zig cc with
glibc, and Zig cc with static musl. Both revisions used Spaceghost's
Nelua fork at `3c6ac095`.

[The runner](../../../tools/profile_shootout.py) reversed program order
on alternate samples. Each sample included the reference binaries and
both revisions of all three standalone profiles. Every operation checked
the expected result, and the runner checked counts and checksums.
The raw files include all observations, including slow outliers.

- [First run](standalone-7.csv) with seven samples and 1,197 observations.
- [Repeat](standalone-15.csv) with 15 samples and 2,565 observations.

The table uses the repeat. Each standalone cell gives medians in
**nanoseconds per operation**, before → after. The last two columns give
host-only medians. A lock pair includes the unlock. The `fgets` case
reads 64 bytes, and the temporary file case includes closing the stream.

| Case | GCC | Zig | TinyCC | GCC/glibc | Zig/musl |
| --- | ---: | ---: | ---: | ---: | ---: |
| `dn_expand` | 35.34 → 13.64 | 35.87 → 14.93 | 35.50 → 36.16 | 27.68 | 13.01 |
| `dn_skipname` | 4.88 → 2.00 | 5.75 → 2.98 | 4.86 → 4.87 | 4.70 | 3.12 |
| `dn_expand_long` | 379.63 → 17.71 | 398.59 → 18.83 | 378.04 → 59.72 | 238.40 | 102.29 |
| `getauxval_pagesz` | 7.66 → 1.72 | 8.20 → 1.50 | 9.40 → 3.75 | 3.46 | 4.17 |
| `getauxval_execfn` | 26.91 → 1.72 | 27.84 → 1.48 | 29.08 → 3.65 | 10.97 | 8.32 |
| `getauxval_missing` | 31.76 → 2.70 | 30.53 → 2.49 | 37.46 → 5.32 | 13.63 | 9.82 |
| `getenv` | 10.89 → 8.72 | 9.30 → 6.65 | 21.68 → 16.64 | 8.35 | 18.36 |
| `strtol_decimal` | 18.99 → 12.52 | 25.95 → 12.60 | 64.49 → 55.16 | 23.43 | 15.13 |
| `strtoul_hex` | 16.67 → 14.59 | 26.11 → 17.30 | 74.49 → 57.41 | 26.00 | 18.04 |
| `wcrtomb_utf8` | 9.73 → 6.14 | 10.21 → 7.45 | 19.15 → 15.67 | 16.59 | 3.18 |
| `pthread_self_equal` | 240.09 → 8.03 | 237.59 → 6.97 | 249.82 → 9.71 | 1.47 | 1.47 |
| `pthread_mutex_lock_unlock` | 255.07 → 24.63 | 261.20 → 30.44 | 277.19 → 38.08 | 4.42 | 12.61 |
| `pthread_getspecific` | 180.10 → 5.97 | 177.95 → 5.37 | 190.53 → 10.48 | 1.71 | 1.23 |
| `tmpfile_close` | 39,449.90 → 24,331.04 | 40,691.01 → 24,225.90 | 40,364.78 → 24,241.96 | 23,768.63 | 36,316.21 |
| `fputc` | 414.80 → 24.66 | 421.29 → 28.78 | 445.95 → 35.46 | 3.10 | 6.86 |
| `fgetc` | 414.50 → 21.99 | 415.30 → 26.08 | 444.97 → 34.95 | 2.16 | 2.46 |
| `putc_unlocked` | 6.58 → 4.14 | 8.51 → 5.23 | 27.87 → 12.09 | 1.67 | 3.92 |
| `getc_unlocked` | 6.71 → 3.55 | 6.24 → 3.87 | 29.83 → 13.17 | 1.39 | 2.63 |
| `fgets_64` | 806.73 → 48.50 | 771.78 → 52.45 | 1,897.33 → 64.22 | 30.55 | 235.36 |

### What changed

- Standalone GCC and Zig had lower medians in all 19 cases in both runs.
  For GCC, `fgetc` was 18.85× faster and `pthread_getspecific` 30.17×
  faster in the repeat. The new implementation caches thread identity
  in TLS and avoids a kernel wake for an uncontended stream unlock.
  Glibc still had lower medians for the lock, key lookup and byte I/O cases.
- In standalone TinyCC, 17 of 19 medians decreased in each run. The
  short `dn_expand` case rose 1.9% and `dn_skipname` rose 0.3% in the
  repeat. In the first run `dn_expand` changed from 35.33 to 35.30 ns and
  both `dn_skipname` medians rounded to 4.83 ns. The long-name case used
  the maximum legal wire length and was 6.33× faster in the repeat.
- The first TinyCC `tmpfile_close` comparison went from 43.76 to 44.43 µs.
  Individual samples for the new revision ranged from 23.8 to 747.6 µs,
  which prompted the longer repeat. That run went from 40.36 to 24.24 µs.
  The new path tries `O_TMPFILE` before a private named fallback.
  Treat the size of the filesystem improvement as workload-dependent.

### Reproduce the comparison

In separate source directories for each revision, set `NELUA` to the
compiler fork, `ZIG` to the Zig executable, and `TCC` and `TCC_LIBTCC1` to
the [patched compiler and its library](../../../tools/toolchains/README.md).
Build the archives in each directory with

```sh
make lib-standalone-gcc lib-standalone-zig lib-standalone-tcc
```

Run the driver from the newer tree with the two build directories.
The driver uses temporary consumer binaries and leaves the archives intact.

```sh
tools/standalone_compare.sh "$BEFORE" "$AFTER" standalone-7.csv --cpu 0 --samples 7
tools/standalone_compare.sh "$BEFORE" "$AFTER" standalone-15.csv --cpu 0 --samples 15
```

## Current profiles against their host libraries

The full matrix and an additional Cosmopolitan comparison ran in a
single serial invocation. With the compiler variables above and
`COSMOCC` pointing to the [Cosmopolitan wrapper](../../../docs/cosmopolitan.md),
run the following in the newer tree.

```sh
make -k shootout-matrix int-shootout-cosmo
```

The following five targets each recorded five samples per supported case
and profile on CPU 0. They used the same order reversal and checksum
checks as the two-revision comparison. Only the last target needs the
Cosmopolitan toolchain.

| Target and raw CSV | Cases | Profiles | Observations |
| --- | ---: | ---: | ---: |
| [extension-shootout](extension-shootout.csv) | 30 | 10 | 1,030 |
| [dns-packet-shootout](dns-packet-shootout.csv) | 7 | 10 | 350 |
| [int-profile-shootout](int-profile-shootout.csv) | 6 | 10 | 300 |
| [threads-shootout](threads-shootout.csv) | 7 | 5 | 175 |
| [int-shootout-cosmo](int-shootout-cosmo.csv) | 6 | 2 | 60 |

`host-gcc` and `host-zig` use glibc. `host-musl` uses static musl with
Zig cc. For the DNS packet reference, Zig compiled the consumer and GCC
linked it with the system glibc and libresolv. `gcc`, `zig` and `tcc`
are the glibc hybrids. `zig-musl` is the static musl hybrid. The
`standalone-*` profiles use only Nelibc. Zig cc built the consumers for
the TinyCC archives. The extension suite excludes host-delegated cases
from hybrid timings. Its caller-managed locking cases also omit host musl.

### Selected medians on bak

These are **nanoseconds per operation**. The DNS tests use an
[offline reply](../../../tools/dns_packet_fixture.h). The record pair
reads the first answer by index, then the next answer sequentially.
A thread cycle includes creation, the callback and a join with a result
check. The terminal cycle creates a child, verifies the controlling
terminal and standard descriptors, then waits for the child.

| Case | GCC/glibc | GCC standalone | Zig standalone | TinyCC standalone | Zig/musl host |
| --- | ---: | ---: | ---: | ---: | ---: |
| `dn_comp_suffix` | 48.36 | 37.72 | 38.14 | 151.61 | 40.66 |
| `ns_initparse` | 37.69 | 28.24 | 32.39 | 139.46 | 27.65 |
| `ns_parserr_pair` | 66.60 | 39.59 | 44.99 | 145.77 | 41.76 |
| `gethostbyname_r_numeric` | 1,584.09 | 97.30 | 101.99 | 221.72 | 74.61 |
| `getservbyname_r` | 6,918.66 | 5,909.97 | 5,409.80 | 12,936.07 | 56,449.02 |
| `c16rtomb_pair` | 19.98 | 9.12 | 12.81 | 23.07 | 6.22 |
| `mtx_lock_unlock` | 7.95 | 26.42 | 32.37 | 43.35 | 15.64 |
| `call_once` | 1.99 | 2.79 | 4.03 | 6.70 | 2.03 |
| `thrd_create_join` | 15,761.73 | 37,296.66 | 36,720.25 | 47,043.95 | 28,854.12 |
| `forkpty_wait` | 119,757.64 | 117,472.34 | 118,140.81 | 121,418.23 | 85,607.06 |

The GCC/glibc hybrid read the pair of DNS records in 55.41 ns and
compressed a suffix in 51.68 ns. Reading the pair beat the glibc median,
while suffix compression took longer. All three standalone compilers
still trailed both reference libraries on uncontended C11 lock pairs and
thread creation. Service lookup depends on local database contents.

### Cosmopolitan integers

The [integer consumer](https://github.com/Spaceghost/nelibc/blob/1e2230b1644e0702543a215a76bbafe5a33e4217/tools/int_bench.c) alternates positive
and negative decimal, base-detected hexadecimal, octal and base-36 inputs.
Each sample parses one million values. The checksum includes the parsed
values and end offsets. The link map selected Nelibc’s `stdlib_int.o` for
the hybrid. All six medians were lower in the hybrid on bak.

| Function | Cosmopolitan alone (ns) | Nelibc with Cosmopolitan (ns) |
| --- | ---: | ---: |
| `strtol` | 21.98 | 16.95 |
| `strtoul` | 23.42 | 16.16 |
| `strtoll` | 22.48 | 17.47 |
| `strtoull` | 23.90 | 15.91 |
| `strtoimax` | 21.53 | 17.30 |
| `strtoumax` | 22.99 | 16.19 |

## Repeatability after the build fixes

[The two-run table](profile-medians.csv) pairs all 383 case and profile
combinations from the five targets above. The second serial run on bak
used [`6f0475e`](../../../docs/integration-gate-20261227.md#follow-up-build-checks)
with the same compiler fork and CPU 0. Both runs recorded five samples
per pair. The call counts and checksums matched across runs. The two
`ns_*` columns are medians in nanoseconds per operation. A positive
`change_pct` means the second run took longer. The percentages use
unrounded medians.

The [repeat samples](repeat/) include all 1,915 observations. To rebuild
the table from the two sets of raw CSVs, run this from the repository root.

```sh
results=benchmarks/results/2026-12-27-bak
mkdir -p build
python3 -B tools/compare_profile_shootouts.py "$results" "$results/repeat" \
  extension-shootout int-profile-shootout int-shootout-cosmo \
  dns-packet-shootout threads-shootout --labels 1e2230b 6f0475e \
  > build/profile-medians.csv
cmp "$results/profile-medians.csv" build/profile-medians.csv
```

For new runs, supply the two build directories, suite names and revision
labels. The [comparison tool](../../../tools/compare_profile_shootouts.py)
requires matching CPUs, cases, profiles, call counts and checksums within
each suite. It expects five samples per case and profile by default.
Use `--samples` for other counts. Run both builds on the same machine
with the same compiler and settings.

| Suite | Pairs | Median absolute change |
| --- | ---: | ---: |
| Extensions | 206 | 1.60% |
| DNS packets | 70 | 0.89% |
| Integer profiles | 60 | 1.09% |
| C11 threads | 35 | 1.50% |
| Cosmopolitan integers | 12 | 1.91% |

Standalone GCC had lower medians than GCC/glibc on all seven DNS packet
cases in both runs. It had higher medians on all seven C11 thread cases.
The lock pair measured 26.86 ns against 8.06 ns in the repeat. All six
Nelibc Cosmopolitan integer medians remained lower, including 17.08 ns
for `strtol` against 21.12 ns with Cosmopolitan alone.

Temporary files varied much more than the other cases. In the Zig/musl
hybrid, the median for `tmpfile_close` went from 24.20 to 70.20 µs.
In standalone Zig it went from 23.96 to 33.08 µs. The two builds used
the same library sources. These runs cannot attribute the variation to
a code change.

## Other suites in the same run

[The 24 matrix CSVs](matrix/) preserve 3,940 rows from the existing
per-suite harnesses. Each file retains the compiler, libc, implementation
and its original measurement fields. The [13 additional CSVs](samples/)
contain 1,550 individual samples including terminals, filesystem calls
and network interfaces. Filenames omit the common `-shootout-matrix` or
`-shootout` suffix. These harnesses use their own sampling and affinity
settings. Compare matching cases within each file.

| GCC/glibc on bak | Host (ns) | Nelibc hybrid (ns) |
| --- | ---: | ---: |
| [64-byte memcpy](matrix/mem.csv) | 1.49 | 2.46 |
| [64-byte memcmp](matrix/mem.csv) | 1.71 | 2.69 |
| [qsort, 16 elements](matrix/qsort.csv) | 175.13 | 112.83 |
| [qsort, 4,096 elements](matrix/qsort.csv) | 243,292.18 | 241,187.06 |
| [bsearch, 4,096 elements](matrix/qsort.csv) | 36.35 | 39.67 |
| [fread, one byte](matrix/stdio.csv) | 17.95 | 12.07 |
| [fwrite, one byte](matrix/stdio.csv) | 18.50 | 14.81 |

Three details matter when interpreting these files.

- The [pathconf matrix](matrix/pathconf.csv) includes 96 untimed probes
  with zero iterations, covering regular files and invalid descriptors.
- In the [legacy IPv4 probe](matrix/inet-legacy.csv), the Zig/musl host
  returned different values for `inet_makeaddr`, `inet_netof` and
  `inet_lnaof`. All Nelibc rows matched the expected results. Exclude
  the three differing host rows from speed comparisons.
- In the [resource probe](matrix/resource.csv), glibc reported 12 CPUs,
  while musl and both standalone builds reported eight. The build user's
  affinity mask allowed eight logical CPUs.
