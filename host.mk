# Host profile: the standalone archive with its Linux entry point and raw
# `syscall` instructions removed, dispatching syscall numbers to a
# nelibc_host table (include/nelibc_host.h, docs/host-profile.md). The Nelua
# modules are the standalone objects unchanged. Included from the Makefile.
HOST_CFLAGS := -DNELIBC_STANDALONE -std=c11 -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude
HOST_LINK_FLAGS := -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Iinclude

HOST_DISPATCH := $(addprefix src/host/,syscall_host.nelua runtime.nelua descriptors.nelua futex.nelua lanes.nelua signals.nelua)
HOST_BACKEND := $(foreach cc,gcc zig,$(OUT)/host-boot-$(cc).o $(OUT)/host-syscall-$(cc).o)
$(HOST_BACKEND): src/host/host_types.nelua include/nelibc_host.h host.mk | $(OUT)
$(OUT)/host-syscall-gcc.o $(OUT)/host-boot-gcc.o: private HOST_EXTRA := -fno-tree-loop-distribute-patterns
$(OUT)/host-syscall-zig.o $(OUT)/host-syscall-gcc.o: $(OUT)/host-syscall-%.o: $(HOST_DISPATCH)
	$(NELUA) -B -r --cc '$(PROFILE_CC_$*)' --cflags='$(HOST_CFLAGS) $(HOST_EXTRA)' -o $@ src/host/syscall_host.nelua
$(OUT)/host-boot-zig.o $(OUT)/host-boot-gcc.o: $(OUT)/host-boot-%.o: src/host/boot_host.nelua
	$(NELUA) -B -r --cc '$(PROFILE_CC_$*)' --cflags='$(HOST_CFLAGS) $(HOST_EXTRA)' -o $@ src/host/boot_host.nelua
$(OUT)/host-context-zig.o $(OUT)/host-context-gcc.o: $(OUT)/host-context-%.o: src/host/context_x86_64.S | $(OUT)
	$(PROFILE_CC_$*) -c $< -o $@

# The environment adapter, compiled for the host archive without
# nelibc_thread_detached_exit: that helper unmaps its own stack and leaves
# through a `syscall` instruction, and the dispatcher's lane version replaces
# it. Function sections, no debug info (zig cc emits it by default), and no
# unwind tables leave nothing referencing that section, so objcopy can drop it.
HOST_ADAPTER_CFLAGS := -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -g0 -ffunction-sections -fno-asynchronous-unwind-tables -fno-unwind-tables
$(OUT)/environment-adapter-host-zig.o: src/environment_adapter.c | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) $(HOST_ADAPTER_CFLAGS) -fno-addrsig -c $< -o $(OUT)/environment-adapter-host-zig-full.o
	$(OBJCOPY) --remove-section=.text.nelibc_thread_detached_exit $(OUT)/environment-adapter-host-zig-full.o $@
$(OUT)/environment-adapter-host-gcc.o: src/environment_adapter.c | $(OUT)
	gcc $(HOST_ADAPTER_CFLAGS) -fno-tree-loop-distribute-patterns -c $< -o $(OUT)/environment-adapter-host-gcc-full.o
	$(OBJCOPY) --remove-section=.text.nelibc_thread_detached_exit $(OUT)/environment-adapter-host-gcc-full.o $@

# The Linux syscall assembly object, compiled for the host archive without
# its raw syscall section (the bodies behind the weak nelibc_raw_syscall3/6
# aliases), so the dispatcher is the only definition the linker can pick. The
# lock, registry, and sigreturn helpers stay.
HOST_ASM_STRIP := --remove-section=.text.nelibc_raw_syscall --strip-symbol=nelibc_raw_syscall3 --strip-symbol=nelibc_raw_syscall6 --strip-symbol=nelibc_raw_syscall3_real --strip-symbol=nelibc_raw_syscall6_real
$(OUT)/sys-linux-x86_64-host-zig-asm.o: src/sys/linux_x86_64.S | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -g0 -c $< -o $(OUT)/sys-linux-x86_64-host-zig-asm-full.o
	$(OBJCOPY) $(HOST_ASM_STRIP) $(OUT)/sys-linux-x86_64-host-zig-asm-full.o $@
$(OUT)/sys-linux-x86_64-host-gcc-asm.o: src/sys/linux_x86_64.S | $(OUT)
	gcc -g0 -c $< -o $(OUT)/sys-linux-x86_64-host-gcc-asm-full.o
	$(OBJCOPY) $(HOST_ASM_STRIP) $(OUT)/sys-linux-x86_64-host-gcc-asm-full.o $@

# The host archive is the standalone archive with the Linux entry point and
# the Linux operation backend (src/sys/linux_x86_64_ops.nelua) removed, and the
# syscall assembly object and environment adapter swapped for the
# host-compiled ones above. The dispatcher defines nelibc_sys3/6 itself.
# Linux startup owns the initial auxiliary vector. A callback host has none.
define host-archive
	cp $< $@
	$(AR) d $@ start-linux-x86_64-standalone-$(1).o sys-linux-x86_64-standalone-$(1)-asm.o sys-ops-standalone-$(1).o environment-adapter-standalone-$(1).o syscall-standalone-$(1).o auxv_linux-standalone-$(1).o
	$(AR) rs $@ $(OUT)/sys-linux-x86_64-host-$(1)-asm.o $(OUT)/environment-adapter-host-$(1).o $(OUT)/host-syscall-$(1).o $(OUT)/host-boot-$(1).o $(OUT)/host-context-$(1).o
endef

$(OUT)/libnelibc-host-zig.a: $(OUT)/libnelibc-standalone-zig.a $(OUT)/host-syscall-zig.o $(OUT)/host-boot-zig.o $(OUT)/host-context-zig.o $(OUT)/environment-adapter-host-zig.o $(OUT)/sys-linux-x86_64-host-zig-asm.o
	$(call host-archive,zig)
$(OUT)/libnelibc-host-gcc.a: $(OUT)/libnelibc-standalone-gcc.a $(OUT)/host-syscall-gcc.o $(OUT)/host-boot-gcc.o $(OUT)/host-context-gcc.o $(OUT)/environment-adapter-host-gcc.o $(OUT)/sys-linux-x86_64-host-gcc-asm.o
	$(call host-archive,gcc)

lib-host-zig: $(OUT)/libnelibc-host-zig.a
lib-host-gcc: $(OUT)/libnelibc-host-gcc.a

# Every symbol the host archive needs is inside it or in nelibc_host, and the
# only `syscall` instruction left is nelibc_rt_sigreturn's, the restorer the
# Linux profiles install with sigaction; the dispatcher never installs it.
HOST_SYSCALL_ALLOWED := nelibc_rt_sigreturn
define host-syscall-scan
	@found="$$($(OBJDUMP) -d $(1) | awk '/^[0-9a-f]+ <.*>:$$/ { fn = $$2 } /\tsyscall/ { print fn }' | sort -u | tr -d '<>:' | grep -vx '$(HOST_SYSCALL_ALLOWED)')"; test -z "$$found" || { echo "syscall instructions in $(1): $$found"; exit 1; }
endef
define host-check
	@test -z "$$($(NM) -u $(OUT)/host-linked-$(1).o | grep -v _GLOBAL_OFFSET_TABLE_)" || { $(NM) -u $(OUT)/host-linked-$(1).o; exit 1; }
	$(call host-syscall-scan,$(OUT)/host-linked-$(1).o)
	@echo 'host archive ($(1)): no undefined symbols, no syscall instruction outside $(HOST_SYSCALL_ALLOWED)'
endef
host-check-zig: $(OUT)/libnelibc-host-zig.a
	$(ZIG) cc $(ZIGFLAGS) -nostdlib -r -Wl,--whole-archive $< -Wl,--no-whole-archive -o $(OUT)/host-linked-zig.o
	$(call host-check,zig)
host-check-gcc: $(OUT)/libnelibc-host-gcc.a
	gcc -nostdlib -r -Wl,--whole-archive $< -Wl,--no-whole-archive -o $(OUT)/host-linked-gcc.o
	$(call host-check,gcc)

# Hosted consumer: tools/host_linux.c is the "kernel" (raw Linux syscalls for
# console, memory, clock, exit); tools/host_smoke.c is the program.
define check-host-output
	@grep -q '^host smoke: OK' $(1).log && grep -q '^atexit handler ran' $(1).log
	@grep -Fxq '$(notdir $(1)): warning through the host console' $(1).log
	@grep -Eq '^host_linux: unsupported operation [0-9]+$$' $(1).log
	@grep -Fxq '$(notdir $(1)): log through the host console: Invalid argument' $(1).log
endef

define host-smoke-run
	@test -z "$$($(NM) -u $(OUT)/host-smoke-$(1))"
	@$(OUT)/host-smoke-$(1) > $(OUT)/host-smoke-$(1).log 2>&1; status=$$?; cat $(OUT)/host-smoke-$(1).log; test $$status -eq 7 || { echo "host smoke ($(1)) exited $$status"; exit 1; }
	$(call check-host-output,$(OUT)/host-smoke-$(1))
endef

host-smoke-zig: $(OUT)/libnelibc-host-zig.a tools/host_smoke.c tools/host_linux.c
	$(ZIG) cc $(ZIGFLAGS) $(HOST_LINK_FLAGS) tools/host_smoke.c tools/host_linux.c $(OUT)/libnelibc-host-zig.a -o $(OUT)/host-smoke-zig
	$(call host-smoke-run,zig)
host-smoke-gcc: $(OUT)/libnelibc-host-gcc.a tools/host_smoke.c tools/host_linux.c
	gcc $(HOST_LINK_FLAGS) -fno-tree-loop-distribute-patterns tools/host_smoke.c tools/host_linux.c $(OUT)/libnelibc-host-gcc.a -o $(OUT)/host-smoke-gcc
	$(call host-smoke-run,gcc)

# Link the Nelua probes through the same Linux callback harness as the
# ordinary C consumer. The dispatcher probe also uses the public op enum.
HOST_PROBES := $(foreach kind,boot dispatch,host-$(kind)-check-zig host-$(kind)-check-gcc)
.PHONY: $(HOST_PROBES)
host-boot-check-gcc host-dispatch-check-gcc: private HOST_EXTRA := -fno-tree-loop-distribute-patterns
host-boot-check-zig host-boot-check-gcc: host-boot-check-%: $(OUT)/libnelibc-host-%.a tools/host_boot_probe.nelua src/host/host_types.nelua
host-dispatch-check-zig host-dispatch-check-gcc: host-dispatch-check-%: $(OUT)/libnelibc-host-%.a tools/host_dispatch_probe.nelua include/nelibc_sys.h
host-boot-check-gcc host-dispatch-check-gcc: private PROBE_CC = $(PROFILE_CC_gcc)
host-boot-check-zig host-dispatch-check-zig: private PROBE_CC = $(PROFILE_CC_zig)
$(HOST_PROBES): tools/host_linux.c host.mk
	$(NELUA) -B -r --cc '$(PROBE_CC)' --cflags='$(HOST_CFLAGS) $(HOST_EXTRA)' -o $(OUT)/$@.o $(filter tools/%.nelua,$^)
	$(PROBE_CC) $(HOST_LINK_FLAGS) $(HOST_EXTRA) $(OUT)/$@.o tools/host_linux.c $(filter %.a,$^) -o $(OUT)/$@
	$(OUT)/$@

host-matrix: host-check-zig host-check-gcc host-smoke-zig host-smoke-gcc $(HOST_PROBES)

# Link any Bend-emitted C file, unmodified, against the host profile and run
# it under the Linux host:
#   make host-bend-run-zig BEND_C=/path/program.c BEND_ARGS='+RTS --threads 1 --gpu off'
# The Zig (clang) driver is required: the generated file uses musttail.
BEND_C ?= $(OUT)/host-bend-hello.c
BEND_OUT ?= $(OUT)/host-bend-program
BEND_ARGS ?=

# A recursive make would rebuild the standalone archive while other
# consumers still link it. Keep all three programs in this dependency graph.
.PHONY: host-bend-run-zig host-bend-hello-zig host-bend-parallel-zig
host-bend-run-zig host-bend-hello-zig host-bend-parallel-zig: $(OUT)/libnelibc-host-zig.a tools/host_linux.c

# Arguments: emitted C, executable, runtime arguments, optional environment.
define host-bend-run
	$(ZIG) cc $(ZIGFLAGS) $(HOST_LINK_FLAGS) -w -O2 $(1) tools/host_linux.c $(OUT)/libnelibc-host-zig.a -o $(2)
	@test -z "$$($(NM) -u $(2))"
	@$(4) $(2) $(3) > $(2).log 2>&1; status=$$?; tail -20 $(2).log; test $$status -eq 0 || { echo "$(2) exited $$status"; exit 1; }
endef

host-bend-run-zig: $(BEND_C)
	$(call host-bend-run,$(BEND_C),$(BEND_OUT),$(BEND_ARGS))

# Always exercise the selected Bend compiler when a smoke is requested.
BEND ?= bend
HOST_BEND_SOURCES := $(OUT)/host-bend-hello.c $(OUT)/host-bend-parallel.c
.PHONY: $(HOST_BEND_SOURCES)
$(HOST_BEND_SOURCES): $(OUT)/host-bend-%.c: tools/host_bend_%.bend | $(OUT)
	BEND_NO_TELEMETRY=1 $(BEND) $< -o $@

host-bend-hello-zig: $(OUT)/host-bend-hello.c
	$(call host-bend-run,$<,$(OUT)/host-bend-hello-zig,$(BEND_ARGS))
	@test "$$(cat $(OUT)/host-bend-hello-zig.log)" = hi || { echo 'expected hi'; exit 1; }
	@echo 'host-bend-hello-zig: Bend 2 IO.print ran through the nelibc host profile'

# The fork-join program must create and switch to three worker lanes.
host-bend-parallel-zig: $(OUT)/host-bend-parallel.c
	$(call host-bend-run,$<,$(OUT)/host-bend-parallel-zig,+RTS --threads 4 --gpu off,NELIBC_HOST_STATS=1)
	@grep -qx 65536 $(OUT)/host-bend-parallel-zig.log || { echo 'expected 65536'; exit 1; }
	@grep -q 'lanes created 3, lane switches [1-9]' $(OUT)/host-bend-parallel-zig.log || { echo 'expected three worker lanes that ran'; exit 1; }
	@echo 'host-bend-parallel-zig: Bend 2 fork-join workers ran as lanes through the nelibc host profile'

# Generated-C snapshot of the host archive (tools/host_snapshot.sh): the
# Nelua modules lowered to C by the pinned Nelua, the C and assembly sources,
# the headers, and a plain Makefile. A consumer needs a C compiler, ar, and
# objcopy only. host-snapshot-check-* rebuilds the archive from the snapshot
# with that compiler, requires no undefined symbols, and runs the hosted smoke.
HOST_SNAPSHOT ?= $(OUT)/host-snapshot
host-snapshot: tools/host_snapshot.sh | $(OUT)
	sh tools/host_snapshot.sh '$(NELUA)' $(HOST_SNAPSHOT)

define host-snapshot-check
	+$(MAKE) -C $(HOST_SNAPSHOT) CC='$(2)' AR='$(AR)' OBJCOPY='$(OBJCOPY)' O=obj-$(1) all
	$(2) -nostdlib -r -Wl,--whole-archive $(HOST_SNAPSHOT)/obj-$(1)/libnelibc-host.a -Wl,--no-whole-archive -o $(OUT)/host-snapshot-linked-$(1).o
	@test -z "$$($(NM) -u $(OUT)/host-snapshot-linked-$(1).o | grep -v _GLOBAL_OFFSET_TABLE_)" || { $(NM) -u $(OUT)/host-snapshot-linked-$(1).o; exit 1; }
	$(call host-syscall-scan,$(OUT)/host-snapshot-linked-$(1).o)
	$(2) $(HOST_LINK_FLAGS) $(3) tools/host_smoke.c tools/host_linux.c $(HOST_SNAPSHOT)/obj-$(1)/libnelibc-host.a -o $(OUT)/host-smoke-snapshot-$(1)
	@test -z "$$($(NM) -u $(OUT)/host-smoke-snapshot-$(1))"
	@$(OUT)/host-smoke-snapshot-$(1) > $(OUT)/host-smoke-snapshot-$(1).log 2>&1; status=$$?; cat $(OUT)/host-smoke-snapshot-$(1).log; test $$status -eq 7 || { echo "host snapshot smoke ($(1)) exited $$status"; exit 1; }
	$(call check-host-output,$(OUT)/host-smoke-snapshot-$(1))
	@echo 'host snapshot ($(1)): archive built from generated C, no undefined symbols, hosted smoke passed'
endef

host-snapshot-check-zig: host-snapshot tools/host_smoke.c tools/host_linux.c
	$(call host-snapshot-check,zig,$(ZIG) cc $(ZIGFLAGS),)
host-snapshot-check-gcc: host-snapshot tools/host_smoke.c tools/host_linux.c
	$(call host-snapshot-check,gcc,gcc,-fno-tree-loop-distribute-patterns)

host-snapshot-matrix: host-snapshot-check-zig host-snapshot-check-gcc

# Check the complete symbol sets separately from rebuilding the snapshot.
# A missing adapter can leave a self-contained archive with fewer APIs.
.PHONY: host-exports-matrix
host-exports-matrix: host-check-gcc host-check-zig host-snapshot-matrix
	@set -e; for cc in gcc zig; do \
		for base in host host-snapshot; do \
			$(NM) -g --defined-only $(OUT)/$$base-linked-$$cc.o > $(OUT)/$$base-$$cc.nm; \
			awk '{print $$2, $$3}' $(OUT)/$$base-$$cc.nm | LC_ALL=C sort > $(OUT)/$$base-$$cc.exports; \
		done; \
		diff -u $(OUT)/host-$$cc.exports $(OUT)/host-snapshot-$$cc.exports; \
		echo "host snapshot ($$cc) matches the host archive exports"; \
	done
