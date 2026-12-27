# Host profile: the standalone archive with its Linux entry point and raw
# `syscall` instructions removed, dispatching syscall numbers to a
# nelibc_host table (include/nelibc_host.h, docs/host-profile.md). The Nelua
# modules are the standalone objects unchanged. Included from the Makefile.
HOST_CFLAGS := -DNELIBC_STANDALONE -std=c11 -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude
HOST_LINK_FLAGS := -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Iinclude

$(OUT)/host-syscall-zig.o: src/host/syscall_host.c include/nelibc_host.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) $(HOST_CFLAGS) -c $< -o $@
$(OUT)/host-boot-zig.o: src/host/boot_host.c include/nelibc_host.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) $(HOST_CFLAGS) -c $< -o $@
$(OUT)/host-syscall-gcc.o: src/host/syscall_host.c include/nelibc_host.h | $(OUT)
	gcc $(HOST_CFLAGS) -fno-tree-loop-distribute-patterns -c $< -o $@
$(OUT)/host-boot-gcc.o: src/host/boot_host.c include/nelibc_host.h | $(OUT)
	gcc $(HOST_CFLAGS) -fno-tree-loop-distribute-patterns -c $< -o $@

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
# the Linux operation backend (src/sys/linux_x86_64_ops.c) removed, and the
# syscall assembly object and environment adapter swapped for the
# host-compiled ones above. The dispatcher defines nelibc_sys3/6 itself.
# Linux startup owns the initial auxiliary vector. A callback host has none.
define host-archive
	cp $< $@
	$(AR) d $@ start-linux-x86_64-standalone-$(1).o sys-linux-x86_64-standalone-$(1)-asm.o sys-ops-standalone-$(1).o environment-adapter-standalone-$(1).o syscall-adapter-standalone-$(1).o auxv_linux-standalone-$(1).o
	$(AR) rs $@ $(OUT)/sys-linux-x86_64-host-$(1)-asm.o $(OUT)/environment-adapter-host-$(1).o $(OUT)/host-syscall-$(1).o $(OUT)/host-boot-$(1).o
endef

$(OUT)/libnelibc-host-zig.a: $(OUT)/libnelibc-standalone-zig.a $(OUT)/host-syscall-zig.o $(OUT)/host-boot-zig.o $(OUT)/environment-adapter-host-zig.o $(OUT)/sys-linux-x86_64-host-zig-asm.o
	$(call host-archive,zig)
$(OUT)/libnelibc-host-gcc.a: $(OUT)/libnelibc-standalone-gcc.a $(OUT)/host-syscall-gcc.o $(OUT)/host-boot-gcc.o $(OUT)/environment-adapter-host-gcc.o $(OUT)/sys-linux-x86_64-host-gcc-asm.o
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
define host-smoke-run
	@test -z "$$($(NM) -u $(OUT)/host-smoke-$(1))"
	@$(OUT)/host-smoke-$(1) > $(OUT)/host-smoke-$(1).log 2>&1; status=$$?; cat $(OUT)/host-smoke-$(1).log; test $$status -eq 7 || { echo "host smoke ($(1)) exited $$status"; exit 1; }
	@grep -q '^host smoke: OK' $(OUT)/host-smoke-$(1).log && grep -q '^atexit handler ran' $(OUT)/host-smoke-$(1).log
endef

host-smoke-zig: $(OUT)/libnelibc-host-zig.a tools/host_smoke.c tools/host_linux.c
	$(ZIG) cc $(ZIGFLAGS) $(HOST_LINK_FLAGS) tools/host_smoke.c tools/host_linux.c $(OUT)/libnelibc-host-zig.a -o $(OUT)/host-smoke-zig
	$(call host-smoke-run,zig)
host-smoke-gcc: $(OUT)/libnelibc-host-gcc.a tools/host_smoke.c tools/host_linux.c
	gcc $(HOST_LINK_FLAGS) -fno-tree-loop-distribute-patterns tools/host_smoke.c tools/host_linux.c $(OUT)/libnelibc-host-gcc.a -o $(OUT)/host-smoke-gcc
	$(call host-smoke-run,gcc)

host-matrix: host-check-zig host-check-gcc host-smoke-zig host-smoke-gcc

# Link any Bend-emitted C file, unmodified, against the host profile and run
# it under the Linux host:
#   make host-bend-run-zig BEND_C=/path/program.c BEND_ARGS='+RTS --threads 1 --gpu off'
# The Zig (clang) driver is required: the generated file uses musttail.
BEND_C ?= $(OUT)/host-bend-hello.c
BEND_OUT ?= $(OUT)/host-bend-program
BEND_ARGS ?=
host-bend-run-zig: $(OUT)/libnelibc-host-zig.a tools/host_linux.c
	$(ZIG) cc $(ZIGFLAGS) $(HOST_LINK_FLAGS) -w -O2 $(BEND_C) tools/host_linux.c $(OUT)/libnelibc-host-zig.a -o $(BEND_OUT)
	@test -z "$$($(NM) -u $(BEND_OUT))"
	@$(BEND_OUT) $(BEND_ARGS) > $(BEND_OUT).log 2>&1; status=$$?; tail -20 $(BEND_OUT).log; test $$status -eq 0 || { echo "bend program exited $$status"; exit 1; }

# Bend runtime smoke: emit C for tools/host_bend_hello.bend with the pinned
# compiler (bend 2.0.39), run it through host-bend-run-zig, expect "hi".
# Skipped when BEND is not installed so the ordinary matrix stays light.
BEND ?= bend
host-bend-hello-zig: $(OUT)/libnelibc-host-zig.a tools/host_bend_hello.bend tools/host_linux.c
	@command -v $(BEND) >/dev/null 2>&1 || { echo 'host-bend-hello-zig: bend not found, skipped'; exit 0; }
	BEND_NO_TELEMETRY=1 $(BEND) tools/host_bend_hello.bend -o $(OUT)/host-bend-hello.c
	$(MAKE) host-bend-run-zig BEND_C=$(OUT)/host-bend-hello.c BEND_OUT=$(OUT)/host-bend-hello-zig
	@test "$$(cat $(OUT)/host-bend-hello-zig.log)" = hi || { echo 'expected hi'; exit 1; }
	@echo 'host-bend-hello-zig: Bend 2 IO.print ran through the nelibc host profile'

# Lane check with the Bend pool: tools/host_bend_parallel.bend is a fork-join
# program, so the runtime creates worker threads at --threads 4; under the
# host profile they must be created and switched to as lanes (the harness
# counts them with NELIBC_HOST_STATS=1) and the result must still be 65536.
host-bend-parallel-zig: $(OUT)/libnelibc-host-zig.a tools/host_bend_parallel.bend tools/host_linux.c
	@command -v $(BEND) >/dev/null 2>&1 || { echo 'host-bend-parallel-zig: bend not found, skipped'; exit 0; }
	BEND_NO_TELEMETRY=1 $(BEND) tools/host_bend_parallel.bend -o $(OUT)/host-bend-parallel.c
	$(ZIG) cc $(ZIGFLAGS) $(HOST_LINK_FLAGS) -w -O2 $(OUT)/host-bend-parallel.c tools/host_linux.c $(OUT)/libnelibc-host-zig.a -o $(OUT)/host-bend-parallel-zig
	@test -z "$$($(NM) -u $(OUT)/host-bend-parallel-zig)"
	@NELIBC_HOST_STATS=1 $(OUT)/host-bend-parallel-zig +RTS --threads 4 --gpu off > $(OUT)/host-bend-parallel-zig.log 2>&1; status=$$?; cat $(OUT)/host-bend-parallel-zig.log; test $$status -eq 0 || { echo "bend parallel program exited $$status"; exit 1; }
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
	@grep -q '^host smoke: OK' $(OUT)/host-smoke-snapshot-$(1).log && grep -q '^atexit handler ran' $(OUT)/host-smoke-snapshot-$(1).log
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
