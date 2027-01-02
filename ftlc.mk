# Optional x86-64 Linux fallback. Build every member with FTLC.
FTLC ?= ftlc
FTLCFLAGS ?= -O3
FTLC_NELUA_CACHE ?= $(OUT)/ftlc/nelua-cache
FTLC_BENCH_CPU ?= $(shell python3 -c 'import os; print(min(os.sched_getaffinity(0)))')
FTLC_MODULES := memory string ctype stdlib_int stdlib_float inet
FTLC_OBJECTS := $(addprefix $(OUT)/ftlc/,$(addsuffix .o,$(FTLC_MODULES))) \
                $(OUT)/ftlc/fallback_adapter.o
FTLC_LIB := $(OUT)/libnelibc-ftlc.a

$(OUT)/ftlc $(FTLC_NELUA_CACHE):
	mkdir -p $@

$(OUT)/ftlc/%.o: src/%.nelua ftlc.mk | $(OUT)/ftlc $(FTLC_NELUA_CACHE)
	$(NELUA_COMMAND) --cache-dir '$(FTLC_NELUA_CACHE)' -B -r --cc '$(FTLC)' \
		--cflags='$(FTLCFLAGS)' -o $@ $<

# FTLC 0.4.26 omits assembly labels from the archive index used for .o
# callers. Embed the SSE2 and AVX2 code in the same unit as its C callers.
# An -include would make the archive depend on a build-time header path.
$(OUT)/ftlc/memory.o: src/memory.nelua src/memory_x86_64.S ftlc.mk | $(OUT)/ftlc $(FTLC_NELUA_CACHE)
	$(NELUA_COMMAND) --cache-dir '$(FTLC_NELUA_CACHE)' -c -r --cc '$(FTLC)' \
		--cflags='$(FTLCFLAGS)' -o $(OUT)/ftlc/memory.c $<
	$(FTLC) -E -P -DNELIBC_DISABLE_AVX512 src/memory_x86_64.S > $(OUT)/ftlc/memory.s
	cp $(OUT)/ftlc/memory.c $(OUT)/ftlc/memory-x86.c
	python3 -c 'import json, sys; print("__asm__(" + json.dumps(sys.stdin.read()) + ");")' \
		< $(OUT)/ftlc/memory.s >> $(OUT)/ftlc/memory-x86.c
	$(FTLC) $(FTLCFLAGS) -DNDEBUG -c $(OUT)/ftlc/memory-x86.c -o $@

$(OUT)/ftlc/inet.o: src/dns_fields.nelua
$(OUT)/ftlc/fallback_adapter.o: private NELUA_COMMAND += -D NELIBC_FALLBACK=true -D NELIBC_FTLC=true
$(OUT)/ftlc/fallback_adapter.o: src/string_locale_freestanding.nelua src/string_locale_lock.nelua

$(FTLC_LIB): $(FTLC_OBJECTS)
	rm -f $@
	$(AR) rcs $@ $^

.PHONY: lib-ftlc smoke-ftlc dogfood-ftlc ftlc-link-check memory-diff-ftlc
lib-ftlc: $(FTLC_LIB)
dogfood-ftlc: ftlc-link-check
smoke-ftlc: dogfood-ftlc memory-diff-ftlc consumer-ftlc

$(OUT)/ftlc/smoke.o: tools/fallback_smoke.c tools/integer_checks.h ftlc.mk | $(OUT)/ftlc
	$(FTLC) $(FTLCFLAGS) -c $< -o $@

$(OUT)/ftlc/smoke: $(OUT)/ftlc/smoke.o $(FTLC_LIB)
	$(FTLC) $(FTLCFLAGS) $^ -o $@

$(OUT)/ftlc/smoke-source: tools/fallback_smoke.c tools/integer_checks.h $(FTLC_LIB)
	$(FTLC) $(FTLCFLAGS) $< $(FTLC_LIB) -o $@

# FTLC emits no conventional symbol table. Check its decoded program and
# verify selection at runtime via the Nelibc tokenizer's thread-local cursor.
$(OUT)/ftlc/smoke.s: tools/fallback_smoke.c tools/integer_checks.h $(FTLC_LIB)
	$(FTLC) $(FTLCFLAGS) -S $< $(FTLC_LIB) -o $@

ftlc-link-check: $(OUT)/ftlc/smoke $(OUT)/ftlc/smoke-source $(OUT)/ftlc/smoke.s
	$<
	$(OUT)/ftlc/smoke-source
	$(READELF) -l -d $< > $<.elf
	@! grep -Eq 'INTERP|NEEDED' $<.elf
	@set -e; for name in memcpy strtok strtol inet_pton src_stdlib_float_strtod_impl nelibc_x86_64_sse_memcpy; do \
		grep -Eq "^[[:space:]]*\.globl[[:space:]]+$$name\$$" $<.s || \
			{ echo "Missing FTLC definition: $$name" >&2; exit 1; }; \
	done

$(OUT)/ftlc/memory-diff: tools/memory_diff.c $(FTLC_LIB)
	$(FTLC) $(FTLCFLAGS) $^ -o $@

memory-diff-ftlc: $(OUT)/ftlc/memory-diff
	$<

$(OUT)/ftlc/consumer: benchmarks/comparison/consumer.c $(FTLC_LIB)
	$(FTLC) $(FTLCFLAGS) $^ -o $@

.PHONY: consumer-ftlc int-shootout-ftlc shootout-ftlc
consumer-ftlc: $(OUT)/ftlc/consumer
	$< --check

$(OUT)/ftlc/int-host: tools/int_bench.c ftlc.mk | $(OUT)/ftlc
	$(FTLC) $(FTLCFLAGS) -DNELIBC_RAW_BENCH $< -o $@

$(OUT)/ftlc/int-nelibc: tools/int_bench.c $(FTLC_LIB)
	$(FTLC) $(FTLCFLAGS) -DNELIBC_RAW_BENCH $^ -o $@

shootout-ftlc: int-shootout-ftlc
	FTLCFLAGS='$(FTLCFLAGS)' python3 -B benchmarks/comparison/run.py --profile ftlc --ftlc '$(FTLC)' \
		--archive-dir '$(OUT)' --cpu $(FTLC_BENCH_CPU) --out $(OUT)/ftlc/comparison

int-shootout-ftlc: $(OUT)/ftlc/int-host $(OUT)/ftlc/int-nelibc tools/profile_shootout.py
	python3 tools/profile_shootout.py --cpu $(FTLC_BENCH_CPU) --out $(OUT)/int-shootout-ftlc.csv \
		ftlc=$(OUT)/ftlc/int-host nelibc-ftlc=$(OUT)/ftlc/int-nelibc

# Experimental glibc loader mode. FTLC produces the executable only.
# Build the DSO separately from PIC objects, never from FTLC archive members.
$(OUT)/ftlc/int-pic.o: src/stdlib_int.nelua ftlc.mk | $(OUT)/ftlc
	$(NELUA) -B -r --cc gcc --cflags='-fPIC -fno-builtin' -o $@ $<

$(OUT)/ftlc/errno-pic.o: src/errno/host.nelua ftlc.mk | $(OUT)/ftlc
	$(NELUA) -B -r --cc gcc --cflags='-fPIC -fno-builtin' -o $@ $<

$(OUT)/libnelibc-int.so: $(OUT)/ftlc/int-pic.o $(OUT)/ftlc/errno-pic.o
	gcc -shared -Wl,-z,defs -Wl,-soname,libnelibc-int.so -o $@ $^

$(OUT)/ftlc/dlopen: examples/ftlc_dlopen.c ftlc.mk | $(OUT)/ftlc
	$(FTLC) $(FTLCFLAGS) -fdlopen $< -o $@

.PHONY: smoke-ftlc-dlopen
smoke-ftlc-dlopen: $(OUT)/ftlc/dlopen $(OUT)/libnelibc-int.so
	$(READELF) -l $< | grep INTERP
	$(READELF) --dyn-syms -W $(OUT)/libnelibc-int.so | grep -E 'GLOBAL +DEFAULT +[0-9]+ +__isoc23_strtol$$'
	$< $(abspath $(OUT)/libnelibc-int.so)
