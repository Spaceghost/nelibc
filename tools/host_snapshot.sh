#!/bin/sh
# Emit a generated-C snapshot of the host profile: every Nelua module of the
# host archive lowered to C with the pinned Nelua, beside the C and assembly
# sources it links with and a plain Makefile. A consumer builds
# libnelibc-host.a from the snapshot with a C compiler, ar, and objcopy; no
# Nelua is needed.
#
# usage: tools/host_snapshot.sh "<nelua command>" <output directory>
set -eu
NELUA=$1
OUT=$2
case "$OUT" in
  ''|/|.|..) echo "host_snapshot: refusing output directory '$OUT'" >&2; exit 2 ;;
esac
if [ -e "$OUT" ] && [ ! -f "$OUT/SNAPSHOT" ]; then
  echo "host_snapshot: $OUT exists and is not a previous snapshot" >&2
  exit 2
fi
rm -rf "$OUT/src" "$OUT/include" "$OUT/obj-"* "$OUT/Makefile" "$OUT/SNAPSHOT"
mkdir -p "$OUT/src"
cp -R include "$OUT/include"

# name  source  (the extra per-object cflags live in the generated Makefile)
MODULES='
string_locale src/string_locale_standalone.nelua
string src/string.nelua
inet src/inet.nelua
inet_globals src/inet_globals.nelua
netif src/netif.nelua
ifaddrs src/ifaddrs.nelua
netdb src/netdb.nelua
netdb_dns src/netdb_dns.nelua
netdb_files src/netdb_files.nelua
netdb_legacy src/netdb_legacy.nelua
dns_name src/dns_name.nelua
dl_standalone src/dl_standalone.nelua
pty_standalone src/pty_standalone.nelua
fcntl src/fcntl.nelua
exec src/exec.nelua
ipc src/ipc.nelua
semaphore src/semaphore.nelua
dns_records src/dns_records.nelua
dns_comp src/dns_comp.nelua
memory src/memory.nelua
ctype src/ctype.nelua
stdlib src/stdlib.nelua
locale src/locale_standalone.nelua
monetary src/monetary.nelua
stdlib_exit src/stdlib_exit_standalone.nelua
search src/search_standalone.nelua
regex src/regex_standalone.nelua
pwd src/pwd_standalone.nelua
termios src/termios_standalone.nelua
wordexp src/wordexp_standalone.nelua
glob src/glob.nelua
ftw src/ftw.nelua
err src/err.nelua
syslog src/syslog.nelua
catalog src/catalog.nelua
crypt src/crypt_standalone.nelua
extras src/extras_standalone.nelua
iconv src/iconv_standalone.nelua
stdlib_float src/stdlib_float.nelua
sys_linux_x86_64 src/sys/linux_x86_64.nelua
errno src/errno/standalone.nelua
thread src/thread.nelua
alloc src/alloc.nelua
alloc_exports src/alloc/standalone_exports.nelua
boot_host src/host/boot_host.nelua
syscall_host src/host/syscall_host.nelua
spawn src/spawn_standalone.nelua
popen src/popen.nelua
mqueue src/mqueue.nelua
mntent src/mntent.nelua
unistd src/unistd.nelua
stdio src/stdio.nelua
stdio_lock src/stdio_lock.nelua
stdio_startup_stub src/stdio_startup_stub.nelua
math_core src/math_core.nelua
complex_abi src/complex_abi.nelua
credential_adapter src/credential_adapter.nelua
fenv src/fenv_standalone.nelua
'
echo "$MODULES" | while read -r name source; do
  [ -n "$name" ] || continue
  set --
  case "$name" in unistd|stdio|stdio_lock|credential_adapter) set -- -D NELIBC_STANDALONE=true ;; esac
  $NELUA -c -r "$@" -o "$OUT/src/$name.c" "$source"
done

cp src/environment_adapter.c "$OUT/src/environment_adapter.c"
cp src/host/context_x86_64.S "$OUT/src/context_x86_64.S"
cp src/sys/linux_x86_64.S "$OUT/src/linux_x86_64.S"
cp src/memory_x86_64.S "$OUT/src/memory_x86_64.S"
cp src/math_core_x86_64.S "$OUT/src/math_core_x86_64.S"
cp src/setjmp_x86_64.S "$OUT/src/setjmp_x86_64.S"

{
  echo "nelibc $(git rev-parse HEAD 2>/dev/null || echo unknown)"
  echo "nelua $($NELUA --version 2>/dev/null | head -1)"
  echo "generated $(date -u +%Y-%m-%dT%H:%M:%SZ)"
} > "$OUT/SNAPSHOT"

cat > "$OUT/Makefile" <<'MK'
# Nelibc host profile, generated-C snapshot. Builds libnelibc-host.a with a C
# compiler, ar, and objcopy; see docs/host-profile.md in the Nelibc tree.
#   make CC='zig cc -mcpu=x86_64'      or      make CC=gcc
# O selects the object/archive directory so several compilers can coexist.
CC ?= cc
AR ?= ar
OBJCOPY ?= objcopy
O ?= .

CFLAGS_BASE := -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude
# GCC turns byte loops back into memcpy/memset calls; this library is them.
GCC_ONLY := $(shell $(CC) --version 2>/dev/null | head -1 | grep -q -i 'gcc' && echo -fno-tree-loop-distribute-patterns)
CFLAGS_stdlib := -ftls-model=local-exec
CFLAGS_errno := -ftls-model=local-exec
CFLAGS_dl_standalone := -ftls-model=local-exec
CFLAGS_syscall_host := -std=c11
CFLAGS_boot_host := -std=c11
# Clang-only: no address-significance table, so objcopy can drop a section.
CLANG_ONLY := $(shell $(CC) --version 2>/dev/null | head -1 | grep -q -i 'clang' && echo -fno-addrsig)
CFLAGS_environment_adapter := -g0 -ffunction-sections -fno-asynchronous-unwind-tables -fno-unwind-tables $(CLANG_ONLY)

# The generator owns src/. Every copied or generated C source belongs
# in the archive. Only environment_adapter needs post-processing.
C_OBJECTS := $(filter-out environment_adapter,$(basename $(notdir $(wildcard src/*.c))))
OBJECTS := $(addprefix $(O)/,$(addsuffix .o,$(C_OBJECTS))) \
  $(O)/environment_adapter_host.o \
  $(O)/linux_x86_64_host.o $(O)/context_x86_64.o $(O)/memory_x86_64.o $(O)/math_core_x86_64.o $(O)/setjmp_x86_64.o

all: $(O)/libnelibc-host.a

$(O):
	mkdir -p $@

$(O)/libnelibc-host.a: $(OBJECTS)
	rm -f $@
	$(AR) rcs $@ $(OBJECTS)

$(O)/%.o: src/%.c | $(O)
	$(CC) $(CFLAGS_BASE) $(GCC_ONLY) $(CFLAGS_$*) -c $< -o $@

# The Linux syscall helper object keeps its lock, registry, and sigreturn
# helpers but loses the raw syscall section and the weak aliases to it, so
# the host dispatcher is the only definition the linker can pick.
$(O)/linux_x86_64_host.o: src/linux_x86_64.S | $(O)
	$(CC) -g0 -c $< -o $(O)/linux_x86_64.o
	$(OBJCOPY) --remove-section=.text.nelibc_raw_syscall --strip-symbol=nelibc_raw_syscall3 --strip-symbol=nelibc_raw_syscall6 --strip-symbol=nelibc_raw_syscall3_real --strip-symbol=nelibc_raw_syscall6_real $(O)/linux_x86_64.o $@

# The environment adapter's nelibc_thread_detached_exit unmaps its own stack
# and leaves through a `syscall` instruction; the dispatcher's lane version
# replaces it, so the section goes.
$(O)/environment_adapter_host.o: $(O)/environment_adapter.o
	$(OBJCOPY) --remove-section=.text.nelibc_thread_detached_exit $< $@

$(O)/context_x86_64.o: src/context_x86_64.S | $(O)
	$(CC) -c $< -o $@
$(O)/memory_x86_64.o: src/memory_x86_64.S | $(O)
	$(CC) -c $< -o $@
$(O)/math_core_x86_64.o: src/math_core_x86_64.S | $(O)
	$(CC) -c $< -o $@
$(O)/setjmp_x86_64.o: src/setjmp_x86_64.S | $(O)
	$(CC) -c $< -o $@

clean:
	rm -f $(OBJECTS) $(O)/linux_x86_64.o $(O)/environment_adapter.o $(O)/libnelibc-host.a

.PHONY: all clean
MK
echo "host snapshot written to $OUT"
