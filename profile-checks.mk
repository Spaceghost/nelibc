# Compile the same consumer against each x86-64 archive. Use Zig to link
# TinyCC objects, as in lib-consumer-standalone-tcc.
CHECK_DIR := $(OUT)/checks
CHECK_HYBRID := gcc zig zig-musl tcc
CHECK_STATIC := standalone-gcc standalone-zig standalone-tcc
CHECK_PROFILES := $(CHECK_HYBRID) $(CHECK_STATIC)
CHECK_FLAGS := -O2 -fno-builtin -fno-sanitize=all
CHECK_STANDALONE := -DNELIBC_STANDALONE -ffreestanding -fno-stack-protector \
	-nostdlib -static -no-pie -fno-pie -Wl,-e,_start
CHECK_ZIG = $(ZIG) cc $(ZIGFLAGS)
CHECK_MUSL = $(CHECK_ZIG) -target x86_64-linux-musl -static

.PHONY: math-header-smoke
math-header-smoke: tools/math_header_smoke.c include/math.h include/tgmath.h | $(CHECK_DIR)
	@set -e; for std in c11 c2x; do \
		gcc -std=$$std -Iinclude -DNELIBC_STANDALONE -ffreestanding -Werror -c $< -o $(CHECK_DIR)/math-header-gcc-$$std.o; \
		$(CHECK_ZIG) -std=$$std -Iinclude -DNELIBC_STANDALONE -ffreestanding -Werror -c $< -o $(CHECK_DIR)/math-header-zig-$$std.o; \
	done

smoke-matrix: math-header-smoke

$(CHECK_DIR):
	mkdir -p $@

# Compile each Nelua consumer once and link it against all three archives.
define nelua-standalone-check
$(CHECK_DIR)/$(1).o: tools/$(1)_smoke.nelua profile-checks.mk | $(CHECK_DIR)
	$$(NELUA) -B -r --cc gcc --cflags='-DNELIBC_STANDALONE -Iinclude -fno-builtin -ffreestanding -fno-stack-protector -fno-pie' -o $$@ $$<

$(addprefix $(CHECK_DIR)/$(1)-,$(CHECK_STATIC)): $(CHECK_DIR)/$(1)-%: $(CHECK_DIR)/$(1).o $(OUT)/libnelibc-%.a
	gcc -nostdlib -static -no-pie -Wl,-e,_start,-z,noexecstack $$^ -o $$@

.PHONY: smoke-$(1)
smoke-$(1): $(addprefix $(CHECK_DIR)/$(1)-,$(CHECK_STATIC))
	@set -e; for exe in $$^; do echo "Running $$$$exe"; "$$$$exe"; done

smoke-matrix: smoke-$(1)
endef
$(foreach test,variadic streams,$(eval $(call nelua-standalone-check,$(test))))

# Generate each Nelua caller once for a given set of feature switches.
# The public headers, compiler and linker still come from the target profile.
CALLER_DIR := $(OUT)/callers
.SECONDEXPANSION:
caller-deps = $(if $(filter %_bench,$(1)),tools/profile_bench.nelua) \
              $(if $(filter dns_packet_%,$(1)),tools/dns_packet_fixture.nelua)
define generate-caller
$(CALLER_DIR)/%-$(1).c: tools/%.nelua profile-checks.mk $$$$(call caller-deps,$$$$*)
	mkdir -p $$(@D)
	$$(NELUA) -c -r --cc gcc $(2) -o $$@ $$<
endef
$(eval $(call generate-caller,common))
$(eval $(call generate-caller,standalone,-D NELIBC_STANDALONE))
$(eval $(call generate-caller,reference,-D NELIBC_REFERENCE))
$(eval $(call generate-caller,musl,-D NELIBC_REFERENCE -D NELIBC_MUSL_REFERENCE))

# Only callers with different code paths need separate translations.
PROFILE_CALLERS := extension_bench paths_bench
caller-mode = $(if $(filter $(PROFILE_CALLERS),$(1)),$(2),common)
check-source = $(if $(wildcard tools/$(1).nelua),$(CALLER_DIR)/$(1)-$(call caller-mode,$(1),$(2)).c,tools/$(1).c)
CHECK_FEATURES = $(if $(filter $(CALLER_DIR)/%,$<),-D_GNU_SOURCE)
$(CHECK_DIR)/%-gcc: $$(call check-source,$$*,common) $(OUT)/libnelibc-gcc.a | $(CHECK_DIR)
	gcc $(CHECK_FLAGS) $(CHECK_FEATURES) -Iinclude $(filter %.c %.a,$^) -o $@
$(CHECK_DIR)/%-zig: $$(call check-source,$$*,common) $(OUT)/libnelibc-zig.a | $(CHECK_DIR)
	$(CHECK_ZIG) $(CHECK_FLAGS) $(CHECK_FEATURES) -Iinclude $(filter %.c %.a,$^) -o $@
$(CHECK_DIR)/%-zig-musl: $$(call check-source,$$*,common) $(OUT)/libnelibc-zig-musl.a | $(CHECK_DIR)
	$(CHECK_MUSL) $(CHECK_FLAGS) $(CHECK_FEATURES) -Iinclude $(MUSL_STDIO_WRAP_FLAGS) $(filter %.c %.a,$^) -o $@
$(CHECK_DIR)/%-tcc: $$(call check-source,$$*,common) $(OUT)/libnelibc-tcc.a | $(CHECK_DIR)
	$(CHECK_ZIG) $(CHECK_FLAGS) $(CHECK_FEATURES) -Iinclude $(filter %.c %.a,$^) $(TCC_LIBTCC1) -o $@
$(CHECK_DIR)/%-standalone-gcc: $$(call check-source,$$*,standalone) $(OUT)/libnelibc-standalone-gcc.a | $(CHECK_DIR)
	gcc $(CHECK_FLAGS) $(CHECK_FEATURES) $(CHECK_STANDALONE) -Iinclude $< -Wl,--whole-archive $(filter %.a,$^) -Wl,--no-whole-archive -o $@
$(CHECK_DIR)/%-standalone-zig: $$(call check-source,$$*,standalone) $(OUT)/libnelibc-standalone-zig.a | $(CHECK_DIR)
	$(CHECK_ZIG) $(CHECK_FLAGS) $(CHECK_FEATURES) $(CHECK_STANDALONE) -Iinclude $< -Wl,--whole-archive $(filter %.a,$^) -Wl,--no-whole-archive -o $@
$(CHECK_DIR)/%-standalone-tcc: $$(call check-source,$$*,standalone) $(OUT)/libnelibc-standalone-tcc.a | $(CHECK_DIR)
	$(CHECK_ZIG) $(CHECK_FLAGS) $(CHECK_FEATURES) $(CHECK_STANDALONE) -Iinclude $< -Wl,--whole-archive $(filter %.a,$^) -Wl,--no-whole-archive -o $@

.PHONY: smoke-dns-name
smoke-dns-name: $(addprefix $(CHECK_DIR)/dns_name_smoke-,$(CHECK_PROFILES))
	@set -e; for exe in $^; do \
		$(NM) -g --defined-only "$$exe" | grep -q ' T dn_expand$$'; \
		$(NM) -g --defined-only "$$exe" | grep -q ' T dn_skipname$$'; \
		echo "Running $$exe"; "$$exe"; \
	done

DNS_PACKET_BINS := $(addprefix $(CHECK_DIR)/dns_packet_smoke-,$(CHECK_PROFILES))
DNS_PACKET_REFS := $(addprefix $(CHECK_DIR)/dns_packet_smoke-host-,gcc zig musl)
$(DNS_PACKET_BINS) $(DNS_PACKET_REFS): tools/dns_packet_fixture.h include/arpa/nameser.h include/resolv.h
.PHONY: smoke-dns-packet
smoke-dns-packet: $(DNS_PACKET_BINS)
	@set -e; for exe in $^; do \
		$(NM) -g --defined-only "$$exe" > "$$exe.symbols"; \
		for sym in dn_comp ns_name_uncompress ns_initparse ns_msg_getflag ns_parserr ns_skiprr; do \
			grep -q " T $$sym$$" "$$exe.symbols"; \
		done; \
		echo "Running $$exe"; "$$exe"; \
	done

.PHONY: smoke-dns-reference
smoke-dns-reference: $(DNS_PACKET_REFS)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

smoke-matrix: smoke-dns-name smoke-dns-packet smoke-dns-reference

.PHONY: smoke-auxv
AUXV_SMOKES := $(addprefix $(CHECK_DIR)/auxv_smoke-,$(CHECK_STATIC))
$(AUXV_SMOKES): tools/auxv_checks.h tools/auxv_linux.h include/sys/auxv.h
smoke-auxv: $(AUXV_SMOKES)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

smoke-matrix: smoke-auxv

.PHONY: smoke-standalone-api
$(CHECK_DIR)/standalone_api_smoke-%: private CHECK_FLAGS += -Wl,--wrap=nelibc_sys3
smoke-standalone-api: $(addprefix $(CHECK_DIR)/standalone_api_smoke-,$(CHECK_STATIC))
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

SIGNAL_API_SMOKES := $(addprefix $(CHECK_DIR)/signal_api_smoke-,$(CHECK_STATIC))
$(SIGNAL_API_SMOKES): include/signal.h
.PHONY: smoke-signal-api
smoke-signal-api: $(SIGNAL_API_SMOKES)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

DIAGNOSTIC_HEADERS := include/err.h include/errno.h include/syslog.h include/sys/syslog.h
DIAGNOSTIC_WRAP := -Wl,--wrap=connect,--wrap=open,--wrap=send
DIAGNOSTIC_SMOKES := $(addprefix $(CHECK_DIR)/diagnostics_smoke-,$(CHECK_STATIC))
$(DIAGNOSTIC_SMOKES): $(DIAGNOSTIC_HEADERS)
$(DIAGNOSTIC_SMOKES): private CHECK_FLAGS += $(DIAGNOSTIC_WRAP)
.PHONY: smoke-diagnostics
smoke-diagnostics: $(DIAGNOSTIC_SMOKES)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

CATALOG_SMOKES := $(addprefix $(CHECK_DIR)/catalog_smoke-,$(CHECK_STATIC))
$(CATALOG_SMOKES): include/nl_types.h include/langinfo.h tools/auxv_linux.h
.PHONY: smoke-catalog smoke-catalog-gnu
smoke-catalog: $(CATALOG_SMOKES)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

# Additional interoperability check when GNU gencat is installed.
GENCAT ?= gencat
$(CHECK_DIR)/messages.cat: tools/catalog_messages.msg | $(CHECK_DIR)
	LC_ALL=C $(GENCAT) --new $@ $<
smoke-catalog-gnu: $(CATALOG_SMOKES) $(CHECK_DIR)/catalog_smoke-host-gcc $(CHECK_DIR)/messages.cat
	@set -e; for exe in $(filter-out %.cat,$^); do echo "Running $$exe with GNU gencat"; "$$exe" $(CHECK_DIR)/messages.cat; done

CATALOG_PROFILES := host-gcc $(CHECK_STATIC)
CATALOG_BENCH := $(addprefix $(CHECK_DIR)/catalog_bench-,$(CATALOG_PROFILES))
$(CATALOG_BENCH): tools/profile_bench.nelua include/nl_types.h
.PHONY: catalog-shootout
catalog-shootout: $(CATALOG_BENCH) $(CHECK_DIR)/messages.cat tools/profile_shootout.py
	NELIBC_CATALOG=$(CHECK_DIR)/messages.cat python3 tools/profile_shootout.py --out $(OUT)/catalog-shootout.csv \
		$(foreach p,$(CATALOG_PROFILES),$(p)=$(CHECK_DIR)/catalog_bench-$(p))

FORMAT_BOUNDS := $(addprefix $(CHECK_DIR)/format_bounds_smoke-,$(CHECK_PROFILES))
$(FORMAT_BOUNDS): include/stdio.h include/nelibc_stdio_standalone.h
.PHONY: smoke-format-bounds
smoke-format-bounds: $(FORMAT_BOUNDS)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

LOCALE_SMOKES := $(addprefix $(CHECK_DIR)/locale_smoke-,$(CHECK_STATIC))
$(LOCALE_SMOKES): include/locale.h include/langinfo.h include/monetary.h
.PHONY: smoke-locale
smoke-locale: $(LOCALE_SMOKES)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

MONETARY_SMOKES := $(addprefix $(CHECK_DIR)/monetary_smoke-,$(CHECK_STATIC))
$(MONETARY_SMOKES): include/monetary.h include/locale.h
.PHONY: smoke-monetary
smoke-monetary: $(MONETARY_SMOKES)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

# The C locale is always available. Select de_DE.UTF-8 on hosts with its data.
MONETARY_LOCALE ?= C
MONETARY_DIFFS := $(addprefix $(CHECK_DIR)/monetary_diff-,$(CHECK_STATIC))
$(MONETARY_DIFFS): include/monetary.h include/locale.h
.PHONY: diff-monetary
diff-monetary: $(CHECK_DIR)/monetary_diff-host-gcc $(MONETARY_DIFFS)
	@set -e; "$<" "$(MONETARY_LOCALE)" > "$<.txt"; \
	for exe in $(MONETARY_DIFFS); do \
		echo "Comparing $$exe in $(MONETARY_LOCALE)"; \
		"$$exe" "$(MONETARY_LOCALE)" > "$$exe.txt"; diff -u "$<.txt" "$$exe.txt"; \
	done

MONETARY_PROFILES := host-gcc $(CHECK_STATIC)
MONETARY_BENCH := $(addprefix $(CHECK_DIR)/monetary_bench-,$(MONETARY_PROFILES))
$(MONETARY_BENCH): tools/profile_bench.nelua include/monetary.h include/locale.h
.PHONY: monetary-shootout
monetary-shootout: $(MONETARY_BENCH) tools/profile_shootout.py
	python3 tools/profile_shootout.py --out $(OUT)/monetary-shootout.csv \
		$(foreach p,$(MONETARY_PROFILES),$(p)=$(CHECK_DIR)/monetary_bench-$(p))

smoke-matrix: smoke-standalone-api smoke-signal-api smoke-catalog smoke-diagnostics smoke-format-bounds smoke-locale smoke-monetary

DIAGNOSTIC_PROFILES := host-gcc host-musl $(CHECK_STATIC)
DIAGNOSTIC_BENCH := $(addprefix $(CHECK_DIR)/diagnostics_bench-,$(DIAGNOSTIC_PROFILES))
$(DIAGNOSTIC_BENCH): tools/profile_bench.nelua $(DIAGNOSTIC_HEADERS)
.PHONY: diagnostics-shootout
diagnostics-shootout: $(DIAGNOSTIC_BENCH) tools/profile_shootout.py
	python3 tools/profile_shootout.py --out $(OUT)/diagnostics-shootout.csv \
		$(foreach p,$(DIAGNOSTIC_PROFILES),$(p)=$(CHECK_DIR)/diagnostics_bench-$(p))

SIGNAL_PROFILES := host-gcc host-musl $(CHECK_STATIC)
SIGNAL_BENCH := $(addprefix $(CHECK_DIR)/signal_bench-,$(SIGNAL_PROFILES))
$(SIGNAL_BENCH): tools/profile_bench.nelua
.PHONY: signal-shootout
signal-shootout: $(SIGNAL_BENCH) tools/profile_shootout.py
	python3 tools/profile_shootout.py --out $(OUT)/signal-shootout.csv \
		$(foreach p,$(SIGNAL_PROFILES),$(p)=$(CHECK_DIR)/signal_bench-$(p))

PATH_PROFILES := host-gcc host-musl $(CHECK_STATIC)
# Zig's bundled musl does not descend into a second directory at limit 1.
# Do not compare its partial traversal with profiles that visit all files.
$(CHECK_DIR)/paths_smoke-host-musl $(CHECK_DIR)/paths_bench-host-musl: private CHECK_FLAGS += -DNELIBC_MUSL_REFERENCE
PATH_SMOKES := $(addprefix $(CHECK_DIR)/paths_smoke-,$(PATH_PROFILES))
$(PATH_SMOKES): include/ftw.h include/glob.h include/sys/stat.h
.PHONY: smoke-paths
smoke-paths: $(PATH_SMOKES)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

PATH_FAULTS := $(addprefix $(CHECK_DIR)/paths_fault_smoke-,$(CHECK_STATIC))
$(PATH_FAULTS): private CHECK_FLAGS += -Wl,--wrap=malloc,--wrap=calloc,--wrap=realloc,--wrap=free \
	-Wl,--wrap=opendir,--wrap=readdir,--wrap=closedir
.PHONY: smoke-path-errors
smoke-path-errors: $(PATH_FAULTS)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

smoke-matrix: smoke-paths smoke-path-errors

PATH_BENCH := $(addprefix $(CHECK_DIR)/paths_bench-,$(PATH_PROFILES))
$(PATH_BENCH): tools/profile_bench.nelua include/ftw.h include/glob.h
.PHONY: paths-shootout
paths-shootout: $(PATH_BENCH) tools/profile_shootout.py
	python3 tools/profile_shootout.py --out $(OUT)/paths-shootout.csv \
		$(foreach p,$(PATH_PROFILES),$(p)=$(CHECK_DIR)/paths_bench-$(p))

.PHONY: smoke-quick-exit
smoke-quick-exit: $(addprefix $(CHECK_DIR)/quick_exit_smoke-,host-gcc host-musl $(CHECK_STATIC))
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

smoke-matrix: smoke-quick-exit

.PHONY: smoke-uchar
UCHAR_SMOKES := $(addprefix $(CHECK_DIR)/uchar_smoke-,host-gcc host-musl $(CHECK_STATIC))
$(UCHAR_SMOKES): include/uchar.h include/nelibc_mbstate.h
smoke-uchar: $(UCHAR_SMOKES)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

smoke-matrix: smoke-uchar

.PHONY: smoke-stdio-ext
smoke-stdio-ext: $(addprefix $(CHECK_DIR)/stdio_ext_smoke-,host-gcc host-musl $(CHECK_STATIC))
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

smoke-matrix: smoke-stdio-ext

.PHONY: smoke-stdio-unlocked
$(CHECK_DIR)/stdio_unlocked_smoke-%: private CHECK_FLAGS += -Wl,--wrap=nelibc_stdio_lock
smoke-stdio-unlocked: $(addprefix $(CHECK_DIR)/stdio_unlocked_smoke-,$(CHECK_STATIC))
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

smoke-matrix: smoke-stdio-unlocked

# Zig's glibc stubs omit libresolv's record readers. Compile the same
# consumer with Zig and link it against the installed glibc and libresolv.
$(CHECK_DIR)/dns_packet_%-host-zig: $$(call check-source,dns_packet_$$*,reference) | $(CHECK_DIR)
	$(CHECK_ZIG) $(CHECK_FLAGS) $(CHECK_FEATURES) -DNELIBC_REFERENCE -c $< -o $@.o
	gcc $@.o -lresolv -o $@

$(CHECK_DIR)/%-host-gcc: $$(call check-source,$$*,reference) | $(CHECK_DIR)
	gcc $(CHECK_FLAGS) $(CHECK_FEATURES) -DNELIBC_REFERENCE $< -lresolv -o $@
$(CHECK_DIR)/%-host-zig: $$(call check-source,$$*,reference) | $(CHECK_DIR)
	$(CHECK_ZIG) $(CHECK_FLAGS) $(CHECK_FEATURES) -DNELIBC_REFERENCE $< -lresolv -o $@
$(CHECK_DIR)/%-host-musl: $$(call check-source,$$*,musl) | $(CHECK_DIR)
	$(CHECK_MUSL) $(CHECK_FLAGS) $(CHECK_FEATURES) -DNELIBC_REFERENCE $< -o $@

EXTENSION_PROFILES := host-gcc gcc standalone-gcc host-zig zig standalone-zig tcc standalone-tcc host-musl zig-musl
EXTENSION_BINS := $(addprefix $(CHECK_DIR)/extension_bench-,$(EXTENSION_PROFILES))
DNS_PACKET_BENCH := $(addprefix $(CHECK_DIR)/dns_packet_bench-,$(EXTENSION_PROFILES))
$(DNS_PACKET_BENCH): tools/dns_packet_fixture.nelua include/arpa/nameser.h include/resolv.h
$(DNS_PACKET_BENCH) $(EXTENSION_BINS): tools/profile_bench.nelua
.PHONY: dns-packet-shootout
dns-packet-shootout: $(DNS_PACKET_BENCH) tools/profile_shootout.py
	python3 tools/profile_shootout.py --out $(OUT)/dns-packet-shootout.csv \
		$(foreach p,$(EXTENSION_PROFILES),$(p)=$(CHECK_DIR)/dns_packet_bench-$(p))

.PHONY: extension-shootout
extension-shootout: $(EXTENSION_BINS) tools/profile_shootout.py
	python3 tools/profile_shootout.py --out $(OUT)/extension-shootout.csv \
		$(foreach p,$(EXTENSION_PROFILES),$(p)=$(CHECK_DIR)/extension_bench-$(p))

.PHONY: profile-shootout-check
profile-shootout-check:
	python3 -B tools/test_profile_shootout.py

shootout-matrix: profile-shootout-check extension-shootout dns-packet-shootout

.PHONY: smoke-pty-session
$(CHECK_DIR)/pty_session_smoke-%: private CHECK_FLAGS += -Wl,--wrap=fork,--wrap=setsid,--wrap=dup2
smoke-pty-session: $(addprefix $(CHECK_DIR)/pty_session_smoke-,$(CHECK_PROFILES))
	@set -e; for exe in $^; do \
		for name in ttyname login_tty forkpty; do \
			$(NM) -g --defined-only "$$exe" | grep -q " T $$name\$$"; \
		done; \
		echo "Running $$exe"; "$$exe"; \
	done

smoke-matrix: smoke-pty-session

.PHONY: smoke-integers
INTEGER_SMOKES := $(addprefix $(CHECK_DIR)/integer_smoke-,$(CHECK_PROFILES))
$(INTEGER_SMOKES): tools/integer_checks.h
smoke-integers: $(INTEGER_SMOKES)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

smoke-matrix: smoke-integers

# Keep the existing per-compiler median CSVs. This variant also checks
# the intmax_t conversions and records interleaved standalone samples.
$(CHECK_DIR)/int_bench-%: private CHECK_FLAGS += -DNELIBC_RAW_BENCH
.PHONY: int-profile-shootout
int-profile-shootout: $(addprefix $(CHECK_DIR)/int_bench-,$(EXTENSION_PROFILES)) tools/profile_shootout.py
	python3 tools/profile_shootout.py --out $(OUT)/int-profile-shootout.csv \
		$(foreach p,$(EXTENSION_PROFILES),$(p)=$(CHECK_DIR)/int_bench-$(p))

shootout-matrix: int-profile-shootout

.PHONY: smoke-threads
THREAD_SMOKES := $(addprefix $(CHECK_DIR)/threads_smoke-,$(CHECK_STATIC))
$(THREAD_SMOKES): include/threads.h
smoke-threads: $(THREAD_SMOKES)
	@set -e; for exe in $^; do echo "Running $$exe"; "$$exe"; done

smoke-matrix: smoke-threads

THREAD_PROFILES := host-gcc host-musl $(CHECK_STATIC)
$(addprefix $(CHECK_DIR)/threads_bench-,$(THREAD_PROFILES)): tools/profile_bench.nelua
.PHONY: threads-shootout
threads-shootout: $(addprefix $(CHECK_DIR)/threads_bench-,$(THREAD_PROFILES)) tools/profile_shootout.py
	python3 tools/profile_shootout.py --out $(OUT)/threads-shootout.csv \
		$(foreach p,$(THREAD_PROFILES),$(p)=$(CHECK_DIR)/threads_bench-$(p))

shootout-matrix: threads-shootout

SOCKET_SMOKES := $(addprefix $(CHECK_DIR)/socket_smoke-,$(CHECK_PROFILES))
$(SOCKET_SMOKES): include/sys/socket.h
.PHONY: smoke-socket
smoke-socket: $(SOCKET_SMOKES)
	@set -e; for exe in $^; do \
		$(NM) -g --defined-only "$$exe" | grep -q ' T sockatmark$$'; \
		echo "Running $$exe"; "$$exe"; \
	done

smoke-matrix: smoke-socket

.PHONY: smoke-tmpfile
$(CHECK_DIR)/tmpfile_smoke-standalone-%: private CHECK_FLAGS += \
	-DNELIBC_TMPFILE_FAULTS -Wl,--wrap=nelibc_cancellable_sys6,--wrap=nelibc_sys3
smoke-tmpfile: $(addprefix $(CHECK_DIR)/tmpfile_smoke-,$(CHECK_PROFILES))
	@set -e; for exe in $^; do \
		$(NM) -g --defined-only "$$exe" | grep -q ' T tmpfile$$'; \
		echo "Running $$exe"; "$$exe"; \
	done

smoke-matrix: smoke-tmpfile
