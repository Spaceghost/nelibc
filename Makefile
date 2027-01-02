.DEFAULT_GOAL := all

NELUA ?= $(shell command -v nelua 2>/dev/null || printf '%s\n' "$$HOME/.local/nelua/bin/nelua")
ZIG ?= zig
ZIGFLAGS ?= -mcpu=x86_64
TCC ?= tcc
TCC_LIBTCC1 ?= $(shell $(TCC) -print-search-dirs 2>/dev/null | sed -n 's/^install: //p')/libtcc1.a
AR ?= ar
OBJCOPY ?= objcopy
HYBRID_HOST_SYMBOLS := --localize-symbol=fork --localize-symbol=_Fork --localize-symbol=pthread_atfork
NM ?= nm
OBJDUMP ?= objdump
OUT ?= build

# Nelua writes <module>.c in its cache while the compiler reads it. Two
# profiles compiling the same module concurrently must use separate paths.
# Serial builds keep the caller's normal cache (including --cache-dir).
NELUA_COMMAND := $(NELUA)
NELUA_PARALLEL_CACHE ?= $(abspath $(OUT))/nelua-cache
override NELUA = $(NELUA_COMMAND)$(if $(and $@,$(filter-out -j1,$(filter -j%,$(MAKEFLAGS)))), --cache-dir $(NELUA_PARALLEL_CACHE)/$(@F))

# thread.nelua imports exit, so Nelua emits <stdlib.h>. On newer glibc
# that header declares call_once with the host's incompatible once_flag.
THREAD_NELUA_CPPFLAGS := -DNELIBC_STANDALONE -Iinclude

PATHCONF_PATHS ?= . /proc /dev/shm /boot
SOURCE := src/string.nelua
# The musl hybrid reserves a third realtime signal. Both string descriptions
# and signal masks must match the SIGRTMIN in the consumer's <signal.h>.
MUSL_SIGNALS := -D NELIBC_SIGRTMIN=35
COLLATION_LOCALE ?= C
MATH_CORE_RENAMES := --redefine-sym fabs=nelibc_fabs --redefine-sym fabsf=nelibc_fabsf \
	--redefine-sym hypotl=nelibc_hypotl --redefine-sym nextafterl=nelibc_nextafterl \
	--redefine-sym nexttowardl=nelibc_nexttowardl \
	--redefine-sym atanl=nelibc_atanl --redefine-sym atan2l=nelibc_atan2l \
	--redefine-sym asinl=nelibc_asinl --redefine-sym acosl=nelibc_acosl \
	--redefine-sym logl=nelibc_logl --redefine-sym log2l=nelibc_log2l \
	--redefine-sym log10l=nelibc_log10l --redefine-sym log1pl=nelibc_log1pl \
	--redefine-sym expl=nelibc_expl --redefine-sym exp2l=nelibc_exp2l \
	--redefine-sym expm1l=nelibc_expm1l \
	--redefine-sym sinl=nelibc_sinl --redefine-sym cosl=nelibc_cosl \
	--redefine-sym tanl=nelibc_tanl \
	--redefine-sym tanhl=nelibc_tanhl \
	--redefine-sym sinhl=nelibc_sinhl --redefine-sym coshl=nelibc_coshl \
	--redefine-sym asinhl=nelibc_asinhl --redefine-sym acoshl=nelibc_acoshl \
	--redefine-sym atanhl=nelibc_atanhl --redefine-sym powl=nelibc_powl \
	--redefine-sym fminl=nelibc_fminl --redefine-sym fmaxl=nelibc_fmaxl \
	--redefine-sym fdiml=nelibc_fdiml --redefine-sym cbrtl=nelibc_cbrtl \
	--redefine-sym sincosl=nelibc_sincosl \
	--redefine-sym sqrtl=nelibc_sqrtl \
	--redefine-sym fmodl=nelibc_fmodl --redefine-sym remainderl=nelibc_remainderl \
	--redefine-sym frexpl=nelibc_frexpl --redefine-sym modfl=nelibc_modfl \
	--redefine-sym ilogbl=nelibc_ilogbl --redefine-sym logbl=nelibc_logbl \
	--redefine-sym ldexpl=nelibc_ldexpl --redefine-sym scalbnl=nelibc_scalbnl \
	--redefine-sym scalblnl=nelibc_scalblnl \
	--redefine-sym truncl=nelibc_truncl --redefine-sym floorl=nelibc_floorl \
	--redefine-sym ceill=nelibc_ceill --redefine-sym rintl=nelibc_rintl \
	--redefine-sym nearbyintl=nelibc_nearbyintl \
	--redefine-sym roundl=nelibc_roundl --redefine-sym lrintl=nelibc_lrintl \
	--redefine-sym llrintl=nelibc_llrintl \
	--redefine-sym lroundl=nelibc_lroundl --redefine-sym llroundl=nelibc_llroundl \
	--redefine-sym fabsl=nelibc_fabsl --redefine-sym copysignl=nelibc_copysignl \
	--redefine-sym copysign=nelibc_copysign --redefine-sym copysignf=nelibc_copysignf \
	--redefine-sym trunc=nelibc_trunc --redefine-sym truncf=nelibc_truncf \
	--redefine-sym floor=nelibc_floor --redefine-sym floorf=nelibc_floorf \
	--redefine-sym ceil=nelibc_ceil --redefine-sym ceilf=nelibc_ceilf \
	--redefine-sym round=nelibc_round --redefine-sym roundf=nelibc_roundf \
	--redefine-sym rint=nelibc_rint --redefine-sym rintf=nelibc_rintf \
	--redefine-sym lrint=nelibc_lrint --redefine-sym lrintf=nelibc_lrintf \
	--redefine-sym llrint=nelibc_llrint --redefine-sym llrintf=nelibc_llrintf \
	--redefine-sym lround=nelibc_lround --redefine-sym lroundf=nelibc_lroundf \
	--redefine-sym llround=nelibc_llround --redefine-sym llroundf=nelibc_llroundf \
	--redefine-sym nearbyint=nelibc_nearbyint --redefine-sym nearbyintf=nelibc_nearbyintf \
	--redefine-sym exp=nelibc_exp --redefine-sym expf=nelibc_expf \
	--redefine-sym exp2=nelibc_exp2 --redefine-sym exp2f=nelibc_exp2f \
	--redefine-sym expm1=nelibc_expm1 --redefine-sym expm1f=nelibc_expm1f \
	--redefine-sym exp10=nelibc_exp10 --redefine-sym exp10f=nelibc_exp10f \
	--redefine-sym pow10=nelibc_pow10 --redefine-sym pow10f=nelibc_pow10f \
	--redefine-sym cbrt=nelibc_cbrt --redefine-sym cbrtf=nelibc_cbrtf \
	--redefine-sym pow=nelibc_pow --redefine-sym powf=nelibc_powf \
	--redefine-sym sinh=nelibc_sinh --redefine-sym sinhf=nelibc_sinhf \
	--redefine-sym cosh=nelibc_cosh --redefine-sym coshf=nelibc_coshf \
	--redefine-sym tanh=nelibc_tanh --redefine-sym tanhf=nelibc_tanhf \
	--redefine-sym asinh=nelibc_asinh --redefine-sym asinhf=nelibc_asinhf \
	--redefine-sym acosh=nelibc_acosh --redefine-sym acoshf=nelibc_acoshf \
	--redefine-sym atanh=nelibc_atanh --redefine-sym atanhf=nelibc_atanhf \
	--redefine-sym atan=nelibc_atan --redefine-sym atanf=nelibc_atanf \
	--redefine-sym atan2=nelibc_atan2 --redefine-sym atan2f=nelibc_atan2f \
	--redefine-sym asin=nelibc_asin --redefine-sym asinf=nelibc_asinf \
	--redefine-sym acos=nelibc_acos --redefine-sym acosf=nelibc_acosf \
	--redefine-sym fma=nelibc_fma --redefine-sym fmaf=nelibc_fmaf \
	--redefine-sym fmal=nelibc_fmal_public \
	--redefine-sym erfl=nelibc_erfl --redefine-sym erfcl=nelibc_erfcl \
	--redefine-sym exp10l=nelibc_exp10l --redefine-sym pow10l=nelibc_pow10l \
	--redefine-sym __fpclassify=nelibc___fpclassify \
	--redefine-sym __fpclassifyf=nelibc___fpclassifyf \
	--redefine-sym __fpclassifyl=nelibc___fpclassifyl \
	--redefine-sym __signbit=nelibc___signbit \
	--redefine-sym __signbitf=nelibc___signbitf \
	--redefine-sym __signbitl=nelibc___signbitl \
	--redefine-sym erf=nelibc_erf --redefine-sym erff=nelibc_erff \
	--redefine-sym erfc=nelibc_erfc --redefine-sym erfcf=nelibc_erfcf \
	--redefine-sym jn=nelibc_jn --redefine-sym jnf=nelibc_jnf \
	--redefine-sym yn=nelibc_yn --redefine-sym ynf=nelibc_ynf \
	--redefine-sym j0=nelibc_j0 --redefine-sym j0f=nelibc_j0f \
	--redefine-sym j1=nelibc_j1 --redefine-sym j1f=nelibc_j1f \
	--redefine-sym y0=nelibc_y0 --redefine-sym y0f=nelibc_y0f \
	--redefine-sym y1=nelibc_y1 --redefine-sym y1f=nelibc_y1f \
	--redefine-sym tgamma=nelibc_tgamma --redefine-sym tgammaf=nelibc_tgammaf \
	--redefine-sym tgammal=nelibc_tgammal \
	--redefine-sym lgamma=nelibc_lgamma --redefine-sym lgammaf=nelibc_lgammaf \
	--redefine-sym lgamma_r=nelibc_lgamma_r --redefine-sym lgammaf_r=nelibc_lgammaf_r \
	--redefine-sym lgammal=nelibc_lgammal --redefine-sym lgammal_r=nelibc_lgammal_r \
	--redefine-sym log=nelibc_log --redefine-sym logf=nelibc_logf \
	--redefine-sym log2=nelibc_log2 --redefine-sym log2f=nelibc_log2f \
	--redefine-sym log1p=nelibc_log1p --redefine-sym log1pf=nelibc_log1pf \
	--redefine-sym log10=nelibc_log10 --redefine-sym log10f=nelibc_log10f \
	--redefine-sym sin=nelibc_sin --redefine-sym sinf=nelibc_sinf \
	--redefine-sym sincos=nelibc_sincos --redefine-sym sincosf=nelibc_sincosf \
	--redefine-sym cos=nelibc_cos --redefine-sym cosf=nelibc_cosf \
	--redefine-sym tan=nelibc_tan --redefine-sym tanf=nelibc_tanf \
	--redefine-sym hypot=nelibc_hypot --redefine-sym hypotf=nelibc_hypotf \
	--redefine-sym sqrt=nelibc_sqrt --redefine-sym sqrtf=nelibc_sqrtf \
	--redefine-sym fmod=nelibc_fmod --redefine-sym fmodf=nelibc_fmodf \
	--redefine-sym remainder=nelibc_remainder --redefine-sym remainderf=nelibc_remainderf \
	--redefine-sym drem=nelibc_drem --redefine-sym dremf=nelibc_dremf \
	--redefine-sym remquo=nelibc_remquo --redefine-sym remquof=nelibc_remquof \
	--redefine-sym remquol=nelibc_remquol \
	--redefine-sym fmin=nelibc_fmin --redefine-sym fminf=nelibc_fminf \
	--redefine-sym fmax=nelibc_fmax --redefine-sym fmaxf=nelibc_fmaxf \
	--redefine-sym finite=nelibc_finite --redefine-sym finitef=nelibc_finitef \
	--redefine-sym nan=nelibc_nan --redefine-sym nanf=nelibc_nanf \
	--redefine-sym nanl=nelibc_nanl \
	--redefine-sym fdim=nelibc_fdim --redefine-sym fdimf=nelibc_fdimf \
	--redefine-sym frexp=nelibc_frexp --redefine-sym frexpf=nelibc_frexpf \
	--redefine-sym modf=nelibc_modf --redefine-sym modff=nelibc_modff \
	--redefine-sym ldexp=nelibc_ldexp --redefine-sym ldexpf=nelibc_ldexpf \
	--redefine-sym scalbn=nelibc_scalbn --redefine-sym scalbnf=nelibc_scalbnf \
	--redefine-sym scalb=nelibc_scalb --redefine-sym scalbf=nelibc_scalbf \
	--redefine-sym significand=nelibc_significand --redefine-sym significandf=nelibc_significandf \
	--redefine-sym ilogb=nelibc_ilogb --redefine-sym ilogbf=nelibc_ilogbf \
	--redefine-sym logb=nelibc_logb --redefine-sym logbf=nelibc_logbf \
	--redefine-sym nextafter=nelibc_nextafter --redefine-sym nextafterf=nelibc_nextafterf \
	--redefine-sym scalbln=nelibc_scalbln --redefine-sym scalblnf=nelibc_scalblnf \
	--redefine-sym nexttoward=nelibc_nexttoward --redefine-sym nexttowardf=nelibc_nexttowardf
MUSL_STDIO_WRAP_FLAGS ?= -Wl,-u,nelibc_hybrid_free -Wl,--wrap=fread -Wl,--wrap=fwrite -Wl,--wrap=fflush \
	-Wl,--wrap=fileno -Wl,--wrap=feof -Wl,--wrap=ferror -Wl,--wrap=clearerr \
	-Wl,--wrap=ungetc -Wl,--wrap=freopen -Wl,--wrap=fgetpos -Wl,--wrap=fsetpos \
	-Wl,--wrap=fseek -Wl,--wrap=ftell -Wl,--wrap=fseeko -Wl,--wrap=ftello \
	-Wl,--wrap=setvbuf -Wl,--wrap=flockfile -Wl,--wrap=ftrylockfile \
	-Wl,--wrap=funlockfile -Wl,--wrap=fclose -Wl,--wrap=localeconv \
	-Wl,--wrap=setlocale -Wl,--wrap=atexit -Wl,--wrap=exit -Wl,--wrap=free -Wl,--wrap=realloc

.PHONY: $(shell awk -F: '/^[[:alnum:]_.-]+:/ { print $$1 }' $(MAKEFILE_LIST))

# Keep address conversion, DNS parsing and compression independently linkable.
NETWORK_MODULES := inet dns_records dns_comp
PATH_MODULES := glob ftw catalog
STANDALONE_MODULES := $(NETWORK_MODULES) $(PATH_MODULES) err syslog
standalone-objs = $(addprefix $(OUT)/,$(addsuffix -standalone-$(1).o,$(STANDALONE_MODULES)))
network-objs = $(addprefix $(OUT)/,$(addsuffix -$(1).o,$(NETWORK_MODULES)))
GLIBC_NETWORK_FLAGS := -D NELIBC_GLIBC_ETHER=true -D NELIBC_GLIBC_RESOLV=true
$(call network-objs,zig): $(OUT)/%-zig.o: src/%.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin $(GLIBC_NETWORK_FLAGS) -o $@ $<
$(call network-objs,gcc): $(OUT)/%-gcc.o: src/%.nelua | $(OUT)
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin' $(GLIBC_NETWORK_FLAGS) -o $@ $<
$(call network-objs,zig-musl): $(OUT)/%-zig-musl.o: src/%.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $@ $<
$(call network-objs,tcc): $(OUT)/%-tcc.o: src/%.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin $(GLIBC_NETWORK_FLAGS) -o $@ $<
# These modules import the standalone stdio declarations and stderr macro.
DIAGNOSTIC_OBJECTS := $(foreach p,standalone-gcc standalone-zig standalone-tcc aarch64-gcc,$(addprefix $(OUT)/,$(addsuffix -$(p).o,err syslog)))
$(DIAGNOSTIC_OBJECTS): include/stdio.h include/nelibc_stdio_standalone.h
$(DIAGNOSTIC_OBJECTS): private STANDALONE_HEADERS := -DNELIBC_STANDALONE -Iinclude
$(OUT)/err-aarch64-gcc.o $(OUT)/syslog-aarch64-gcc.o: private AARCH64_NELUA_FLAGS += -Iinclude
$(call standalone-objs,zig): $(OUT)/%-standalone-zig.o: src/%.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector $(STANDALONE_HEADERS)' -o $@ $<
$(call standalone-objs,gcc): $(OUT)/%-standalone-gcc.o: src/%.nelua | $(OUT)
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns $(STANDALONE_HEADERS)' -o $@ $<
$(call standalone-objs,tcc): $(OUT)/%-standalone-tcc.o: src/%.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector $(STANDALONE_HEADERS)' -o $@ $<

$(foreach p,standalone-gcc standalone-zig standalone-tcc aarch64-gcc,$(addprefix $(OUT)/,$(addsuffix -$(p).o,$(PATH_MODULES)))): src/fs_types.nelua src/path_buffer.nelua

NETWORK_VARIANTS := gcc zig zig-musl tcc standalone-gcc standalone-zig standalone-tcc
$(foreach p,$(NETWORK_VARIANTS) aarch64-gcc armv7,$(OUT)/inet-$(p).o $(OUT)/dns_records-$(p).o): src/dns_fields.nelua

# Reuse the standalone interface ioctl implementation in hybrid archives.
$(OUT)/netif-zig.o: src/netif.c include/net/if.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -c $< -o $@
$(OUT)/netif-gcc.o: src/netif.c include/net/if.h | $(OUT)
	gcc -O2 -Iinclude -fno-builtin -c $< -o $@
$(OUT)/netif-zig-musl.o: src/netif.c include/net/if.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -O2 -Iinclude -fno-builtin -c $< -o $@
$(OUT)/netif-tcc.o: src/netif.c include/net/if.h | $(OUT)
	$(TCC) -O2 -Iinclude -fno-builtin -c $< -o $@

# The netlink snapshot implementation serves standalone and hybrid profiles.
$(OUT)/ifaddrs-zig.o: src/ifaddrs.c include/ifaddrs.h include/net/if.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -O2 -pthread -Iinclude -fno-builtin -c $< -o $@
$(OUT)/ifaddrs-gcc.o: src/ifaddrs.c include/ifaddrs.h include/net/if.h | $(OUT)
	gcc -O2 -pthread -Iinclude -fno-builtin -c $< -o $@
$(OUT)/ifaddrs-zig-musl.o: src/ifaddrs.c include/ifaddrs.h include/net/if.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -O2 -pthread -Iinclude -fno-builtin -c $< -o $@
$(OUT)/ifaddrs-tcc.o: src/ifaddrs.c include/ifaddrs.h include/net/if.h | $(OUT)
	$(TCC) -O2 -pthread -Iinclude -fno-builtin -c $< -o $@

# Pseudo-terminal helpers share the standalone implementation, with host
# profile error semantics selected at Nelua compile time.
$(OUT)/pty-zig.o: src/termios_standalone.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -D NELIBC_GLIBC_PTY=true -o $@ $<
$(OUT)/pty-gcc.o: src/termios_standalone.nelua | $(OUT)
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -D NELIBC_GLIBC_PTY=true -o $@ $<
$(OUT)/pty-zig-musl.o: src/termios_standalone.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $@ $<
$(OUT)/pty-tcc.o: src/termios_standalone.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -D NELIBC_GLIBC_PTY=true -o $@ $<

$(OUT)/pty-lib-zig.o: src/pty_standalone.c include/pty.h include/utmp.h include/unistd.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DNELIBC_GLIBC_PTY_BRIDGE -Iinclude -c $< -o $@
$(OUT)/pty-lib-gcc.o: src/pty_standalone.c include/pty.h include/utmp.h include/unistd.h | $(OUT)
	gcc -O2 -fno-builtin -DNELIBC_GLIBC_PTY_BRIDGE -Iinclude -c $< -o $@
$(OUT)/pty-lib-zig-musl.o: src/pty_standalone.c include/pty.h include/utmp.h include/unistd.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -O2 -fno-builtin -Iinclude -c $< -o $@
$(OUT)/pty-lib-tcc.o: src/pty_standalone.c include/pty.h include/utmp.h include/unistd.h | $(OUT)
	$(TCC) -O2 -fno-builtin -DNELIBC_GLIBC_PTY_BRIDGE -Iinclude -c $< -o $@

# Standalone and hybrid resolv.h share a small object with no stdio dependencies.
$(OUT)/dns-name-gcc.o $(OUT)/dns-name-standalone-gcc.o: private DNS_CC = gcc
$(OUT)/dns-name-zig.o $(OUT)/dns-name-standalone-zig.o: private DNS_CC = $(ZIG) cc $(ZIGFLAGS)
$(OUT)/dns-name-zig-musl.o: private DNS_CC = $(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl
$(OUT)/dns-name-tcc.o $(OUT)/dns-name-standalone-tcc.o: private DNS_CC = $(TCC)
$(OUT)/dns-name-standalone-%.o: private DNS_FLAGS = -DNELIBC_STANDALONE -ffreestanding -fno-stack-protector
DNS_OBJECTS := $(addprefix $(OUT)/dns-name-,$(addsuffix .o,$(NETWORK_VARIANTS)))
$(DNS_OBJECTS): src/dns_name.c include/resolv.h include/arpa/nameser.h | $(OUT)
	$(DNS_CC) -O2 -fno-builtin -fno-sanitize=all $(DNS_FLAGS) -Iinclude -c $< -o $@

# Allocation-free search.h helpers for hybrid archives.
$(OUT)/search-linear-zig.o: src/search_linear_hybrid.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $@ $<
$(OUT)/search-linear-gcc.o: src/search_linear_hybrid.nelua | $(OUT)
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin' -o $@ $<
$(OUT)/search-linear-zig-musl.o: src/search_linear_hybrid.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $@ $<
$(OUT)/search-linear-tcc.o: src/search_linear_hybrid.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $@ $<

all: smoke-cosmo

include host.mk
include cosmopolitan.mk
include ftlc.mk
include purity.mk
include armv7.mk
include profile-checks.mk

$(OUT):
	mkdir -p $@

$(OUT)/math-core-zig.o: src/math_core.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $@ $<

$(OUT)/math-core-zig-musl.o: src/math_core.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $@ $<

$(OUT)/math-core-gcc.o: src/math_core.nelua | $(OUT)
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-stack-protector -fno-builtin' -o $@ $<

$(OUT)/math-core-tcc.o: src/math_core.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $@ $<

$(OUT)/math-core-x86_64.o: src/math_core_x86_64.S | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -c $< -o $@

# SysV x86-64 complex-value ABI shim. TinyCC cannot parse C complex types, so
# this tiny calling-convention adapter is compiled by Zig cc for every profile.
$(OUT)/complex-abi-x86_64.o: src/complex_abi.c | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c $< -o $@

$(OUT)/setjmp-x86_64.o: src/setjmp_x86_64.S | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -c $< -o $@

$(OUT)/fenv-standalone-zig.o: src/fenv_standalone.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $@ $<

$(OUT)/fenv-standalone-gcc.o: src/fenv_standalone.nelua | $(OUT)
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-stack-protector -fno-builtin' -o $@ $<

$(OUT)/fenv-standalone-tcc.o: src/fenv_standalone.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $@ $<

$(OUT)/libnelibc-zig.a: $(OUT)/math-core-zig.o $(OUT)/math-core-x86_64.o $(OUT)/complex-abi-x86_64.o $(OUT)/mqueue-adapter-zig.o $(OUT)/netif-zig.o $(OUT)/ifaddrs-zig.o $(OUT)/pty-zig.o $(OUT)/pty-lib-zig.o $(OUT)/dns-name-zig.o
$(OUT)/libnelibc-gcc.a: $(OUT)/math-core-gcc.o $(OUT)/math-core-x86_64.o $(OUT)/complex-abi-x86_64.o $(OUT)/mqueue-adapter-gcc.o $(OUT)/netif-gcc.o $(OUT)/ifaddrs-gcc.o $(OUT)/pty-gcc.o $(OUT)/pty-lib-gcc.o $(OUT)/dns-name-gcc.o
$(OUT)/libnelibc-zig-musl.a: $(OUT)/math-core-zig-musl.o $(OUT)/math-core-x86_64.o $(OUT)/complex-abi-x86_64.o $(OUT)/mqueue-adapter-zig-musl.o $(OUT)/netif-zig-musl.o $(OUT)/ifaddrs-zig-musl.o $(OUT)/pty-zig-musl.o $(OUT)/pty-lib-zig-musl.o $(OUT)/dns-name-zig-musl.o
$(OUT)/libnelibc-tcc.a: $(OUT)/math-core-tcc.o $(OUT)/math-core-x86_64.o $(OUT)/complex-abi-x86_64.o $(OUT)/mqueue-adapter-tcc.o $(OUT)/netif-tcc.o $(OUT)/ifaddrs-tcc.o $(OUT)/pty-tcc.o $(OUT)/pty-lib-tcc.o $(OUT)/dns-name-tcc.o
$(OUT)/dl_standalone-standalone-zig.o: src/dl_standalone.c include/dlfcn.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -ftls-model=local-exec -Iinclude -c $< -o $@

$(OUT)/libnelibc-standalone-zig.a: $(OUT)/setjmp-x86_64.o $(OUT)/math-core-zig.o $(OUT)/math-core-x86_64.o $(OUT)/complex-abi-x86_64.o $(OUT)/mqueue-adapter-standalone-zig.o
$(OUT)/dl_standalone-standalone-gcc.o: src/dl_standalone.c include/dlfcn.h | $(OUT)
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -ftls-model=local-exec -Iinclude -c $< -o $@

$(OUT)/libnelibc-standalone-gcc.a: $(OUT)/setjmp-x86_64.o $(OUT)/math-core-gcc.o $(OUT)/math-core-x86_64.o $(OUT)/complex-abi-x86_64.o $(OUT)/mqueue-adapter-standalone-gcc.o
$(OUT)/dl_standalone-standalone-tcc.o: src/dl_standalone.c include/dlfcn.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -ftls-model=local-exec -Iinclude -c $< -o $@

$(OUT)/libnelibc-standalone-tcc.a: $(OUT)/setjmp-x86_64.o $(OUT)/math-core-tcc.o $(OUT)/math-core-x86_64.o $(OUT)/complex-abi-x86_64.o $(OUT)/mqueue-adapter-standalone-tcc.o

math-core-diff-zig: $(OUT)/math-core-zig.o $(OUT)/math-core-x86_64.o tools/math_core_diff.c
	cp $(OUT)/math-core-zig.o $(OUT)/math-core-zig-renamed.o
	$(OBJCOPY) $(MATH_CORE_RENAMES) $(OUT)/math-core-zig-renamed.o
	# Keep the reference math functions bound to glibc libm, not Zig compiler-rt fallbacks.
	gcc -Iinclude -fno-builtin tools/math_core_diff.c $(OUT)/math-core-zig-renamed.o $(OUT)/math-core-x86_64.o -lm -o $(OUT)/math-core-diff-zig
	$(OUT)/math-core-diff-zig

math-core-diff-gcc: $(OUT)/math-core-gcc.o $(OUT)/math-core-x86_64.o tools/math_core_diff.c
	cp $(OUT)/math-core-gcc.o $(OUT)/math-core-gcc-renamed.o
	$(OBJCOPY) $(MATH_CORE_RENAMES) $(OUT)/math-core-gcc-renamed.o
	gcc -Iinclude -fno-builtin tools/math_core_diff.c $(OUT)/math-core-gcc-renamed.o $(OUT)/math-core-x86_64.o -lm -o $(OUT)/math-core-diff-gcc
	$(OUT)/math-core-diff-gcc

math-core-diff-zig-musl: $(OUT)/math-core-zig-musl.o $(OUT)/math-core-x86_64.o tools/math_core_diff.c
	cp $(OUT)/math-core-zig-musl.o $(OUT)/math-core-zig-musl-renamed.o
	$(OBJCOPY) $(MATH_CORE_RENAMES) $(OUT)/math-core-zig-musl-renamed.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -DNELIBC_MUSL_PROFILE -Iinclude -fno-builtin tools/math_core_diff.c $(OUT)/math-core-zig-musl-renamed.o $(OUT)/math-core-x86_64.o -lm -o $(OUT)/math-core-diff-zig-musl
	$(OUT)/math-core-diff-zig-musl

math-core-diff-tcc: $(OUT)/math-core-tcc.o $(OUT)/math-core-x86_64.o tools/math_core_diff.c
	$(TCC) -Iinclude -fno-builtin -c tools/math_core_diff.c -o $(OUT)/math-core-diff-tcc.o
	cp $(OUT)/math-core-tcc.o $(OUT)/math-core-tcc-renamed.o
	$(OBJCOPY) $(MATH_CORE_RENAMES) $(OUT)/math-core-tcc-renamed.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin $(OUT)/math-core-diff-tcc.o $(OUT)/math-core-tcc-renamed.o $(OUT)/math-core-x86_64.o $(TCC_LIBTCC1) -lm -o $(OUT)/math-core-diff-tcc
	$(OUT)/math-core-diff-tcc

math-core-diff-matrix: math-core-diff-zig math-core-diff-gcc math-core-diff-zig-musl math-core-diff-tcc

math-core-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/math_core_standalone_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/math_core_standalone_smoke.c -o $(OUT)/math-core-standalone-zig
	@test -z "$$($(NM) -u $(OUT)/math-core-standalone-zig)"
	$(OUT)/math-core-standalone-zig

math-core-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/math_core_standalone_smoke.c
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/math_core_standalone_smoke.c -o $(OUT)/math-core-standalone-gcc
	@test -z "$$($(NM) -u $(OUT)/math-core-standalone-gcc)"
	$(OUT)/math-core-standalone-gcc

math-core-standalone-tcc: $(OUT)/libnelibc-standalone-tcc.a tools/math_core_standalone_smoke.c
	$(TCC) -DNELIBC_STANDALONE -Iinclude -ffreestanding -fno-builtin -c tools/math_core_standalone_smoke.c -o $(OUT)/math-core-standalone-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-tcc.a -Wl,--no-whole-archive $(OUT)/math-core-standalone-tcc.o -o $(OUT)/math-core-standalone-tcc
	@test -z "$$($(NM) -u $(OUT)/math-core-standalone-tcc)"
	$(OUT)/math-core-standalone-tcc

math-core-standalone-matrix: math-core-standalone-zig math-core-standalone-gcc math-core-standalone-tcc


.PHONY: math-core-diff-zig math-core-diff-gcc math-core-diff-zig-musl math-core-diff-tcc math-core-diff-matrix math-core-standalone-zig math-core-standalone-gcc math-core-standalone-tcc math-core-standalone-matrix

complex-math-smoke-zig: $(OUT)/libnelibc-zig.a tools/complex_math_smoke.c include/complex.h
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/complex_math_smoke.c $(OUT)/libnelibc-zig.a -lm -o $(OUT)/complex-math-smoke-zig
	$(OUT)/complex-math-smoke-zig

complex-math-smoke-gcc: $(OUT)/libnelibc-gcc.a tools/complex_math_smoke.c include/complex.h
	gcc -Iinclude -fno-builtin tools/complex_math_smoke.c $(OUT)/libnelibc-gcc.a -lm -o $(OUT)/complex-math-smoke-gcc
	$(OUT)/complex-math-smoke-gcc

complex-math-smoke-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/complex_math_smoke.c include/complex.h
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/complex_math_smoke.c $(OUT)/libnelibc-zig-musl.a -lm -o $(OUT)/complex-math-smoke-zig-musl
	$(OUT)/complex-math-smoke-zig-musl

# TinyCC lacks C _Complex syntax; test its Nelua core through the Zig-built ABI shim.
complex-math-smoke-tcc: $(OUT)/libnelibc-tcc.a tools/complex_math_smoke.c include/complex.h
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/complex_math_smoke.c $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -lm -o $(OUT)/complex-math-smoke-tcc
	$(OUT)/complex-math-smoke-tcc

complex-math-smoke-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/complex_math_smoke.c include/complex.h
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/complex_math_smoke.c -o $(OUT)/complex-math-smoke-standalone-zig
	@test -z "$$($(NM) -u $(OUT)/complex-math-smoke-standalone-zig)"
	$(OUT)/complex-math-smoke-standalone-zig

complex-math-smoke-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/complex_math_smoke.c include/complex.h
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/complex_math_smoke.c -o $(OUT)/complex-math-smoke-standalone-gcc
	@test -z "$$($(NM) -u $(OUT)/complex-math-smoke-standalone-gcc)"
	$(OUT)/complex-math-smoke-standalone-gcc

complex-math-smoke-standalone-tcc: $(OUT)/libnelibc-standalone-tcc.a tools/complex_math_smoke.c include/complex.h
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-tcc.a -Wl,--no-whole-archive -Iinclude tools/complex_math_smoke.c -o $(OUT)/complex-math-smoke-standalone-tcc
	@test -z "$$($(NM) -u $(OUT)/complex-math-smoke-standalone-tcc)"
	$(OUT)/complex-math-smoke-standalone-tcc

complex-math-smoke-matrix: complex-math-smoke-zig complex-math-smoke-gcc complex-math-smoke-zig-musl complex-math-smoke-tcc complex-math-smoke-standalone-zig complex-math-smoke-standalone-gcc complex-math-smoke-standalone-tcc

.PHONY: complex-math-smoke-zig complex-math-smoke-gcc complex-math-smoke-zig-musl complex-math-smoke-tcc complex-math-smoke-standalone-zig complex-math-smoke-standalone-gcc complex-math-smoke-standalone-tcc complex-math-smoke-matrix

# Check C assertion semantics and the path limit used by LuaFileSystem.
.PHONY: assert-header-smoke-zig
assert-header-smoke-zig: $(OUT)/libnelibc-standalone-zig.a tools/assert_header_smoke.c include/assert.h include/sys/param.h
	$(ZIG) cc $(ZIGFLAGS) -std=c11 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/assert_header_smoke.c -o $(OUT)/assert-header-smoke-zig
	@set -e; ulimit -c 0; $(OUT)/assert-header-smoke-zig 2>$(OUT)/assert-header-smoke-zig.log; grep -F 'main: assertion failed: 0 && "standalone assertion smoke"' $(OUT)/assert-header-smoke-zig.log

unistd-header-smoke: $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -c tools/unistd_header_smoke.c -o $(OUT)/unistd-header-zig.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -c tools/unistd_header_smoke.c -o $(OUT)/unistd-header-zig-musl.o
	gcc -Iinclude -c tools/unistd_header_smoke.c -o $(OUT)/unistd-header-gcc.o
	$(TCC) -Iinclude -c tools/unistd_header_smoke.c -o $(OUT)/unistd-header-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -Iinclude -ffreestanding -c tools/unistd_header_smoke.c -o $(OUT)/unistd-header-standalone-zig.o
	gcc -DNELIBC_STANDALONE -Iinclude -ffreestanding -c tools/unistd_header_smoke.c -o $(OUT)/unistd-header-standalone-gcc.o

zig: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o $(OUT)/math-core-zig.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/string-zig.o $(SOURCE)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/memory-zig.o src/memory.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/ctype-zig.o src/ctype.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -DNELIBC_QSORT_HOLE_SIFT' -o $(OUT)/stdlib-zig.o src/stdlib.nelua
	$(OBJCOPY) --localize-symbol=nelibc_test_qsort_depth_fallbacks $(OUT)/stdlib-zig.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdlib-float-zig.o src/stdlib_float.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/errno-host-zig.o src/errno/host.nelua
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/abi_smoke.c $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o $(OUT)/string-zig.o $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/ctype-zig.o $(OUT)/stdlib-zig.o $(OUT)/stdlib-float-zig.o $(OUT)/errno-host-zig.o src/environment_adapter.c -o $(OUT)/abi-smoke-zig

smoke-zig: zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/memory_diff.c $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/memory-diff-zig
	$(OUT)/memory-diff-zig
	$(OUT)/abi-smoke-zig

zig-musl: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/string-locale-zig-musl.o $(OUT)/string-locale-lock-zig-musl.o $(OUT)/math-core-zig-musl.o
	$(NELUA) $(MUSL_SIGNALS) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/string-zig-musl.o $(SOURCE)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/memory-zig-musl.o src/memory.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/ctype-zig-musl.o src/ctype.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin -DNELIBC_QSORT_HOLE_SIFT' -o $(OUT)/stdlib-zig-musl.o src/stdlib.nelua
	$(OBJCOPY) --localize-symbol=nelibc_test_qsort_depth_fallbacks $(OUT)/stdlib-zig-musl.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/stdlib-float-zig-musl.o src/stdlib_float.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/errno-host-zig-musl.o src/errno/host.nelua
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/abi_smoke.c $(OUT)/string-locale-zig-musl.o $(OUT)/string-locale-lock-zig-musl.o $(OUT)/string-zig-musl.o $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/ctype-zig-musl.o $(OUT)/stdlib-zig-musl.o $(OUT)/stdlib-float-zig-musl.o $(OUT)/errno-host-zig-musl.o src/environment_adapter.c -o $(OUT)/abi-smoke-zig-musl

smoke-zig-musl: zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/memory_diff.c $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/memory-diff-zig-musl
	$(OUT)/memory-diff-zig-musl
	$(OUT)/abi-smoke-zig-musl

$(OUT)/memory-x86_64-simd.o: src/memory_x86_64.S | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -c $< -o $@

$(OUT)/memory-tcc-simd.o: src/memory_x86_64.S | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -c -DNELIBC_TCC_PUBLIC_MEMCPY $< -o $@

$(OUT)/string-locale-zig.o: src/string_locale.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $@ $<

$(OUT)/string-locale-zig-musl.o: src/string_locale.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $@ $<

$(OUT)/string-locale-gcc.o: src/string_locale.nelua | $(OUT)
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $@ $<

$(OUT)/string-locale-musl.o: src/string_locale.nelua | $(OUT)
	$(NELUA) -B -r --cc musl-gcc --cflags=-fno-builtin -o $@ $<

$(OUT)/string-locale-tcc.o: src/string_locale.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $@ $<

$(OUT)/string-locale-lock-zig.o: src/string_locale_lock.c | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -pthread -fno-builtin -fno-sanitize=all -c $< -o $@

$(OUT)/string-locale-lock-zig-musl.o: src/string_locale_lock.c | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -pthread -fno-builtin -fno-sanitize=all -c $< -o $@

$(OUT)/string-locale-lock-gcc.o: src/string_locale_lock.c | $(OUT)
	gcc -pthread -fno-builtin -c $< -o $@

$(OUT)/string-locale-lock-musl.o: src/string_locale_lock.c | $(OUT)
	musl-gcc -pthread -fno-builtin -c $< -o $@

$(OUT)/string-locale-lock-tcc.o: src/string_locale_lock.c | $(OUT)
	$(TCC) -pthread -fno-builtin -c $< -o $@

$(OUT)/memory-x86_64-sse2-baseline.o: src/memory_x86_64.S | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -c -DNELIBC_DISABLE_AVX2 $< -o $@

gcc: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o $(OUT)/math-core-gcc.o
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/string-gcc.o $(SOURCE)
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/memory-gcc.o src/memory.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/ctype-gcc.o src/ctype.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -DNELIBC_QSORT_GCC_INTROSORT' -o $(OUT)/stdlib-gcc.o src/stdlib.nelua
	$(OBJCOPY) --localize-symbol=nelibc_test_qsort_depth_fallbacks $(OUT)/stdlib-gcc.o
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/stdlib-float-gcc.o src/stdlib_float.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/errno-host-gcc.o src/errno/host.nelua
	gcc -Iinclude -fno-builtin tools/abi_smoke.c $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o $(OUT)/string-gcc.o $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/ctype-gcc.o $(OUT)/stdlib-gcc.o $(OUT)/stdlib-float-gcc.o $(OUT)/errno-host-gcc.o src/environment_adapter.c -o $(OUT)/abi-smoke-gcc

smoke-gcc: gcc
	gcc -Iinclude -fno-builtin tools/memory_diff.c $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/memory-diff-gcc
	$(OUT)/memory-diff-gcc
	$(OUT)/abi-smoke-gcc

AARCH64_CC ?= gcc
AARCH64_RUN ?=

.PHONY: lib-memory-aarch64-gcc memory-diff-aarch64-gcc

$(OUT)/memory-aarch64-gcc.o: src/memory.nelua Makefile | $(OUT)
	@case "$$($(AARCH64_CC) -dumpmachine)" in aarch64*-linux*) ;; \
		*) echo 'Nelibc AArch64 memory requires Linux AArch64 GCC' >&2; exit 1 ;; esac
	$(NELUA) -B -r --cc '$(AARCH64_CC)' --cflags='-fno-builtin -fno-tree-loop-distribute-patterns' -o $@ $<

$(OUT)/libnelibc-memory-aarch64-gcc.a: $(OUT)/memory-aarch64-gcc.o
	$(AR) rcs $@ $<

lib-memory-aarch64-gcc: $(OUT)/libnelibc-memory-aarch64-gcc.a

$(OUT)/memory-diff-aarch64-gcc: tools/memory_diff.c include/string.h $(OUT)/libnelibc-memory-aarch64-gcc.a
	$(AARCH64_CC) -O2 -Iinclude -fno-builtin $< $(OUT)/libnelibc-memory-aarch64-gcc.a -o $@

memory-diff-aarch64-gcc: $(OUT)/memory-diff-aarch64-gcc
	$(AARCH64_RUN) $<

.PHONY: smoke-freestanding-aarch64-gcc

$(OUT)/linux-aarch64-raw-syscall.o: src/sys/linux_aarch64.S | $(OUT)
	$(AARCH64_CC) -c $< -o $@

$(OUT)/start-linux-aarch64.o: src/sys/start_linux_aarch64.S | $(OUT)
	$(AARCH64_CC) -c $< -o $@

$(OUT)/boot-linux-aarch64-standalone.o: private ARM_BOOT_FLAGS = -DNELIBC_STANDALONE

$(OUT)/boot-linux-aarch64.o $(OUT)/boot-linux-aarch64-standalone.o: src/sys/boot_linux_aarch64.c src/sys/thread_linux_aarch64.h src/sys/auxv_linux.h | $(OUT)
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-stack-protector \
		-fno-tree-loop-distribute-patterns -fno-pie $(ARM_BOOT_FLAGS) -c $< -o $@

$(OUT)/clone-linux-aarch64.o: src/sys/clone_linux_aarch64.S | $(OUT)
	$(AARCH64_CC) -c $< -o $@

$(OUT)/stat-linux-aarch64.o: src/sys/stat_linux_aarch64.c include/sys/stat.h | $(OUT)
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-stack-protector \
		-fno-pie -DNELIBC_STANDALONE -Iinclude -c $< -o $@

$(OUT)/linux-aarch64-ops.o: src/sys/linux_aarch64_ops.c src/sys/linux_aarch64_ops.h include/nelibc_sys.h | $(OUT)
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-stack-protector -fno-pie -c $< -o $@

$(OUT)/freestanding-aarch64-tls-gcc: private ARM_STARTUP_FIXTURE = -DNELIBC_ARM_TEST_TLS

$(OUT)/freestanding-aarch64-gcc $(OUT)/freestanding-aarch64-tls-gcc: tools/freestanding_aarch64_smoke.c $(OUT)/start-linux-aarch64.o $(OUT)/boot-linux-aarch64.o $(OUT)/clone-linux-aarch64.o $(OUT)/linux-aarch64-raw-syscall.o $(OUT)/linux-aarch64-ops.o $(OUT)/stat-linux-aarch64.o include/nelibc_sys.h src/sys/thread_linux_aarch64.h include/sys/stat.h include/sys/epoll.h include/sys/select.h include/sys/time.h
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-stack-protector \
		-fno-pie -no-pie -ftls-model=local-exec -DNELIBC_STANDALONE -Iinclude -nostdlib -static -Wl,-e,_start \
		$(ARM_STARTUP_FIXTURE) $(filter-out %.h,$^) -o $@

smoke-freestanding-aarch64-gcc: $(OUT)/freestanding-aarch64-gcc $(OUT)/freestanding-aarch64-tls-gcc
	@set -e; fixture=$$(mktemp -d); trap 'rm -rf "$$fixture"' EXIT; \
	ln -s . "$$fixture/link"; \
	for binary in $(abspath $^); do \
		undefined=$$($(NM) -u "$$binary"); test -z "$$undefined"; \
		(cd "$$fixture" && NELIBC_ARM_SMOKE=present $(AARCH64_RUN) "$$binary" a); \
	done
	@if NELIBC_ARM_SMOKE=present $(AARCH64_RUN) $<; then exit 1; else test "$$?" -eq 1; fi

.PHONY: smoke-signal-aarch64-gcc

AARCH64_NELUA_FLAGS = -U_FORTIFY_SOURCE -fno-builtin -ffreestanding \
	-fno-stack-protector -fno-tree-loop-distribute-patterns -ffunction-sections \
	-fdata-sections -fno-pie -ftls-model=local-exec

$(OUT)/memory-standalone-aarch64-gcc.o: src/memory.nelua Makefile | $(OUT)
	$(NELUA) -B -r --cc '$(AARCH64_CC)' --cflags='$(AARCH64_NELUA_FLAGS) -mno-outline-atomics' -o $@ $<

$(OUT)/unistd-aarch64-gcc.o: src/unistd.nelua src/fs_types.nelua Makefile | $(OUT)
	$(NELUA) -B -r -D NELIBC_STANDALONE=true --cc '$(AARCH64_CC)' --cflags='$(AARCH64_NELUA_FLAGS)' -o $@ $<

$(OUT)/errno-aarch64-gcc.o: src/errno/standalone.nelua Makefile | $(OUT)
	$(NELUA) -B -r --cc '$(AARCH64_CC)' --cflags='$(AARCH64_NELUA_FLAGS)' -o $@ $<

$(OUT)/stdlib-exit-aarch64-gcc.o: src/stdlib_exit_standalone.nelua Makefile | $(OUT)
	$(NELUA) -B -r --cc '$(AARCH64_CC)' --cflags='$(AARCH64_NELUA_FLAGS)' -o $@ $<

$(OUT)/startup-aarch64-gcc: tools/startup_aarch64_smoke.c $(OUT)/start-linux-aarch64.o \
	$(OUT)/boot-linux-aarch64-standalone.o $(OUT)/auxv_linux-aarch64-gcc.o $(OUT)/linux-aarch64-raw-syscall.o \
	$(OUT)/linux-aarch64-ops.o $(OUT)/stat-linux-aarch64.o \
	$(OUT)/unistd-aarch64-gcc.o $(OUT)/stdlib-exit-aarch64-gcc.o $(OUT)/environment_adapter-aarch64-gcc.o include/nelibc_sys.h
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-stack-protector \
		-fno-pie -no-pie -DNELIBC_STANDALONE -Iinclude -nostdlib -static \
		-Wl,-e,_start,--gc-sections $(filter-out %.h,$^) -o $@

.PHONY: smoke-startup-aarch64-gcc
smoke-startup-aarch64-gcc: $(OUT)/startup-aarch64-gcc
	@undefined=$$($(NM) -u $<) && test -z "$$undefined"
	@status=0; output=$$($(AARCH64_RUN) $<) || status=$$?; \
		test "$$status" -eq 42 && test "$$output" = 'SICMBAYXF' || { \
			printf 'Startup order: %s, exit status: %s\n' "$$output" "$$status" >&2; exit 1; \
		}
	@echo 'Nelibc AArch64 standalone startup and exit passed'

$(OUT)/setjmp-aarch64.o: src/setjmp_aarch64.S | $(OUT)
	$(AARCH64_CC) -c $< -o $@

$(OUT)/signal-aarch64-gcc: tools/signal_aarch64_smoke.c $(OUT)/start-linux-aarch64.o \
	$(OUT)/boot-linux-aarch64.o $(OUT)/linux-aarch64-raw-syscall.o \
	$(OUT)/linux-aarch64-ops.o $(OUT)/stat-linux-aarch64.o \
	$(OUT)/unistd-aarch64-gcc.o $(OUT)/errno-aarch64-gcc.o $(OUT)/setjmp-aarch64.o \
	include/signal.h include/setjmp.h
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror -ffreestanding -fno-builtin -fno-stack-protector \
		-fno-pie -no-pie -DNELIBC_STANDALONE -Iinclude -nostdlib -static \
		-Wl,-e,_start,--gc-sections $(filter-out %.h,$^) -o $@

smoke-signal-aarch64-gcc: $(OUT)/signal-aarch64-gcc
	@undefined=$$($(NM) -u $<) && test -z "$$undefined"
	$(AARCH64_RUN) $<

AARCH64_PTHREAD_NELUA_OBJECTS := $(OUT)/thread-aarch64-gcc.o $(OUT)/alloc-aarch64-gcc.o
AARCH64_PTHREAD_ADAPTERS := $(OUT)/environment_adapter-aarch64-gcc.o $(OUT)/credential_adapter-aarch64-gcc.o

$(AARCH64_PTHREAD_NELUA_OBJECTS): $(OUT)/%-aarch64-gcc.o: src/%.nelua Makefile | $(OUT)
	$(NELUA) -B -r --cc '$(AARCH64_CC)' --cflags='$(AARCH64_NELUA_FLAGS) -mno-outline-atomics' -o $@ $<

$(OUT)/thread-aarch64-gcc.o: private AARCH64_NELUA_FLAGS += $(THREAD_NELUA_CPPFLAGS)
$(OUT)/thread-aarch64-gcc.o: include/stdlib.h include/string.h include/locale.h \
	include/nelibc_stdlib.h include/nelibc_attributes.h include/nelibc_wait_status.h

$(AARCH64_PTHREAD_ADAPTERS): $(OUT)/%-aarch64-gcc.o: src/%.c src/sys/thread_linux_aarch64.h Makefile | $(OUT)
	$(AARCH64_CC) -O2 $(AARCH64_NELUA_FLAGS) -mno-outline-atomics -DNELIBC_STANDALONE -Iinclude -c $< -o $@

$(OUT)/alloc-exports-aarch64-gcc.o: src/alloc/standalone_exports.c Makefile | $(OUT)
	$(AARCH64_CC) -O2 $(AARCH64_NELUA_FLAGS) -mno-outline-atomics -DNELIBC_STANDALONE -Iinclude -c $< -o $@

$(OUT)/allocator-linux-aarch64.o: src/sys/allocator_linux_aarch64.c | $(OUT)
	$(AARCH64_CC) -O2 $(AARCH64_NELUA_FLAGS) -mno-outline-atomics -c $< -o $@

AARCH64_RUNTIME_OBJECTS := $(OUT)/start-linux-aarch64.o \
	$(OUT)/clone-linux-aarch64.o $(OUT)/linux-aarch64-raw-syscall.o \
	$(OUT)/linux-aarch64-ops.o $(OUT)/stat-linux-aarch64.o $(OUT)/unistd-aarch64-gcc.o \
	$(OUT)/errno-aarch64-gcc.o $(OUT)/stdlib-exit-aarch64-gcc.o $(OUT)/memory-standalone-aarch64-gcc.o \
	$(AARCH64_PTHREAD_NELUA_OBJECTS) $(AARCH64_PTHREAD_ADAPTERS) $(OUT)/alloc-exports-aarch64-gcc.o \
	$(OUT)/allocator-linux-aarch64.o

$(OUT)/pthread-aarch64-gcc: tools/pthread_aarch64_smoke.c $(OUT)/boot-linux-aarch64.o \
	$(AARCH64_RUNTIME_OBJECTS) include/pthread.h
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror $(AARCH64_NELUA_FLAGS) -mno-outline-atomics -no-pie \
		-DNELIBC_STANDALONE -Iinclude -nostdlib -static -Wl,-e,_start,--gc-sections \
		$(filter-out %.h,$^) -o $@

.PHONY: smoke-pthread-aarch64-gcc
smoke-pthread-aarch64-gcc: $(OUT)/pthread-aarch64-gcc
	@undefined=$$($(NM) -u $<) && test -z "$$undefined"
	$(AARCH64_RUN) $<

$(OUT)/math-core-aarch64.o: src/math_core_aarch64.c | $(OUT)
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror $(AARCH64_NELUA_FLAGS) -c $< -o $@

$(OUT)/math-primitives-aarch64-gcc: tools/math_primitives_aarch64_smoke.c $(OUT)/math-core-aarch64.o
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror -fno-builtin -no-pie $^ -lm -o $@

$(OUT)/fenv-linux-aarch64.o: src/sys/fenv_linux_aarch64.c include/fenv.h | $(OUT)
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror $(AARCH64_NELUA_FLAGS) -DNELIBC_STANDALONE -Iinclude -c $< -o $@

$(OUT)/fenv-aarch64-gcc: tools/fenv_aarch64_smoke.c $(OUT)/fenv-linux-aarch64.o \
	$(OUT)/start-linux-aarch64.o $(OUT)/boot-linux-aarch64.o $(OUT)/linux-aarch64-raw-syscall.o include/fenv.h
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror $(AARCH64_NELUA_FLAGS) -frounding-math -no-pie \
		-DNELIBC_STANDALONE -Iinclude -nostdlib -static -Wl,-e,_start \
		$(filter-out %.h,$^) -o $@

.PHONY: smoke-math-primitives-aarch64-gcc smoke-fenv-aarch64-gcc
smoke-math-primitives-aarch64-gcc: $(OUT)/math-primitives-aarch64-gcc
	$(AARCH64_RUN) $<

smoke-fenv-aarch64-gcc: $(OUT)/fenv-aarch64-gcc
	@undefined=$$($(NM) -u $<) && test -z "$$undefined"
	$(AARCH64_RUN) $<

AARCH64_STDIO_NELUA_OBJECTS := $(addprefix $(OUT)/,$(addsuffix -aarch64-gcc.o,\
	ctype locale_standalone math_core stdio stdlib stdlib_float string))
AARCH64_STDIO_ADAPTERS := $(addprefix $(OUT)/,$(addsuffix -aarch64-gcc.o,\
	stdio_lock_standalone stdio_startup_stub stdio_varargs))

AARCH64_LIBC_NELUA_OBJECTS := $(addprefix $(OUT)/,$(addsuffix -aarch64-gcc.o,\
	string_locale_standalone $(STANDALONE_MODULES) search_standalone regex_standalone pwd_standalone \
	termios_standalone wordexp_standalone crypt_standalone extras_standalone \
	iconv_standalone spawn_standalone))
STANDALONE_ADAPTERS := auxv_linux netdb netdb_dns netdb_files netdb_legacy netif ifaddrs inet_globals pty_standalone
AARCH64_LIBC_ADAPTERS := $(addprefix $(OUT)/,$(addsuffix -aarch64-gcc.o,\
	fcntl_adapter exec_adapter ipc_adapter mqueue_adapter semaphore_adapter \
	stdio_extras_adapter syscall_adapter dns_name dl_standalone $(STANDALONE_ADAPTERS)))

$(OUT)/stdio-aarch64-gcc.o: private AARCH64_NELUA_DEFINES += -D NELIBC_STANDALONE=true
$(AARCH64_STDIO_NELUA_OBJECTS) $(AARCH64_LIBC_NELUA_OBJECTS): $(OUT)/%-aarch64-gcc.o: src/%.nelua Makefile | $(OUT)
	$(NELUA) -B -r $(AARCH64_NELUA_DEFINES) --cc '$(AARCH64_CC)' --cflags='$(AARCH64_NELUA_FLAGS) -DNELIBC_STANDALONE -mno-outline-atomics' -o $@ $<

$(OUT)/locale_standalone-aarch64-gcc.o: src/uchar_standalone.nelua
$(OUT)/stdlib-aarch64-gcc.o: src/stdlib_int.nelua src/getenv.nelua
$(OUT)/netdb-aarch64-gcc.o $(OUT)/netdb_dns-aarch64-gcc.o $(OUT)/netdb_files-aarch64-gcc.o $(OUT)/netdb_legacy-aarch64-gcc.o: src/netdb_internal.h include/netdb.h include/net/if.h
$(OUT)/syscall_adapter-aarch64-gcc.o $(OUT)/auxv_linux-aarch64-gcc.o: src/sys/auxv_linux.h
$(OUT)/dns_name-aarch64-gcc.o: include/resolv.h include/arpa/nameser.h
$(OUT)/netif-aarch64-gcc.o: include/net/if.h
$(OUT)/ifaddrs-aarch64-gcc.o: include/ifaddrs.h include/net/if.h
$(OUT)/inet_globals-aarch64-gcc.o: include/netinet/in.h
$(OUT)/dl_standalone-aarch64-gcc.o: include/dlfcn.h
$(OUT)/pty_standalone-aarch64-gcc.o: include/pty.h include/utmp.h include/unistd.h

$(AARCH64_STDIO_ADAPTERS) $(AARCH64_LIBC_ADAPTERS): $(OUT)/%-aarch64-gcc.o: src/%.c Makefile | $(OUT)
	$(AARCH64_CC) -O2 $(AARCH64_NELUA_FLAGS) -DNELIBC_STANDALONE -mno-outline-atomics -Iinclude -c $< -o $@

.PHONY: lib-standalone-aarch64-gcc
lib-standalone-aarch64-gcc: $(OUT)/libnelibc-standalone-aarch64-gcc.a

$(OUT)/libnelibc-standalone-aarch64-gcc.a: $(OUT)/boot-linux-aarch64-standalone.o \
	$(AARCH64_RUNTIME_OBJECTS) $(AARCH64_STDIO_NELUA_OBJECTS) $(AARCH64_STDIO_ADAPTERS) \
	$(AARCH64_LIBC_NELUA_OBJECTS) $(AARCH64_LIBC_ADAPTERS) $(OUT)/math-core-aarch64.o \
	$(OUT)/fenv-linux-aarch64.o $(OUT)/setjmp-aarch64.o
	$(RM) $@.tmp
	$(AR) rcsD $@.tmp $^
	mv $@.tmp $@

$(OUT)/auxv-aarch64-gcc: tools/auxv_smoke.c tools/auxv_checks.h include/sys/auxv.h
$(OUT)/threads-aarch64-gcc: tools/threads_smoke.c include/threads.h
$(OUT)/integer-aarch64-gcc: tools/integer_smoke.c tools/integer_checks.h
$(OUT)/dns-name-aarch64-gcc: tools/dns_name_smoke.c include/resolv.h
$(OUT)/dns-packet-aarch64-gcc: tools/dns_packet_smoke.c tools/dns_packet_fixture.h include/resolv.h include/arpa/nameser.h
$(OUT)/socket-aarch64-gcc: tools/socket_smoke.c include/sys/socket.h
$(OUT)/stdio-ext-aarch64-gcc: tools/stdio_ext_smoke.c include/stdio_ext.h
$(OUT)/tmpfile-aarch64-gcc: tools/tmpfile_smoke.c
$(OUT)/quick-exit-aarch64-gcc: tools/quick_exit_smoke.c
$(OUT)/uchar-aarch64-gcc: tools/uchar_smoke.c include/uchar.h include/nelibc_mbstate.h
$(OUT)/dirent-aarch64-gcc: tools/dirent_aarch64_smoke.c
$(OUT)/catalog-aarch64-gcc: tools/catalog_smoke.c include/nl_types.h include/langinfo.h src/sys/auxv_linux.h
$(OUT)/paths-aarch64-gcc: tools/paths_smoke.c include/glob.h include/ftw.h
$(OUT)/signal-api-aarch64-gcc: tools/signal_api_smoke.c include/signal.h
$(OUT)/diagnostics-aarch64-gcc: tools/diagnostics_smoke.c $(DIAGNOSTIC_HEADERS)
$(OUT)/diagnostics-aarch64-gcc: private AARCH64_NELUA_FLAGS += $(DIAGNOSTIC_WRAP)
$(OUT)/format-bounds-aarch64-gcc: tools/format_bounds_smoke.c include/nelibc_stdio_standalone.h
$(OUT)/binary128-stdio-aarch64-gcc: tools/binary128_stdio_smoke.c
$(OUT)/catalog-aarch64-gcc $(OUT)/diagnostics-aarch64-gcc $(OUT)/format-bounds-aarch64-gcc \
$(OUT)/binary128-stdio-aarch64-gcc $(OUT)/dirent-aarch64-gcc $(OUT)/auxv-aarch64-gcc $(OUT)/paths-aarch64-gcc \
	$(OUT)/integer-aarch64-gcc $(OUT)/dns-name-aarch64-gcc $(OUT)/dns-packet-aarch64-gcc $(OUT)/socket-aarch64-gcc \
	$(OUT)/threads-aarch64-gcc $(OUT)/stdio-ext-aarch64-gcc $(OUT)/tmpfile-aarch64-gcc $(OUT)/signal-api-aarch64-gcc \
	$(OUT)/uchar-aarch64-gcc $(OUT)/quick-exit-aarch64-gcc: $(OUT)/libnelibc-standalone-aarch64-gcc.a
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror $(AARCH64_NELUA_FLAGS) -mno-outline-atomics -no-pie \
		-DNELIBC_STANDALONE -Iinclude -nostdlib -static -Wl,-u,_start,-e,_start,--gc-sections $(filter %.c,$^) $(filter %.a,$^) -lgcc -o $@

AARCH64_ARCHIVE_SMOKES := $(addsuffix -aarch64-gcc,auxv catalog diagnostics dirent paths signal-api threads integer dns-name dns-packet socket stdio-ext format-bounds tmpfile uchar quick-exit)
.PHONY: $(addprefix smoke-,$(AARCH64_ARCHIVE_SMOKES))
$(addprefix smoke-,$(AARCH64_ARCHIVE_SMOKES)): smoke-%: $(OUT)/%
	@undefined=$$($(NM) -u $<) && test -z "$$undefined"
	$(AARCH64_RUN) $<

$(OUT)/binary128-stdio-reference-aarch64-gcc: tools/binary128_stdio_smoke.c | $(OUT)
	$(AARCH64_CC) -O2 -Wall -Wextra -Werror -fno-builtin $< -o $@

.PHONY: diff-binary128-stdio-aarch64-gcc
diff-binary128-stdio-aarch64-gcc: $(OUT)/binary128-stdio-aarch64-gcc $(OUT)/binary128-stdio-reference-aarch64-gcc
	@undefined=$$($(NM) -u $<) && test -z "$$undefined"
	@set -e; fixture=$$(mktemp -d); trap 'rm -rf "$$fixture"' EXIT; \
		LC_ALL=C $(AARCH64_RUN) $(OUT)/binary128-stdio-reference-aarch64-gcc > "$$fixture/reference"; \
		LC_ALL=C $(AARCH64_RUN) $< > "$$fixture/nelibc"; \
		cmp "$$fixture/reference" "$$fixture/nelibc"
	@echo 'Nelibc AArch64 binary128 stdio matches the system libc'

$(OUT)/stdio-cursor-standalone-gcc: tools/stdio_cursor_smoke.c $(OUT)/libnelibc-standalone-gcc.a
	gcc -O2 -Wall -Wextra -Werror -DNELIBC_STANDALONE -Iinclude -nostdlib -static -no-pie \
		-ffreestanding -fno-builtin -fno-pie -fno-stack-protector -Wl,-e,_start \
		$< -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $@

.PHONY: smoke-stdio-cursor-standalone-gcc
smoke-stdio-cursor-standalone-gcc: $(OUT)/stdio-cursor-standalone-gcc
	@undefined=$$($(NM) -u $<) && test -z "$$undefined"
	$<

float-diff-zig: zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/float_diff.c $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-zig.o $(OUT)/errno-host-zig.o -o $(OUT)/float-diff-zig
	$(OUT)/float-diff-zig

float-diff-gcc: gcc
	gcc -Iinclude -fno-builtin tools/float_diff.c $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-gcc.o $(OUT)/errno-host-gcc.o -o $(OUT)/float-diff-gcc
	$(OUT)/float-diff-gcc

float-diff-zig-musl: zig-musl
	cp $(OUT)/stdlib-float-zig-musl.o $(OUT)/stdlib-float-zig-musl-diff.o
	$(OBJCOPY) --redefine-sym strtof=nelibc_strtof --redefine-sym strtod=nelibc_strtod --redefine-sym strtold=nelibc_strtold $(OUT)/stdlib-float-zig-musl-diff.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin -DNELIBC_RENAMED_FLOAT tools/float_diff.c $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-zig-musl-diff.o $(OUT)/errno-host-zig-musl.o -o $(OUT)/float-diff-zig-musl
	$(OUT)/float-diff-zig-musl

float-diff-tcc: tcc
	$(TCC) -Iinclude -fno-builtin tools/float_diff.c -o $(OUT)/float-diff-host-tcc
	$(TCC) -Iinclude -fno-builtin tools/float_diff.c $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/stdlib-float-tcc.o $(OUT)/errno-host-tcc.o -o $(OUT)/float-diff-nelibc-tcc
	$(OUT)/float-diff-host-tcc > $(OUT)/float-diff-host-tcc.csv
	$(OUT)/float-diff-nelibc-tcc > $(OUT)/float-diff-nelibc-tcc.csv
	cmp $(OUT)/float-diff-host-tcc.csv $(OUT)/float-diff-nelibc-tcc.csv && echo 'floating-point conversion cases passed (TinyCC/glibc)'


.PHONY: float-diff-tcc
float-diff-matrix: float-diff-zig float-diff-gcc float-diff-zig-musl float-diff-tcc float-divide-precheck-matrix float-radix-smoke-matrix

float-radix-smoke-zig: zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/float_radix_smoke.c $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-zig.o $(OUT)/errno-host-zig.o -o $(OUT)/float-radix-smoke-zig
	$(OUT)/float-radix-smoke-zig

float-radix-smoke-gcc: gcc
	gcc -Iinclude -fno-builtin tools/float_radix_smoke.c $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-gcc.o $(OUT)/errno-host-gcc.o -o $(OUT)/float-radix-smoke-gcc
	$(OUT)/float-radix-smoke-gcc

float-radix-smoke-zig-musl: zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/float_radix_smoke.c $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-zig-musl.o $(OUT)/errno-host-zig-musl.o -o $(OUT)/float-radix-smoke-zig-musl
	$(OUT)/float-radix-smoke-zig-musl

float-radix-smoke-tcc: tcc
	$(TCC) -Iinclude -fno-builtin tools/float_radix_smoke.c $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/stdlib-float-tcc.o $(OUT)/errno-host-tcc.o -o $(OUT)/float-radix-smoke-tcc
	$(OUT)/float-radix-smoke-tcc


.PHONY: float-radix-smoke-zig float-radix-smoke-gcc float-radix-smoke-zig-musl float-radix-smoke-tcc float-radix-smoke-matrix
float-radix-smoke-matrix: float-radix-smoke-zig float-radix-smoke-gcc float-radix-smoke-zig-musl float-radix-smoke-tcc

$(OUT)/stdlib_float_divide_test.nelua: src/stdlib_float.nelua tools/gen_float_divide_precheck_test.py | $(OUT)
	python3 tools/gen_float_divide_precheck_test.py src/stdlib_float.nelua $@

float-divide-precheck-zig: zig $(OUT)/stdlib_float_divide_test.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdlib-float-divide-test-zig.o $(OUT)/stdlib_float_divide_test.nelua
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/float_divide_precheck_test.c $(OUT)/stdlib-float-divide-test-zig.o $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/errno-host-zig.o -o $(OUT)/float-divide-precheck-zig
	$(OUT)/float-divide-precheck-zig

float-divide-precheck-gcc: gcc $(OUT)/stdlib_float_divide_test.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/stdlib-float-divide-test-gcc.o $(OUT)/stdlib_float_divide_test.nelua
	gcc -Iinclude -fno-builtin tools/float_divide_precheck_test.c $(OUT)/stdlib-float-divide-test-gcc.o $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/errno-host-gcc.o -o $(OUT)/float-divide-precheck-gcc
	$(OUT)/float-divide-precheck-gcc

float-divide-precheck-zig-musl: zig-musl $(OUT)/stdlib_float_divide_test.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/stdlib-float-divide-test-zig-musl.o $(OUT)/stdlib_float_divide_test.nelua
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/float_divide_precheck_test.c $(OUT)/stdlib-float-divide-test-zig-musl.o $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/errno-host-zig-musl.o -o $(OUT)/float-divide-precheck-zig-musl
	$(OUT)/float-divide-precheck-zig-musl

float-divide-precheck-tcc: tcc $(OUT)/stdlib_float_divide_test.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/stdlib-float-divide-test-tcc.o $(OUT)/stdlib_float_divide_test.nelua
	$(TCC) -Iinclude -fno-builtin tools/float_divide_precheck_test.c $(OUT)/stdlib-float-divide-test-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/errno-host-tcc.o -o $(OUT)/float-divide-precheck-tcc
	$(OUT)/float-divide-precheck-tcc

float-divide-precheck-matrix: float-divide-precheck-zig float-divide-precheck-gcc float-divide-precheck-zig-musl float-divide-precheck-tcc


.PHONY: float-divide-precheck-zig float-divide-precheck-gcc float-divide-precheck-zig-musl float-divide-precheck-tcc float-divide-precheck-matrix

$(OUT)/stdio-format-zig.o: Makefile src/stdio.nelua src/stdio_varargs.c src/stdio_lock_standalone.c src/stdio_format_host_adapter.c
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdio-format-zig-raw.o src/stdio.nelua
	$(NM) -g --defined-only $(OUT)/stdio-format-zig-raw.o | awk '$$3 != "snprintf" && $$3 != "vsnprintf" && $$3 != "sprintf" && $$3 != "vsprintf" && $$3 != "dprintf" && $$3 != "vdprintf" && $$3 != "nelibc_vfprintf_host" { print $$3 }' > $(OUT)/stdio-format-zig-localize.txt
	$(OBJCOPY) --localize-symbols=$(OUT)/stdio-format-zig-localize.txt $(OUT)/stdio-format-zig-raw.o $@
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_varargs.c -o $(OUT)/stdio-varargs-hybrid-zig.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_lock_standalone.c -o $(OUT)/stdio-lock-hybrid-zig.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_format_host_adapter.c -o $(OUT)/stdio-format-host-adapter-zig.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdio-asprintf-hybrid-zig.o src/stdio_asprintf_hybrid.nelua

$(OUT)/strerror-r-hybrid-zig.o: src/strerror_r_hybrid_gnu.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $@ $<

$(OUT)/libnelibc-zig.a: Makefile zig $(call network-objs,zig) $(OUT)/search-linear-zig.o $(OUT)/stdio-format-zig.o src/environment_adapter.c src/stdio_host_adapter.c src/alloc_hybrid_adapter.c src/calloc_hybrid.nelua src/fcntl_adapter.c src/credential_adapter.c src/sem_clockwait_glibc.c src/stdio_hybrid.nelua src/alloc.nelua src/unistd.nelua src/sys/linux_x86_64.nelua src/sys/linux_x86_64.S src/sys/linux_x86_64_ops.c include/nelibc_sys.h src/stdio_asprintf_hybrid.nelua src/aligned_alloc_hybrid.nelua src/posix_memalign_hybrid.nelua src/atexit_hybrid.nelua src/rewind_hybrid.nelua src/fclose_hybrid.nelua src/fdopen_hybrid.nelua src/fopen_hybrid.nelua src/tmpfile_hybrid.nelua src/stdio_file_lock_hybrid.nelua src/stdio_seek_hybrid.nelua src/stdio_fpos_hybrid.nelua src/stdio_setvbuf_hybrid.nelua src/stdio_buffer_extras_hybrid.nelua src/open_memstream_hybrid.nelua src/fmemopen_hybrid.nelua src/strerror_r_hybrid_gnu.nelua $(OUT)/strerror-r-hybrid-zig.o $(OUT)/mqueue-adapter-zig.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/alloc-zig.o src/alloc.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/alloc-hybrid-exports-zig.o src/alloc_hybrid_exports.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/calloc-hybrid-zig.o src/calloc_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/aligned-alloc-hybrid-zig.o src/aligned_alloc_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/posix-memalign-hybrid-zig.o src/posix_memalign_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/atexit-hybrid-zig.o src/atexit_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/rewind-hybrid-zig.o src/rewind_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/fdopen-hybrid-zig.o src/fdopen_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/tmpfile-hybrid-zig.o src/tmpfile_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdio-seek-hybrid-zig.o src/stdio_seek_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdio-file-lock-hybrid-zig.o src/stdio_file_lock_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdio-fpos-hybrid-zig.o src/stdio_fpos_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdio-setvbuf-hybrid-zig.o src/stdio_setvbuf_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdio-buffer-extras-hybrid-zig.o src/stdio_buffer_extras_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/open-memstream-hybrid-zig.o src/open_memstream_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/fmemopen-hybrid-zig.o src/fmemopen_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/fopen-hybrid-zig.o src/fopen_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/unistd-zig.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-zig.o $(OUT)/unistd-zig.o.host && mv $(OUT)/unistd-zig.o.host $(OUT)/unistd-zig.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdio-hybrid-zig.o src/stdio_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/fclose-hybrid-zig.o src/fclose_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/sys-linux-x86_64-zig.o src/sys/linux_x86_64.nelua
	$(ZIG) cc $(ZIGFLAGS) -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-zig-asm.o
	$(ZIG) cc $(ZIGFLAGS) -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-zig.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -fno-sanitize=all -DNELIBC_WITH_UNISTD -DNELIBC_USE_GLIBC_CANCEL_WRAPPERS -DNELIBC_ALLOCATOR_FASTPATH_SAFE -c src/environment_adapter.c -o $(OUT)/environment-adapter-zig.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_host_adapter.c -o $(OUT)/stdio-host-adapter-zig.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -fno-sanitize=all -c src/alloc_hybrid_adapter.c -o $(OUT)/alloc-hybrid-adapter-zig.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -fno-sanitize=all -c src/fcntl_adapter.c -o $(OUT)/fcntl-adapter-zig.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -c src/credential_adapter.c -o $(OUT)/credential-adapter-zig.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -c src/sem_clockwait_glibc.c -o $(OUT)/sem-clockwait-glibc-zig.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-zig.o
	rm -f $@
	$(AR) rcs $@ $(OUT)/stdio-format-zig.o $(OUT)/stdio-varargs-hybrid-zig.o $(OUT)/stdio-lock-hybrid-zig.o $(OUT)/stdio-format-host-adapter-zig.o $(OUT)/stdio-asprintf-hybrid-zig.o $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o $(OUT)/string-zig.o $(call network-objs,zig) $(OUT)/netif-zig.o $(OUT)/ifaddrs-zig.o $(OUT)/pty-zig.o $(OUT)/pty-lib-zig.o $(OUT)/dns-name-zig.o $(OUT)/search-linear-zig.o $(OUT)/strerror-r-hybrid-zig.o $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/ctype-zig.o $(OUT)/stdlib-zig.o $(OUT)/stdlib-float-zig.o $(OUT)/errno-host-zig.o $(OUT)/environment-adapter-zig.o $(OUT)/stdio-host-adapter-zig.o $(OUT)/alloc-hybrid-adapter-zig.o $(OUT)/alloc-hybrid-exports-zig.o $(OUT)/calloc-hybrid-zig.o $(OUT)/aligned-alloc-hybrid-zig.o $(OUT)/posix-memalign-hybrid-zig.o $(OUT)/atexit-hybrid-zig.o $(OUT)/rewind-hybrid-zig.o $(OUT)/fdopen-hybrid-zig.o $(OUT)/tmpfile-hybrid-zig.o $(OUT)/stdio-seek-hybrid-zig.o $(OUT)/stdio-file-lock-hybrid-zig.o $(OUT)/stdio-fpos-hybrid-zig.o $(OUT)/stdio-setvbuf-hybrid-zig.o $(OUT)/stdio-buffer-extras-hybrid-zig.o $(OUT)/open-memstream-hybrid-zig.o $(OUT)/fmemopen-hybrid-zig.o $(OUT)/fopen-hybrid-zig.o $(OUT)/fcntl-adapter-zig.o $(OUT)/credential-adapter-zig.o $(OUT)/mqueue-adapter-zig.o $(OUT)/sem-clockwait-glibc-zig.o $(OUT)/stdio-hybrid-zig.o $(OUT)/fclose-hybrid-zig.o $(OUT)/alloc-zig.o $(OUT)/unistd-zig.o $(OUT)/sys-linux-x86_64-zig.o $(OUT)/sys-linux-x86_64-zig-asm.o $(OUT)/sys-ops-zig.o
	$(AR) rcs $@ $(OUT)/math-core-zig.o
	$(AR) rcs $@ $(OUT)/math-core-x86_64.o
	$(AR) rcs $@ $(OUT)/complex-abi-x86_64.o

$(OUT)/stdio-format-gcc.o: Makefile src/stdio.nelua src/stdio_varargs.c src/stdio_lock_standalone.c src/stdio_format_host_adapter.c
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/stdio-format-gcc-raw.o src/stdio.nelua
	$(NM) -g --defined-only $(OUT)/stdio-format-gcc-raw.o | awk '$$3 != "snprintf" && $$3 != "vsnprintf" && $$3 != "sprintf" && $$3 != "vsprintf" && $$3 != "dprintf" && $$3 != "vdprintf" && $$3 != "nelibc_vfprintf_host" { print $$3 }' > $(OUT)/stdio-format-gcc-localize.txt
	$(OBJCOPY) --localize-symbols=$(OUT)/stdio-format-gcc-localize.txt $(OUT)/stdio-format-gcc-raw.o $@
	gcc -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_varargs.c -o $(OUT)/stdio-varargs-hybrid-gcc.o
	gcc -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_lock_standalone.c -o $(OUT)/stdio-lock-hybrid-gcc.o
	gcc -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_format_host_adapter.c -o $(OUT)/stdio-format-host-adapter-gcc.o
	$(NELUA) -B -r --cc 'gcc' --cflags=-fno-builtin -o $(OUT)/stdio-asprintf-hybrid-gcc.o src/stdio_asprintf_hybrid.nelua

$(OUT)/strerror-r-hybrid-gcc.o: src/strerror_r_hybrid_gnu.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $@ $<

$(OUT)/libnelibc-gcc.a: Makefile gcc $(call network-objs,gcc) $(OUT)/search-linear-gcc.o $(OUT)/stdio-format-gcc.o src/environment_adapter.c src/stdio_host_adapter.c src/alloc_hybrid_adapter.c src/calloc_hybrid.nelua src/fcntl_adapter.c src/credential_adapter.c src/sem_clockwait_glibc.c src/stdio_hybrid.nelua src/alloc.nelua src/unistd.nelua src/sys/linux_x86_64.nelua src/sys/linux_x86_64.S src/sys/linux_x86_64_ops.c include/nelibc_sys.h src/stdio_asprintf_hybrid.nelua src/aligned_alloc_hybrid.nelua src/posix_memalign_hybrid.nelua src/atexit_hybrid.nelua src/rewind_hybrid.nelua src/fclose_hybrid.nelua src/fdopen_hybrid.nelua src/fopen_hybrid.nelua src/tmpfile_hybrid.nelua src/stdio_file_lock_hybrid.nelua src/stdio_seek_hybrid.nelua src/stdio_fpos_hybrid.nelua src/stdio_setvbuf_hybrid.nelua src/stdio_buffer_extras_hybrid.nelua src/open_memstream_hybrid.nelua src/fmemopen_hybrid.nelua src/strerror_r_hybrid_gnu.nelua $(OUT)/strerror-r-hybrid-gcc.o $(OUT)/mqueue-adapter-gcc.o
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/alloc-gcc.o src/alloc.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/alloc-hybrid-exports-gcc.o src/alloc_hybrid_exports.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/calloc-hybrid-gcc.o src/calloc_hybrid.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/aligned-alloc-hybrid-gcc.o src/aligned_alloc_hybrid.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/posix-memalign-hybrid-gcc.o src/posix_memalign_hybrid.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/atexit-hybrid-gcc.o src/atexit_hybrid.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/rewind-hybrid-gcc.o src/rewind_hybrid.nelua
	$(NELUA) -B -r --cc 'gcc' --cflags=-fno-builtin -o $(OUT)/fdopen-hybrid-gcc.o src/fdopen_hybrid.nelua
	$(NELUA) -B -r --cc 'gcc' --cflags=-fno-builtin -o $(OUT)/tmpfile-hybrid-gcc.o src/tmpfile_hybrid.nelua
	$(NELUA) -B -r --cc 'gcc' --cflags=-fno-builtin -o $(OUT)/stdio-seek-hybrid-gcc.o src/stdio_seek_hybrid.nelua
	$(NELUA) -B -r --cc 'gcc' --cflags=-fno-builtin -o $(OUT)/stdio-file-lock-hybrid-gcc.o src/stdio_file_lock_hybrid.nelua
	$(NELUA) -B -r --cc 'gcc' --cflags=-fno-builtin -o $(OUT)/stdio-fpos-hybrid-gcc.o src/stdio_fpos_hybrid.nelua
	$(NELUA) -B -r --cc 'gcc' --cflags=-fno-builtin -o $(OUT)/stdio-setvbuf-hybrid-gcc.o src/stdio_setvbuf_hybrid.nelua
	$(NELUA) -B -r --cc 'gcc' --cflags=-fno-builtin -o $(OUT)/stdio-buffer-extras-hybrid-gcc.o src/stdio_buffer_extras_hybrid.nelua
	$(NELUA) -B -r --cc 'gcc' --cflags=-fno-builtin -o $(OUT)/open-memstream-hybrid-gcc.o src/open_memstream_hybrid.nelua
	$(NELUA) -B -r --cc 'gcc' --cflags=-fno-builtin -o $(OUT)/fmemopen-hybrid-gcc.o src/fmemopen_hybrid.nelua
	$(NELUA) -B -r --cc 'gcc' --cflags=-fno-builtin -o $(OUT)/fopen-hybrid-gcc.o src/fopen_hybrid.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/unistd-gcc.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-gcc.o $(OUT)/unistd-gcc.o.host && mv $(OUT)/unistd-gcc.o.host $(OUT)/unistd-gcc.o
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/stdio-hybrid-gcc.o src/stdio_hybrid.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/fclose-hybrid-gcc.o src/fclose_hybrid.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/sys-linux-x86_64-gcc.o src/sys/linux_x86_64.nelua
	gcc -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-gcc-asm.o
	gcc -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-gcc.o
	gcc -Iinclude -fno-builtin -fno-sanitize=all -DNELIBC_WITH_UNISTD -DNELIBC_USE_GLIBC_CANCEL_WRAPPERS -DNELIBC_ALLOCATOR_FASTPATH_SAFE -c src/environment_adapter.c -o $(OUT)/environment-adapter-gcc.o
	gcc -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_host_adapter.c -o $(OUT)/stdio-host-adapter-gcc.o
	gcc -Iinclude -fno-builtin -c src/alloc_hybrid_adapter.c -o $(OUT)/alloc-hybrid-adapter-gcc.o
	gcc -Iinclude -fno-builtin -c src/fcntl_adapter.c -o $(OUT)/fcntl-adapter-gcc.o
	gcc -Iinclude -fno-builtin -c src/credential_adapter.c -o $(OUT)/credential-adapter-gcc.o
	gcc -Iinclude -fno-builtin -c src/sem_clockwait_glibc.c -o $(OUT)/sem-clockwait-glibc-gcc.o
	gcc -Iinclude -fno-builtin -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-gcc.o
	rm -f $@
	$(AR) rcs $@ $(OUT)/stdio-format-gcc.o $(OUT)/stdio-varargs-hybrid-gcc.o $(OUT)/stdio-lock-hybrid-gcc.o $(OUT)/stdio-format-host-adapter-gcc.o $(OUT)/stdio-asprintf-hybrid-gcc.o $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o $(OUT)/string-gcc.o $(call network-objs,gcc) $(OUT)/netif-gcc.o $(OUT)/ifaddrs-gcc.o $(OUT)/pty-gcc.o $(OUT)/pty-lib-gcc.o $(OUT)/dns-name-gcc.o $(OUT)/search-linear-gcc.o $(OUT)/strerror-r-hybrid-gcc.o $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/ctype-gcc.o $(OUT)/stdlib-gcc.o $(OUT)/stdlib-float-gcc.o $(OUT)/errno-host-gcc.o $(OUT)/environment-adapter-gcc.o $(OUT)/stdio-host-adapter-gcc.o $(OUT)/alloc-hybrid-adapter-gcc.o $(OUT)/alloc-hybrid-exports-gcc.o $(OUT)/calloc-hybrid-gcc.o $(OUT)/aligned-alloc-hybrid-gcc.o $(OUT)/posix-memalign-hybrid-gcc.o $(OUT)/atexit-hybrid-gcc.o $(OUT)/rewind-hybrid-gcc.o $(OUT)/fdopen-hybrid-gcc.o $(OUT)/tmpfile-hybrid-gcc.o $(OUT)/stdio-seek-hybrid-gcc.o $(OUT)/stdio-file-lock-hybrid-gcc.o $(OUT)/stdio-fpos-hybrid-gcc.o $(OUT)/stdio-setvbuf-hybrid-gcc.o $(OUT)/stdio-buffer-extras-hybrid-gcc.o $(OUT)/open-memstream-hybrid-gcc.o $(OUT)/fmemopen-hybrid-gcc.o $(OUT)/fopen-hybrid-gcc.o $(OUT)/fcntl-adapter-gcc.o $(OUT)/credential-adapter-gcc.o $(OUT)/mqueue-adapter-gcc.o $(OUT)/sem-clockwait-glibc-gcc.o $(OUT)/stdio-hybrid-gcc.o $(OUT)/fclose-hybrid-gcc.o $(OUT)/alloc-gcc.o $(OUT)/unistd-gcc.o $(OUT)/sys-linux-x86_64-gcc.o $(OUT)/sys-linux-x86_64-gcc-asm.o $(OUT)/sys-ops-gcc.o
	$(AR) rcs $@ $(OUT)/math-core-gcc.o
	$(AR) rcs $@ $(OUT)/math-core-x86_64.o
	$(AR) rcs $@ $(OUT)/complex-abi-x86_64.o

$(OUT)/stdio-format-zig-musl.o: Makefile src/stdio.nelua src/stdio_varargs.c src/stdio_lock_standalone.c src/stdio_format_host_adapter.c
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/stdio-format-zig-musl-raw.o src/stdio.nelua
	$(NM) -g --defined-only $(OUT)/stdio-format-zig-musl-raw.o | awk '$$3 != "snprintf" && $$3 != "vsnprintf" && $$3 != "sprintf" && $$3 != "vsprintf" && $$3 != "dprintf" && $$3 != "vdprintf" && $$3 != "nelibc_vfprintf_host" { print $$3 }' > $(OUT)/stdio-format-zig-musl-localize.txt
	$(OBJCOPY) --localize-symbols=$(OUT)/stdio-format-zig-musl-localize.txt $(OUT)/stdio-format-zig-musl-raw.o $@
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_varargs.c -o $(OUT)/stdio-varargs-hybrid-zig-musl.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_lock_standalone.c -o $(OUT)/stdio-lock-hybrid-zig-musl.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_format_host_adapter.c -o $(OUT)/stdio-format-host-adapter-zig-musl.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/stdio-asprintf-hybrid-zig-musl.o src/stdio_asprintf_hybrid.nelua

$(OUT)/strerror-r-hybrid-zig-musl.o: src/strerror_r_hybrid_posix.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $@ $<

$(OUT)/malloc-hybrid-zig-musl.o: src/malloc_hybrid_export.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $@ $<

$(OUT)/libnelibc-zig-musl.a: Makefile zig-musl $(call network-objs,zig-musl) $(OUT)/search-linear-zig-musl.o $(OUT)/malloc-hybrid-zig-musl.o $(OUT)/stdio-format-zig-musl.o src/environment_adapter.c src/stdio_host_adapter.c src/alloc_hybrid_adapter.c src/calloc_hybrid.nelua src/fcntl_adapter.c src/credential_adapter.c src/sem_clockwait_musl.c src/stdio_hybrid_musl.nelua src/atexit_musl_hybrid.nelua src/alloc.nelua src/unistd.nelua src/sys/linux_x86_64.nelua src/sys/linux_x86_64.S src/sys/linux_x86_64_ops.c include/nelibc_sys.h src/stdio_asprintf_hybrid.nelua src/aligned_alloc_hybrid.nelua src/posix_memalign_hybrid.nelua src/rewind_hybrid.nelua src/fdopen_hybrid.nelua src/stdio_setbuf_musl_hybrid.nelua src/stdio_buffer_extras_hybrid.nelua src/open_memstream_hybrid.nelua src/fmemopen_hybrid.nelua src/strerror_r_hybrid_posix.nelua $(OUT)/strerror-r-hybrid-zig-musl.o $(OUT)/mqueue-adapter-zig-musl.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/alloc-zig-musl.o src/alloc.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/calloc-hybrid-zig-musl.o src/calloc_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/aligned-alloc-hybrid-zig-musl.o src/aligned_alloc_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/posix-memalign-hybrid-zig-musl.o src/posix_memalign_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/rewind-hybrid-zig-musl.o src/rewind_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/fdopen-hybrid-zig-musl.o src/fdopen_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/tmpfile-hybrid-zig-musl.o src/tmpfile_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/stdio-setbuf-musl-hybrid-zig-musl.o src/stdio_setbuf_musl_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/stdio-buffer-extras-hybrid-zig-musl.o src/stdio_buffer_extras_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/open-memstream-hybrid-zig-musl.o src/open_memstream_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/fmemopen-hybrid-zig-musl.o src/fmemopen_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/fopen-hybrid-zig-musl.o src/fopen_hybrid.nelua
	$(NELUA) $(MUSL_SIGNALS) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/unistd-zig-musl.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-zig-musl.o $(OUT)/unistd-zig-musl.o.host && mv $(OUT)/unistd-zig-musl.o.host $(OUT)/unistd-zig-musl.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/stdio-hybrid-zig-musl.o src/stdio_hybrid_musl.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/atexit-musl-hybrid-zig-musl.o src/atexit_musl_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/sys-linux-x86_64-zig-musl.o src/sys/linux_x86_64.nelua
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-zig-musl-asm.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-zig-musl.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -fno-sanitize=all -DNELIBC_WITH_UNISTD -DNELIBC_USE_MUSL_SYSCALL_CP -DNELIBC_ALLOCATOR_FASTPATH_SAFE -c src/environment_adapter.c -o $(OUT)/environment-adapter-zig-musl.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_host_adapter.c -o $(OUT)/stdio-host-adapter-zig-musl.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -fno-sanitize=all -DNELIBC_STATIC_MUSL -c src/alloc_hybrid_adapter.c -o $(OUT)/alloc-hybrid-adapter-zig-musl.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -fno-sanitize=all -c src/fcntl_adapter.c -o $(OUT)/fcntl-adapter-zig-musl.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -c src/credential_adapter.c -o $(OUT)/credential-adapter-zig-musl.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -c src/sem_clockwait_musl.c -o $(OUT)/sem-clockwait-musl-zig-musl.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-zig-musl.o
	rm -f $@
	$(AR) rcs $@ $(OUT)/malloc-hybrid-zig-musl.o $(OUT)/stdio-format-zig-musl.o $(OUT)/stdio-varargs-hybrid-zig-musl.o $(OUT)/stdio-lock-hybrid-zig-musl.o $(OUT)/stdio-format-host-adapter-zig-musl.o $(OUT)/stdio-asprintf-hybrid-zig-musl.o $(OUT)/string-locale-zig-musl.o $(OUT)/string-locale-lock-zig-musl.o $(OUT)/string-zig-musl.o $(call network-objs,zig-musl) $(OUT)/netif-zig-musl.o $(OUT)/ifaddrs-zig-musl.o $(OUT)/pty-zig-musl.o $(OUT)/pty-lib-zig-musl.o $(OUT)/dns-name-zig-musl.o $(OUT)/search-linear-zig-musl.o $(OUT)/strerror-r-hybrid-zig-musl.o $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/ctype-zig-musl.o $(OUT)/stdlib-zig-musl.o $(OUT)/stdlib-float-zig-musl.o $(OUT)/errno-host-zig-musl.o $(OUT)/environment-adapter-zig-musl.o $(OUT)/stdio-host-adapter-zig-musl.o $(OUT)/alloc-hybrid-adapter-zig-musl.o $(OUT)/calloc-hybrid-zig-musl.o $(OUT)/aligned-alloc-hybrid-zig-musl.o $(OUT)/posix-memalign-hybrid-zig-musl.o $(OUT)/rewind-hybrid-zig-musl.o $(OUT)/fdopen-hybrid-zig-musl.o $(OUT)/tmpfile-hybrid-zig-musl.o $(OUT)/stdio-setbuf-musl-hybrid-zig-musl.o $(OUT)/stdio-buffer-extras-hybrid-zig-musl.o $(OUT)/open-memstream-hybrid-zig-musl.o $(OUT)/fmemopen-hybrid-zig-musl.o $(OUT)/fopen-hybrid-zig-musl.o $(OUT)/fcntl-adapter-zig-musl.o $(OUT)/credential-adapter-zig-musl.o $(OUT)/mqueue-adapter-zig-musl.o $(OUT)/sem-clockwait-musl-zig-musl.o $(OUT)/stdio-hybrid-zig-musl.o $(OUT)/atexit-musl-hybrid-zig-musl.o $(OUT)/alloc-zig-musl.o $(OUT)/unistd-zig-musl.o $(OUT)/sys-linux-x86_64-zig-musl.o $(OUT)/sys-linux-x86_64-zig-musl-asm.o $(OUT)/sys-ops-zig-musl.o
	$(AR) rcs $@ $(OUT)/math-core-zig-musl.o
	$(AR) rcs $@ $(OUT)/math-core-x86_64.o
	$(AR) rcs $@ $(OUT)/complex-abi-x86_64.o

$(OUT)/stdio-format-tcc.o: Makefile src/stdio.nelua src/stdio_varargs.c src/stdio_lock_tcc.c src/stdio_format_host_adapter.c
	$(NELUA) --print-code -r src/stdio.nelua > $(OUT)/stdio-format-tcc-generated.c
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -Iinclude -fno-sanitize=all -c $(OUT)/stdio-format-tcc-generated.c -o $(OUT)/stdio-format-tcc-raw.o
	$(NM) -g --defined-only $(OUT)/stdio-format-tcc-raw.o | awk '$$3 != "snprintf" && $$3 != "vsnprintf" && $$3 != "sprintf" && $$3 != "vsprintf" && $$3 != "dprintf" && $$3 != "vdprintf" && $$3 != "nelibc_vfprintf_host" { print $$3 }' > $(OUT)/stdio-format-tcc-localize.txt
	$(OBJCOPY) --localize-symbols=$(OUT)/stdio-format-tcc-localize.txt $(OUT)/stdio-format-tcc-raw.o $@
	$(TCC) -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_varargs.c -o $(OUT)/stdio-varargs-hybrid-tcc.o
	$(TCC) -pthread -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_lock_tcc.c -o $(OUT)/stdio-lock-hybrid-tcc.o
	$(TCC) -Iinclude -fno-builtin -fno-sanitize=all -c src/stdio_format_host_adapter.c -o $(OUT)/stdio-format-host-adapter-tcc.o
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/stdio-asprintf-hybrid-tcc.o src/stdio_asprintf_hybrid.nelua

$(OUT)/strerror-r-hybrid-tcc.o: src/strerror_r_hybrid_gnu.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $@ $<

$(OUT)/libnelibc-tcc.a: Makefile tcc $(call network-objs,tcc) $(OUT)/search-linear-tcc.o $(OUT)/stdio-format-tcc.o src/environment_adapter.c src/stdio_host_adapter.c src/alloc_hybrid_adapter.c src/calloc_hybrid.nelua src/fcntl_adapter.c src/credential_adapter.c src/sem_clockwait_glibc.c src/stdio_hybrid.nelua src/alloc.nelua src/unistd.nelua src/sys/linux_x86_64.nelua src/sys/linux_x86_64.S src/sys/linux_x86_64_ops.c include/nelibc_sys.h src/stdio_asprintf_hybrid.nelua src/aligned_alloc_hybrid.nelua src/posix_memalign_hybrid.nelua src/atexit_hybrid.nelua src/rewind_hybrid.nelua src/fclose_hybrid.nelua src/fdopen_hybrid.nelua src/fopen_hybrid.nelua src/tmpfile_hybrid.nelua src/stdio_file_lock_hybrid.nelua src/stdio_seek_hybrid.nelua src/stdio_fpos_hybrid.nelua src/stdio_setvbuf_hybrid.nelua src/stdio_buffer_extras_hybrid.nelua src/open_memstream_hybrid.nelua src/fmemopen_hybrid.nelua src/strerror_r_hybrid_gnu.nelua $(OUT)/strerror-r-hybrid-tcc.o $(OUT)/mqueue-adapter-tcc.o
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/alloc-tcc.o src/alloc.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/alloc-hybrid-exports-tcc.o src/alloc_hybrid_exports.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/calloc-hybrid-tcc.o src/calloc_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/aligned-alloc-hybrid-tcc.o src/aligned_alloc_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/posix-memalign-hybrid-tcc.o src/posix_memalign_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/atexit-hybrid-tcc.o src/atexit_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/rewind-hybrid-tcc.o src/rewind_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/fdopen-hybrid-tcc.o src/fdopen_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/tmpfile-hybrid-tcc.o src/tmpfile_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/stdio-seek-hybrid-tcc.o src/stdio_seek_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/stdio-file-lock-hybrid-tcc.o src/stdio_file_lock_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/stdio-fpos-hybrid-tcc.o src/stdio_fpos_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/stdio-setvbuf-hybrid-tcc.o src/stdio_setvbuf_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/stdio-buffer-extras-hybrid-tcc.o src/stdio_buffer_extras_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/open-memstream-hybrid-tcc.o src/open_memstream_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/fmemopen-hybrid-tcc.o src/fmemopen_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/fopen-hybrid-tcc.o src/fopen_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/unistd-tcc.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-tcc.o $(OUT)/unistd-tcc.o.host && mv $(OUT)/unistd-tcc.o.host $(OUT)/unistd-tcc.o
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/stdio-hybrid-tcc.o src/stdio_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/fclose-hybrid-tcc.o src/fclose_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/sys-linux-x86_64-tcc.o src/sys/linux_x86_64.nelua
	$(ZIG) cc $(ZIGFLAGS) -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-tcc-asm.o
	$(ZIG) cc $(ZIGFLAGS) -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-tcc.o
	# TinyCC lacks C TLS; compile this TLS-bearing adapter with Zig cc.
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin -fno-sanitize=all -DNELIBC_WITH_UNISTD -DNELIBC_USE_GLIBC_CANCEL_WRAPPERS -DNELIBC_ALLOCATOR_FASTPATH_SAFE -c src/environment_adapter.c -o $(OUT)/environment-adapter-tcc.o
	$(TCC) -Iinclude -fno-builtin -c src/stdio_host_adapter.c -o $(OUT)/stdio-host-adapter-tcc.o
	$(TCC) -Iinclude -fno-builtin -c src/alloc_hybrid_adapter.c -o $(OUT)/alloc-hybrid-adapter-tcc.o
	$(TCC) -Iinclude -fno-builtin -c src/fcntl_adapter.c -o $(OUT)/fcntl-adapter-tcc.o
	$(TCC) -Iinclude -fno-builtin -c src/credential_adapter.c -o $(OUT)/credential-adapter-tcc.o
	$(TCC) -Iinclude -fno-builtin -c src/sem_clockwait_glibc.c -o $(OUT)/sem-clockwait-glibc-tcc.o
	$(TCC) -Iinclude -fno-builtin -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-tcc.o
	rm -f $@
	$(AR) rcs $@ $(OUT)/stdio-format-tcc.o $(OUT)/stdio-varargs-hybrid-tcc.o $(OUT)/stdio-lock-hybrid-tcc.o $(OUT)/stdio-format-host-adapter-tcc.o $(OUT)/stdio-asprintf-hybrid-tcc.o $(OUT)/string-locale-tcc.o $(OUT)/string-locale-lock-tcc.o $(OUT)/string-tcc.o $(call network-objs,tcc) $(OUT)/netif-tcc.o $(OUT)/ifaddrs-tcc.o $(OUT)/pty-tcc.o $(OUT)/pty-lib-tcc.o $(OUT)/dns-name-tcc.o $(OUT)/search-linear-tcc.o $(OUT)/strerror-r-hybrid-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/ctype-tcc.o $(OUT)/stdlib-tcc.o $(OUT)/stdlib-float-tcc.o $(OUT)/errno-host-tcc.o $(OUT)/environment-adapter-tcc.o $(OUT)/stdio-host-adapter-tcc.o $(OUT)/alloc-hybrid-adapter-tcc.o $(OUT)/alloc-hybrid-exports-tcc.o $(OUT)/calloc-hybrid-tcc.o $(OUT)/aligned-alloc-hybrid-tcc.o $(OUT)/posix-memalign-hybrid-tcc.o $(OUT)/atexit-hybrid-tcc.o $(OUT)/rewind-hybrid-tcc.o $(OUT)/fdopen-hybrid-tcc.o $(OUT)/tmpfile-hybrid-tcc.o $(OUT)/stdio-seek-hybrid-tcc.o $(OUT)/stdio-file-lock-hybrid-tcc.o $(OUT)/stdio-fpos-hybrid-tcc.o $(OUT)/stdio-setvbuf-hybrid-tcc.o $(OUT)/stdio-buffer-extras-hybrid-tcc.o $(OUT)/open-memstream-hybrid-tcc.o $(OUT)/fmemopen-hybrid-tcc.o $(OUT)/fopen-hybrid-tcc.o $(OUT)/fcntl-adapter-tcc.o $(OUT)/credential-adapter-tcc.o $(OUT)/mqueue-adapter-tcc.o $(OUT)/sem-clockwait-glibc-tcc.o $(OUT)/stdio-hybrid-tcc.o $(OUT)/fclose-hybrid-tcc.o $(OUT)/alloc-tcc.o $(OUT)/unistd-tcc.o $(OUT)/sys-linux-x86_64-tcc.o $(OUT)/sys-linux-x86_64-tcc-asm.o $(OUT)/sys-ops-tcc.o
	$(AR) rcs $@ $(OUT)/math-core-tcc.o
	$(AR) rcs $@ $(OUT)/math-core-x86_64.o
	$(AR) rcs $@ $(OUT)/complex-abi-x86_64.o

$(OUT)/mqueue-adapter-zig.o: src/mqueue_adapter.c include/mqueue.h
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-zig.o
$(OUT)/mqueue-adapter-gcc.o: src/mqueue_adapter.c include/mqueue.h
	gcc -Iinclude -fno-builtin -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-gcc.o
$(OUT)/mqueue-adapter-zig-musl.o: src/mqueue_adapter.c include/mqueue.h
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-zig-musl.o
$(OUT)/mqueue-adapter-tcc.o: src/mqueue_adapter.c include/mqueue.h
	$(TCC) -Iinclude -fno-builtin -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-tcc.o
$(OUT)/mqueue-adapter-standalone-zig.o: src/mqueue_adapter.c include/mqueue.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-standalone-zig.o
$(OUT)/mqueue-adapter-standalone-gcc.o: src/mqueue_adapter.c include/mqueue.h | $(OUT)
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -Iinclude -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-standalone-gcc.o
$(OUT)/mqueue-adapter-standalone-tcc.o: src/mqueue_adapter.c include/mqueue.h | $(OUT)
	$(TCC) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-standalone-tcc.o

lib-zig: $(OUT)/libnelibc-zig.a
lib-gcc: $(OUT)/libnelibc-gcc.a
lib-zig-musl: $(OUT)/libnelibc-zig-musl.a
lib-tcc: $(OUT)/libnelibc-tcc.a

# The platform-operation vocabulary (tools/sys_ops.py) must match the header,
# the Linux x86-64 table, and the SYS_* blocks in the Nelua modules.
sys-ops-check:
	python3 tools/sys_ops.py --check
	@echo 'sys-ops-check: include/nelibc_sys.h, the Linux syscall tables, and the module blocks match tools/sys_ops.py'

.PHONY: api-scanner-check
api-scanner-check:
	MUSL_STDIO_WRAP_FLAGS='$(MUSL_STDIO_WRAP_FLAGS)' python3 -B tools/test_api_coverage.py

api-coverage: api-scanner-check $(OUT)/libnelibc-zig.a $(OUT)/libnelibc-gcc.a \
	$(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-tcc.a \
	$(OUT)/libnelibc-standalone-zig.a $(OUT)/libnelibc-standalone-gcc.a \
	$(OUT)/libnelibc-standalone-tcc.a lib-private-test-symbols \
	lib-private-test-symbols-tcc lib-private-test-symbols-standalone
	python3 tools/api_coverage.py --nm '$(NM)' --output $(OUT)/api-coverage.csv \
		--profile zig_glibc=$(OUT)/libnelibc-zig.a \
		--profile gcc_glibc=$(OUT)/libnelibc-gcc.a \
		--profile zig_musl=$(OUT)/libnelibc-zig-musl.a \
		--profile tcc_glibc=$(OUT)/libnelibc-tcc.a \
		--profile zig_standalone=$(OUT)/libnelibc-standalone-zig.a \
		--profile gcc_standalone=$(OUT)/libnelibc-standalone-gcc.a \
		--profile tcc_standalone=$(OUT)/libnelibc-standalone-tcc.a

.PHONY: check-wcwidth-data
check-wcwidth-data:
	python3 tools/gen_wcwidth_data.py --check


.PHONY: lib-private-test-symbols
lib-private-test-symbols: $(OUT)/libnelibc-zig.a $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a
	@for archive in $^; do \
	  for symbol in __nelibc_tz_file_signature __nelibc_set_localtime_path; do \
	    if $(NM) -g --defined-only "$$archive" | awk '{print $$NF}' | grep -Fxq "$$symbol"; then \
	      echo "$$archive exports test-only symbol $$symbol" >&2; exit 1; \
	    fi; \
	  done; \
	done

api-coverage-available: $(OUT)/libnelibc-zig.a $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a lib-private-test-symbols
	python3 tools/api_coverage.py --nm '$(NM)' --output $(OUT)/api-coverage-available.csv \
		--profile zig_glibc=$(OUT)/libnelibc-zig.a \
		--profile gcc_glibc=$(OUT)/libnelibc-gcc.a \
		--profile zig_musl=$(OUT)/libnelibc-zig-musl.a

api-coverage-hybrid: $(OUT)/libnelibc-zig.a $(OUT)/libnelibc-gcc.a \
	$(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-tcc.a lib-private-test-symbols-tcc
	python3 tools/api_coverage.py --nm '$(NM)' --output $(OUT)/api-coverage-hybrid.csv \
		--profile zig_glibc=$(OUT)/libnelibc-zig.a \
		--profile gcc_glibc=$(OUT)/libnelibc-gcc.a \
		--profile zig_musl=$(OUT)/libnelibc-zig-musl.a \
		--profile tcc_glibc=$(OUT)/libnelibc-tcc.a


.PHONY: lib-private-test-symbols-tcc
lib-private-test-symbols-tcc: $(OUT)/libnelibc-tcc.a
	@for symbol in __nelibc_tz_file_signature __nelibc_set_localtime_path; do \
	  if $(NM) -g --defined-only "$<" | awk '{print $$NF}' | grep -Fxq "$$symbol"; then \
	    echo "$< exports test-only symbol $$symbol" >&2; exit 1; \
	  fi; \
	done


.PHONY: lib-private-test-symbols-standalone
lib-private-test-symbols-standalone: $(OUT)/libnelibc-standalone-zig.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-tcc.a
	@for archive in $^; do \
	  for symbol in __nelibc_tz_file_signature __nelibc_set_localtime_path; do \
	    if $(NM) -g --defined-only "$$archive" | awk '{print $$NF}' | grep -Fxq "$$symbol"; then \
	      echo "$$archive exports test-only symbol $$symbol" >&2; exit 1; \
	    fi; \
	  done; \
	done


.PHONY: lib-adapter-symbols
lib-adapter-symbols: $(OUT)/libnelibc-zig.a $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-tcc.a
	@for archive in $^; do \
	  for symbol in fcntl mremap _Exit reallocarray nelibc_allocator_owns nelibc_hybrid_free nelibc_hybrid_realloc setuid seteuid setgid setegid setreuid setregid setresuid setresgid setgroups; do \
	    nm -g --defined-only "$$archive" | awk '{print $$3}' | grep -Fxq "$$symbol" || { echo "$$archive is missing $$symbol" >&2; exit 1; }; \
	  done; \
	done

lib-smoke-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin tools/abi_smoke.c $(OUT)/libnelibc-zig.a -o $(OUT)/lib-smoke-zig
	NELIBC_GETENV_PROBE=visible $(OUT)/lib-smoke-zig

lib-smoke-gcc: $(OUT)/libnelibc-gcc.a
	gcc -pthread -Iinclude -fno-builtin tools/abi_smoke.c $(OUT)/libnelibc-gcc.a -o $(OUT)/lib-smoke-gcc
	NELIBC_GETENV_PROBE=visible $(OUT)/lib-smoke-gcc

lib-smoke-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/abi_smoke.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/lib-smoke-zig-musl
	NELIBC_GETENV_PROBE=visible $(OUT)/lib-smoke-zig-musl

lib-smoke-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -pthread -Iinclude -fno-builtin -c tools/abi_smoke.c -o $(OUT)/lib-smoke-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin $(OUT)/lib-smoke-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/lib-smoke-tcc
	NELIBC_GETENV_PROBE=visible $(OUT)/lib-smoke-tcc

lib-smoke-matrix: lib-smoke-zig lib-smoke-gcc lib-smoke-zig-musl lib-smoke-tcc

lib-consumer-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -pthread -ldl -Iinclude -fno-builtin tools/lib_consumer_smoke.c $(OUT)/libnelibc-zig.a -o $(OUT)/lib-consumer-zig
	$(OUT)/lib-consumer-zig

lib-consumer-gcc: $(OUT)/libnelibc-gcc.a
	gcc -pthread -ldl -Iinclude -fno-builtin tools/lib_consumer_smoke.c $(OUT)/libnelibc-gcc.a -o $(OUT)/lib-consumer-gcc
	$(OUT)/lib-consumer-gcc

lib-consumer-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DNELIBC_STATIC_MUSL tools/lib_consumer_smoke.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/lib-consumer-zig-musl
	$(OUT)/lib-consumer-zig-musl

musl-malloc-smoke-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/musl_malloc_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/musl_malloc_smoke.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/musl-malloc-smoke-zig-musl
	$(OUT)/musl-malloc-smoke-zig-musl

lib-consumer-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -pthread -Iinclude -fno-builtin -c tools/lib_consumer_smoke.c -o $(OUT)/lib-consumer-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -pthread -ldl -Iinclude -fno-builtin $(OUT)/lib-consumer-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/lib-consumer-tcc
	$(OUT)/lib-consumer-tcc

qsort-r-smoke-zig: $(OUT)/libnelibc-zig.a tools/qsort_r_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/qsort_r_smoke.c $(OUT)/libnelibc-zig.a -o $(OUT)/qsort-r-smoke-zig
	$(OUT)/qsort-r-smoke-zig
	@nm --defined-only $(OUT)/qsort-r-smoke-zig | awk '{print $$3}' | grep -Fxq qsort_r

qsort-r-smoke-gcc: $(OUT)/libnelibc-gcc.a tools/qsort_r_smoke.c
	gcc -Iinclude -fno-builtin tools/qsort_r_smoke.c $(OUT)/libnelibc-gcc.a -o $(OUT)/qsort-r-smoke-gcc
	$(OUT)/qsort-r-smoke-gcc
	@nm --defined-only $(OUT)/qsort-r-smoke-gcc | awk '{print $$3}' | grep -Fxq qsort_r

qsort-r-smoke-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/qsort_r_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/qsort_r_smoke.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/qsort-r-smoke-zig-musl
	$(OUT)/qsort-r-smoke-zig-musl
	@nm --defined-only $(OUT)/qsort-r-smoke-zig-musl | awk '{print $$3}' | grep -Fxq qsort_r

qsort-r-smoke-tcc: $(OUT)/libnelibc-tcc.a tools/qsort_r_smoke.c
	$(TCC) -Iinclude -fno-builtin -c tools/qsort_r_smoke.c -o $(OUT)/qsort-r-smoke-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin $(OUT)/qsort-r-smoke-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/qsort-r-smoke-tcc
	$(OUT)/qsort-r-smoke-tcc
	@nm --defined-only $(OUT)/qsort-r-smoke-tcc | awk '{print $$3}' | grep -Fxq qsort_r

qsort-r-smoke-matrix: qsort-r-smoke-zig qsort-r-smoke-gcc qsort-r-smoke-zig-musl qsort-r-smoke-tcc

.PHONY: qsort-r-smoke-zig qsort-r-smoke-gcc qsort-r-smoke-zig-musl qsort-r-smoke-tcc qsort-r-smoke-matrix

dogfood-zig: $(OUT)/libnelibc-zig.a examples/incremental.c
	$(ZIG) cc $(ZIGFLAGS) -Wl,-u,memcpy -Iinclude -fno-builtin examples/incremental.c $(OUT)/libnelibc-zig.a -o $(OUT)/dogfood-zig
	$(OUT)/dogfood-zig
	@for symbol in memcpy strlen strchr strtol sincos sincosf sqrt hypotl nextafterl atanl atan2l asinl acosl logl log2l log10l log1pl expl exp2l expm1l sinl cosl sincosl tanl tanhl sinhl coshl asinhl acoshl atanhl powl fminl fmaxl fdiml cbrtl cbrt cbrtf fmod remainder remquo remquof remquol drem dremf fmin fmax finite finitef nan nanf nanl fdim fdimf fma fmaf fmal erfl erfcl __fpclassify __fpclassifyf __fpclassifyl __signbit __signbitf __signbitl exp10l pow10l erf erff erfc erfcf jn jnf yn ynf j0 j0f j1 j1f y0 y0f y1 y1f tgamma tgammaf tgammal lgamma lgammaf lgamma_r lgammaf_r lgammal lgammal_r tan tanf sinh sinhf cosh coshf tanh tanhf asinh asinhf acosh acoshf atanh atanhf atan atanf atan2 atan2f pow powf modf frexp ldexp ldexpf scalbn scalbnf scalb scalbf significand significandf scalbln scalblnf ldexpl scalbnl scalblnl truncl floorl ceill rintl nearbyintl roundl lrintl llrintl lroundl llroundl rint rintf lrint lrintf llrint llrintf lround lroundf llround llroundf nearbyint nearbyintf exp expf exp2 exp2f expm1 expm1f exp10 exp10f pow10 pow10f log logf log2 log2f log1p log1pf log10 log10f ilogb logb nextafter nextafterf nexttoward nexttowardf; do nm --defined-only $(OUT)/dogfood-zig | awk '{print $$3}' | grep -Fxq "$$symbol" || { echo "dogfood binary did not link Nelibc $$symbol" >&2; exit 1; }; done

dogfood-gcc: $(OUT)/libnelibc-gcc.a examples/incremental.c
	gcc -Wl,-u,memcpy -Iinclude -fno-builtin examples/incremental.c $(OUT)/libnelibc-gcc.a -o $(OUT)/dogfood-gcc
	$(OUT)/dogfood-gcc
	@for symbol in memcpy strlen strchr strtol sincos sincosf sqrt hypotl nextafterl atanl atan2l asinl acosl logl log2l log10l log1pl expl exp2l expm1l sinl cosl sincosl tanl tanhl sinhl coshl asinhl acoshl atanhl powl fminl fmaxl fdiml cbrtl cbrt cbrtf fmod remainder remquo remquof remquol drem dremf fmin fmax finite finitef nan nanf nanl fdim fdimf fma fmaf fmal erfl erfcl __fpclassify __fpclassifyf __fpclassifyl __signbit __signbitf __signbitl exp10l pow10l erf erff erfc erfcf jn jnf yn ynf j0 j0f j1 j1f y0 y0f y1 y1f tgamma tgammaf tgammal lgamma lgammaf lgamma_r lgammaf_r lgammal lgammal_r tan tanf sinh sinhf cosh coshf tanh tanhf asinh asinhf acosh acoshf atanh atanhf atan atanf atan2 atan2f pow powf modf frexp ldexp ldexpf scalbn scalbnf scalb scalbf significand significandf scalbln scalblnf ldexpl scalbnl scalblnl truncl floorl ceill rintl nearbyintl roundl lrintl llrintl lroundl llroundl rint rintf lrint lrintf llrint llrintf lround lroundf llround llroundf nearbyint nearbyintf exp expf exp2 exp2f expm1 expm1f exp10 exp10f pow10 pow10f log logf log2 log2f log1p log1pf log10 log10f ilogb logb nextafter nextafterf nexttoward nexttowardf; do nm --defined-only $(OUT)/dogfood-gcc | awk '{print $$3}' | grep -Fxq "$$symbol" || { echo "dogfood binary did not link Nelibc $$symbol" >&2; exit 1; }; done

dogfood-zig-musl: $(OUT)/libnelibc-zig-musl.a examples/incremental.c
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Wl,-u,memcpy -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) examples/incremental.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/dogfood-zig-musl
	$(OUT)/dogfood-zig-musl
	@for symbol in memcpy strlen strchr strtol sincos sincosf sqrt hypotl nextafterl atanl atan2l asinl acosl logl log2l log10l log1pl expl exp2l expm1l sinl cosl sincosl tanl tanhl sinhl coshl asinhl acoshl atanhl powl fminl fmaxl fdiml cbrtl cbrt cbrtf fmod remainder remquo remquof remquol drem dremf fmin fmax finite finitef nan nanf nanl fdim fdimf fma fmaf fmal erfl erfcl __fpclassify __fpclassifyf __fpclassifyl __signbit __signbitf __signbitl exp10l pow10l erf erff erfc erfcf jn jnf yn ynf j0 j0f j1 j1f y0 y0f y1 y1f tgamma tgammaf tgammal lgamma lgammaf lgamma_r lgammaf_r lgammal lgammal_r tan tanf sinh sinhf cosh coshf tanh tanhf asinh asinhf acosh acoshf atanh atanhf atan atanf atan2 atan2f pow powf modf frexp ldexp ldexpf scalbn scalbnf scalb scalbf significand significandf scalbln scalblnf ldexpl scalbnl scalblnl truncl floorl ceill rintl nearbyintl roundl lrintl llrintl lroundl llroundl rint rintf lrint lrintf llrint llrintf lround lroundf llround llroundf nearbyint nearbyintf exp expf exp2 exp2f expm1 expm1f exp10 exp10f pow10 pow10f log logf log2 log2f log1p log1pf log10 log10f ilogb logb nextafter nextafterf nexttoward nexttowardf; do nm --defined-only $(OUT)/dogfood-zig-musl | awk '{print $$3}' | grep -Fxq "$$symbol" || { echo "dogfood binary did not link Nelibc $$symbol" >&2; exit 1; }; done

dogfood-tcc: $(OUT)/libnelibc-tcc.a examples/incremental.c
	$(TCC) -Iinclude -fno-builtin -c examples/incremental.c -o $(OUT)/dogfood-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -Wl,-u,memcpy -Iinclude -fno-builtin $(OUT)/dogfood-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/dogfood-tcc
	$(OUT)/dogfood-tcc
	@for symbol in memcpy strlen strchr strtol sincos sincosf sqrt hypotl nextafterl atanl atan2l asinl acosl logl log2l log10l log1pl expl exp2l expm1l sinl cosl sincosl tanl tanhl sinhl coshl asinhl acoshl atanhl powl fminl fmaxl fdiml cbrtl cbrt cbrtf fmod remainder remquo remquof remquol drem dremf fmin fmax finite finitef nan nanf nanl fdim fdimf fma fmaf fmal erfl erfcl __fpclassify __fpclassifyf __fpclassifyl __signbit __signbitf __signbitl exp10l pow10l erf erff erfc erfcf jn jnf yn ynf j0 j0f j1 j1f y0 y0f y1 y1f tgamma tgammaf tgammal lgamma lgammaf lgamma_r lgammaf_r lgammal lgammal_r tan tanf sinh sinhf cosh coshf tanh tanhf asinh asinhf acosh acoshf atanh atanhf atan atanf atan2 atan2f pow powf modf frexp ldexp ldexpf scalbn scalbnf scalb scalbf significand significandf scalbln scalblnf ldexpl scalbnl scalblnl truncl floorl ceill rintl nearbyintl roundl lrintl llrintl lroundl llroundl rint rintf lrint lrintf llrint llrintf lround lroundf llround llroundf nearbyint nearbyintf exp expf exp2 exp2f expm1 expm1f exp10 exp10f pow10 pow10f log logf log2 log2f log1p log1pf log10 log10f ilogb logb nextafter nextafterf nexttoward nexttowardf; do nm --defined-only $(OUT)/dogfood-tcc | awk '{print $$3}' | grep -Fxq "$$symbol" || { echo "dogfood binary did not link Nelibc $$symbol" >&2; exit 1; }; done

dogfood-matrix: dogfood-zig dogfood-gcc dogfood-zig-musl dogfood-tcc

.PHONY: dogfood-spinel-musl
dogfood-spinel-musl: $(OUT)/libnelibc-zig.a $(OUT)/libnelibc-zig-musl.a
	ZIG='$(ZIG)' MUSL_STDIO_WRAP_FLAGS='$(MUSL_STDIO_WRAP_FLAGS)' \
		tools/dogfood_spinel_musl.sh '$(SPINEL_DIR)'

.PHONY: dogfood-spinel-tcc
dogfood-spinel-tcc: $(OUT)/libnelibc-zig.a $(OUT)/libnelibc-tcc.a
	ZIG='$(ZIG)' TCC='$(TCC)' TCC_LIBTCC1='$(TCC_LIBTCC1)' \
		tools/dogfood_spinel_tcc.sh '$(SPINEL_DIR)'

.PHONY: dogfood-spinel-matrix
dogfood-spinel-matrix:
	$(MAKE) dogfood-spinel-musl
	$(MAKE) dogfood-spinel-tcc

.PHONY: dogfood-zig dogfood-gcc dogfood-zig-musl dogfood-tcc dogfood-matrix dogfood-spinel-musl dogfood-spinel-tcc dogfood-spinel-matrix

getopt-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -Iinclude tools/getopt_diff.c -o $(OUT)/getopt-diff-host
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/getopt_diff.c $(OUT)/libnelibc-zig.a -o $(OUT)/getopt-diff-nelibc
	set -e; for mode in mixed terminator missing optional cluster unknown plus minus; do $(OUT)/getopt-diff-host $$mode > $(OUT)/getopt-host.out; $(OUT)/getopt-diff-nelibc $$mode > $(OUT)/getopt-nelibc.out; cmp $(OUT)/getopt-host.out $(OUT)/getopt-nelibc.out; done
	POSIXLY_CORRECT=1 $(OUT)/getopt-diff-host mixed > $(OUT)/getopt-host.out
	POSIXLY_CORRECT=1 $(OUT)/getopt-diff-nelibc mixed > $(OUT)/getopt-nelibc.out
	cmp $(OUT)/getopt-host.out $(OUT)/getopt-nelibc.out

getopt-long-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -Iinclude tools/getopt_long_diff.c -o $(OUT)/getopt-long-diff-host
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/getopt_long_diff.c $(OUT)/libnelibc-zig.a -o $(OUT)/getopt-long-diff-nelibc
	set -e; for mode in exact abbrev required optional flag ambiguous unknown missing single-long single-short single-short-arg; do $(OUT)/getopt-long-diff-host $$mode > $(OUT)/getopt-long-host.out; $(OUT)/getopt-long-diff-nelibc $$mode > $(OUT)/getopt-long-nelibc.out; cmp $(OUT)/getopt-long-host.out $(OUT)/getopt-long-nelibc.out; done

getsubopt-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -Iinclude tools/getsubopt_diff.c -o $(OUT)/getsubopt-diff-host
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/getsubopt_diff.c $(OUT)/libnelibc-zig.a -o $(OUT)/getsubopt-diff-nelibc
	$(OUT)/getsubopt-diff-host > $(OUT)/getsubopt-host.out
	$(OUT)/getsubopt-diff-nelibc > $(OUT)/getsubopt-nelibc.out
	cmp $(OUT)/getsubopt-host.out $(OUT)/getsubopt-nelibc.out

strerror-r-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STRERROR_R_HOST -Iinclude tools/strerror_r_diff.c -o $(OUT)/strerror-r-diff-host
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/strerror_r_diff.c $(OUT)/libnelibc-zig.a -o $(OUT)/strerror-r-diff-nelibc
	$(OUT)/strerror-r-diff-host > $(OUT)/strerror-r-host.out
	$(OUT)/strerror-r-diff-nelibc > $(OUT)/strerror-r-nelibc.out
	cmp $(OUT)/strerror-r-host.out $(OUT)/strerror-r-nelibc.out

multibyte-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -Iinclude tools/multibyte_diff.c -o $(OUT)/multibyte-diff-host-zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/multibyte_diff.c $(OUT)/libnelibc-zig.a -o $(OUT)/multibyte-diff-nelibc-zig
	$(OUT)/multibyte-diff-host-zig > $(OUT)/multibyte-host-zig.out
	$(OUT)/multibyte-diff-nelibc-zig > $(OUT)/multibyte-nelibc-zig.out
	cmp $(OUT)/multibyte-host-zig.out $(OUT)/multibyte-nelibc-zig.out

multibyte-diff-gcc: $(OUT)/libnelibc-gcc.a
	gcc -Iinclude tools/multibyte_diff.c -o $(OUT)/multibyte-diff-host-gcc
	gcc -Iinclude -fno-builtin tools/multibyte_diff.c $(OUT)/libnelibc-gcc.a -o $(OUT)/multibyte-diff-nelibc-gcc
	$(OUT)/multibyte-diff-host-gcc > $(OUT)/multibyte-host-gcc.out
	$(OUT)/multibyte-diff-nelibc-gcc > $(OUT)/multibyte-nelibc-gcc.out
	cmp $(OUT)/multibyte-host-gcc.out $(OUT)/multibyte-nelibc-gcc.out

multibyte-diff-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude tools/multibyte_diff.c -o $(OUT)/multibyte-diff-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/multibyte_diff.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/multibyte-diff-nelibc-zig-musl
	$(OUT)/multibyte-diff-host-zig-musl > $(OUT)/multibyte-host-zig-musl.out
	$(OUT)/multibyte-diff-nelibc-zig-musl > $(OUT)/multibyte-nelibc-zig-musl.out
	cmp $(OUT)/multibyte-host-zig-musl.out $(OUT)/multibyte-nelibc-zig-musl.out

multibyte-diff-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -Iinclude tools/multibyte_diff.c -o $(OUT)/multibyte-diff-host-tcc
	$(TCC) -Iinclude -fno-builtin -c tools/multibyte_diff.c -o $(OUT)/multibyte-diff-nelibc-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -Iinclude -fno-builtin $(OUT)/multibyte-diff-nelibc-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/multibyte-diff-nelibc-tcc
	$(OUT)/multibyte-diff-host-tcc > $(OUT)/multibyte-host-tcc.out
	$(OUT)/multibyte-diff-nelibc-tcc > $(OUT)/multibyte-nelibc-tcc.out
	cmp $(OUT)/multibyte-host-tcc.out $(OUT)/multibyte-nelibc-tcc.out

multibyte-diff-matrix: multibyte-diff-zig multibyte-diff-gcc multibyte-diff-zig-musl multibyte-diff-tcc

# musl's libc-test against the hybrid archives (docs/libc-test.md). Point
# LIBC_TEST at a checkout of https://git.musl-libc.org/cgit/libc-test.
LIBC_TEST ?= ../libc-test
libc-test-gcc: $(OUT)/libnelibc-gcc.a tools/libc_test.sh tools/libc_test_expected_gcc.txt
	NELIBC_ARCHIVE="$(abspath $<)" tools/libc_test.sh gcc "$(LIBC_TEST)" $(OUT)/libc-test-gcc
libc-test-zig: $(OUT)/libnelibc-zig.a tools/libc_test.sh tools/libc_test_expected_zig.txt
	ZIG="$(ZIG)" ZIGFLAGS="$(ZIGFLAGS)" NELIBC_ARCHIVE="$(abspath $<)" tools/libc_test.sh zig "$(LIBC_TEST)" $(OUT)/libc-test-zig
# The same suite against the standalone archives: Nelibc's headers only, a
# static link with Nelibc's _start, libc-test's runner built the same way.
libc-test-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/libc_test_standalone.sh tools/libc_test_expected_standalone_gcc.txt
	NELIBC_ARCHIVE="$(abspath $<)" tools/libc_test_standalone.sh gcc "$(LIBC_TEST)" $(OUT)/libc-test-standalone-gcc
libc-test-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/libc_test_standalone.sh tools/libc_test_expected_standalone_zig.txt
	ZIG="$(ZIG)" ZIGFLAGS="$(ZIGFLAGS)" NELIBC_ARCHIVE="$(abspath $<)" tools/libc_test_standalone.sh zig "$(LIBC_TEST)" $(OUT)/libc-test-standalone-zig

.PHONY: libc-test-api-gcc libc-test-api-zig
libc-test-api-gcc:
	tools/libc_test_standalone.sh --api gcc "$(LIBC_TEST)" $(OUT)/$@
libc-test-api-zig:
	ZIG="$(ZIG)" ZIGFLAGS="$(ZIGFLAGS)" tools/libc_test_standalone.sh --api zig "$(LIBC_TEST)" $(OUT)/$@

libc-test-standalone-gcc: libc-test-api-gcc
libc-test-standalone-zig: libc-test-api-zig

lib-consumer-matrix: lib-adapter-symbols lib-consumer-zig lib-consumer-gcc lib-consumer-zig-musl musl-malloc-smoke-zig-musl lib-consumer-tcc getopt-diff-zig getopt-long-diff-zig getsubopt-diff-zig strerror-r-diff-zig multibyte-diff-matrix wide-int-diff-matrix wide-string-diff-matrix rand-r-diff-matrix strtok-thread-matrix strtok-diff-matrix strverscmp-diff-matrix

strtok-thread-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin tools/strtok_thread_smoke.c $(OUT)/libnelibc-zig.a -o $(OUT)/strtok-thread-zig
	$(OUT)/strtok-thread-zig

strtok-thread-gcc: $(OUT)/libnelibc-gcc.a
	gcc -pthread -Iinclude -fno-builtin tools/strtok_thread_smoke.c $(OUT)/libnelibc-gcc.a -o $(OUT)/strtok-thread-gcc
	$(OUT)/strtok-thread-gcc

strtok-thread-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/strtok_thread_smoke.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/strtok-thread-zig-musl
	$(OUT)/strtok-thread-zig-musl

strtok-thread-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -pthread -Iinclude -fno-builtin -c tools/strtok_thread_smoke.c -o $(OUT)/strtok-thread-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -pthread -Iinclude -fno-builtin $(OUT)/strtok-thread-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/strtok-thread-tcc
	$(OUT)/strtok-thread-tcc

strtok-thread-matrix: strtok-thread-zig strtok-thread-gcc strtok-thread-zig-musl strtok-thread-tcc

strtok-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/strtok_diff.c -o $(OUT)/strtok-diff-host-zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/strtok_diff.c $(OUT)/libnelibc-zig.a -o $(OUT)/strtok-diff-nelibc-zig
	$(OUT)/strtok-diff-host-zig > $(OUT)/strtok-diff-host-zig.out
	$(OUT)/strtok-diff-nelibc-zig > $(OUT)/strtok-diff-nelibc-zig.out
	cmp $(OUT)/strtok-diff-host-zig.out $(OUT)/strtok-diff-nelibc-zig.out && echo '18434 tokenizer traces matched (Zig/glibc)'

strtok-diff-gcc: $(OUT)/libnelibc-gcc.a
	gcc -Iinclude -fno-builtin tools/strtok_diff.c -o $(OUT)/strtok-diff-host-gcc
	gcc -Iinclude -fno-builtin tools/strtok_diff.c $(OUT)/libnelibc-gcc.a -o $(OUT)/strtok-diff-nelibc-gcc
	$(OUT)/strtok-diff-host-gcc > $(OUT)/strtok-diff-host-gcc.out
	$(OUT)/strtok-diff-nelibc-gcc > $(OUT)/strtok-diff-nelibc-gcc.out
	cmp $(OUT)/strtok-diff-host-gcc.out $(OUT)/strtok-diff-nelibc-gcc.out && echo '18434 tokenizer traces matched (GCC/glibc)'

strtok-diff-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/strtok_diff.c -o $(OUT)/strtok-diff-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/strtok_diff.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/strtok-diff-nelibc-zig-musl
	$(OUT)/strtok-diff-host-zig-musl > $(OUT)/strtok-diff-host-zig-musl.out
	$(OUT)/strtok-diff-nelibc-zig-musl > $(OUT)/strtok-diff-nelibc-zig-musl.out
	cmp $(OUT)/strtok-diff-host-zig-musl.out $(OUT)/strtok-diff-nelibc-zig-musl.out && echo '18434 tokenizer traces matched (Zig/musl)'

strtok-diff-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -Iinclude -fno-builtin tools/strtok_diff.c -o $(OUT)/strtok-diff-host-tcc
	$(TCC) -Iinclude -fno-builtin -c tools/strtok_diff.c -o $(OUT)/strtok-diff-nelibc-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -Iinclude -fno-builtin $(OUT)/strtok-diff-nelibc-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/strtok-diff-nelibc-tcc
	$(OUT)/strtok-diff-host-tcc > $(OUT)/strtok-diff-host-tcc.out
	$(OUT)/strtok-diff-nelibc-tcc > $(OUT)/strtok-diff-nelibc-tcc.out
	cmp $(OUT)/strtok-diff-host-tcc.out $(OUT)/strtok-diff-nelibc-tcc.out && echo '18434 tokenizer traces matched (TinyCC/glibc)'

strtok-diff-matrix: strtok-diff-zig strtok-diff-gcc strtok-diff-zig-musl strtok-diff-tcc


.PHONY: strtok-diff-zig strtok-diff-gcc strtok-diff-zig-musl strtok-diff-tcc strtok-diff-matrix

strverscmp-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/strverscmp_diff.c -o $(OUT)/strverscmp-diff-host-zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/strverscmp_diff.c $(OUT)/libnelibc-zig.a -o $(OUT)/strverscmp-diff-nelibc-zig
	$(OUT)/strverscmp-diff-host-zig > $(OUT)/strverscmp-diff-host-zig.out
	$(OUT)/strverscmp-diff-nelibc-zig > $(OUT)/strverscmp-diff-nelibc-zig.out
	cmp $(OUT)/strverscmp-diff-host-zig.out $(OUT)/strverscmp-diff-nelibc-zig.out && echo '16384 strverscmp cases matched (Zig/glibc)'

strverscmp-diff-gcc: $(OUT)/libnelibc-gcc.a
	gcc -Iinclude -fno-builtin tools/strverscmp_diff.c -o $(OUT)/strverscmp-diff-host-gcc
	gcc -Iinclude -fno-builtin tools/strverscmp_diff.c $(OUT)/libnelibc-gcc.a -o $(OUT)/strverscmp-diff-nelibc-gcc
	$(OUT)/strverscmp-diff-host-gcc > $(OUT)/strverscmp-diff-host-gcc.out
	$(OUT)/strverscmp-diff-nelibc-gcc > $(OUT)/strverscmp-diff-nelibc-gcc.out
	cmp $(OUT)/strverscmp-diff-host-gcc.out $(OUT)/strverscmp-diff-nelibc-gcc.out && echo '16384 strverscmp cases matched (GCC/glibc)'

strverscmp-diff-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/strverscmp_diff.c -o $(OUT)/strverscmp-diff-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/strverscmp_diff.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/strverscmp-diff-nelibc-zig-musl
	$(OUT)/strverscmp-diff-host-zig-musl > $(OUT)/strverscmp-diff-host-zig-musl.out
	$(OUT)/strverscmp-diff-nelibc-zig-musl > $(OUT)/strverscmp-diff-nelibc-zig-musl.out
	cmp $(OUT)/strverscmp-diff-host-zig-musl.out $(OUT)/strverscmp-diff-nelibc-zig-musl.out && echo '16384 strverscmp cases matched (Zig/musl)'

strverscmp-diff-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -Iinclude -fno-builtin tools/strverscmp_diff.c -o $(OUT)/strverscmp-diff-host-tcc
	$(TCC) -Iinclude -fno-builtin -c tools/strverscmp_diff.c -o $(OUT)/strverscmp-diff-nelibc-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -Iinclude -fno-builtin $(OUT)/strverscmp-diff-nelibc-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/strverscmp-diff-nelibc-tcc
	$(OUT)/strverscmp-diff-host-tcc > $(OUT)/strverscmp-diff-host-tcc.out
	$(OUT)/strverscmp-diff-nelibc-tcc > $(OUT)/strverscmp-diff-nelibc-tcc.out
	cmp $(OUT)/strverscmp-diff-host-tcc.out $(OUT)/strverscmp-diff-nelibc-tcc.out && echo '16384 strverscmp cases matched (TinyCC/glibc)'

strverscmp-diff-matrix: strverscmp-diff-zig strverscmp-diff-gcc strverscmp-diff-zig-musl strverscmp-diff-tcc


.PHONY: strverscmp-diff-zig strverscmp-diff-gcc strverscmp-diff-zig-musl strverscmp-diff-tcc strverscmp-diff-matrix

strtok-shootout-zig: $(OUT)/libnelibc-zig.a
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/string-strtok-zig.o src/string.nelua
	$(ZIG) cc $(ZIGFLAGS) -O2 -pthread -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strtok_bench.c -o $(OUT)/strtok-zig-host
	$(ZIG) cc $(ZIGFLAGS) -O2 -pthread -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC_STRTOK_R tools/strtok_bench.c $(OUT)/string-strtok-zig.o $(OUT)/libnelibc-zig.a -o $(OUT)/strtok-zig-nelibc
	$(OUT)/strtok-zig-host > $(OUT)/strtok-shootout-zig-host.csv
	$(OUT)/strtok-zig-nelibc > $(OUT)/strtok-shootout-zig-nelibc.csv
	{ cat $(OUT)/strtok-shootout-zig-host.csv; tail -n +2 $(OUT)/strtok-shootout-zig-nelibc.csv; } > $(OUT)/strtok-shootout-zig.csv
	cat $(OUT)/strtok-shootout-zig.csv

strtok-shootout-gcc: $(OUT)/libnelibc-gcc.a
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/string-strtok-gcc.o src/string.nelua
	gcc -O2 -pthread -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strtok_bench.c -o $(OUT)/strtok-gcc-host
	gcc -O2 -pthread -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC_STRTOK_R tools/strtok_bench.c $(OUT)/string-strtok-gcc.o $(OUT)/libnelibc-gcc.a -o $(OUT)/strtok-gcc-nelibc
	$(OUT)/strtok-gcc-host > $(OUT)/strtok-shootout-gcc-host.csv
	$(OUT)/strtok-gcc-nelibc > $(OUT)/strtok-shootout-gcc-nelibc.csv
	{ cat $(OUT)/strtok-shootout-gcc-host.csv; tail -n +2 $(OUT)/strtok-shootout-gcc-nelibc.csv; } > $(OUT)/strtok-shootout-gcc.csv
	cat $(OUT)/strtok-shootout-gcc.csv

strtok-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(NELUA) $(MUSL_SIGNALS) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/string-strtok-zig-musl.o src/string.nelua
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -pthread -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strtok_bench.c -o $(OUT)/strtok-zig-musl-host
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -pthread -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC_STRTOK_R tools/strtok_bench.c $(OUT)/string-strtok-zig-musl.o $(OUT)/libnelibc-zig-musl.a -o $(OUT)/strtok-zig-musl-nelibc
	$(OUT)/strtok-zig-musl-host > $(OUT)/strtok-shootout-zig-musl-host.csv
	$(OUT)/strtok-zig-musl-nelibc > $(OUT)/strtok-shootout-zig-musl-nelibc.csv
	{ cat $(OUT)/strtok-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/strtok-shootout-zig-musl-nelibc.csv; } > $(OUT)/strtok-shootout-zig-musl.csv
	cat $(OUT)/strtok-shootout-zig-musl.csv

strtok-shootout-tcc: $(OUT)/libnelibc-tcc.a
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/string-strtok-tcc.o src/string.nelua
	$(TCC) -O2 -pthread -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strtok_bench.c -o $(OUT)/strtok-tcc-host
	$(TCC) -O2 -pthread -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC_STRTOK_R tools/strtok_bench.c $(OUT)/string-strtok-tcc.o $(OUT)/libnelibc-tcc.a -o $(OUT)/strtok-tcc-nelibc
	$(OUT)/strtok-tcc-host > $(OUT)/strtok-shootout-tcc-host.csv
	$(OUT)/strtok-tcc-nelibc > $(OUT)/strtok-shootout-tcc-nelibc.csv
	{ cat $(OUT)/strtok-shootout-tcc-host.csv; tail -n +2 $(OUT)/strtok-shootout-tcc-nelibc.csv; } > $(OUT)/strtok-shootout-tcc.csv
	cat $(OUT)/strtok-shootout-tcc.csv

strtok-shootout-matrix: strtok-shootout-zig strtok-shootout-gcc strtok-shootout-zig-musl strtok-shootout-tcc
	awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/strtok-shootout-zig.csv $(OUT)/strtok-shootout-gcc.csv $(OUT)/strtok-shootout-zig-musl.csv $(OUT)/strtok-shootout-tcc.csv > $(OUT)/strtok-shootout-matrix.csv
	cat $(OUT)/strtok-shootout-matrix.csv

lib-stdio-smoke-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin tools/lib_stdio_smoke.c $(OUT)/libnelibc-zig.a -o $(OUT)/lib-stdio-smoke-zig
	$(OUT)/lib-stdio-smoke-zig

lib-stdio-smoke-gcc: $(OUT)/libnelibc-gcc.a
	gcc -pthread -Iinclude -fno-builtin tools/lib_stdio_smoke.c $(OUT)/libnelibc-gcc.a -o $(OUT)/lib-stdio-smoke-gcc
	$(OUT)/lib-stdio-smoke-gcc

lib-stdio-smoke-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DNELIBC_STATIC_MUSL tools/lib_stdio_smoke.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/lib-stdio-smoke-zig-musl
	$(OUT)/lib-stdio-smoke-zig-musl

lib-stdio-smoke-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -pthread -Iinclude -fno-builtin -c tools/lib_stdio_smoke.c -o $(OUT)/lib-stdio-smoke-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -pthread -Iinclude -fno-builtin $(OUT)/lib-stdio-smoke-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/lib-stdio-smoke-tcc
	$(OUT)/lib-stdio-smoke-tcc

lib-stdio-smoke-matrix: lib-stdio-smoke-zig lib-stdio-smoke-gcc lib-stdio-smoke-zig-musl lib-stdio-smoke-tcc fmemopen-diff-matrix

lib-stdio-smoke-available: lib-stdio-smoke-zig lib-stdio-smoke-gcc lib-stdio-smoke-zig-musl fmemopen-diff-matrix

atexit-hybrid-smoke-zig: $(OUT)/libnelibc-zig.a tools/atexit_hybrid_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/atexit_hybrid_smoke.c $(OUT)/libnelibc-zig.a -o $(OUT)/atexit-hybrid-smoke-zig
	$(OUT)/atexit-hybrid-smoke-zig

atexit-hybrid-smoke-gcc: $(OUT)/libnelibc-gcc.a tools/atexit_hybrid_smoke.c
	gcc -Iinclude -fno-builtin tools/atexit_hybrid_smoke.c $(OUT)/libnelibc-gcc.a -o $(OUT)/atexit-hybrid-smoke-gcc
	$(OUT)/atexit-hybrid-smoke-gcc

atexit-hybrid-smoke-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/atexit_hybrid_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -Wl,--wrap=atexit -Wl,--wrap=exit tools/atexit_hybrid_smoke.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/atexit-hybrid-smoke-zig-musl
	$(OUT)/atexit-hybrid-smoke-zig-musl

atexit-hybrid-smoke-tcc: $(OUT)/libnelibc-tcc.a tools/atexit_hybrid_smoke.c
	$(TCC) -Iinclude -fno-builtin -c tools/atexit_hybrid_smoke.c -o $(OUT)/atexit-hybrid-smoke-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -Iinclude -fno-builtin $(OUT)/atexit-hybrid-smoke-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/atexit-hybrid-smoke-tcc
	$(OUT)/atexit-hybrid-smoke-tcc

atexit-hybrid-smoke-matrix: atexit-hybrid-smoke-zig atexit-hybrid-smoke-gcc atexit-hybrid-smoke-zig-musl atexit-hybrid-smoke-tcc

stdio-format-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/stdio_format_diff.c -o $(OUT)/stdio-format-host-zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/stdio_format_diff.c $(OUT)/libnelibc-zig.a -o $(OUT)/stdio-format-nelibc-zig
	$(OUT)/stdio-format-host-zig > $(OUT)/stdio-format-host-zig.txt
	$(OUT)/stdio-format-nelibc-zig > $(OUT)/stdio-format-nelibc-zig.txt
	cmp $(OUT)/stdio-format-host-zig.txt $(OUT)/stdio-format-nelibc-zig.txt

stdio-format-diff-gcc: $(OUT)/libnelibc-gcc.a
	gcc -Iinclude -fno-builtin tools/stdio_format_diff.c -o $(OUT)/stdio-format-host-gcc
	gcc -Iinclude -fno-builtin tools/stdio_format_diff.c $(OUT)/libnelibc-gcc.a -o $(OUT)/stdio-format-nelibc-gcc
	$(OUT)/stdio-format-host-gcc > $(OUT)/stdio-format-host-gcc.txt
	$(OUT)/stdio-format-nelibc-gcc > $(OUT)/stdio-format-nelibc-gcc.txt
	cmp $(OUT)/stdio-format-host-gcc.txt $(OUT)/stdio-format-nelibc-gcc.txt

stdio-format-diff-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/stdio_format_diff.c -o $(OUT)/stdio-format-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/stdio_format_diff.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/stdio-format-nelibc-zig-musl
	$(OUT)/stdio-format-host-zig-musl > $(OUT)/stdio-format-host-zig-musl.txt
	$(OUT)/stdio-format-nelibc-zig-musl > $(OUT)/stdio-format-nelibc-zig-musl.txt
	cmp $(OUT)/stdio-format-host-zig-musl.txt $(OUT)/stdio-format-nelibc-zig-musl.txt

stdio-format-diff-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -Iinclude -fno-builtin tools/stdio_format_diff.c -o $(OUT)/stdio-format-host-tcc
	$(TCC) -Iinclude -fno-builtin -c tools/stdio_format_diff.c -o $(OUT)/stdio-format-nelibc-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -Iinclude -fno-builtin $(OUT)/stdio-format-nelibc-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/stdio-format-nelibc-tcc
	$(OUT)/stdio-format-host-tcc > $(OUT)/stdio-format-host-tcc.txt
	$(OUT)/stdio-format-nelibc-tcc > $(OUT)/stdio-format-nelibc-tcc.txt
	cmp $(OUT)/stdio-format-host-tcc.txt $(OUT)/stdio-format-nelibc-tcc.txt

stdio-format-diff-matrix: stdio-format-diff-zig stdio-format-diff-gcc stdio-format-diff-zig-musl stdio-format-diff-tcc

fmemopen-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/fmemopen_diff.c -o $(OUT)/fmemopen-host-zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/fmemopen_diff.c $(OUT)/libnelibc-zig.a -o $(OUT)/fmemopen-nelibc-zig
	$(OUT)/fmemopen-host-zig > $(OUT)/fmemopen-host-zig.txt
	$(OUT)/fmemopen-nelibc-zig > $(OUT)/fmemopen-nelibc-zig.txt
	cmp $(OUT)/fmemopen-host-zig.txt $(OUT)/fmemopen-nelibc-zig.txt

fmemopen-diff-gcc: $(OUT)/libnelibc-gcc.a
	gcc -Iinclude -fno-builtin tools/fmemopen_diff.c -o $(OUT)/fmemopen-host-gcc
	gcc -Iinclude -fno-builtin tools/fmemopen_diff.c $(OUT)/libnelibc-gcc.a -o $(OUT)/fmemopen-nelibc-gcc
	$(OUT)/fmemopen-host-gcc > $(OUT)/fmemopen-host-gcc.txt
	$(OUT)/fmemopen-nelibc-gcc > $(OUT)/fmemopen-nelibc-gcc.txt
	cmp $(OUT)/fmemopen-host-gcc.txt $(OUT)/fmemopen-nelibc-gcc.txt

fmemopen-diff-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/fmemopen_diff.c -o $(OUT)/fmemopen-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/fmemopen_diff.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/fmemopen-nelibc-zig-musl
	$(OUT)/fmemopen-host-zig-musl > $(OUT)/fmemopen-host-zig-musl.txt
	$(OUT)/fmemopen-nelibc-zig-musl > $(OUT)/fmemopen-nelibc-zig-musl.txt
	cmp $(OUT)/fmemopen-host-zig-musl.txt $(OUT)/fmemopen-nelibc-zig-musl.txt

fmemopen-diff-matrix: fmemopen-diff-zig fmemopen-diff-gcc fmemopen-diff-zig-musl

stdio-shootout-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/stdio_bench.c -o $(OUT)/stdio-host-zig
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/stdio_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/stdio-nelibc-zig
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/stdio-shootout-zig.csv
	$(OUT)/stdio-host-zig >> $(OUT)/stdio-shootout-zig.csv
	$(OUT)/stdio-nelibc-zig >> $(OUT)/stdio-shootout-zig.csv
	cat $(OUT)/stdio-shootout-zig.csv

stdio-shootout-gcc: $(OUT)/libnelibc-gcc.a
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/stdio_bench.c -o $(OUT)/stdio-host-gcc
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/stdio_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/stdio-nelibc-gcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/stdio-shootout-gcc.csv
	$(OUT)/stdio-host-gcc >> $(OUT)/stdio-shootout-gcc.csv
	$(OUT)/stdio-nelibc-gcc >> $(OUT)/stdio-shootout-gcc.csv
	cat $(OUT)/stdio-shootout-gcc.csv

stdio-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/stdio_bench.c -o $(OUT)/stdio-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/stdio_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/stdio-nelibc-zig-musl
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/stdio-shootout-zig-musl.csv
	$(OUT)/stdio-host-zig-musl >> $(OUT)/stdio-shootout-zig-musl.csv
	$(OUT)/stdio-nelibc-zig-musl >> $(OUT)/stdio-shootout-zig-musl.csv
	cat $(OUT)/stdio-shootout-zig-musl.csv

stdio-shootout-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/stdio_bench.c -o $(OUT)/stdio-host-tcc
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/stdio_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/stdio-nelibc-tcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/stdio-shootout-tcc.csv
	$(OUT)/stdio-host-tcc >> $(OUT)/stdio-shootout-tcc.csv
	$(OUT)/stdio-nelibc-tcc >> $(OUT)/stdio-shootout-tcc.csv
	cat $(OUT)/stdio-shootout-tcc.csv

stdio-shootout-matrix: stdio-shootout-zig stdio-shootout-gcc stdio-shootout-zig-musl stdio-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/stdio-shootout-zig.csv $(OUT)/stdio-shootout-gcc.csv $(OUT)/stdio-shootout-zig-musl.csv $(OUT)/stdio-shootout-tcc.csv > $(OUT)/stdio-shootout-matrix.csv
	@cat $(OUT)/stdio-shootout-matrix.csv

stdio-shootout-available: stdio-shootout-zig stdio-shootout-gcc stdio-shootout-zig-musl
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/stdio-shootout-zig.csv $(OUT)/stdio-shootout-gcc.csv $(OUT)/stdio-shootout-zig-musl.csv > $(OUT)/stdio-shootout-available.csv
	@cat $(OUT)/stdio-shootout-available.csv


.PHONY: lib-stdio-smoke-available fmemopen-diff-zig fmemopen-diff-gcc fmemopen-diff-zig-musl fmemopen-diff-matrix lib-zig lib-gcc lib-zig-musl lib-tcc lib-smoke-zig lib-smoke-gcc lib-smoke-zig-musl lib-smoke-tcc lib-smoke-matrix lib-consumer-zig lib-consumer-gcc lib-consumer-zig-musl lib-consumer-tcc lib-consumer-matrix lib-stdio-smoke-zig lib-stdio-smoke-gcc lib-stdio-smoke-zig-musl lib-stdio-smoke-tcc lib-stdio-smoke-matrix atexit-hybrid-smoke-zig atexit-hybrid-smoke-gcc atexit-hybrid-smoke-zig-musl atexit-hybrid-smoke-tcc atexit-hybrid-smoke-matrix stdio-shootout-zig stdio-shootout-gcc stdio-shootout-zig-musl stdio-shootout-tcc stdio-shootout-matrix getopt-diff-zig getopt-long-diff-zig getsubopt-diff-zig strerror-r-diff-zig multibyte-diff-zig multibyte-diff-gcc multibyte-diff-zig-musl multibyte-diff-tcc multibyte-diff-matrix wide-int-diff-zig wide-int-diff-gcc wide-int-diff-zig-musl wide-int-diff-tcc wide-int-diff-matrix wide-string-diff-zig wide-string-diff-gcc wide-string-diff-zig-musl wide-string-diff-tcc wide-string-diff-matrix

int-diff-zig: zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/int_diff.c -o $(OUT)/int-diff-host-zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/int_diff.c $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-zig.o $(OUT)/errno-host-zig.o src/environment_adapter.c -o $(OUT)/int-diff-nelibc-zig
	$(OUT)/int-diff-host-zig > $(OUT)/int-diff-host-zig.csv
	$(OUT)/int-diff-nelibc-zig > $(OUT)/int-diff-nelibc-zig.csv
	cmp $(OUT)/int-diff-host-zig.csv $(OUT)/int-diff-nelibc-zig.csv && echo '1209 integer conversion cases passed (Zig/glibc)'

int-diff-gcc: gcc
	gcc -Iinclude -fno-builtin tools/int_diff.c -o $(OUT)/int-diff-host-gcc
	gcc -Iinclude -fno-builtin tools/int_diff.c $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-gcc.o $(OUT)/errno-host-gcc.o src/environment_adapter.c -o $(OUT)/int-diff-nelibc-gcc
	$(OUT)/int-diff-host-gcc > $(OUT)/int-diff-host-gcc.csv
	$(OUT)/int-diff-nelibc-gcc > $(OUT)/int-diff-nelibc-gcc.csv
	cmp $(OUT)/int-diff-host-gcc.csv $(OUT)/int-diff-nelibc-gcc.csv && echo '1209 integer conversion cases passed (GCC/glibc)'

int-diff-zig-musl: zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/int_diff.c -o $(OUT)/int-diff-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/int_diff.c $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-zig-musl.o $(OUT)/errno-host-zig-musl.o src/environment_adapter.c -o $(OUT)/int-diff-nelibc-zig-musl
	$(OUT)/int-diff-host-zig-musl > $(OUT)/int-diff-host-zig-musl.csv
	$(OUT)/int-diff-nelibc-zig-musl > $(OUT)/int-diff-nelibc-zig-musl.csv
	cmp $(OUT)/int-diff-host-zig-musl.csv $(OUT)/int-diff-nelibc-zig-musl.csv && echo '1209 integer conversion cases passed (Zig/musl)'

int-diff-tcc: tcc
	$(TCC) -Iinclude -fno-builtin tools/int_diff.c -o $(OUT)/int-diff-host-tcc
	$(TCC) -Iinclude -fno-builtin -c tools/int_diff.c -o $(OUT)/int-diff-nelibc-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -c src/environment_adapter.c -o $(OUT)/environment-adapter-int-diff-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin $(OUT)/int-diff-nelibc-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/stdlib-tcc.o $(OUT)/errno-host-tcc.o $(OUT)/environment-adapter-int-diff-tcc.o $(TCC_LIBTCC1) -o $(OUT)/int-diff-nelibc-tcc
	$(OUT)/int-diff-host-tcc > $(OUT)/int-diff-host-tcc.csv
	$(OUT)/int-diff-nelibc-tcc > $(OUT)/int-diff-nelibc-tcc.csv
	cmp $(OUT)/int-diff-host-tcc.csv $(OUT)/int-diff-nelibc-tcc.csv && echo '1209 integer conversion cases passed (TinyCC/glibc)'


.PHONY: int-diff-tcc
int-diff-matrix: int-diff-zig int-diff-gcc int-diff-zig-musl int-diff-tcc

qsort-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/qsort_diff.c -o $(OUT)/qsort-diff-host-zig
	$(NELUA) --print-code -r src/stdlib.nelua > $(OUT)/stdlib-zig-qsort-test-generated.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_QSORT_DIAGNOSTICS -DNELIBC_QSORT_HOLE_SIFT -fno-builtin -Iinclude -c $(OUT)/stdlib-zig-qsort-test-generated.c -o $(OUT)/stdlib-zig-qsort-test.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_QSORT_DIAGNOSTICS -Iinclude -fno-builtin tools/qsort_diff.c $(OUT)/stdlib-zig-qsort-test.o $(OUT)/libnelibc-zig.a -o $(OUT)/qsort-diff-nelibc-zig
	$(OUT)/qsort-diff-host-zig > $(OUT)/qsort-diff-host-zig.csv
	$(OUT)/qsort-diff-nelibc-zig > $(OUT)/qsort-diff-nelibc-zig.csv
	cmp $(OUT)/qsort-diff-host-zig.csv $(OUT)/qsort-diff-nelibc-zig.csv && echo 'qsort/bsearch: boundary, patterned, and randomized arrays match (Zig/glibc)'

qsort-diff-gcc: $(OUT)/libnelibc-gcc.a
	gcc -Iinclude -fno-builtin tools/qsort_diff.c -o $(OUT)/qsort-diff-host-gcc
	$(NELUA) --print-code -r src/stdlib.nelua > $(OUT)/stdlib-gcc-qsort-test-generated.c
	gcc -DNELIBC_QSORT_DIAGNOSTICS -DNELIBC_QSORT_GCC_INTROSORT -fno-builtin -Iinclude -c $(OUT)/stdlib-gcc-qsort-test-generated.c -o $(OUT)/stdlib-gcc-qsort-test.o
	gcc -DNELIBC_QSORT_DIAGNOSTICS -Iinclude -fno-builtin tools/qsort_diff.c $(OUT)/stdlib-gcc-qsort-test.o $(OUT)/libnelibc-gcc.a -o $(OUT)/qsort-diff-nelibc-gcc
	$(OUT)/qsort-diff-host-gcc > $(OUT)/qsort-diff-host-gcc.csv
	$(OUT)/qsort-diff-nelibc-gcc > $(OUT)/qsort-diff-nelibc-gcc.csv
	cmp $(OUT)/qsort-diff-host-gcc.csv $(OUT)/qsort-diff-nelibc-gcc.csv && echo 'qsort/bsearch: boundary, patterned, and randomized arrays match (GCC/glibc)'

qsort-diff-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/qsort_diff.c -o $(OUT)/qsort-diff-host-zig-musl
	$(NELUA) --print-code -r src/stdlib.nelua > $(OUT)/stdlib-zig-musl-qsort-test-generated.c
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -DNELIBC_QSORT_DIAGNOSTICS -DNELIBC_QSORT_HOLE_SIFT -fno-builtin -Iinclude -c $(OUT)/stdlib-zig-musl-qsort-test-generated.c -o $(OUT)/stdlib-zig-musl-qsort-test.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -DNELIBC_QSORT_DIAGNOSTICS -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/qsort_diff.c $(OUT)/stdlib-zig-musl-qsort-test.o $(OUT)/libnelibc-zig-musl.a -o $(OUT)/qsort-diff-nelibc-zig-musl
	$(OUT)/qsort-diff-host-zig-musl > $(OUT)/qsort-diff-host-zig-musl.csv
	$(OUT)/qsort-diff-nelibc-zig-musl > $(OUT)/qsort-diff-nelibc-zig-musl.csv
	cmp $(OUT)/qsort-diff-host-zig-musl.csv $(OUT)/qsort-diff-nelibc-zig-musl.csv && echo 'qsort/bsearch: boundary, patterned, and randomized arrays match (Zig/musl)'

qsort-diff-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -Iinclude -fno-builtin tools/qsort_diff.c -o $(OUT)/qsort-diff-host-tcc
	$(NELUA) --print-code -r src/stdlib.nelua > $(OUT)/stdlib-tcc-qsort-test-generated.c
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_QSORT_DIAGNOSTICS -DNELIBC_QSORT_HOLE_SIFT -fno-builtin -Iinclude -fno-sanitize=all -c $(OUT)/stdlib-tcc-qsort-test-generated.c -o $(OUT)/stdlib-tcc-qsort-test.o
	$(TCC) -DNELIBC_QSORT_DIAGNOSTICS -Iinclude -fno-builtin tools/qsort_diff.c $(OUT)/stdlib-tcc-qsort-test.o $(OUT)/libnelibc-tcc.a -o $(OUT)/qsort-diff-nelibc-tcc
	$(OUT)/qsort-diff-host-tcc > $(OUT)/qsort-diff-host-tcc.csv
	$(OUT)/qsort-diff-nelibc-tcc > $(OUT)/qsort-diff-nelibc-tcc.csv
	cmp $(OUT)/qsort-diff-host-tcc.csv $(OUT)/qsort-diff-nelibc-tcc.csv && echo 'qsort/bsearch: boundary, patterned, and randomized arrays match (TinyCC/glibc)'

qsort-diff-matrix: qsort-diff-zig qsort-diff-gcc qsort-diff-zig-musl qsort-diff-tcc

.PHONY: qsort-diff-zig qsort-diff-gcc qsort-diff-zig-musl qsort-diff-tcc qsort-diff-matrix

qsort-shootout-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/qsort_bench.c -o $(OUT)/qsort-host-zig
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/qsort_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/qsort-nelibc-zig
	$(OUT)/qsort-host-zig > $(OUT)/qsort-shootout-zig-host.csv
	$(OUT)/qsort-nelibc-zig > $(OUT)/qsort-shootout-zig-nelibc.csv
	{ cat $(OUT)/qsort-shootout-zig-host.csv; tail -n +2 $(OUT)/qsort-shootout-zig-nelibc.csv; } > $(OUT)/qsort-shootout-zig.csv
	cat $(OUT)/qsort-shootout-zig.csv

qsort-shootout-gcc: $(OUT)/libnelibc-gcc.a
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/qsort_bench.c -o $(OUT)/qsort-host-gcc
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/qsort_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/qsort-nelibc-gcc
	$(OUT)/qsort-host-gcc > $(OUT)/qsort-shootout-gcc-host.csv
	$(OUT)/qsort-nelibc-gcc > $(OUT)/qsort-shootout-gcc-nelibc.csv
	{ cat $(OUT)/qsort-shootout-gcc-host.csv; tail -n +2 $(OUT)/qsort-shootout-gcc-nelibc.csv; } > $(OUT)/qsort-shootout-gcc.csv
	cat $(OUT)/qsort-shootout-gcc.csv

qsort-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/qsort_bench.c -o $(OUT)/qsort-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/qsort_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/qsort-nelibc-zig-musl
	$(OUT)/qsort-host-zig-musl > $(OUT)/qsort-shootout-zig-musl-host.csv
	$(OUT)/qsort-nelibc-zig-musl > $(OUT)/qsort-shootout-zig-musl-nelibc.csv
	{ cat $(OUT)/qsort-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/qsort-shootout-zig-musl-nelibc.csv; } > $(OUT)/qsort-shootout-zig-musl.csv
	cat $(OUT)/qsort-shootout-zig-musl.csv

qsort-shootout-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/qsort_bench.c -o $(OUT)/qsort-host-tcc
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/qsort_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/qsort-nelibc-tcc
	$(OUT)/qsort-host-tcc > $(OUT)/qsort-shootout-tcc-host.csv
	$(OUT)/qsort-nelibc-tcc > $(OUT)/qsort-shootout-tcc-nelibc.csv
	{ cat $(OUT)/qsort-shootout-tcc-host.csv; tail -n +2 $(OUT)/qsort-shootout-tcc-nelibc.csv; } > $(OUT)/qsort-shootout-tcc.csv
	cat $(OUT)/qsort-shootout-tcc.csv

qsort-shootout-matrix: qsort-shootout-zig qsort-shootout-gcc qsort-shootout-zig-musl qsort-shootout-tcc
	awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/qsort-shootout-zig.csv $(OUT)/qsort-shootout-gcc.csv $(OUT)/qsort-shootout-zig-musl.csv $(OUT)/qsort-shootout-tcc.csv > $(OUT)/qsort-shootout-matrix.csv
	cat $(OUT)/qsort-shootout-matrix.csv

.PHONY: qsort-shootout-zig qsort-shootout-gcc qsort-shootout-zig-musl qsort-shootout-tcc qsort-shootout-matrix

wide-int-diff-zig: zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/wide_int_diff.c -o $(OUT)/wide-int-diff-host-zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/wide_int_diff.c $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-zig.o $(OUT)/errno-host-zig.o src/environment_adapter.c -o $(OUT)/wide-int-diff-nelibc-zig
	$(OUT)/wide-int-diff-host-zig > $(OUT)/wide-int-diff-host-zig.csv
	$(OUT)/wide-int-diff-nelibc-zig > $(OUT)/wide-int-diff-nelibc-zig.csv
	cmp $(OUT)/wide-int-diff-host-zig.csv $(OUT)/wide-int-diff-nelibc-zig.csv && echo '1210 wide integer conversion cases passed (Zig/glibc)'

wide-int-diff-gcc: gcc
	gcc -Iinclude -fno-builtin tools/wide_int_diff.c -o $(OUT)/wide-int-diff-host-gcc
	gcc -Iinclude -fno-builtin tools/wide_int_diff.c $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-gcc.o $(OUT)/errno-host-gcc.o src/environment_adapter.c -o $(OUT)/wide-int-diff-nelibc-gcc
	$(OUT)/wide-int-diff-host-gcc > $(OUT)/wide-int-diff-host-gcc.csv
	$(OUT)/wide-int-diff-nelibc-gcc > $(OUT)/wide-int-diff-nelibc-gcc.csv
	cmp $(OUT)/wide-int-diff-host-gcc.csv $(OUT)/wide-int-diff-nelibc-gcc.csv && echo '1210 wide integer conversion cases passed (GCC/glibc)'

wide-int-diff-zig-musl: zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/wide_int_diff.c -o $(OUT)/wide-int-diff-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/wide_int_diff.c $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-zig-musl.o $(OUT)/errno-host-zig-musl.o src/environment_adapter.c -o $(OUT)/wide-int-diff-nelibc-zig-musl
	$(OUT)/wide-int-diff-host-zig-musl > $(OUT)/wide-int-diff-host-zig-musl.csv
	$(OUT)/wide-int-diff-nelibc-zig-musl > $(OUT)/wide-int-diff-nelibc-zig-musl.csv
	cmp $(OUT)/wide-int-diff-host-zig-musl.csv $(OUT)/wide-int-diff-nelibc-zig-musl.csv && echo '1210 wide integer conversion cases passed (Zig/musl)'

wide-int-diff-tcc: tcc
	$(TCC) -Iinclude -fno-builtin tools/wide_int_diff.c -o $(OUT)/wide-int-diff-host-tcc
	$(TCC) -Iinclude -fno-builtin -c tools/wide_int_diff.c -o $(OUT)/wide-int-diff-nelibc-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -c src/environment_adapter.c -o $(OUT)/environment-adapter-wide-int-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin $(OUT)/wide-int-diff-nelibc-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/stdlib-tcc.o $(OUT)/errno-host-tcc.o $(OUT)/environment-adapter-wide-int-tcc.o $(TCC_LIBTCC1) -o $(OUT)/wide-int-diff-nelibc-tcc
	$(OUT)/wide-int-diff-host-tcc > $(OUT)/wide-int-diff-host-tcc.csv
	$(OUT)/wide-int-diff-nelibc-tcc > $(OUT)/wide-int-diff-nelibc-tcc.csv
	cmp $(OUT)/wide-int-diff-host-tcc.csv $(OUT)/wide-int-diff-nelibc-tcc.csv && echo '1210 wide integer conversion cases passed (TinyCC/glibc)'

wide-int-diff-matrix: wide-int-diff-zig wide-int-diff-gcc wide-int-diff-zig-musl wide-int-diff-tcc

wide-string-diff-zig: zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/wide_string_diff.c -o $(OUT)/wide-string-diff-host-zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/wide_string_diff.c $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-zig.o $(OUT)/errno-host-zig.o src/environment_adapter.c -o $(OUT)/wide-string-diff-nelibc-zig
	$(OUT)/wide-string-diff-host-zig > $(OUT)/wide-string-diff-host-zig.csv
	$(OUT)/wide-string-diff-nelibc-zig > $(OUT)/wide-string-diff-nelibc-zig.csv
	cmp $(OUT)/wide-string-diff-host-zig.csv $(OUT)/wide-string-diff-nelibc-zig.csv && echo '256 wide string and memory cases passed (Zig/glibc)'

wide-string-diff-gcc: gcc
	gcc -Iinclude -fno-builtin tools/wide_string_diff.c -o $(OUT)/wide-string-diff-host-gcc
	gcc -Iinclude -fno-builtin tools/wide_string_diff.c $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-gcc.o $(OUT)/errno-host-gcc.o src/environment_adapter.c -o $(OUT)/wide-string-diff-nelibc-gcc
	$(OUT)/wide-string-diff-host-gcc > $(OUT)/wide-string-diff-host-gcc.csv
	$(OUT)/wide-string-diff-nelibc-gcc > $(OUT)/wide-string-diff-nelibc-gcc.csv
	cmp $(OUT)/wide-string-diff-host-gcc.csv $(OUT)/wide-string-diff-nelibc-gcc.csv && echo '256 wide string and memory cases passed (GCC/glibc)'

wide-string-diff-zig-musl: zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/wide_string_diff.c -o $(OUT)/wide-string-diff-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/wide_string_diff.c $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-zig-musl.o $(OUT)/errno-host-zig-musl.o src/environment_adapter.c -o $(OUT)/wide-string-diff-nelibc-zig-musl
	$(OUT)/wide-string-diff-host-zig-musl > $(OUT)/wide-string-diff-host-zig-musl.csv
	$(OUT)/wide-string-diff-nelibc-zig-musl > $(OUT)/wide-string-diff-nelibc-zig-musl.csv
	cmp $(OUT)/wide-string-diff-host-zig-musl.csv $(OUT)/wide-string-diff-nelibc-zig-musl.csv && echo '256 wide string and memory cases passed (Zig/musl)'

wide-string-diff-tcc: tcc
	$(TCC) -Iinclude -fno-builtin tools/wide_string_diff.c -o $(OUT)/wide-string-diff-host-tcc
	$(TCC) -Iinclude -fno-builtin -c tools/wide_string_diff.c -o $(OUT)/wide-string-diff-nelibc-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin -c src/environment_adapter.c -o $(OUT)/environment-adapter-wide-string-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin $(OUT)/wide-string-diff-nelibc-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/stdlib-tcc.o $(OUT)/errno-host-tcc.o $(OUT)/environment-adapter-wide-string-tcc.o $(TCC_LIBTCC1) -o $(OUT)/wide-string-diff-nelibc-tcc
	$(OUT)/wide-string-diff-host-tcc > $(OUT)/wide-string-diff-host-tcc.csv
	$(OUT)/wide-string-diff-nelibc-tcc > $(OUT)/wide-string-diff-nelibc-tcc.csv
	cmp $(OUT)/wide-string-diff-host-tcc.csv $(OUT)/wide-string-diff-nelibc-tcc.csv && echo '256 wide string and memory cases passed (TinyCC/glibc)'

wide-string-diff-matrix: wide-string-diff-zig wide-string-diff-gcc wide-string-diff-zig-musl wide-string-diff-tcc

collation-diff-zig: zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/collation_diff.c $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o $(OUT)/string-zig.o $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/errno-host-zig.o -o $(OUT)/collation-diff-zig
	$(OUT)/collation-diff-zig --global C

collation-diff-gcc: gcc
	gcc -Iinclude -fno-builtin tools/collation_diff.c $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o $(OUT)/string-gcc.o $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/errno-host-gcc.o -o $(OUT)/collation-diff-gcc
	$(OUT)/collation-diff-gcc --global C

collation-diff-zig-musl: zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/collation_diff.c $(OUT)/string-locale-zig-musl.o $(OUT)/string-locale-lock-zig-musl.o $(OUT)/string-zig-musl.o $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/errno-host-zig-musl.o -o $(OUT)/collation-diff-zig-musl
	$(OUT)/collation-diff-zig-musl --global C

collation-diff-tcc: tcc
	$(TCC) -pthread -Iinclude -fno-builtin -c tools/collation_diff.c -o $(OUT)/collation-diff-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -pthread -fno-builtin -c src/string_locale_lock.c -o $(OUT)/string-locale-lock-collation-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin $(OUT)/collation-diff-tcc.o $(OUT)/string-locale-tcc.o $(OUT)/string-locale-lock-collation-tcc.o $(OUT)/string-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/errno-host-tcc.o $(TCC_LIBTCC1) -o $(OUT)/collation-diff-tcc
	$(OUT)/collation-diff-tcc --global C

collation-diff-matrix: collation-diff-zig collation-diff-gcc collation-diff-zig-musl collation-diff-tcc

collation-shootout-zig: zig
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/string-collation-zig.o src/string.nelua
	$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' tools/collation_bench.c $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o $(OUT)/string-collation-zig.o $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/collation-shootout-zig
	$(OUT)/collation-shootout-zig $(COLLATION_LOCALE) > $(OUT)/collation-shootout-zig.csv
	cat $(OUT)/collation-shootout-zig.csv

collation-shootout-gcc: gcc
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/string-collation-gcc.o src/string.nelua
	gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' tools/collation_bench.c $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o $(OUT)/string-collation-gcc.o $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/collation-shootout-gcc
	$(OUT)/collation-shootout-gcc $(COLLATION_LOCALE) > $(OUT)/collation-shootout-gcc.csv
	cat $(OUT)/collation-shootout-gcc.csv

collation-shootout-zig-musl: zig-musl
	$(NELUA) $(MUSL_SIGNALS) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/string-collation-zig-musl.o src/string.nelua
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' tools/collation_bench.c $(OUT)/string-locale-zig-musl.o $(OUT)/string-locale-lock-zig-musl.o $(OUT)/string-collation-zig-musl.o $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/collation-shootout-zig-musl
	$(OUT)/collation-shootout-zig-musl $(COLLATION_LOCALE) > $(OUT)/collation-shootout-zig-musl.csv
	cat $(OUT)/collation-shootout-zig-musl.csv

collation-shootout-tcc: tcc
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/string-collation-tcc.o src/string.nelua
	$(TCC) -pthread -O2 -Iinclude -fno-builtin -DNELIBC_ALLOCATOR_FASTPATH_SAFE -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' tools/collation_bench.c $(OUT)/string-locale-tcc.o $(OUT)/string-locale-lock-tcc.o $(OUT)/string-collation-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o -o $(OUT)/collation-shootout-tcc
	$(OUT)/collation-shootout-tcc $(COLLATION_LOCALE) > $(OUT)/collation-shootout-tcc.csv
	cat $(OUT)/collation-shootout-tcc.csv

collation-shootout-matrix: collation-shootout-zig collation-shootout-gcc collation-shootout-zig-musl collation-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/collation-shootout-zig.csv $(OUT)/collation-shootout-gcc.csv $(OUT)/collation-shootout-zig-musl.csv $(OUT)/collation-shootout-tcc.csv > $(OUT)/collation-shootout-matrix.csv
	@cat $(OUT)/collation-shootout-matrix.csv

collation-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/collation_standalone_bench.c
	$(ZIG) cc $(ZIGFLAGS) -O2 -DBENCH_COMPILER='"Zig cc"' -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/collation_standalone_bench.c -o $(OUT)/collation-shootout-standalone-zig
	@test -z "$$($(NM) -u $(OUT)/collation-shootout-standalone-zig)"
	$(OUT)/collation-shootout-standalone-zig > $(OUT)/collation-shootout-standalone-zig.csv
	cat $(OUT)/collation-shootout-standalone-zig.csv

collation-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/collation_standalone_bench.c
	gcc -O2 -DBENCH_COMPILER='"GCC"' -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/collation_standalone_bench.c -o $(OUT)/collation-shootout-standalone-gcc
	@test -z "$$($(NM) -u $(OUT)/collation-shootout-standalone-gcc)"
	$(OUT)/collation-shootout-standalone-gcc > $(OUT)/collation-shootout-standalone-gcc.csv
	cat $(OUT)/collation-shootout-standalone-gcc.csv

collation-shootout-standalone-tcc: $(OUT)/libnelibc-standalone-tcc.a tools/collation_standalone_bench.c
	$(TCC) -O2 -DBENCH_COMPILER='"TinyCC"' -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-tcc.a -Wl,--no-whole-archive -Iinclude tools/collation_standalone_bench.c -o $(OUT)/collation-shootout-standalone-tcc
	@test -z "$$($(NM) -u $(OUT)/collation-shootout-standalone-tcc)"
	$(OUT)/collation-shootout-standalone-tcc > $(OUT)/collation-shootout-standalone-tcc.csv
	cat $(OUT)/collation-shootout-standalone-tcc.csv

collation-shootout-standalone-matrix: collation-shootout-standalone-zig collation-shootout-standalone-gcc collation-shootout-standalone-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/collation-shootout-standalone-zig.csv $(OUT)/collation-shootout-standalone-gcc.csv $(OUT)/collation-shootout-standalone-tcc.csv > $(OUT)/collation-shootout-standalone-matrix.csv
	@cat $(OUT)/collation-shootout-standalone-matrix.csv

float-shootout-zig: zig
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/stdlib-float-bench-zig.o src/stdlib_float.nelua
	$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -fno-sanitize=undefined -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' tools/float_bench.c $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-bench-zig.o $(OUT)/errno-host-zig.o -o $(OUT)/float-shootout-zig
	$(OUT)/float-shootout-zig > $(OUT)/float-shootout-zig.csv
	cat $(OUT)/float-shootout-zig.csv

float-shootout-gcc: gcc
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/stdlib-float-bench-gcc.o src/stdlib_float.nelua
	gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' tools/float_bench.c $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-bench-gcc.o $(OUT)/errno-host-gcc.o -o $(OUT)/float-shootout-gcc
	$(OUT)/float-shootout-gcc > $(OUT)/float-shootout-gcc.csv
	cat $(OUT)/float-shootout-gcc.csv

float-shootout-zig-musl: zig-musl
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/stdlib-float-bench-zig-musl.o src/stdlib_float.nelua
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DBENCH_HOST_ONLY -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' tools/float_bench.c -o $(OUT)/float-shootout-zig-musl-host
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -fno-sanitize=undefined -DBENCH_NELIBC_ONLY -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' tools/float_bench.c $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-bench-zig-musl.o $(OUT)/errno-host-zig-musl.o -o $(OUT)/float-shootout-zig-musl-nelibc
	$(OUT)/float-shootout-zig-musl-host > $(OUT)/float-shootout-zig-musl-host.csv
	$(OUT)/float-shootout-zig-musl-nelibc > $(OUT)/float-shootout-zig-musl-nelibc.csv
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/float-shootout-zig-musl-host.csv $(OUT)/float-shootout-zig-musl-nelibc.csv > $(OUT)/float-shootout-zig-musl.csv
	cat $(OUT)/float-shootout-zig-musl.csv

float-shootout-tcc: tcc
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/stdlib-float-bench-tcc.o src/stdlib_float.nelua
	$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' tools/float_bench.c $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/stdlib-float-bench-tcc.o $(OUT)/errno-host-tcc.o -o $(OUT)/float-shootout-tcc
	$(OUT)/float-shootout-tcc > $(OUT)/float-shootout-tcc.csv
	cat $(OUT)/float-shootout-tcc.csv


.PHONY: float-shootout-tcc
float-shootout-matrix: float-shootout-zig float-shootout-gcc float-shootout-zig-musl float-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/float-shootout-zig.csv $(OUT)/float-shootout-gcc.csv $(OUT)/float-shootout-zig-musl.csv $(OUT)/float-shootout-tcc.csv > $(OUT)/float-shootout-matrix.csv
	@cat $(OUT)/float-shootout-matrix.csv

float-long-shootout-zig: zig
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/stdlib-float-bench-zig.o src/stdlib_float.nelua
	$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -fno-sanitize=undefined -DBENCH_LONG_DECIMALS -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' tools/float_bench.c $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-bench-zig.o $(OUT)/errno-host-zig.o -o $(OUT)/float-long-shootout-zig
	$(OUT)/float-long-shootout-zig > $(OUT)/float-long-shootout-zig.csv
	cat $(OUT)/float-long-shootout-zig.csv

float-long-shootout-gcc: gcc
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/stdlib-float-bench-gcc.o src/stdlib_float.nelua
	gcc -O2 -Iinclude -fno-builtin -DBENCH_LONG_DECIMALS -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' tools/float_bench.c $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-bench-gcc.o $(OUT)/errno-host-gcc.o -o $(OUT)/float-long-shootout-gcc
	$(OUT)/float-long-shootout-gcc > $(OUT)/float-long-shootout-gcc.csv
	cat $(OUT)/float-long-shootout-gcc.csv

float-long-shootout-zig-musl: zig-musl
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/stdlib-float-bench-zig-musl.o src/stdlib_float.nelua
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DBENCH_LONG_DECIMALS -DBENCH_HOST_ONLY -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' tools/float_bench.c -o $(OUT)/float-long-shootout-zig-musl-host
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -fno-sanitize=undefined -DBENCH_LONG_DECIMALS -DBENCH_NELIBC_ONLY -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' tools/float_bench.c $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-float-bench-zig-musl.o $(OUT)/errno-host-zig-musl.o -o $(OUT)/float-long-shootout-zig-musl-nelibc
	$(OUT)/float-long-shootout-zig-musl-host > $(OUT)/float-long-shootout-zig-musl-host.csv
	$(OUT)/float-long-shootout-zig-musl-nelibc > $(OUT)/float-long-shootout-zig-musl-nelibc.csv
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/float-long-shootout-zig-musl-host.csv $(OUT)/float-long-shootout-zig-musl-nelibc.csv > $(OUT)/float-long-shootout-zig-musl.csv
	cat $(OUT)/float-long-shootout-zig-musl.csv

float-long-shootout-tcc: tcc
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/stdlib-float-bench-tcc.o src/stdlib_float.nelua
	$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_LONG_DECIMALS -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' tools/float_bench.c $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/stdlib-float-bench-tcc.o $(OUT)/errno-host-tcc.o -o $(OUT)/float-long-shootout-tcc
	$(OUT)/float-long-shootout-tcc > $(OUT)/float-long-shootout-tcc.csv
	cat $(OUT)/float-long-shootout-tcc.csv

float-long-shootout-matrix: float-long-shootout-zig float-long-shootout-gcc float-long-shootout-zig-musl float-long-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/float-long-shootout-zig.csv $(OUT)/float-long-shootout-gcc.csv $(OUT)/float-long-shootout-zig-musl.csv $(OUT)/float-long-shootout-tcc.csv > $(OUT)/float-long-shootout-matrix.csv
	@cat $(OUT)/float-long-shootout-matrix.csv

float-shootout-tcc-opt: tcc
	@for opt in 0 1 2 3; do \
		$(NELUA) -B -r --cc '$(TCC)' --cflags='-O$$opt -fno-builtin' -o $(OUT)/stdlib-float-opt-O$$opt.o src/stdlib_float.nelua || exit; \
		$(TCC) -O$$opt -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC -O'$$opt'"' -DBENCH_LIBC='"glibc"' tools/float_bench.c $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/stdlib-float-opt-O$$opt.o $(OUT)/errno-host-tcc.o -o $(OUT)/float-shootout-opt-O$$opt || exit; \
		$(OUT)/float-shootout-opt-O$$opt > $(OUT)/float-shootout-opt-O$$opt.csv || exit; \
	done
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/float-shootout-opt-O0.csv $(OUT)/float-shootout-opt-O1.csv $(OUT)/float-shootout-opt-O2.csv $(OUT)/float-shootout-opt-O3.csv > $(OUT)/float-shootout-tcc-opt.csv
	@cat $(OUT)/float-shootout-tcc-opt.csv


.PHONY: float-shootout-tcc-opt

int-shootout-zig: zig
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/stdlib-int-bench-zig.o src/stdlib.nelua
	$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/int_bench.c -o $(OUT)/int-shootout-host-zig
	$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/int_bench.c $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-int-bench-zig.o $(OUT)/errno-host-zig.o src/environment_adapter.c -o $(OUT)/int-shootout-nelibc-zig
	$(OUT)/int-shootout-host-zig > $(OUT)/int-shootout-host-zig.csv
	$(OUT)/int-shootout-nelibc-zig > $(OUT)/int-shootout-nelibc-zig.csv
	{ cat $(OUT)/int-shootout-host-zig.csv; tail -n +2 $(OUT)/int-shootout-nelibc-zig.csv; } > $(OUT)/int-shootout-zig.csv
	cat $(OUT)/int-shootout-zig.csv

int-shootout-gcc: gcc
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/stdlib-int-bench-gcc.o src/stdlib.nelua
	gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/int_bench.c -o $(OUT)/int-shootout-host-gcc
	gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/int_bench.c $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-int-bench-gcc.o $(OUT)/errno-host-gcc.o src/environment_adapter.c -o $(OUT)/int-shootout-nelibc-gcc
	$(OUT)/int-shootout-host-gcc > $(OUT)/int-shootout-host-gcc.csv
	$(OUT)/int-shootout-nelibc-gcc > $(OUT)/int-shootout-nelibc-gcc.csv
	{ cat $(OUT)/int-shootout-host-gcc.csv; tail -n +2 $(OUT)/int-shootout-nelibc-gcc.csv; } > $(OUT)/int-shootout-gcc.csv
	cat $(OUT)/int-shootout-gcc.csv

int-shootout-zig-musl: zig-musl
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/stdlib-int-bench-zig-musl.o src/stdlib.nelua
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/int_bench.c -o $(OUT)/int-shootout-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/int_bench.c $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/stdlib-int-bench-zig-musl.o $(OUT)/errno-host-zig-musl.o src/environment_adapter.c -o $(OUT)/int-shootout-nelibc-zig-musl
	$(OUT)/int-shootout-host-zig-musl > $(OUT)/int-shootout-host-zig-musl.csv
	$(OUT)/int-shootout-nelibc-zig-musl > $(OUT)/int-shootout-nelibc-zig-musl.csv
	{ cat $(OUT)/int-shootout-host-zig-musl.csv; tail -n +2 $(OUT)/int-shootout-nelibc-zig-musl.csv; } > $(OUT)/int-shootout-zig-musl.csv
	cat $(OUT)/int-shootout-zig-musl.csv

int-shootout-tcc: tcc
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/stdlib-int-bench-tcc.o src/stdlib.nelua
	$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/int_bench.c -o $(OUT)/int-shootout-host-tcc
	$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/int_bench.c $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/stdlib-int-bench-tcc.o $(OUT)/errno-host-tcc.o $(OUT)/environment-adapter-smoke-tcc.o -o $(OUT)/int-shootout-nelibc-tcc
	$(OUT)/int-shootout-host-tcc > $(OUT)/int-shootout-host-tcc.csv
	$(OUT)/int-shootout-nelibc-tcc > $(OUT)/int-shootout-nelibc-tcc.csv
	{ cat $(OUT)/int-shootout-host-tcc.csv; tail -n +2 $(OUT)/int-shootout-nelibc-tcc.csv; } > $(OUT)/int-shootout-tcc.csv
	cat $(OUT)/int-shootout-tcc.csv

int-shootout-matrix: int-shootout-zig int-shootout-gcc int-shootout-zig-musl int-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/int-shootout-zig.csv $(OUT)/int-shootout-gcc.csv $(OUT)/int-shootout-zig-musl.csv $(OUT)/int-shootout-tcc.csv > $(OUT)/int-shootout-matrix.csv
	@cat $(OUT)/int-shootout-matrix.csv

rand-r-shootout-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/rand_r_bench.c -o $(OUT)/rand-r-shootout-host-zig
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/rand_r_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/rand-r-shootout-nelibc-zig
	$(OUT)/rand-r-shootout-host-zig > $(OUT)/rand-r-shootout-host-zig.csv
	$(OUT)/rand-r-shootout-nelibc-zig > $(OUT)/rand-r-shootout-nelibc-zig.csv
	{ cat $(OUT)/rand-r-shootout-host-zig.csv; tail -n +2 $(OUT)/rand-r-shootout-nelibc-zig.csv; } > $(OUT)/rand-r-shootout-zig.csv
	cat $(OUT)/rand-r-shootout-zig.csv

rand-r-shootout-gcc: $(OUT)/libnelibc-gcc.a
	gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/rand_r_bench.c -o $(OUT)/rand-r-shootout-host-gcc
	gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/rand_r_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/rand-r-shootout-nelibc-gcc
	$(OUT)/rand-r-shootout-host-gcc > $(OUT)/rand-r-shootout-host-gcc.csv
	$(OUT)/rand-r-shootout-nelibc-gcc > $(OUT)/rand-r-shootout-nelibc-gcc.csv
	{ cat $(OUT)/rand-r-shootout-host-gcc.csv; tail -n +2 $(OUT)/rand-r-shootout-nelibc-gcc.csv; } > $(OUT)/rand-r-shootout-gcc.csv
	cat $(OUT)/rand-r-shootout-gcc.csv

rand-r-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/rand_r_bench.c -o $(OUT)/rand-r-shootout-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -fsanitize=undefined -O2 -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/rand_r_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/rand-r-shootout-nelibc-zig-musl
	$(OUT)/rand-r-shootout-host-zig-musl > $(OUT)/rand-r-shootout-host-zig-musl.csv
	$(OUT)/rand-r-shootout-nelibc-zig-musl > $(OUT)/rand-r-shootout-nelibc-zig-musl.csv
	{ cat $(OUT)/rand-r-shootout-host-zig-musl.csv; tail -n +2 $(OUT)/rand-r-shootout-nelibc-zig-musl.csv; } > $(OUT)/rand-r-shootout-zig-musl.csv
	cat $(OUT)/rand-r-shootout-zig-musl.csv

rand-r-shootout-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/rand_r_bench.c -o $(OUT)/rand-r-shootout-host-tcc
	$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/rand_r_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/rand-r-shootout-nelibc-tcc
	$(OUT)/rand-r-shootout-host-tcc > $(OUT)/rand-r-shootout-host-tcc.csv
	$(OUT)/rand-r-shootout-nelibc-tcc > $(OUT)/rand-r-shootout-nelibc-tcc.csv
	{ cat $(OUT)/rand-r-shootout-host-tcc.csv; tail -n +2 $(OUT)/rand-r-shootout-nelibc-tcc.csv; } > $(OUT)/rand-r-shootout-tcc.csv
	cat $(OUT)/rand-r-shootout-tcc.csv

rand-r-shootout-matrix: rand-r-shootout-zig rand-r-shootout-gcc rand-r-shootout-zig-musl rand-r-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/rand-r-shootout-zig.csv $(OUT)/rand-r-shootout-gcc.csv $(OUT)/rand-r-shootout-zig-musl.csv $(OUT)/rand-r-shootout-tcc.csv > $(OUT)/rand-r-shootout-matrix.csv
	@cat $(OUT)/rand-r-shootout-matrix.csv

rand-r-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin tools/rand_r_diff.c $(OUT)/libnelibc-zig.a -o $(OUT)/rand-r-diff-zig
	$(OUT)/rand-r-diff-zig

rand-r-diff-gcc: $(OUT)/libnelibc-gcc.a
	gcc -pthread -Iinclude -fno-builtin tools/rand_r_diff.c $(OUT)/libnelibc-gcc.a -o $(OUT)/rand-r-diff-gcc
	$(OUT)/rand-r-diff-gcc

rand-r-diff-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/rand_r_diff.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/rand-r-diff-zig-musl
	$(OUT)/rand-r-diff-zig-musl

rand-r-diff-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -pthread -Iinclude -fno-builtin -c tools/rand_r_diff.c -o $(OUT)/rand-r-diff-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -pthread -Iinclude -fno-builtin $(OUT)/rand-r-diff-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/rand-r-diff-tcc
	$(OUT)/rand-r-diff-tcc

rand-r-diff-matrix: rand-r-diff-zig rand-r-diff-gcc rand-r-diff-zig-musl rand-r-diff-tcc


.PHONY: rand-r-shootout-zig rand-r-shootout-gcc rand-r-shootout-zig-musl rand-r-shootout-tcc rand-r-shootout-matrix rand-r-diff-zig rand-r-diff-gcc rand-r-diff-zig-musl rand-r-diff-tcc rand-r-diff-matrix


.PHONY: int-shootout-tcc

alloc-shootout-zig: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/libnelibc-zig.a
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/memory-bench-zig.o src/memory.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/alloc-bench-zig.o src/alloc.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/sys-linux-x86_64-bench-zig.o src/sys/linux_x86_64.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/errno-host-bench-zig.o src/errno/host.nelua
	$(ZIG) cc $(ZIGFLAGS) -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-bench-zig-asm.o
	$(ZIG) cc $(ZIGFLAGS) -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-bench-zig.o
	$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DNELIBC_ALLOCATOR_FASTPATH_SAFE -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DNELIBC_BENCH_GLIBC tools/alloc_bench.c $(OUT)/alloc-bench-zig.o $(OUT)/memory-bench-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/sys-linux-x86_64-bench-zig.o $(OUT)/sys-linux-x86_64-bench-zig-asm.o $(OUT)/sys-ops-bench-zig.o $(OUT)/errno-host-bench-zig.o $(OUT)/libnelibc-zig.a -o $(OUT)/alloc-shootout-zig
	$(OUT)/alloc-shootout-zig > $(OUT)/alloc-shootout-zig.csv
	cat $(OUT)/alloc-shootout-zig.csv

alloc-shootout-gcc: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/libnelibc-gcc.a
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/memory-bench-gcc.o src/memory.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/alloc-bench-gcc.o src/alloc.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/sys-linux-x86_64-bench-gcc.o src/sys/linux_x86_64.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/errno-host-bench-gcc.o src/errno/host.nelua
	gcc -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-bench-gcc-asm.o
	gcc -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-bench-gcc.o
	gcc -O2 -Iinclude -fno-builtin -DNELIBC_ALLOCATOR_FASTPATH_SAFE -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DNELIBC_BENCH_GLIBC tools/alloc_bench.c $(OUT)/alloc-bench-gcc.o $(OUT)/memory-bench-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/sys-linux-x86_64-bench-gcc.o $(OUT)/sys-linux-x86_64-bench-gcc-asm.o $(OUT)/sys-ops-bench-gcc.o $(OUT)/errno-host-bench-gcc.o $(OUT)/libnelibc-gcc.a -o $(OUT)/alloc-shootout-gcc
	$(OUT)/alloc-shootout-gcc > $(OUT)/alloc-shootout-gcc.csv
	cat $(OUT)/alloc-shootout-gcc.csv

alloc-shootout-zig-musl: $(OUT) $(OUT)/memory-x86_64-simd.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/memory-bench-zig-musl.o src/memory.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/alloc-bench-zig-musl.o src/alloc.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/sys-linux-x86_64-bench-zig-musl.o src/sys/linux_x86_64.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/errno-host-bench-zig-musl.o src/errno/host.nelua
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-bench-zig-musl-asm.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-bench-zig-musl.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -fno-sanitize=all -DNELIBC_STATIC_MUSL -c src/alloc_hybrid_adapter.c -o $(OUT)/alloc-hybrid-adapter-zig-musl-bench.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -Iinclude -fno-builtin -fno-sanitize=all -DNELIBC_ALLOCATOR_FASTPATH_SAFE -c src/environment_adapter.c -o $(OUT)/environment-adapter-zig-musl-bench.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' tools/alloc_bench.c $(OUT)/alloc-hybrid-adapter-zig-musl-bench.o $(OUT)/alloc-bench-zig-musl.o $(OUT)/memory-bench-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/sys-linux-x86_64-bench-zig-musl.o $(OUT)/sys-linux-x86_64-bench-zig-musl-asm.o $(OUT)/sys-ops-bench-zig-musl.o $(OUT)/errno-host-bench-zig-musl.o $(OUT)/environment-adapter-zig-musl-bench.o -o $(OUT)/alloc-shootout-zig-musl
	$(OUT)/alloc-shootout-zig-musl > $(OUT)/alloc-shootout-zig-musl.csv
	cat $(OUT)/alloc-shootout-zig-musl.csv

alloc-shootout-tcc: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/libnelibc-tcc.a
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/memory-bench-tcc.o src/memory.nelua
	$(TCC) -c -fno-builtin src/memory_tcc_x86_64.c -o $(OUT)/memory-tcc-helper-bench.o
	$(ZIG) cc $(ZIGFLAGS) -c -DNELIBC_TCC_PUBLIC_MEMCPY src/memory_x86_64.S -o $(OUT)/memory-tcc-simd-bench.o
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/alloc-bench-tcc.o src/alloc.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/sys-linux-x86_64-bench-tcc.o src/sys/linux_x86_64.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/errno-host-bench-tcc.o src/errno/host.nelua
	$(ZIG) cc $(ZIGFLAGS) -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-bench-tcc-asm.o
	$(ZIG) cc $(ZIGFLAGS) -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-bench-tcc.o
	$(TCC) -O2 -Iinclude -fno-builtin -DNELIBC_ALLOCATOR_FASTPATH_SAFE -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DNELIBC_BENCH_GLIBC tools/alloc_bench.c $(OUT)/alloc-bench-tcc.o $(OUT)/memory-bench-tcc.o $(OUT)/memory-tcc-helper-bench.o $(OUT)/memory-tcc-simd-bench.o $(OUT)/sys-linux-x86_64-bench-tcc.o $(OUT)/sys-linux-x86_64-bench-tcc-asm.o $(OUT)/sys-ops-bench-tcc.o $(OUT)/errno-host-bench-tcc.o $(OUT)/libnelibc-tcc.a -o $(OUT)/alloc-shootout-tcc
	$(OUT)/alloc-shootout-tcc > $(OUT)/alloc-shootout-tcc.csv
	cat $(OUT)/alloc-shootout-tcc.csv

alloc-shootout-matrix: alloc-shootout-zig alloc-shootout-gcc alloc-shootout-zig-musl alloc-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/alloc-shootout-zig.csv $(OUT)/alloc-shootout-gcc.csv $(OUT)/alloc-shootout-zig-musl.csv $(OUT)/alloc-shootout-tcc.csv > $(OUT)/alloc-shootout-matrix.csv
	@cat $(OUT)/alloc-shootout-matrix.csv

alloc-public-zig-musl-shootout: $(OUT)/libnelibc-zig-musl.a tools/alloc_public_musl_bench.c tools/alloc_public_musl_shootout.py
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin tools/alloc_public_musl_bench.c -o $(OUT)/alloc-public-musl-host
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -O2 -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_NELIBC_PUBLIC tools/alloc_public_musl_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/alloc-public-musl-nelibc
	python3 tools/alloc_public_musl_shootout.py --host $(OUT)/alloc-public-musl-host --nelibc $(OUT)/alloc-public-musl-nelibc --output $(OUT)/alloc-public-zig-musl-shootout.csv --pairs 24

alloc-thread-shootout-zig: alloc-shootout-zig
	$(ZIG) cc $(ZIGFLAGS) -pthread -O2 -Iinclude -fno-builtin -DNELIBC_ALLOCATOR_FASTPATH_SAFE -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' tools/alloc_thread_bench.c $(OUT)/alloc-bench-zig.o $(OUT)/memory-bench-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/sys-linux-x86_64-bench-zig.o $(OUT)/sys-linux-x86_64-bench-zig-asm.o $(OUT)/sys-ops-bench-zig.o $(OUT)/errno-host-bench-zig.o src/environment_adapter.c -o $(OUT)/alloc-thread-shootout-zig
	$(OUT)/alloc-thread-shootout-zig > $(OUT)/alloc-thread-shootout-zig.csv
	cat $(OUT)/alloc-thread-shootout-zig.csv

alloc-thread-shootout-gcc: alloc-shootout-gcc
	gcc -pthread -O2 -Iinclude -fno-builtin -DNELIBC_ALLOCATOR_FASTPATH_SAFE -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' tools/alloc_thread_bench.c $(OUT)/alloc-bench-gcc.o $(OUT)/memory-bench-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/sys-linux-x86_64-bench-gcc.o $(OUT)/sys-linux-x86_64-bench-gcc-asm.o $(OUT)/sys-ops-bench-gcc.o $(OUT)/errno-host-bench-gcc.o src/environment_adapter.c -o $(OUT)/alloc-thread-shootout-gcc
	$(OUT)/alloc-thread-shootout-gcc > $(OUT)/alloc-thread-shootout-gcc.csv
	cat $(OUT)/alloc-thread-shootout-gcc.csv

alloc-thread-shootout-zig-musl: alloc-shootout-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -pthread -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_ALLOCATOR_FASTPATH_SAFE -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' tools/alloc_thread_bench.c $(OUT)/alloc-bench-zig-musl.o $(OUT)/memory-bench-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/sys-linux-x86_64-bench-zig-musl.o $(OUT)/sys-linux-x86_64-bench-zig-musl-asm.o $(OUT)/sys-ops-bench-zig-musl.o $(OUT)/errno-host-bench-zig-musl.o src/environment_adapter.c -o $(OUT)/alloc-thread-shootout-zig-musl
	$(OUT)/alloc-thread-shootout-zig-musl > $(OUT)/alloc-thread-shootout-zig-musl.csv
	cat $(OUT)/alloc-thread-shootout-zig-musl.csv

alloc-thread-shootout-tcc: alloc-shootout-tcc
	$(TCC) -pthread -O2 -Iinclude -fno-builtin -DNELIBC_ALLOCATOR_FASTPATH_SAFE -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' tools/alloc_thread_bench.c $(OUT)/alloc-bench-tcc.o $(OUT)/memory-bench-tcc.o $(OUT)/memory-tcc-helper-bench.o $(OUT)/memory-tcc-simd-bench.o $(OUT)/sys-linux-x86_64-bench-tcc.o $(OUT)/sys-linux-x86_64-bench-tcc-asm.o $(OUT)/sys-ops-bench-tcc.o $(OUT)/errno-host-bench-tcc.o src/environment_adapter.c -o $(OUT)/alloc-thread-shootout-tcc
	$(OUT)/alloc-thread-shootout-tcc > $(OUT)/alloc-thread-shootout-tcc.csv
	cat $(OUT)/alloc-thread-shootout-tcc.csv

alloc-thread-shootout-matrix: alloc-thread-shootout-zig alloc-thread-shootout-gcc alloc-thread-shootout-zig-musl alloc-thread-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/alloc-thread-shootout-zig.csv $(OUT)/alloc-thread-shootout-gcc.csv $(OUT)/alloc-thread-shootout-zig-musl.csv $(OUT)/alloc-thread-shootout-tcc.csv > $(OUT)/alloc-thread-shootout-matrix.csv
	@cat $(OUT)/alloc-thread-shootout-matrix.csv


.PHONY: alloc-thread-shootout-zig alloc-thread-shootout-gcc alloc-thread-shootout-zig-musl alloc-thread-shootout-tcc alloc-thread-shootout-matrix

getentropy-shootout-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/getentropy_bench.c -o $(OUT)/getentropy-host-zig
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/getentropy_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/getentropy-nelibc-zig
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/getentropy-shootout-zig.csv
	$(OUT)/getentropy-host-zig >> $(OUT)/getentropy-shootout-zig.csv
	$(OUT)/getentropy-nelibc-zig >> $(OUT)/getentropy-shootout-zig.csv
	cat $(OUT)/getentropy-shootout-zig.csv

getentropy-shootout-gcc: $(OUT)/libnelibc-gcc.a
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/getentropy_bench.c -o $(OUT)/getentropy-host-gcc
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/getentropy_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/getentropy-nelibc-gcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/getentropy-shootout-gcc.csv
	$(OUT)/getentropy-host-gcc >> $(OUT)/getentropy-shootout-gcc.csv
	$(OUT)/getentropy-nelibc-gcc >> $(OUT)/getentropy-shootout-gcc.csv
	cat $(OUT)/getentropy-shootout-gcc.csv

getentropy-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/getentropy_bench.c -o $(OUT)/getentropy-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/getentropy_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/getentropy-nelibc-zig-musl
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/getentropy-shootout-zig-musl.csv
	$(OUT)/getentropy-host-zig-musl >> $(OUT)/getentropy-shootout-zig-musl.csv
	$(OUT)/getentropy-nelibc-zig-musl >> $(OUT)/getentropy-shootout-zig-musl.csv
	cat $(OUT)/getentropy-shootout-zig-musl.csv

getentropy-shootout-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/getentropy_bench.c -o $(OUT)/getentropy-host-tcc
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/getentropy_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/getentropy-nelibc-tcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/getentropy-shootout-tcc.csv
	$(OUT)/getentropy-host-tcc >> $(OUT)/getentropy-shootout-tcc.csv
	$(OUT)/getentropy-nelibc-tcc >> $(OUT)/getentropy-shootout-tcc.csv
	cat $(OUT)/getentropy-shootout-tcc.csv

getentropy-shootout-matrix: getentropy-shootout-zig getentropy-shootout-gcc getentropy-shootout-zig-musl getentropy-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/getentropy-shootout-zig.csv $(OUT)/getentropy-shootout-gcc.csv $(OUT)/getentropy-shootout-zig-musl.csv $(OUT)/getentropy-shootout-tcc.csv > $(OUT)/getentropy-shootout-matrix.csv
	@cat $(OUT)/getentropy-shootout-matrix.csv


.PHONY: getentropy-shootout-zig getentropy-shootout-gcc getentropy-shootout-zig-musl getentropy-shootout-tcc getentropy-shootout-matrix

process-id-shootout-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/process_id_bench.c -o $(OUT)/process-id-host-zig
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/process_id_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/process-id-nelibc-zig
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/process-id-shootout-zig.csv
	$(OUT)/process-id-host-zig >> $(OUT)/process-id-shootout-zig.csv
	$(OUT)/process-id-nelibc-zig >> $(OUT)/process-id-shootout-zig.csv
	cat $(OUT)/process-id-shootout-zig.csv

process-id-shootout-gcc: $(OUT)/libnelibc-gcc.a
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/process_id_bench.c -o $(OUT)/process-id-host-gcc
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/process_id_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/process-id-nelibc-gcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/process-id-shootout-gcc.csv
	$(OUT)/process-id-host-gcc >> $(OUT)/process-id-shootout-gcc.csv
	$(OUT)/process-id-nelibc-gcc >> $(OUT)/process-id-shootout-gcc.csv
	cat $(OUT)/process-id-shootout-gcc.csv

process-id-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/process_id_bench.c -o $(OUT)/process-id-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/process_id_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/process-id-nelibc-zig-musl
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/process-id-shootout-zig-musl.csv
	$(OUT)/process-id-host-zig-musl >> $(OUT)/process-id-shootout-zig-musl.csv
	$(OUT)/process-id-nelibc-zig-musl >> $(OUT)/process-id-shootout-zig-musl.csv
	cat $(OUT)/process-id-shootout-zig-musl.csv

process-id-shootout-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/process_id_bench.c -o $(OUT)/process-id-host-tcc
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/process_id_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/process-id-nelibc-tcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/process-id-shootout-tcc.csv
	$(OUT)/process-id-host-tcc >> $(OUT)/process-id-shootout-tcc.csv
	$(OUT)/process-id-nelibc-tcc >> $(OUT)/process-id-shootout-tcc.csv
	cat $(OUT)/process-id-shootout-tcc.csv

process-id-shootout-matrix: process-id-shootout-zig process-id-shootout-gcc process-id-shootout-zig-musl process-id-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/process-id-shootout-zig.csv $(OUT)/process-id-shootout-gcc.csv $(OUT)/process-id-shootout-zig-musl.csv $(OUT)/process-id-shootout-tcc.csv > $(OUT)/process-id-shootout-matrix.csv
	@cat $(OUT)/process-id-shootout-matrix.csv


.PHONY: process-id-shootout-zig process-id-shootout-gcc process-id-shootout-zig-musl process-id-shootout-tcc process-id-shootout-matrix

eventfd-shootout-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/eventfd_bench.c -o $(OUT)/eventfd-host-zig
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/eventfd_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/eventfd-nelibc-zig
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/eventfd-shootout-zig.csv
	$(OUT)/eventfd-host-zig >> $(OUT)/eventfd-shootout-zig.csv
	$(OUT)/eventfd-nelibc-zig >> $(OUT)/eventfd-shootout-zig.csv
	cat $(OUT)/eventfd-shootout-zig.csv

eventfd-shootout-gcc: $(OUT)/libnelibc-gcc.a
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/eventfd_bench.c -o $(OUT)/eventfd-host-gcc
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/eventfd_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/eventfd-nelibc-gcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/eventfd-shootout-gcc.csv
	$(OUT)/eventfd-host-gcc >> $(OUT)/eventfd-shootout-gcc.csv
	$(OUT)/eventfd-nelibc-gcc >> $(OUT)/eventfd-shootout-gcc.csv
	cat $(OUT)/eventfd-shootout-gcc.csv

eventfd-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/eventfd_bench.c -o $(OUT)/eventfd-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/eventfd_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/eventfd-nelibc-zig-musl
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/eventfd-shootout-zig-musl.csv
	$(OUT)/eventfd-host-zig-musl >> $(OUT)/eventfd-shootout-zig-musl.csv
	$(OUT)/eventfd-nelibc-zig-musl >> $(OUT)/eventfd-shootout-zig-musl.csv
	cat $(OUT)/eventfd-shootout-zig-musl.csv

eventfd-shootout-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/eventfd_bench.c -o $(OUT)/eventfd-host-tcc
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/eventfd_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/eventfd-nelibc-tcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/eventfd-shootout-tcc.csv
	$(OUT)/eventfd-host-tcc >> $(OUT)/eventfd-shootout-tcc.csv
	$(OUT)/eventfd-nelibc-tcc >> $(OUT)/eventfd-shootout-tcc.csv
	cat $(OUT)/eventfd-shootout-tcc.csv

eventfd-shootout-matrix: eventfd-shootout-zig eventfd-shootout-gcc eventfd-shootout-zig-musl eventfd-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/eventfd-shootout-zig.csv $(OUT)/eventfd-shootout-gcc.csv $(OUT)/eventfd-shootout-zig-musl.csv $(OUT)/eventfd-shootout-tcc.csv > $(OUT)/eventfd-shootout-matrix.csv
	@cat $(OUT)/eventfd-shootout-matrix.csv


.PHONY: eventfd-shootout-zig eventfd-shootout-gcc eventfd-shootout-zig-musl eventfd-shootout-tcc eventfd-shootout-matrix

dirent-shootout-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/dirent_bench.c -o $(OUT)/dirent-host-zig
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/dirent_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/dirent-nelibc-zig
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/dirent-shootout-zig.csv
	$(OUT)/dirent-host-zig >> $(OUT)/dirent-shootout-zig.csv
	$(OUT)/dirent-nelibc-zig >> $(OUT)/dirent-shootout-zig.csv
	cat $(OUT)/dirent-shootout-zig.csv

dirent-shootout-gcc: $(OUT)/libnelibc-gcc.a
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/dirent_bench.c -o $(OUT)/dirent-host-gcc
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/dirent_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/dirent-nelibc-gcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/dirent-shootout-gcc.csv
	$(OUT)/dirent-host-gcc >> $(OUT)/dirent-shootout-gcc.csv
	$(OUT)/dirent-nelibc-gcc >> $(OUT)/dirent-shootout-gcc.csv
	cat $(OUT)/dirent-shootout-gcc.csv

dirent-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/dirent_bench.c -o $(OUT)/dirent-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/dirent_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/dirent-nelibc-zig-musl
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/dirent-shootout-zig-musl.csv
	$(OUT)/dirent-host-zig-musl >> $(OUT)/dirent-shootout-zig-musl.csv
	$(OUT)/dirent-nelibc-zig-musl >> $(OUT)/dirent-shootout-zig-musl.csv
	cat $(OUT)/dirent-shootout-zig-musl.csv

dirent-shootout-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/dirent_bench.c -o $(OUT)/dirent-host-tcc
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/dirent_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/dirent-nelibc-tcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/dirent-shootout-tcc.csv
	$(OUT)/dirent-host-tcc >> $(OUT)/dirent-shootout-tcc.csv
	$(OUT)/dirent-nelibc-tcc >> $(OUT)/dirent-shootout-tcc.csv
	cat $(OUT)/dirent-shootout-tcc.csv

dirent-shootout-matrix: dirent-shootout-zig dirent-shootout-gcc dirent-shootout-zig-musl dirent-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/dirent-shootout-zig.csv $(OUT)/dirent-shootout-gcc.csv $(OUT)/dirent-shootout-zig-musl.csv $(OUT)/dirent-shootout-tcc.csv > $(OUT)/dirent-shootout-matrix.csv
	@cat $(OUT)/dirent-shootout-matrix.csv


.PHONY: dirent-shootout-zig dirent-shootout-gcc dirent-shootout-zig-musl dirent-shootout-tcc dirent-shootout-matrix

waitpid-shootout-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -pthread -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' tools/waitpid_bench.c -DBENCH_IMPLEMENTATION='"host-libc"' -o $(OUT)/waitpid-host-zig
	$(ZIG) cc $(ZIGFLAGS) -pthread -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/waitpid_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/waitpid-nelibc-zig
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/waitpid-shootout-zig.csv
	$(OUT)/waitpid-host-zig >> $(OUT)/waitpid-shootout-zig.csv
	$(OUT)/waitpid-nelibc-zig >> $(OUT)/waitpid-shootout-zig.csv
	cat $(OUT)/waitpid-shootout-zig.csv

waitpid-shootout-gcc: $(OUT)/libnelibc-gcc.a
	gcc -pthread -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' tools/waitpid_bench.c -DBENCH_IMPLEMENTATION='"host-libc"' -o $(OUT)/waitpid-host-gcc
	gcc -pthread -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/waitpid_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/waitpid-nelibc-gcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/waitpid-shootout-gcc.csv
	$(OUT)/waitpid-host-gcc >> $(OUT)/waitpid-shootout-gcc.csv
	$(OUT)/waitpid-nelibc-gcc >> $(OUT)/waitpid-shootout-gcc.csv
	cat $(OUT)/waitpid-shootout-gcc.csv

waitpid-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' tools/waitpid_bench.c -DBENCH_IMPLEMENTATION='"host-libc"' -o $(OUT)/waitpid-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -O2 -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/waitpid_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/waitpid-nelibc-zig-musl
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/waitpid-shootout-zig-musl.csv
	$(OUT)/waitpid-host-zig-musl >> $(OUT)/waitpid-shootout-zig-musl.csv
	$(OUT)/waitpid-nelibc-zig-musl >> $(OUT)/waitpid-shootout-zig-musl.csv
	cat $(OUT)/waitpid-shootout-zig-musl.csv

waitpid-shootout-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -pthread -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' tools/waitpid_bench.c -DBENCH_IMPLEMENTATION='"host-libc"' -o $(OUT)/waitpid-host-tcc
	$(TCC) -pthread -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/waitpid_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/waitpid-nelibc-tcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/waitpid-shootout-tcc.csv
	$(OUT)/waitpid-host-tcc >> $(OUT)/waitpid-shootout-tcc.csv
	$(OUT)/waitpid-nelibc-tcc >> $(OUT)/waitpid-shootout-tcc.csv
	cat $(OUT)/waitpid-shootout-tcc.csv

waitpid-shootout-matrix: waitpid-shootout-zig waitpid-shootout-gcc waitpid-shootout-zig-musl waitpid-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/waitpid-shootout-zig.csv $(OUT)/waitpid-shootout-gcc.csv $(OUT)/waitpid-shootout-zig-musl.csv $(OUT)/waitpid-shootout-tcc.csv > $(OUT)/waitpid-shootout-matrix.csv
	@cat $(OUT)/waitpid-shootout-matrix.csv


.PHONY: waitpid-shootout-zig waitpid-shootout-gcc waitpid-shootout-zig-musl waitpid-shootout-tcc waitpid-shootout-matrix

io-shootout-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/io_bench.c -o $(OUT)/io-host-zig
	$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/io_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/io-nelibc-zig
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/io-shootout-zig.csv
	$(OUT)/io-host-zig >> $(OUT)/io-shootout-zig.csv
	$(OUT)/io-nelibc-zig >> $(OUT)/io-shootout-zig.csv
	cat $(OUT)/io-shootout-zig.csv

io-shootout-gcc: $(OUT)/libnelibc-gcc.a
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/io_bench.c -o $(OUT)/io-host-gcc
	gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/io_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/io-nelibc-gcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/io-shootout-gcc.csv
	$(OUT)/io-host-gcc >> $(OUT)/io-shootout-gcc.csv
	$(OUT)/io-nelibc-gcc >> $(OUT)/io-shootout-gcc.csv
	cat $(OUT)/io-shootout-gcc.csv

io-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/io_bench.c -o $(OUT)/io-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/io_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/io-nelibc-zig-musl
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/io-shootout-zig-musl.csv
	$(OUT)/io-host-zig-musl >> $(OUT)/io-shootout-zig-musl.csv
	$(OUT)/io-nelibc-zig-musl >> $(OUT)/io-shootout-zig-musl.csv
	cat $(OUT)/io-shootout-zig-musl.csv

io-shootout-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/io_bench.c -o $(OUT)/io-host-tcc
	$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/io_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/io-nelibc-tcc
	@printf 'compiler,libc,implementation,function,iterations,median_ns_per_call\n' > $(OUT)/io-shootout-tcc.csv
	$(OUT)/io-host-tcc >> $(OUT)/io-shootout-tcc.csv
	$(OUT)/io-nelibc-tcc >> $(OUT)/io-shootout-tcc.csv
	cat $(OUT)/io-shootout-tcc.csv

io-shootout-matrix: io-shootout-zig io-shootout-gcc io-shootout-zig-musl io-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/io-shootout-zig.csv $(OUT)/io-shootout-gcc.csv $(OUT)/io-shootout-zig-musl.csv $(OUT)/io-shootout-tcc.csv > $(OUT)/io-shootout-matrix.csv
	@cat $(OUT)/io-shootout-matrix.csv


.PHONY: io-shootout-zig io-shootout-gcc io-shootout-zig-musl io-shootout-tcc io-shootout-matrix

unistd-cancel-zig: $(OUT)/libnelibc-zig.a tools/unistd_cancel_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin tools/unistd_cancel_smoke.c $(OUT)/libnelibc-zig.a -o $(OUT)/unistd-cancel-zig
	$(OUT)/unistd-cancel-zig

unistd-cancel-gcc: $(OUT)/libnelibc-gcc.a tools/unistd_cancel_smoke.c
	gcc -pthread -Iinclude -fno-builtin tools/unistd_cancel_smoke.c $(OUT)/libnelibc-gcc.a -o $(OUT)/unistd-cancel-gcc
	$(OUT)/unistd-cancel-gcc

unistd-cancel-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/unistd_cancel_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/unistd_cancel_smoke.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/unistd-cancel-zig-musl
	$(OUT)/unistd-cancel-zig-musl

unistd-cancel-tcc: $(OUT)/libnelibc-tcc.a tools/unistd_cancel_smoke.c
	$(TCC) -pthread -Iinclude -fno-builtin -c tools/unistd_cancel_smoke.c -o $(OUT)/unistd-cancel-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -pthread -Iinclude -fno-builtin $(OUT)/unistd-cancel-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/unistd-cancel-tcc
	$(OUT)/unistd-cancel-tcc

unistd-cancel-matrix: unistd-cancel-zig unistd-cancel-gcc unistd-cancel-zig-musl unistd-cancel-tcc

.PHONY: unistd-cancel-standalone-zig unistd-cancel-standalone-gcc unistd-cancel-standalone-tcc unistd-cancel-standalone-matrix

unistd-cancel-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/unistd_cancel_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/unistd_cancel_smoke.c -o $(OUT)/unistd-cancel-standalone-zig
	$(OUT)/unistd-cancel-standalone-zig

unistd-cancel-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/unistd_cancel_smoke.c
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/unistd_cancel_smoke.c -o $(OUT)/unistd-cancel-standalone-gcc
	$(OUT)/unistd-cancel-standalone-gcc

unistd-cancel-standalone-tcc: $(OUT)/libnelibc-standalone-tcc.a tools/unistd_cancel_smoke.c
	$(TCC) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -Iinclude -c tools/unistd_cancel_smoke.c -o $(OUT)/unistd-cancel-standalone-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-tcc.a -Wl,--no-whole-archive $(OUT)/unistd-cancel-standalone-tcc.o -o $(OUT)/unistd-cancel-standalone-tcc
	$(OUT)/unistd-cancel-standalone-tcc

unistd-cancel-standalone-matrix: unistd-cancel-standalone-zig unistd-cancel-standalone-gcc unistd-cancel-standalone-tcc


.PHONY: unistd-cancel-zig unistd-cancel-gcc unistd-cancel-zig-musl unistd-cancel-tcc unistd-cancel-matrix

musl: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/string-locale-musl.o $(OUT)/string-locale-lock-musl.o
	$(NELUA) $(MUSL_SIGNALS) -B -r --cc musl-gcc --cflags=-fno-builtin -o $(OUT)/string-musl.o $(SOURCE)
	$(NELUA) -B -r --cc musl-gcc --cflags=-fno-builtin -o $(OUT)/memory-musl.o src/memory.nelua
	$(NELUA) -B -r --cc musl-gcc --cflags=-fno-builtin -o $(OUT)/ctype-musl.o src/ctype.nelua
	$(NELUA) -B -r --cc musl-gcc --cflags=-fno-builtin -o $(OUT)/stdlib-musl.o src/stdlib.nelua
	$(OBJCOPY) --localize-symbol=nelibc_test_qsort_depth_fallbacks $(OUT)/stdlib-musl.o
	$(NELUA) -B -r --cc musl-gcc --cflags=-fno-builtin -o $(OUT)/stdlib-float-musl.o src/stdlib_float.nelua
	$(NELUA) -B -r --cc musl-gcc --cflags=-fno-builtin -o $(OUT)/errno-host-musl.o src/errno/host.nelua
	musl-gcc -Iinclude -fno-builtin tools/abi_smoke.c $(OUT)/string-locale-musl.o $(OUT)/string-locale-lock-musl.o $(OUT)/string-musl.o $(OUT)/memory-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/ctype-musl.o $(OUT)/stdlib-musl.o $(OUT)/stdlib-float-musl.o $(OUT)/errno-host-musl.o src/environment_adapter.c -o $(OUT)/abi-smoke-musl

smoke-musl: musl
	$(OUT)/abi-smoke-musl

# The stdio smoke below links these runtime objects before syscall-tcc runs.
# Declare them here so a clean TinyCC build does not depend on target order.
$(OUT)/alloc-tcc.o: src/alloc.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $@ $<

$(OUT)/sys-linux-x86_64-tcc.o: src/sys/linux_x86_64.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $@ $<

$(OUT)/sys-linux-x86_64-tcc-asm.o: src/sys/linux_x86_64.S | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -c $< -o $@

$(OUT)/sys-ops-tcc.o: src/sys/linux_x86_64_ops.c include/nelibc_sys.h | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c $< -o $@

tcc: $(OUT) $(OUT)/memory-tcc-simd.o $(OUT)/string-locale-tcc.o $(OUT)/string-locale-lock-tcc.o $(OUT)/alloc-tcc.o $(OUT)/sys-linux-x86_64-tcc.o $(OUT)/sys-linux-x86_64-tcc-asm.o $(OUT)/sys-ops-tcc.o
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/string-tcc.o $(SOURCE)
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/memory-tcc.o src/memory.nelua
	$(TCC) -c -fno-builtin src/memory_tcc_x86_64.c -o $(OUT)/memory-tcc-helper.o
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/ctype-tcc.o src/ctype.nelua
	$(NELUA) --print-code -r src/stdlib.nelua > $(OUT)/stdlib-tcc-generated.c
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_QSORT_HOLE_SIFT -fno-builtin -Iinclude -fno-sanitize=all -c $(OUT)/stdlib-tcc-generated.c -o $(OUT)/stdlib-tcc.o
	$(OBJCOPY) --localize-symbol=nelibc_test_qsort_depth_fallbacks $(OUT)/stdlib-tcc.o
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/stdlib-float-tcc.o src/stdlib_float.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/errno-host-tcc.o src/errno/host.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/stdio-hybrid-tcc.o src/stdio_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/open-memstream-hybrid-tcc.o src/open_memstream_hybrid.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/fmemopen-hybrid-tcc.o src/fmemopen_hybrid.nelua
	# TinyCC lacks C TLS; compile the adapter used by TCC smoke programs with Zig cc.
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin -fno-sanitize=all -c src/environment_adapter.c -o $(OUT)/environment-adapter-smoke-tcc.o
	$(TCC) -fno-builtin tools/memory_tcc_diff.c $(OUT)/memory-tcc-simd.o -o $(OUT)/memory-tcc-diff
	$(TCC) -Iinclude -fno-builtin tools/memory_diff.c $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o -o $(OUT)/memory-diff-tcc
	$(TCC) -pthread -Iinclude -fno-builtin -c tools/abi_smoke.c -o $(OUT)/abi-smoke-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin $(OUT)/abi-smoke-tcc.o $(OUT)/string-locale-tcc.o $(OUT)/string-locale-lock-tcc.o $(OUT)/string-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/ctype-tcc.o $(OUT)/stdlib-tcc.o $(OUT)/stdlib-float-tcc.o $(OUT)/errno-host-tcc.o $(OUT)/environment-adapter-smoke-tcc.o -o $(OUT)/abi-smoke-tcc
	$(TCC) -Iinclude -fno-builtin -c tools/lib_stdio_smoke.c -o $(OUT)/lib-stdio-smoke-tcc.o
	$(TCC) -Iinclude -fno-builtin -c src/stdio_host_adapter.c -o $(OUT)/stdio-host-smoke-tcc.o
	$(TCC) -Iinclude -fno-builtin -c src/alloc_hybrid_adapter.c -o $(OUT)/alloc-hybrid-smoke-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin $(OUT)/lib-stdio-smoke-tcc.o $(OUT)/stdio-host-smoke-tcc.o $(OUT)/alloc-hybrid-smoke-tcc.o $(OUT)/environment-adapter-smoke-tcc.o $(OUT)/stdio-hybrid-tcc.o $(OUT)/open-memstream-hybrid-tcc.o $(OUT)/fmemopen-hybrid-tcc.o $(OUT)/alloc-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/errno-host-tcc.o $(OUT)/sys-linux-x86_64-tcc.o $(OUT)/sys-linux-x86_64-tcc-asm.o $(OUT)/sys-ops-tcc.o -o $(OUT)/stdio-smoke-tcc

smoke-tcc: tcc
	$(OUT)/memory-tcc-diff
	$(OUT)/memory-diff-tcc
	$(OUT)/abi-smoke-tcc
	$(OUT)/stdio-smoke-tcc

smoke-stdio-tcc: tcc
	$(OUT)/stdio-smoke-tcc

bench-zig: $(OUT) $(OUT)/memory-x86_64-simd.o
	@$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/memory-bench-zig.o src/memory.nelua
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"libc"' tools/mem_bench.c -o $(OUT)/mem-bench-zig-libc
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/mem_bench.c $(OUT)/memory-bench-zig.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/mem-bench-zig-nelibc

shootout-zig: bench-zig
	@$(OUT)/mem-bench-zig-libc > $(OUT)/mem-shootout-zig-libc.csv
	@$(OUT)/mem-bench-zig-nelibc > $(OUT)/mem-shootout-zig-nelibc.csv
	@{ cat $(OUT)/mem-shootout-zig-libc.csv; tail -n +2 $(OUT)/mem-shootout-zig-nelibc.csv; } > $(OUT)/mem-shootout-zig.csv
	@cat $(OUT)/mem-shootout-zig.csv

bench-gcc: $(OUT) $(OUT)/memory-x86_64-simd.o
	@$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/memory-bench-gcc.o src/memory.nelua
	@gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"libc"' tools/mem_bench.c -o $(OUT)/mem-bench-gcc-libc
	@gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/mem_bench.c $(OUT)/memory-bench-gcc.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/mem-bench-gcc-nelibc

shootout-gcc: bench-gcc
	@$(OUT)/mem-bench-gcc-libc > $(OUT)/mem-shootout-gcc-libc.csv
	@$(OUT)/mem-bench-gcc-nelibc > $(OUT)/mem-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/mem-shootout-gcc-libc.csv; tail -n +2 $(OUT)/mem-shootout-gcc-nelibc.csv; } > $(OUT)/mem-shootout-gcc.csv
	@cat $(OUT)/mem-shootout-gcc.csv

bench-zig-musl: $(OUT) $(OUT)/memory-x86_64-simd.o
	@$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/memory-bench-zig-musl.o src/memory.nelua
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -O2 -static -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"libc"' tools/mem_bench.c -o $(OUT)/mem-bench-zig-musl-libc
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -O2 -static -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/mem_bench.c $(OUT)/memory-bench-zig-musl.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/mem-bench-zig-musl-nelibc

shootout-zig-musl: bench-zig-musl
	@$(OUT)/mem-bench-zig-musl-libc > $(OUT)/mem-shootout-zig-musl-libc.csv
	@$(OUT)/mem-bench-zig-musl-nelibc > $(OUT)/mem-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/mem-shootout-zig-musl-libc.csv; tail -n +2 $(OUT)/mem-shootout-zig-musl-nelibc.csv; } > $(OUT)/mem-shootout-zig-musl.csv
	@cat $(OUT)/mem-shootout-zig-musl.csv

memory-size-shootout-matrix: bench-zig bench-zig-musl
	python3 tools/mem_shootout_pairs.py --pairs 7 --output $(OUT)/memory-size-shootout-matrix.csv \
		--profile zig-glibc $(OUT)/mem-bench-zig-libc $(OUT)/mem-bench-zig-nelibc \
		--profile zig-musl $(OUT)/mem-bench-zig-musl-libc $(OUT)/mem-bench-zig-musl-nelibc
	@cat $(OUT)/memory-size-shootout-matrix.csv

bench-musl-gcc: $(OUT) $(OUT)/memory-x86_64-simd.o
	@$(NELUA) -B -r --cc musl-gcc --cflags='-O2 -fno-builtin' -o $(OUT)/memory-bench-musl-gcc.o src/memory.nelua
	@musl-gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC via musl-gcc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"libc"' tools/mem_bench.c -o $(OUT)/mem-bench-musl-gcc-libc
	@musl-gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC via musl-gcc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/mem_bench.c $(OUT)/memory-bench-musl-gcc.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/mem-bench-musl-gcc-nelibc

shootout-musl-gcc: bench-musl-gcc
	@$(OUT)/mem-bench-musl-gcc-libc
	@$(OUT)/mem-bench-musl-gcc-nelibc | tail -n +2

bench-tcc: $(OUT)
	@$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/memory-bench-tcc.o src/memory.nelua
	@$(TCC) -O2 -c -fno-builtin src/memory_tcc_x86_64.c -o $(OUT)/memory-bench-tcc-helper.o
	@$(ZIG) cc $(ZIGFLAGS) -c -DNELIBC_TCC_PUBLIC_MEMCPY src/memory_x86_64.S -o $(OUT)/memory-bench-tcc-simd.o
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"libc"' tools/mem_bench.c -o $(OUT)/mem-bench-tcc-libc
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/mem_bench.c $(OUT)/memory-bench-tcc.o $(OUT)/memory-bench-tcc-helper.o $(OUT)/memory-bench-tcc-simd.o -o $(OUT)/mem-bench-tcc-nelibc

shootout-tcc: bench-tcc
	@$(OUT)/mem-bench-tcc-libc > $(OUT)/mem-shootout-tcc-libc.csv
	@$(OUT)/mem-bench-tcc-nelibc > $(OUT)/mem-shootout-tcc-nelibc.csv
	@{ cat $(OUT)/mem-shootout-tcc-libc.csv; tail -n +2 $(OUT)/mem-shootout-tcc-nelibc.csv; } > $(OUT)/mem-shootout-tcc.csv
	@cat $(OUT)/mem-shootout-tcc.csv

shootout-tcc-memcpy-variants: bench-tcc
	@$(ZIG) cc $(ZIGFLAGS) -c -DNELIBC_TCC_PUBLIC_MEMCPY -DNELIBC_TCC_MEMCPY_REP_ONLY src/memory_x86_64.S -o $(OUT)/memory-tcc-repmovsb-baseline.o
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc-repmovsb-baseline"' tools/mem_bench.c $(OUT)/memory-bench-tcc.o $(OUT)/memory-bench-tcc-helper.o $(OUT)/memory-tcc-repmovsb-baseline.o -o $(OUT)/mem-bench-tcc-repmovsb-baseline
	@$(OUT)/mem-bench-tcc-libc > $(OUT)/mem-shootout-tcc-memcpy-libc.csv
	@$(OUT)/mem-bench-tcc-nelibc > $(OUT)/mem-shootout-tcc-memcpy-sse64.csv
	@$(OUT)/mem-bench-tcc-repmovsb-baseline > $(OUT)/mem-shootout-tcc-memcpy-repmovsb.csv
	@cat $(OUT)/mem-shootout-tcc-memcpy-libc.csv $(OUT)/mem-shootout-tcc-memcpy-sse64.csv $(OUT)/mem-shootout-tcc-memcpy-repmovsb.csv | awk -F, 'NR == 1 || $$4 == "memcpy"'

memcmp-shootout-zig: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/memory-x86_64-sse2-baseline.o
	@$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/memory-memcmp-zig.o src/memory.nelua
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"libc"' tools/memcmp_bench.c -o $(OUT)/memcmp-bench-zig-libc
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc-sse2"' tools/memcmp_bench.c $(OUT)/memory-memcmp-zig.o $(OUT)/memory-x86_64-sse2-baseline.o -o $(OUT)/memcmp-bench-zig-sse2
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/memcmp_bench.c $(OUT)/memory-memcmp-zig.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/memcmp-bench-zig-nelibc
	@$(OUT)/memcmp-bench-zig-libc > $(OUT)/memcmp-shootout-zig-libc.csv
	@$(OUT)/memcmp-bench-zig-sse2 > $(OUT)/memcmp-shootout-zig-sse2.csv
	@$(OUT)/memcmp-bench-zig-nelibc > $(OUT)/memcmp-shootout-zig-nelibc.csv
	@{ cat $(OUT)/memcmp-shootout-zig-libc.csv; tail -n +2 $(OUT)/memcmp-shootout-zig-sse2.csv; tail -n +2 $(OUT)/memcmp-shootout-zig-nelibc.csv; } > $(OUT)/memcmp-shootout-zig.csv
	@cat $(OUT)/memcmp-shootout-zig.csv

memcmp-shootout-gcc: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/memory-x86_64-sse2-baseline.o
	@$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/memory-memcmp-gcc.o src/memory.nelua
	@gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"libc"' tools/memcmp_bench.c -o $(OUT)/memcmp-bench-gcc-libc
	@gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc-sse2"' tools/memcmp_bench.c $(OUT)/memory-memcmp-gcc.o $(OUT)/memory-x86_64-sse2-baseline.o -o $(OUT)/memcmp-bench-gcc-sse2
	@gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/memcmp_bench.c $(OUT)/memory-memcmp-gcc.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/memcmp-bench-gcc-nelibc
	@$(OUT)/memcmp-bench-gcc-libc > $(OUT)/memcmp-shootout-gcc-libc.csv
	@$(OUT)/memcmp-bench-gcc-sse2 > $(OUT)/memcmp-shootout-gcc-sse2.csv
	@$(OUT)/memcmp-bench-gcc-nelibc > $(OUT)/memcmp-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/memcmp-shootout-gcc-libc.csv; tail -n +2 $(OUT)/memcmp-shootout-gcc-sse2.csv; tail -n +2 $(OUT)/memcmp-shootout-gcc-nelibc.csv; } > $(OUT)/memcmp-shootout-gcc.csv
	@cat $(OUT)/memcmp-shootout-gcc.csv

memcmp-shootout-zig-musl: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/memory-x86_64-sse2-baseline.o
	@$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/memory-memcmp-zig-musl.o src/memory.nelua
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"libc"' tools/memcmp_bench.c -o $(OUT)/memcmp-bench-zig-musl-libc
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc-sse2"' tools/memcmp_bench.c $(OUT)/memory-memcmp-zig-musl.o $(OUT)/memory-x86_64-sse2-baseline.o -o $(OUT)/memcmp-bench-zig-musl-sse2
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/memcmp_bench.c $(OUT)/memory-memcmp-zig-musl.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/memcmp-bench-zig-musl-nelibc
	@$(OUT)/memcmp-bench-zig-musl-libc > $(OUT)/memcmp-shootout-zig-musl-libc.csv
	@$(OUT)/memcmp-bench-zig-musl-sse2 > $(OUT)/memcmp-shootout-zig-musl-sse2.csv
	@$(OUT)/memcmp-bench-zig-musl-nelibc > $(OUT)/memcmp-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/memcmp-shootout-zig-musl-libc.csv; tail -n +2 $(OUT)/memcmp-shootout-zig-musl-sse2.csv; tail -n +2 $(OUT)/memcmp-shootout-zig-musl-nelibc.csv; } > $(OUT)/memcmp-shootout-zig-musl.csv
	@cat $(OUT)/memcmp-shootout-zig-musl.csv

memcmp-shootout-tcc: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/memory-x86_64-sse2-baseline.o
	@$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/memory-memcmp-tcc.o src/memory.nelua
	@$(TCC) -O2 -c -fno-builtin src/memory_tcc_x86_64.c -o $(OUT)/memory-memcmp-tcc-helper.o
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"libc"' tools/memcmp_bench.c -o $(OUT)/memcmp-bench-tcc-libc
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc-sse2"' tools/memcmp_bench.c $(OUT)/memory-memcmp-tcc.o $(OUT)/memory-memcmp-tcc-helper.o $(OUT)/memory-x86_64-sse2-baseline.o -o $(OUT)/memcmp-bench-tcc-sse2
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/memcmp_bench.c $(OUT)/memory-memcmp-tcc.o $(OUT)/memory-memcmp-tcc-helper.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/memcmp-bench-tcc-nelibc
	@$(OUT)/memcmp-bench-tcc-libc > $(OUT)/memcmp-shootout-tcc-libc.csv
	@$(OUT)/memcmp-bench-tcc-sse2 > $(OUT)/memcmp-shootout-tcc-sse2.csv
	@$(OUT)/memcmp-bench-tcc-nelibc > $(OUT)/memcmp-shootout-tcc-nelibc.csv
	@{ cat $(OUT)/memcmp-shootout-tcc-libc.csv; tail -n +2 $(OUT)/memcmp-shootout-tcc-sse2.csv; tail -n +2 $(OUT)/memcmp-shootout-tcc-nelibc.csv; } > $(OUT)/memcmp-shootout-tcc.csv
	@cat $(OUT)/memcmp-shootout-tcc.csv

memcmp-shootout-matrix: memcmp-shootout-zig memcmp-shootout-gcc memcmp-shootout-zig-musl memcmp-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/memcmp-shootout-zig.csv $(OUT)/memcmp-shootout-gcc.csv $(OUT)/memcmp-shootout-zig-musl.csv $(OUT)/memcmp-shootout-tcc.csv > $(OUT)/memcmp-shootout-matrix.csv
	@cat $(OUT)/memcmp-shootout-matrix.csv

memcmp-size-shootout-matrix: memcmp-shootout-zig memcmp-shootout-zig-musl
	python3 tools/mem_shootout_pairs.py --pairs 7 --output $(OUT)/memcmp-size-shootout-matrix.csv \
		--profile zig-glibc $(OUT)/memcmp-bench-zig-libc $(OUT)/memcmp-bench-zig-nelibc \
		--profile zig-musl $(OUT)/memcmp-bench-zig-musl-libc $(OUT)/memcmp-bench-zig-musl-nelibc
	@cat $(OUT)/memcmp-size-shootout-matrix.csv

strstr-shootout-zig: $(OUT) $(OUT)/memory-x86_64-simd.o
	@$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/string-strstr-zig.o src/string.nelua
	@$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/memory-strstr-zig.o src/memory.nelua
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"libc"' tools/strstr_bench.c -o $(OUT)/strstr-bench-zig-libc
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/strstr_bench.c $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o $(OUT)/string-strstr-zig.o $(OUT)/memory-strstr-zig.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strstr-bench-zig-nelibc
	@$(OUT)/strstr-bench-zig-libc > $(OUT)/strstr-shootout-zig-libc.csv
	@$(OUT)/strstr-bench-zig-nelibc > $(OUT)/strstr-shootout-zig-nelibc.csv
	@{ cat $(OUT)/strstr-shootout-zig-libc.csv; tail -n +2 $(OUT)/strstr-shootout-zig-nelibc.csv; } > $(OUT)/strstr-shootout-zig.csv
	@cat $(OUT)/strstr-shootout-zig.csv

strstr-shootout-gcc: $(OUT) $(OUT)/memory-x86_64-simd.o
	@$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/string-strstr-gcc.o src/string.nelua
	@$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/memory-strstr-gcc.o src/memory.nelua
	@gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"libc"' tools/strstr_bench.c -o $(OUT)/strstr-bench-gcc-libc
	@gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/strstr_bench.c $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o $(OUT)/string-strstr-gcc.o $(OUT)/memory-strstr-gcc.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strstr-bench-gcc-nelibc
	@$(OUT)/strstr-bench-gcc-libc > $(OUT)/strstr-shootout-gcc-libc.csv
	@$(OUT)/strstr-bench-gcc-nelibc > $(OUT)/strstr-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/strstr-shootout-gcc-libc.csv; tail -n +2 $(OUT)/strstr-shootout-gcc-nelibc.csv; } > $(OUT)/strstr-shootout-gcc.csv
	@cat $(OUT)/strstr-shootout-gcc.csv

strstr-shootout-zig-musl: $(OUT) $(OUT)/memory-x86_64-simd.o
	@$(NELUA) $(MUSL_SIGNALS) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/string-strstr-zig-musl.o src/string.nelua
	@$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/memory-strstr-zig-musl.o src/memory.nelua
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"libc"' tools/strstr_bench.c -o $(OUT)/strstr-bench-zig-musl-libc
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/strstr_bench.c $(OUT)/string-locale-zig-musl.o $(OUT)/string-locale-lock-zig-musl.o $(OUT)/string-strstr-zig-musl.o $(OUT)/memory-strstr-zig-musl.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strstr-bench-zig-musl-nelibc
	@$(OUT)/strstr-bench-zig-musl-libc > $(OUT)/strstr-shootout-zig-musl-libc.csv
	@$(OUT)/strstr-bench-zig-musl-nelibc > $(OUT)/strstr-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/strstr-shootout-zig-musl-libc.csv; tail -n +2 $(OUT)/strstr-shootout-zig-musl-nelibc.csv; } > $(OUT)/strstr-shootout-zig-musl.csv
	@cat $(OUT)/strstr-shootout-zig-musl.csv

strstr-shootout-tcc: $(OUT) $(OUT)/memory-x86_64-simd.o
	@$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/string-strstr-tcc.o src/string.nelua
	@$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/memory-strstr-tcc.o src/memory.nelua
	@$(TCC) -O2 -c -fno-builtin src/memory_tcc_x86_64.c -o $(OUT)/memory-strstr-tcc-helper.o
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"libc"' tools/strstr_bench.c -o $(OUT)/strstr-bench-tcc-libc
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/strstr_bench.c $(OUT)/string-locale-tcc.o $(OUT)/string-locale-lock-tcc.o $(OUT)/string-strstr-tcc.o $(OUT)/memory-strstr-tcc.o $(OUT)/memory-strstr-tcc-helper.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strstr-bench-tcc-nelibc
	@$(OUT)/strstr-bench-tcc-libc > $(OUT)/strstr-shootout-tcc-libc.csv
	@$(OUT)/strstr-bench-tcc-nelibc > $(OUT)/strstr-shootout-tcc-nelibc.csv
	@{ cat $(OUT)/strstr-shootout-tcc-libc.csv; tail -n +2 $(OUT)/strstr-shootout-tcc-nelibc.csv; } > $(OUT)/strstr-shootout-tcc.csv
	@cat $(OUT)/strstr-shootout-tcc.csv

strstr-shootout-matrix: strstr-shootout-zig strstr-shootout-gcc strstr-shootout-zig-musl strstr-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/strstr-shootout-zig.csv $(OUT)/strstr-shootout-gcc.csv $(OUT)/strstr-shootout-zig-musl.csv $(OUT)/strstr-shootout-tcc.csv > $(OUT)/strstr-shootout-matrix.csv
	@cat $(OUT)/strstr-shootout-matrix.csv

strcasecmp-shootout-zig: zig
	@$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/string-strcasecmp-zig.o src/string.nelua
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strcasecmp_bench.c -o $(OUT)/strcasecmp-bench-zig-libc
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC tools/strcasecmp_bench.c $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o $(OUT)/string-strcasecmp-zig.o $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strcasecmp-bench-zig-nelibc
	@$(OUT)/strcasecmp-bench-zig-libc --exhaustive > $(OUT)/strcasecmp-exhaustive-zig-libc.csv
	@$(OUT)/strcasecmp-bench-zig-nelibc --exhaustive > $(OUT)/strcasecmp-exhaustive-zig-nelibc.csv
	@cmp $(OUT)/strcasecmp-exhaustive-zig-libc.csv $(OUT)/strcasecmp-exhaustive-zig-nelibc.csv && echo '3,670,016 prefix-pattern byte cases matched (Zig/glibc)'
	@$(OUT)/strcasecmp-bench-zig-libc --random > $(OUT)/strcasecmp-random-zig-libc.csv
	@$(OUT)/strcasecmp-bench-zig-nelibc --random > $(OUT)/strcasecmp-random-zig-nelibc.csv
	@cmp $(OUT)/strcasecmp-random-zig-libc.csv $(OUT)/strcasecmp-random-zig-nelibc.csv && echo '100,000 randomized, page-edge, same-pointer, and overlap cases matched (Zig/glibc)'
	@$(OUT)/strcasecmp-bench-zig-libc > $(OUT)/strcasecmp-shootout-zig-libc.csv
	@$(OUT)/strcasecmp-bench-zig-nelibc > $(OUT)/strcasecmp-shootout-zig-nelibc.csv
	@{ cat $(OUT)/strcasecmp-shootout-zig-libc.csv; tail -n +2 $(OUT)/strcasecmp-shootout-zig-nelibc.csv; } > $(OUT)/strcasecmp-shootout-zig.csv
	@cat $(OUT)/strcasecmp-shootout-zig.csv

strcasecmp-shootout-gcc: gcc
	@$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/string-strcasecmp-gcc.o src/string.nelua
	@gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strcasecmp_bench.c -o $(OUT)/strcasecmp-bench-gcc-libc
	@gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC tools/strcasecmp_bench.c $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o $(OUT)/string-strcasecmp-gcc.o $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strcasecmp-bench-gcc-nelibc
	@$(OUT)/strcasecmp-bench-gcc-libc --exhaustive > $(OUT)/strcasecmp-exhaustive-gcc-libc.csv
	@$(OUT)/strcasecmp-bench-gcc-nelibc --exhaustive > $(OUT)/strcasecmp-exhaustive-gcc-nelibc.csv
	@cmp $(OUT)/strcasecmp-exhaustive-gcc-libc.csv $(OUT)/strcasecmp-exhaustive-gcc-nelibc.csv && echo '3,670,016 prefix-pattern byte cases matched (GCC/glibc)'
	@$(OUT)/strcasecmp-bench-gcc-libc --random > $(OUT)/strcasecmp-random-gcc-libc.csv
	@$(OUT)/strcasecmp-bench-gcc-nelibc --random > $(OUT)/strcasecmp-random-gcc-nelibc.csv
	@cmp $(OUT)/strcasecmp-random-gcc-libc.csv $(OUT)/strcasecmp-random-gcc-nelibc.csv && echo '100,000 randomized, page-edge, same-pointer, and overlap cases matched (GCC/glibc)'
	@$(OUT)/strcasecmp-bench-gcc-libc > $(OUT)/strcasecmp-shootout-gcc-libc.csv
	@$(OUT)/strcasecmp-bench-gcc-nelibc > $(OUT)/strcasecmp-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/strcasecmp-shootout-gcc-libc.csv; tail -n +2 $(OUT)/strcasecmp-shootout-gcc-nelibc.csv; } > $(OUT)/strcasecmp-shootout-gcc.csv
	@cat $(OUT)/strcasecmp-shootout-gcc.csv

strcasecmp-shootout-zig-musl: zig-musl
	@$(NELUA) $(MUSL_SIGNALS) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/string-strcasecmp-zig-musl.o src/string.nelua
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strcasecmp_bench.c -o $(OUT)/strcasecmp-bench-zig-musl-libc
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC tools/strcasecmp_bench.c $(OUT)/string-locale-zig-musl.o $(OUT)/string-locale-lock-zig-musl.o $(OUT)/string-strcasecmp-zig-musl.o $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strcasecmp-bench-zig-musl-nelibc
	@$(OUT)/strcasecmp-bench-zig-musl-libc --exhaustive > $(OUT)/strcasecmp-exhaustive-zig-musl-libc.csv
	@$(OUT)/strcasecmp-bench-zig-musl-nelibc --exhaustive > $(OUT)/strcasecmp-exhaustive-zig-musl-nelibc.csv
	@cmp $(OUT)/strcasecmp-exhaustive-zig-musl-libc.csv $(OUT)/strcasecmp-exhaustive-zig-musl-nelibc.csv && echo '3,670,016 prefix-pattern byte cases matched (Zig/musl)'
	@$(OUT)/strcasecmp-bench-zig-musl-libc --random > $(OUT)/strcasecmp-random-zig-musl-libc.csv
	@$(OUT)/strcasecmp-bench-zig-musl-nelibc --random > $(OUT)/strcasecmp-random-zig-musl-nelibc.csv
	@cmp $(OUT)/strcasecmp-random-zig-musl-libc.csv $(OUT)/strcasecmp-random-zig-musl-nelibc.csv && echo '100,000 randomized, page-edge, same-pointer, and overlap cases matched (Zig/musl)'
	@$(OUT)/strcasecmp-bench-zig-musl-libc > $(OUT)/strcasecmp-shootout-zig-musl-libc.csv
	@$(OUT)/strcasecmp-bench-zig-musl-nelibc > $(OUT)/strcasecmp-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/strcasecmp-shootout-zig-musl-libc.csv; tail -n +2 $(OUT)/strcasecmp-shootout-zig-musl-nelibc.csv; } > $(OUT)/strcasecmp-shootout-zig-musl.csv
	@cat $(OUT)/strcasecmp-shootout-zig-musl.csv

strcasecmp-shootout-tcc: tcc
	@$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/string-strcasecmp-tcc.o src/string.nelua
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strcasecmp_bench.c -o $(OUT)/strcasecmp-bench-tcc-libc
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC tools/strcasecmp_bench.c $(OUT)/string-locale-tcc.o $(OUT)/string-locale-lock-tcc.o $(OUT)/string-strcasecmp-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o -o $(OUT)/strcasecmp-bench-tcc-nelibc
	@$(OUT)/strcasecmp-bench-tcc-libc --exhaustive > $(OUT)/strcasecmp-exhaustive-tcc-libc.csv
	@$(OUT)/strcasecmp-bench-tcc-nelibc --exhaustive > $(OUT)/strcasecmp-exhaustive-tcc-nelibc.csv
	@cmp $(OUT)/strcasecmp-exhaustive-tcc-libc.csv $(OUT)/strcasecmp-exhaustive-tcc-nelibc.csv && echo '3,670,016 prefix-pattern byte cases matched (TinyCC/glibc)'
	@$(OUT)/strcasecmp-bench-tcc-libc --random > $(OUT)/strcasecmp-random-tcc-libc.csv
	@$(OUT)/strcasecmp-bench-tcc-nelibc --random > $(OUT)/strcasecmp-random-tcc-nelibc.csv
	@cmp $(OUT)/strcasecmp-random-tcc-libc.csv $(OUT)/strcasecmp-random-tcc-nelibc.csv && echo '100,000 randomized, page-edge, same-pointer, and overlap cases matched (TinyCC/glibc)'
	@$(OUT)/strcasecmp-bench-tcc-libc > $(OUT)/strcasecmp-shootout-tcc-libc.csv
	@$(OUT)/strcasecmp-bench-tcc-nelibc > $(OUT)/strcasecmp-shootout-tcc-nelibc.csv
	@{ cat $(OUT)/strcasecmp-shootout-tcc-libc.csv; tail -n +2 $(OUT)/strcasecmp-shootout-tcc-nelibc.csv; } > $(OUT)/strcasecmp-shootout-tcc.csv
	@cat $(OUT)/strcasecmp-shootout-tcc.csv

strcasecmp-sse2-fallback: strcasecmp-shootout-zig $(OUT)/memory-x86_64-sse2-baseline.o
	@$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc SSE2-only"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC tools/strcasecmp_bench.c $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o $(OUT)/string-strcasecmp-zig.o $(OUT)/memory-zig.o $(OUT)/memory-x86_64-sse2-baseline.o -o $(OUT)/strcasecmp-bench-zig-sse2-only
	@$(OUT)/strcasecmp-bench-zig-libc --exhaustive > $(OUT)/strcasecmp-exhaustive-zig-sse2-host.csv
	@$(OUT)/strcasecmp-bench-zig-sse2-only --exhaustive > $(OUT)/strcasecmp-exhaustive-zig-sse2-only.csv
	@cmp $(OUT)/strcasecmp-exhaustive-zig-sse2-host.csv $(OUT)/strcasecmp-exhaustive-zig-sse2-only.csv && echo 'SSE2-only fallback passed 3,670,016 prefix-pattern byte cases (Zig/glibc)'
	@$(OUT)/strcasecmp-bench-zig-libc --random > $(OUT)/strcasecmp-random-zig-sse2-host.csv
	@$(OUT)/strcasecmp-bench-zig-sse2-only --random > $(OUT)/strcasecmp-random-zig-sse2-only.csv
	@cmp $(OUT)/strcasecmp-random-zig-sse2-host.csv $(OUT)/strcasecmp-random-zig-sse2-only.csv && echo 'SSE2-only fallback passed 100,000 randomized/page-edge cases (Zig/glibc)'
	@if objdump -d $(OUT)/memory-x86_64-sse2-baseline.o | grep -Eq 'ymm[0-9]+'; then echo 'SSE2-only object contains YMM instructions'; exit 1; fi

strcasecmp-shootout-matrix: strcasecmp-shootout-zig strcasecmp-shootout-gcc strcasecmp-shootout-zig-musl strcasecmp-shootout-tcc strcasecmp-sse2-fallback
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/strcasecmp-shootout-zig.csv $(OUT)/strcasecmp-shootout-gcc.csv $(OUT)/strcasecmp-shootout-zig-musl.csv $(OUT)/strcasecmp-shootout-tcc.csv > $(OUT)/strcasecmp-shootout-matrix.csv
	@cat $(OUT)/strcasecmp-shootout-matrix.csv

strcasecmp-perf-matrix: strcasecmp-shootout-matrix
	@$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strcasecmp_perf.c -o $(OUT)/strcasecmp-perf-zig-libc
	@$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC tools/strcasecmp_perf.c $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o $(OUT)/string-strcasecmp-zig.o $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strcasecmp-perf-zig-nelibc
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strcasecmp_perf.c -o $(OUT)/strcasecmp-perf-gcc-libc
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC tools/strcasecmp_perf.c $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o $(OUT)/string-strcasecmp-gcc.o $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strcasecmp-perf-gcc-nelibc
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strcasecmp_perf.c -o $(OUT)/strcasecmp-perf-zig-musl-libc
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC tools/strcasecmp_perf.c $(OUT)/string-locale-zig-musl.o $(OUT)/string-locale-lock-zig-musl.o $(OUT)/string-strcasecmp-zig-musl.o $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strcasecmp-perf-zig-musl-nelibc
	@$(TCC) -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strcasecmp_perf.c -o $(OUT)/strcasecmp-perf-tcc-libc
	@$(TCC) -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' -DBENCH_NELIBC tools/strcasecmp_perf.c $(OUT)/string-locale-tcc.o $(OUT)/string-locale-lock-tcc.o $(OUT)/string-strcasecmp-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o -o $(OUT)/strcasecmp-perf-tcc-nelibc
	@for row in zig-libc zig-nelibc gcc-libc gcc-nelibc zig-musl-libc zig-musl-nelibc tcc-libc tcc-nelibc; do $(OUT)/strcasecmp-perf-$$row > $(OUT)/strcasecmp-perf-$$row.csv || exit $$?; done
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/strcasecmp-perf-zig-libc.csv $(OUT)/strcasecmp-perf-zig-nelibc.csv $(OUT)/strcasecmp-perf-gcc-libc.csv $(OUT)/strcasecmp-perf-gcc-nelibc.csv $(OUT)/strcasecmp-perf-zig-musl-libc.csv $(OUT)/strcasecmp-perf-zig-musl-nelibc.csv $(OUT)/strcasecmp-perf-tcc-libc.csv $(OUT)/strcasecmp-perf-tcc-nelibc.csv > $(OUT)/strcasecmp-perf-matrix.csv
	@cat $(OUT)/strcasecmp-perf-matrix.csv

strverscmp-shootout-zig: zig
	@$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/string-strverscmp-zig.o src/string.nelua
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strverscmp_bench.c -o $(OUT)/strverscmp-zig-libc
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/strverscmp_bench.c $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o $(OUT)/string-strverscmp-zig.o $(OUT)/memory-zig.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strverscmp-zig-nelibc
	@$(OUT)/strverscmp-zig-libc > $(OUT)/strverscmp-shootout-zig-libc.csv
	@$(OUT)/strverscmp-zig-nelibc > $(OUT)/strverscmp-shootout-zig-nelibc.csv
	@{ cat $(OUT)/strverscmp-shootout-zig-libc.csv; tail -n +2 $(OUT)/strverscmp-shootout-zig-nelibc.csv; } > $(OUT)/strverscmp-shootout-zig.csv
	@cat $(OUT)/strverscmp-shootout-zig.csv

strverscmp-shootout-gcc: gcc
	@$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -O2 -fno-builtin' -o $(OUT)/string-strverscmp-gcc.o src/string.nelua
	@gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strverscmp_bench.c -o $(OUT)/strverscmp-gcc-libc
	@gcc -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/strverscmp_bench.c $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o $(OUT)/string-strverscmp-gcc.o $(OUT)/memory-gcc.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strverscmp-gcc-nelibc
	@$(OUT)/strverscmp-gcc-libc > $(OUT)/strverscmp-shootout-gcc-libc.csv
	@$(OUT)/strverscmp-gcc-nelibc > $(OUT)/strverscmp-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/strverscmp-shootout-gcc-libc.csv; tail -n +2 $(OUT)/strverscmp-shootout-gcc-nelibc.csv; } > $(OUT)/strverscmp-shootout-gcc.csv
	@cat $(OUT)/strverscmp-shootout-gcc.csv

strverscmp-shootout-zig-musl: zig-musl
	@$(NELUA) $(MUSL_SIGNALS) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -O2 -fno-builtin' -o $(OUT)/string-strverscmp-zig-musl.o src/string.nelua
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strverscmp_bench.c -o $(OUT)/strverscmp-zig-musl-libc
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL -Wl,--wrap=free -Wl,--wrap=realloc -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/strverscmp_bench.c $(OUT)/string-locale-zig-musl.o $(OUT)/string-locale-lock-zig-musl.o $(OUT)/string-strverscmp-zig-musl.o $(OUT)/memory-zig-musl.o $(OUT)/memory-x86_64-simd.o -o $(OUT)/strverscmp-zig-musl-nelibc
	@$(OUT)/strverscmp-zig-musl-libc > $(OUT)/strverscmp-shootout-zig-musl-libc.csv
	@$(OUT)/strverscmp-zig-musl-nelibc > $(OUT)/strverscmp-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/strverscmp-shootout-zig-musl-libc.csv; tail -n +2 $(OUT)/strverscmp-shootout-zig-musl-nelibc.csv; } > $(OUT)/strverscmp-shootout-zig-musl.csv
	@cat $(OUT)/strverscmp-shootout-zig-musl.csv

strverscmp-shootout-tcc: tcc
	@$(NELUA) -B -r --cc '$(TCC)' --cflags='-O2 -fno-builtin' -o $(OUT)/string-strverscmp-tcc.o src/string.nelua
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/strverscmp_bench.c -o $(OUT)/strverscmp-tcc-libc
	@$(TCC) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/strverscmp_bench.c $(OUT)/string-locale-tcc.o $(OUT)/string-locale-lock-tcc.o $(OUT)/string-strverscmp-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o -o $(OUT)/strverscmp-tcc-nelibc
	@$(OUT)/strverscmp-tcc-libc > $(OUT)/strverscmp-shootout-tcc-libc.csv
	@$(OUT)/strverscmp-tcc-nelibc > $(OUT)/strverscmp-shootout-tcc-nelibc.csv
	@{ cat $(OUT)/strverscmp-shootout-tcc-libc.csv; tail -n +2 $(OUT)/strverscmp-shootout-tcc-nelibc.csv; } > $(OUT)/strverscmp-shootout-tcc.csv
	@cat $(OUT)/strverscmp-shootout-tcc.csv

strverscmp-shootout-matrix: strverscmp-shootout-zig strverscmp-shootout-gcc strverscmp-shootout-zig-musl strverscmp-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/strverscmp-shootout-zig.csv $(OUT)/strverscmp-shootout-gcc.csv $(OUT)/strverscmp-shootout-zig-musl.csv $(OUT)/strverscmp-shootout-tcc.csv > $(OUT)/strverscmp-shootout-matrix.csv
	@cat $(OUT)/strverscmp-shootout-matrix.csv

sysconf-shootout-zig: $(OUT)/libnelibc-zig.a
	@$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/sysconf_bench.c -o $(OUT)/sysconf-host-zig
	@$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/sysconf_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/sysconf-nelibc-zig
	@$(OUT)/sysconf-host-zig > $(OUT)/sysconf-shootout-zig-host.csv
	@$(OUT)/sysconf-nelibc-zig > $(OUT)/sysconf-shootout-zig-nelibc.csv
	@{ cat $(OUT)/sysconf-shootout-zig-host.csv; tail -n +2 $(OUT)/sysconf-shootout-zig-nelibc.csv; } > $(OUT)/sysconf-shootout-zig.csv
	@cat $(OUT)/sysconf-shootout-zig.csv

sysconf-shootout-gcc: $(OUT)/libnelibc-gcc.a
	@gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/sysconf_bench.c -o $(OUT)/sysconf-host-gcc
	@gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/sysconf_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/sysconf-nelibc-gcc
	@$(OUT)/sysconf-host-gcc > $(OUT)/sysconf-shootout-gcc-host.csv
	@$(OUT)/sysconf-nelibc-gcc > $(OUT)/sysconf-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/sysconf-shootout-gcc-host.csv; tail -n +2 $(OUT)/sysconf-shootout-gcc-nelibc.csv; } > $(OUT)/sysconf-shootout-gcc.csv
	@cat $(OUT)/sysconf-shootout-gcc.csv

sysconf-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/sysconf_bench.c -o $(OUT)/sysconf-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/sysconf_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/sysconf-nelibc-zig-musl
	@$(OUT)/sysconf-host-zig-musl > $(OUT)/sysconf-shootout-zig-musl-host.csv
	@$(OUT)/sysconf-nelibc-zig-musl > $(OUT)/sysconf-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/sysconf-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/sysconf-shootout-zig-musl-nelibc.csv; } > $(OUT)/sysconf-shootout-zig-musl.csv
	@cat $(OUT)/sysconf-shootout-zig-musl.csv

sysconf-shootout-tcc: $(OUT)/libnelibc-tcc.a
	@$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/sysconf_bench.c -o $(OUT)/sysconf-host-tcc
	@$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/sysconf_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/sysconf-nelibc-tcc
	@$(OUT)/sysconf-host-tcc > $(OUT)/sysconf-shootout-tcc-host.csv
	@$(OUT)/sysconf-nelibc-tcc > $(OUT)/sysconf-shootout-tcc-nelibc.csv
	@{ cat $(OUT)/sysconf-shootout-tcc-host.csv; tail -n +2 $(OUT)/sysconf-shootout-tcc-nelibc.csv; } > $(OUT)/sysconf-shootout-tcc.csv
	@cat $(OUT)/sysconf-shootout-tcc.csv

sysconf-shootout-matrix: sysconf-shootout-zig sysconf-shootout-gcc sysconf-shootout-zig-musl sysconf-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/sysconf-shootout-zig.csv $(OUT)/sysconf-shootout-gcc.csv $(OUT)/sysconf-shootout-zig-musl.csv $(OUT)/sysconf-shootout-tcc.csv > $(OUT)/sysconf-shootout-matrix.csv
	@cat $(OUT)/sysconf-shootout-matrix.csv

confstr-shootout-zig: $(OUT)/libnelibc-zig.a
	@$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/confstr_bench.c -o $(OUT)/confstr-host-zig
	@$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/confstr_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/confstr-nelibc-zig
	@$(OUT)/confstr-host-zig > $(OUT)/confstr-shootout-zig-host.csv
	@$(OUT)/confstr-nelibc-zig > $(OUT)/confstr-shootout-zig-nelibc.csv
	@{ cat $(OUT)/confstr-shootout-zig-host.csv; tail -n +2 $(OUT)/confstr-shootout-zig-nelibc.csv; } > $(OUT)/confstr-shootout-zig.csv
	@cat $(OUT)/confstr-shootout-zig.csv

confstr-shootout-gcc: $(OUT)/libnelibc-gcc.a
	@gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/confstr_bench.c -o $(OUT)/confstr-host-gcc
	@gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/confstr_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/confstr-nelibc-gcc
	@$(OUT)/confstr-host-gcc > $(OUT)/confstr-shootout-gcc-host.csv
	@$(OUT)/confstr-nelibc-gcc > $(OUT)/confstr-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/confstr-shootout-gcc-host.csv; tail -n +2 $(OUT)/confstr-shootout-gcc-nelibc.csv; } > $(OUT)/confstr-shootout-gcc.csv
	@cat $(OUT)/confstr-shootout-gcc.csv

confstr-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/confstr_bench.c -o $(OUT)/confstr-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/confstr_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/confstr-nelibc-zig-musl
	@$(OUT)/confstr-host-zig-musl > $(OUT)/confstr-shootout-zig-musl-host.csv
	@$(OUT)/confstr-nelibc-zig-musl > $(OUT)/confstr-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/confstr-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/confstr-shootout-zig-musl-nelibc.csv; } > $(OUT)/confstr-shootout-zig-musl.csv
	@cat $(OUT)/confstr-shootout-zig-musl.csv

confstr-shootout-tcc: $(OUT)/libnelibc-tcc.a
	@$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/confstr_bench.c -o $(OUT)/confstr-host-tcc
	@$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/confstr_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/confstr-nelibc-tcc
	@$(OUT)/confstr-host-tcc > $(OUT)/confstr-shootout-tcc-host.csv
	@$(OUT)/confstr-nelibc-tcc > $(OUT)/confstr-shootout-tcc-nelibc.csv
	@{ cat $(OUT)/confstr-shootout-tcc-host.csv; tail -n +2 $(OUT)/confstr-shootout-tcc-nelibc.csv; } > $(OUT)/confstr-shootout-tcc.csv
	@cat $(OUT)/confstr-shootout-tcc.csv

confstr-shootout-matrix: confstr-shootout-zig confstr-shootout-gcc confstr-shootout-zig-musl confstr-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/confstr-shootout-zig.csv $(OUT)/confstr-shootout-gcc.csv $(OUT)/confstr-shootout-zig-musl.csv $(OUT)/confstr-shootout-tcc.csv > $(OUT)/confstr-shootout-matrix.csv
	@cat $(OUT)/confstr-shootout-matrix.csv

pathconf-shootout-zig: $(OUT)/libnelibc-zig.a
	@$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/pathconf_bench.c -o $(OUT)/pathconf-host-zig
	@$(ZIG) cc $(ZIGFLAGS) -O2 -fno-builtin -DBENCH_NELIBC -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/pathconf_bench.c $(OUT)/libnelibc-zig.a -o $(OUT)/pathconf-nelibc-zig
	@sh tools/pathconf_shootout.sh $(OUT)/pathconf-host-zig $(OUT)/pathconf-nelibc-zig $(OUT)/pathconf-shootout-zig $(PATHCONF_PATHS)

pathconf-shootout-gcc: $(OUT)/libnelibc-gcc.a
	@gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/pathconf_bench.c -o $(OUT)/pathconf-host-gcc
	@gcc -O2 -fno-builtin -DBENCH_NELIBC -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/pathconf_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/pathconf-nelibc-gcc
	@sh tools/pathconf_shootout.sh $(OUT)/pathconf-host-gcc $(OUT)/pathconf-nelibc-gcc $(OUT)/pathconf-shootout-gcc $(PATHCONF_PATHS)

pathconf-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/pathconf_bench.c -o $(OUT)/pathconf-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_NELIBC -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/pathconf_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/pathconf-nelibc-zig-musl
	@sh tools/pathconf_shootout.sh $(OUT)/pathconf-host-zig-musl $(OUT)/pathconf-nelibc-zig-musl $(OUT)/pathconf-shootout-zig-musl $(PATHCONF_PATHS)

pathconf-shootout-tcc: $(OUT)/libnelibc-tcc.a
	@$(TCC) -O2 -fno-builtin -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/pathconf_bench.c -o $(OUT)/pathconf-host-tcc
	@$(TCC) -O2 -fno-builtin -DBENCH_NELIBC -DBENCH_COMPILER='"TinyCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/pathconf_bench.c $(OUT)/libnelibc-tcc.a -o $(OUT)/pathconf-nelibc-tcc
	@sh tools/pathconf_shootout.sh $(OUT)/pathconf-host-tcc $(OUT)/pathconf-nelibc-tcc $(OUT)/pathconf-shootout-tcc $(PATHCONF_PATHS)

pathconf-shootout-matrix: pathconf-shootout-zig pathconf-shootout-gcc pathconf-shootout-zig-musl pathconf-shootout-tcc
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/pathconf-shootout-zig.csv $(OUT)/pathconf-shootout-gcc.csv $(OUT)/pathconf-shootout-zig-musl.csv $(OUT)/pathconf-shootout-tcc.csv > $(OUT)/pathconf-shootout-matrix.csv
	@cat $(OUT)/pathconf-shootout-matrix.csv


.PHONY: strcasecmp-shootout-zig strcasecmp-shootout-gcc strcasecmp-shootout-zig-musl strcasecmp-shootout-tcc strcasecmp-shootout-matrix strcasecmp-sse2-fallback strcasecmp-perf-matrix strverscmp-shootout-zig strverscmp-shootout-gcc strverscmp-shootout-zig-musl strverscmp-shootout-tcc strverscmp-shootout-matrix sysconf-shootout-zig sysconf-shootout-gcc sysconf-shootout-zig-musl sysconf-shootout-tcc sysconf-shootout-matrix confstr-shootout-zig confstr-shootout-gcc confstr-shootout-zig-musl confstr-shootout-tcc confstr-shootout-matrix pathconf-shootout-zig pathconf-shootout-gcc pathconf-shootout-zig-musl pathconf-shootout-tcc pathconf-shootout-matrix

inet-legacy-shootout-gcc: $(OUT)/libnelibc-gcc.a tools/inet_legacy_bench.c
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/inet_legacy_bench.c -o $(OUT)/inet-legacy-host-gcc
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/inet_legacy_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/inet-legacy-nelibc-gcc
	@$(OUT)/inet-legacy-host-gcc > $(OUT)/inet-legacy-shootout-gcc-host.csv
	@$(OUT)/inet-legacy-nelibc-gcc > $(OUT)/inet-legacy-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/inet-legacy-shootout-gcc-host.csv; tail -n +2 $(OUT)/inet-legacy-shootout-gcc-nelibc.csv; } > $(OUT)/inet-legacy-shootout-gcc.csv

inet-legacy-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/inet_legacy_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/inet_legacy_bench.c -o $(OUT)/inet-legacy-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/inet_legacy_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/inet-legacy-nelibc-zig-musl
	@$(OUT)/inet-legacy-host-zig-musl > $(OUT)/inet-legacy-shootout-zig-musl-host.csv
	@$(OUT)/inet-legacy-nelibc-zig-musl > $(OUT)/inet-legacy-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/inet-legacy-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/inet-legacy-shootout-zig-musl-nelibc.csv; } > $(OUT)/inet-legacy-shootout-zig-musl.csv

inet-legacy-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/inet_legacy_bench.c
	@gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/inet_legacy_bench.c -o $(OUT)/inet-legacy-standalone-gcc
	@$(OUT)/inet-legacy-standalone-gcc > $(OUT)/inet-legacy-shootout-standalone-gcc.csv

inet-legacy-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/inet_legacy_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/inet_legacy_bench.c -o $(OUT)/inet-legacy-standalone-zig
	@$(OUT)/inet-legacy-standalone-zig > $(OUT)/inet-legacy-shootout-standalone-zig.csv

inet-legacy-shootout-matrix: inet-legacy-shootout-gcc inet-legacy-shootout-zig-musl inet-legacy-shootout-standalone-gcc inet-legacy-shootout-standalone-zig
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/inet-legacy-shootout-gcc.csv $(OUT)/inet-legacy-shootout-zig-musl.csv $(OUT)/inet-legacy-shootout-standalone-gcc.csv $(OUT)/inet-legacy-shootout-standalone-zig.csv > $(OUT)/inet-legacy-shootout-matrix.csv
	@cat $(OUT)/inet-legacy-shootout-matrix.csv

.PHONY: inet-legacy-shootout-gcc inet-legacy-shootout-zig-musl inet-legacy-shootout-standalone-gcc inet-legacy-shootout-standalone-zig inet-legacy-shootout-matrix

resource-shootout-gcc: tools/resource_bench.c | $(OUT)
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/resource_bench.c -o $(OUT)/resource-host-gcc
	@$(OUT)/resource-host-gcc > $(OUT)/resource-shootout-gcc.csv

resource-shootout-zig-musl: tools/resource_bench.c | $(OUT)
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/resource_bench.c -o $(OUT)/resource-host-zig-musl
	@$(OUT)/resource-host-zig-musl > $(OUT)/resource-shootout-zig-musl.csv

resource-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/resource_bench.c
	@gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/resource_bench.c -o $(OUT)/resource-standalone-gcc
	@$(OUT)/resource-standalone-gcc > $(OUT)/resource-shootout-standalone-gcc.csv

resource-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/resource_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/resource_bench.c -o $(OUT)/resource-standalone-zig
	@$(OUT)/resource-standalone-zig > $(OUT)/resource-shootout-standalone-zig.csv

resource-shootout-matrix: resource-shootout-gcc resource-shootout-zig-musl resource-shootout-standalone-gcc resource-shootout-standalone-zig
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/resource-shootout-gcc.csv $(OUT)/resource-shootout-zig-musl.csv $(OUT)/resource-shootout-standalone-gcc.csv $(OUT)/resource-shootout-standalone-zig.csv > $(OUT)/resource-shootout-matrix.csv
	@cat $(OUT)/resource-shootout-matrix.csv

.PHONY: resource-shootout-gcc resource-shootout-zig-musl resource-shootout-standalone-gcc resource-shootout-standalone-zig resource-shootout-matrix

access-lock-shootout-gcc: $(OUT)/libnelibc-gcc.a tools/access_lock_bench.c
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/access_lock_bench.c -o $(OUT)/access-lock-host-gcc
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/access_lock_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/access-lock-nelibc-gcc
	@$(OUT)/access-lock-host-gcc > $(OUT)/access-lock-shootout-gcc-host.csv
	@$(OUT)/access-lock-nelibc-gcc > $(OUT)/access-lock-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/access-lock-shootout-gcc-host.csv; tail -n +2 $(OUT)/access-lock-shootout-gcc-nelibc.csv; } > $(OUT)/access-lock-shootout-gcc.csv

access-lock-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/access_lock_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/access_lock_bench.c -o $(OUT)/access-lock-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/access_lock_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/access-lock-nelibc-zig-musl
	@$(OUT)/access-lock-host-zig-musl > $(OUT)/access-lock-shootout-zig-musl-host.csv
	@$(OUT)/access-lock-nelibc-zig-musl > $(OUT)/access-lock-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/access-lock-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/access-lock-shootout-zig-musl-nelibc.csv; } > $(OUT)/access-lock-shootout-zig-musl.csv

access-lock-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/access_lock_bench.c
	@gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/access_lock_bench.c -o $(OUT)/access-lock-standalone-gcc
	@$(OUT)/access-lock-standalone-gcc > $(OUT)/access-lock-shootout-standalone-gcc.csv

access-lock-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/access_lock_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/access_lock_bench.c -o $(OUT)/access-lock-standalone-zig
	@$(OUT)/access-lock-standalone-zig > $(OUT)/access-lock-shootout-standalone-zig.csv

access-lock-shootout-matrix: access-lock-shootout-gcc access-lock-shootout-zig-musl access-lock-shootout-standalone-gcc access-lock-shootout-standalone-zig
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/access-lock-shootout-gcc.csv $(OUT)/access-lock-shootout-zig-musl.csv $(OUT)/access-lock-shootout-standalone-gcc.csv $(OUT)/access-lock-shootout-standalone-zig.csv > $(OUT)/access-lock-shootout-matrix.csv
	@cat $(OUT)/access-lock-shootout-matrix.csv

.PHONY: access-lock-shootout-gcc access-lock-shootout-zig-musl access-lock-shootout-standalone-gcc access-lock-shootout-standalone-zig access-lock-shootout-matrix

radix64-shootout-gcc: $(OUT)/libnelibc-gcc.a tools/radix64_bench.c
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/radix64_bench.c -o $(OUT)/radix64-host-gcc
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/radix64_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/radix64-nelibc-gcc
	@$(OUT)/radix64-host-gcc > $(OUT)/radix64-shootout-gcc-host.csv
	@$(OUT)/radix64-nelibc-gcc > $(OUT)/radix64-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/radix64-shootout-gcc-host.csv; tail -n +2 $(OUT)/radix64-shootout-gcc-nelibc.csv; } > $(OUT)/radix64-shootout-gcc.csv

radix64-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/radix64_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/radix64_bench.c -o $(OUT)/radix64-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/radix64_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/radix64-nelibc-zig-musl
	@$(OUT)/radix64-host-zig-musl > $(OUT)/radix64-shootout-zig-musl-host.csv
	@$(OUT)/radix64-nelibc-zig-musl > $(OUT)/radix64-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/radix64-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/radix64-shootout-zig-musl-nelibc.csv; } > $(OUT)/radix64-shootout-zig-musl.csv

radix64-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/radix64_bench.c
	@gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/radix64_bench.c -o $(OUT)/radix64-standalone-gcc
	@$(OUT)/radix64-standalone-gcc > $(OUT)/radix64-shootout-standalone-gcc.csv

radix64-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/radix64_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/radix64_bench.c -o $(OUT)/radix64-standalone-zig
	@$(OUT)/radix64-standalone-zig > $(OUT)/radix64-shootout-standalone-zig.csv

radix64-shootout-matrix: radix64-shootout-gcc radix64-shootout-zig-musl radix64-shootout-standalone-gcc radix64-shootout-standalone-zig
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/radix64-shootout-gcc.csv $(OUT)/radix64-shootout-zig-musl.csv $(OUT)/radix64-shootout-standalone-gcc.csv $(OUT)/radix64-shootout-standalone-zig.csv > $(OUT)/radix64-shootout-matrix.csv
	@cat $(OUT)/radix64-shootout-matrix.csv

.PHONY: radix64-shootout-gcc radix64-shootout-zig-musl radix64-shootout-standalone-gcc radix64-shootout-standalone-zig radix64-shootout-matrix

priority-limit-shootout-gcc: $(OUT)/libnelibc-gcc.a tools/priority_limit_bench.c
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/priority_limit_bench.c -o $(OUT)/priority-limit-host-gcc
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/priority_limit_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/priority-limit-nelibc-gcc
	@$(OUT)/priority-limit-host-gcc > $(OUT)/priority-limit-shootout-gcc-host.csv
	@$(OUT)/priority-limit-nelibc-gcc > $(OUT)/priority-limit-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/priority-limit-shootout-gcc-host.csv; tail -n +2 $(OUT)/priority-limit-shootout-gcc-nelibc.csv; } > $(OUT)/priority-limit-shootout-gcc.csv

priority-limit-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/priority_limit_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/priority_limit_bench.c -o $(OUT)/priority-limit-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/priority_limit_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/priority-limit-nelibc-zig-musl
	@$(OUT)/priority-limit-host-zig-musl > $(OUT)/priority-limit-shootout-zig-musl-host.csv
	@$(OUT)/priority-limit-nelibc-zig-musl > $(OUT)/priority-limit-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/priority-limit-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/priority-limit-shootout-zig-musl-nelibc.csv; } > $(OUT)/priority-limit-shootout-zig-musl.csv

priority-limit-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/priority_limit_bench.c
	@gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/priority_limit_bench.c -o $(OUT)/priority-limit-standalone-gcc
	@$(OUT)/priority-limit-standalone-gcc > $(OUT)/priority-limit-shootout-standalone-gcc.csv

priority-limit-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/priority_limit_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/priority_limit_bench.c -o $(OUT)/priority-limit-standalone-zig
	@$(OUT)/priority-limit-standalone-zig > $(OUT)/priority-limit-shootout-standalone-zig.csv

priority-limit-shootout-matrix: priority-limit-shootout-gcc priority-limit-shootout-zig-musl priority-limit-shootout-standalone-gcc priority-limit-shootout-standalone-zig
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/priority-limit-shootout-gcc.csv $(OUT)/priority-limit-shootout-zig-musl.csv $(OUT)/priority-limit-shootout-standalone-gcc.csv $(OUT)/priority-limit-shootout-standalone-zig.csv > $(OUT)/priority-limit-shootout-matrix.csv
	@cat $(OUT)/priority-limit-shootout-matrix.csv

.PHONY: priority-limit-shootout-gcc priority-limit-shootout-zig-musl priority-limit-shootout-standalone-gcc priority-limit-shootout-standalone-zig priority-limit-shootout-matrix

process-lock-shootout-gcc: $(OUT)/libnelibc-gcc.a tools/process_lock_bench.c
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/process_lock_bench.c -o $(OUT)/process-lock-host-gcc
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/process_lock_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/process-lock-nelibc-gcc
	@$(OUT)/process-lock-host-gcc > $(OUT)/process-lock-shootout-gcc-host.csv
	@$(OUT)/process-lock-nelibc-gcc > $(OUT)/process-lock-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/process-lock-shootout-gcc-host.csv; tail -n +2 $(OUT)/process-lock-shootout-gcc-nelibc.csv; } > $(OUT)/process-lock-shootout-gcc.csv

process-lock-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/process_lock_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/process_lock_bench.c -o $(OUT)/process-lock-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/process_lock_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/process-lock-nelibc-zig-musl
	@$(OUT)/process-lock-host-zig-musl > $(OUT)/process-lock-shootout-zig-musl-host.csv
	@$(OUT)/process-lock-nelibc-zig-musl > $(OUT)/process-lock-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/process-lock-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/process-lock-shootout-zig-musl-nelibc.csv; } > $(OUT)/process-lock-shootout-zig-musl.csv

process-lock-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/process_lock_bench.c
	@gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/process_lock_bench.c -o $(OUT)/process-lock-standalone-gcc
	@$(OUT)/process-lock-standalone-gcc > $(OUT)/process-lock-shootout-standalone-gcc.csv

process-lock-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/process_lock_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/process_lock_bench.c -o $(OUT)/process-lock-standalone-zig
	@$(OUT)/process-lock-standalone-zig > $(OUT)/process-lock-shootout-standalone-zig.csv

process-lock-shootout-matrix: process-lock-shootout-gcc process-lock-shootout-zig-musl process-lock-shootout-standalone-gcc process-lock-shootout-standalone-zig
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/process-lock-shootout-gcc.csv $(OUT)/process-lock-shootout-zig-musl.csv $(OUT)/process-lock-shootout-standalone-gcc.csv $(OUT)/process-lock-shootout-standalone-zig.csv > $(OUT)/process-lock-shootout-matrix.csv
	@cat $(OUT)/process-lock-shootout-matrix.csv

.PHONY: process-lock-shootout-gcc process-lock-shootout-zig-musl process-lock-shootout-standalone-gcc process-lock-shootout-standalone-zig process-lock-shootout-matrix

io-barrier-shootout-gcc: $(OUT)/libnelibc-gcc.a tools/io_barrier_bench.c
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_HOST -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/io_barrier_bench.c -o $(OUT)/io-barrier-host-gcc
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/io_barrier_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/io-barrier-nelibc-gcc
	@$(OUT)/io-barrier-host-gcc > $(OUT)/io-barrier-shootout-gcc-host.csv
	@$(OUT)/io-barrier-nelibc-gcc > $(OUT)/io-barrier-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/io-barrier-shootout-gcc-host.csv; tail -n +2 $(OUT)/io-barrier-shootout-gcc-nelibc.csv; } > $(OUT)/io-barrier-shootout-gcc.csv

io-barrier-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/io_barrier_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude -DBENCH_HOST -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/io_barrier_bench.c -o $(OUT)/io-barrier-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/io_barrier_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/io-barrier-nelibc-zig-musl
	@$(OUT)/io-barrier-host-zig-musl > $(OUT)/io-barrier-shootout-zig-musl-host.csv
	@$(OUT)/io-barrier-nelibc-zig-musl > $(OUT)/io-barrier-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/io-barrier-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/io-barrier-shootout-zig-musl-nelibc.csv; } > $(OUT)/io-barrier-shootout-zig-musl.csv

io-barrier-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/io_barrier_bench.c
	@gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/io_barrier_bench.c -o $(OUT)/io-barrier-standalone-gcc
	@$(OUT)/io-barrier-standalone-gcc > $(OUT)/io-barrier-shootout-standalone-gcc.csv

io-barrier-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/io_barrier_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/io_barrier_bench.c -o $(OUT)/io-barrier-standalone-zig
	@$(OUT)/io-barrier-standalone-zig > $(OUT)/io-barrier-shootout-standalone-zig.csv

io-barrier-shootout-matrix: io-barrier-shootout-gcc io-barrier-shootout-zig-musl io-barrier-shootout-standalone-gcc io-barrier-shootout-standalone-zig
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/io-barrier-shootout-gcc.csv $(OUT)/io-barrier-shootout-zig-musl.csv $(OUT)/io-barrier-shootout-standalone-gcc.csv $(OUT)/io-barrier-shootout-standalone-zig.csv > $(OUT)/io-barrier-shootout-matrix.csv
	@cat $(OUT)/io-barrier-shootout-matrix.csv

.PHONY: io-barrier-shootout-gcc io-barrier-shootout-zig-musl io-barrier-shootout-standalone-gcc io-barrier-shootout-standalone-zig io-barrier-shootout-matrix

tty-window-shootout-gcc: $(OUT)/libnelibc-gcc.a tools/tty_window_bench.c tools/tty_window_compare.c
	@gcc -O2 -fno-builtin tools/tty_window_compare.c -o $(OUT)/tty-window-compare-host-gcc
	@gcc -O2 -fno-builtin -Iinclude -DNELIBC_WINDOW_API tools/tty_window_compare.c $(OUT)/libnelibc-gcc.a -o $(OUT)/tty-window-compare-nelibc-gcc
	@$(OUT)/tty-window-compare-host-gcc > $(OUT)/tty-window-compare-host-gcc.csv
	@$(OUT)/tty-window-compare-nelibc-gcc > $(OUT)/tty-window-compare-nelibc-gcc.csv
	@diff -u $(OUT)/tty-window-compare-host-gcc.csv $(OUT)/tty-window-compare-nelibc-gcc.csv
	@gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/tty_window_bench.c -o $(OUT)/tty-window-host-gcc
	@gcc -O2 -fno-builtin -Iinclude -DNELIBC_WINDOW_API -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/tty_window_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/tty-window-nelibc-gcc
	@$(OUT)/tty-window-host-gcc > $(OUT)/tty-window-shootout-gcc-host.csv
	@$(OUT)/tty-window-nelibc-gcc > $(OUT)/tty-window-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/tty-window-shootout-gcc-host.csv; tail -n +2 $(OUT)/tty-window-shootout-gcc-nelibc.csv; } > $(OUT)/tty-window-shootout-gcc.csv

tty-window-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/tty_window_bench.c tools/tty_window_compare.c
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/tty_window_compare.c -o $(OUT)/tty-window-compare-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) -DNELIBC_WINDOW_API tools/tty_window_compare.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/tty-window-compare-nelibc-zig-musl
	@$(OUT)/tty-window-compare-host-zig-musl > $(OUT)/tty-window-compare-host-zig-musl.csv
	@$(OUT)/tty-window-compare-nelibc-zig-musl > $(OUT)/tty-window-compare-nelibc-zig-musl.csv
	@diff -u $(OUT)/tty-window-compare-host-zig-musl.csv $(OUT)/tty-window-compare-nelibc-zig-musl.csv
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/tty_window_bench.c -o $(OUT)/tty-window-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) -DNELIBC_WINDOW_API -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/tty_window_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/tty-window-nelibc-zig-musl
	@$(OUT)/tty-window-host-zig-musl > $(OUT)/tty-window-shootout-zig-musl-host.csv
	@$(OUT)/tty-window-nelibc-zig-musl > $(OUT)/tty-window-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/tty-window-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/tty-window-shootout-zig-musl-nelibc.csv; } > $(OUT)/tty-window-shootout-zig-musl.csv

tty-window-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/tty_window_bench.c tools/tty_window_compare.c tty-window-shootout-gcc
	@gcc -O2 -DNELIBC_STANDALONE -DNELIBC_WINDOW_API -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/tty_window_compare.c -o $(OUT)/tty-window-compare-standalone-gcc
	@$(OUT)/tty-window-compare-standalone-gcc > $(OUT)/tty-window-compare-standalone-gcc.csv
	@diff -u $(OUT)/tty-window-compare-host-gcc.csv $(OUT)/tty-window-compare-standalone-gcc.csv
	@gcc -O2 -DNELIBC_STANDALONE -DNELIBC_WINDOW_API -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/tty_window_bench.c -o $(OUT)/tty-window-standalone-gcc
	@$(OUT)/tty-window-standalone-gcc > $(OUT)/tty-window-shootout-standalone-gcc.csv

tty-window-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/tty_window_bench.c tools/tty_window_compare.c tty-window-shootout-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -DNELIBC_WINDOW_API -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/tty_window_compare.c -o $(OUT)/tty-window-compare-standalone-zig
	@$(OUT)/tty-window-compare-standalone-zig > $(OUT)/tty-window-compare-standalone-zig.csv
	@diff -u $(OUT)/tty-window-compare-host-zig-musl.csv $(OUT)/tty-window-compare-standalone-zig.csv
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -DNELIBC_WINDOW_API -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/tty_window_bench.c -o $(OUT)/tty-window-standalone-zig
	@$(OUT)/tty-window-standalone-zig > $(OUT)/tty-window-shootout-standalone-zig.csv

tty-window-shootout-matrix: tty-window-shootout-gcc tty-window-shootout-zig-musl tty-window-shootout-standalone-gcc tty-window-shootout-standalone-zig
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/tty-window-shootout-gcc.csv $(OUT)/tty-window-shootout-zig-musl.csv $(OUT)/tty-window-shootout-standalone-gcc.csv $(OUT)/tty-window-shootout-standalone-zig.csv > $(OUT)/tty-window-shootout-matrix.csv
	@cat $(OUT)/tty-window-shootout-matrix.csv

.PHONY: tty-window-shootout-gcc tty-window-shootout-zig-musl tty-window-shootout-standalone-gcc tty-window-shootout-standalone-zig tty-window-shootout-matrix

termios-helper-shootout-gcc: $(OUT)/libnelibc-gcc.a tools/termios_helpers_bench.c tools/termios_helpers_compare.c
	@gcc -O2 -fno-builtin tools/termios_helpers_compare.c -o $(OUT)/termios-helper-compare-host-gcc
	@gcc -O2 -fno-builtin -Iinclude tools/termios_helpers_compare.c $(OUT)/libnelibc-gcc.a -o $(OUT)/termios-helper-compare-nelibc-gcc
	@$(OUT)/termios-helper-compare-host-gcc > $(OUT)/termios-helper-compare-host-gcc.csv
	@$(OUT)/termios-helper-compare-nelibc-gcc > $(OUT)/termios-helper-compare-nelibc-gcc.csv
	@diff -u $(OUT)/termios-helper-compare-host-gcc.csv $(OUT)/termios-helper-compare-nelibc-gcc.csv
	@gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/termios_helpers_bench.c -o $(OUT)/termios-helper-host-gcc
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/termios_helpers_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/termios-helper-nelibc-gcc
	@$(OUT)/termios-helper-host-gcc > $(OUT)/termios-helper-shootout-gcc-host.csv
	@$(OUT)/termios-helper-nelibc-gcc > $(OUT)/termios-helper-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/termios-helper-shootout-gcc-host.csv; tail -n +2 $(OUT)/termios-helper-shootout-gcc-nelibc.csv; } > $(OUT)/termios-helper-shootout-gcc.csv

termios-helper-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/termios_helpers_bench.c tools/termios_helpers_compare.c
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/termios_helpers_compare.c -o $(OUT)/termios-helper-compare-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/termios_helpers_compare.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/termios-helper-compare-nelibc-zig-musl
	@$(OUT)/termios-helper-compare-host-zig-musl > $(OUT)/termios-helper-compare-host-zig-musl.csv
	@$(OUT)/termios-helper-compare-nelibc-zig-musl > $(OUT)/termios-helper-compare-nelibc-zig-musl.csv
	@diff -u $(OUT)/termios-helper-compare-host-zig-musl.csv $(OUT)/termios-helper-compare-nelibc-zig-musl.csv
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/termios_helpers_bench.c -o $(OUT)/termios-helper-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/termios_helpers_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/termios-helper-nelibc-zig-musl
	@$(OUT)/termios-helper-host-zig-musl > $(OUT)/termios-helper-shootout-zig-musl-host.csv
	@$(OUT)/termios-helper-nelibc-zig-musl > $(OUT)/termios-helper-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/termios-helper-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/termios-helper-shootout-zig-musl-nelibc.csv; } > $(OUT)/termios-helper-shootout-zig-musl.csv

termios-helper-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/termios_helpers_bench.c
	@gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/termios_helpers_bench.c -o $(OUT)/termios-helper-standalone-gcc
	@$(OUT)/termios-helper-standalone-gcc > $(OUT)/termios-helper-shootout-standalone-gcc.csv

termios-helper-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/termios_helpers_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/termios_helpers_bench.c -o $(OUT)/termios-helper-standalone-zig
	@$(OUT)/termios-helper-standalone-zig > $(OUT)/termios-helper-shootout-standalone-zig.csv

termios-helper-shootout-matrix: termios-helper-shootout-gcc termios-helper-shootout-zig-musl termios-helper-shootout-standalone-gcc termios-helper-shootout-standalone-zig
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/termios-helper-shootout-gcc.csv $(OUT)/termios-helper-shootout-zig-musl.csv $(OUT)/termios-helper-shootout-standalone-gcc.csv $(OUT)/termios-helper-shootout-standalone-zig.csv > $(OUT)/termios-helper-shootout-matrix.csv
	@cat $(OUT)/termios-helper-shootout-matrix.csv

.PHONY: termios-helper-shootout-gcc termios-helper-shootout-zig-musl termios-helper-shootout-standalone-gcc termios-helper-shootout-standalone-zig termios-helper-shootout-matrix

path-stat-shootout-gcc: $(OUT)/libnelibc-gcc.a tools/path_stat_bench.c
	@gcc -O2 -fno-builtin -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/path_stat_bench.c -o $(OUT)/path-stat-host-gcc
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/path_stat_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/path-stat-nelibc-gcc
	@$(OUT)/path-stat-host-gcc > $(OUT)/path-stat-shootout-gcc-host.csv
	@$(OUT)/path-stat-nelibc-gcc > $(OUT)/path-stat-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/path-stat-shootout-gcc-host.csv; tail -n +2 $(OUT)/path-stat-shootout-gcc-nelibc.csv; } > $(OUT)/path-stat-shootout-gcc.csv

path-stat-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/path_stat_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/path_stat_bench.c -o $(OUT)/path-stat-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/path_stat_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/path-stat-nelibc-zig-musl
	@$(OUT)/path-stat-host-zig-musl > $(OUT)/path-stat-shootout-zig-musl-host.csv
	@$(OUT)/path-stat-nelibc-zig-musl > $(OUT)/path-stat-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/path-stat-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/path-stat-shootout-zig-musl-nelibc.csv; } > $(OUT)/path-stat-shootout-zig-musl.csv

path-stat-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/path_stat_bench.c
	@gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/path_stat_bench.c -o $(OUT)/path-stat-standalone-gcc
	@$(OUT)/path-stat-standalone-gcc > $(OUT)/path-stat-shootout-standalone-gcc.csv

path-stat-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/path_stat_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/path_stat_bench.c -o $(OUT)/path-stat-standalone-zig
	@$(OUT)/path-stat-standalone-zig > $(OUT)/path-stat-shootout-standalone-zig.csv

path-stat-compare-gcc: $(OUT)/libnelibc-gcc.a tools/path_stat_compare.c tools/path_stat_compare.py
	@gcc -O2 -fno-builtin tools/path_stat_compare.c -o $(OUT)/path-stat-compare-host-gcc
	@gcc -O2 -fno-builtin -Iinclude tools/path_stat_compare.c $(OUT)/libnelibc-gcc.a -o $(OUT)/path-stat-compare-nelibc-gcc
	@$(OUT)/path-stat-compare-host-gcc > $(OUT)/path-stat-compare-host-gcc.csv
	@$(OUT)/path-stat-compare-nelibc-gcc > $(OUT)/path-stat-compare-nelibc-gcc.csv
	@python3 tools/path_stat_compare.py $(OUT)/path-stat-compare-host-gcc.csv $(OUT)/path-stat-compare-nelibc-gcc.csv

path-stat-shootout-matrix: path-stat-compare-gcc path-stat-shootout-gcc path-stat-shootout-zig-musl path-stat-shootout-standalone-gcc path-stat-shootout-standalone-zig
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/path-stat-shootout-gcc.csv $(OUT)/path-stat-shootout-zig-musl.csv $(OUT)/path-stat-shootout-standalone-gcc.csv $(OUT)/path-stat-shootout-standalone-zig.csv > $(OUT)/path-stat-shootout-matrix.csv
	@cat $(OUT)/path-stat-shootout-matrix.csv

.PHONY: path-stat-compare-gcc path-stat-shootout-gcc path-stat-shootout-zig-musl path-stat-shootout-standalone-gcc path-stat-shootout-standalone-zig path-stat-shootout-matrix

page-advice-shootout-gcc: $(OUT)/libnelibc-gcc.a tools/page_advice_bench.c
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/page_advice_bench.c -o $(OUT)/page-advice-host-gcc
	@gcc -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/page_advice_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/page-advice-nelibc-gcc
	@$(OUT)/page-advice-host-gcc > $(OUT)/page-advice-shootout-gcc-host.csv
	@$(OUT)/page-advice-nelibc-gcc > $(OUT)/page-advice-shootout-gcc-nelibc.csv
	@{ cat $(OUT)/page-advice-shootout-gcc-host.csv; tail -n +2 $(OUT)/page-advice-shootout-gcc-nelibc.csv; } > $(OUT)/page-advice-shootout-gcc.csv

page-advice-shootout-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/page_advice_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"host-libc"' tools/page_advice_bench.c -o $(OUT)/page-advice-host-zig-musl
	@$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"musl"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/page_advice_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/page-advice-nelibc-zig-musl
	@$(OUT)/page-advice-host-zig-musl > $(OUT)/page-advice-shootout-zig-musl-host.csv
	@$(OUT)/page-advice-nelibc-zig-musl > $(OUT)/page-advice-shootout-zig-musl-nelibc.csv
	@{ cat $(OUT)/page-advice-shootout-zig-musl-host.csv; tail -n +2 $(OUT)/page-advice-shootout-zig-musl-nelibc.csv; } > $(OUT)/page-advice-shootout-zig-musl.csv

page-advice-shootout-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/page_advice_bench.c
	@gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"GCC"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/page_advice_bench.c -o $(OUT)/page-advice-standalone-gcc
	@$(OUT)/page-advice-standalone-gcc > $(OUT)/page-advice-shootout-standalone-gcc.csv

page-advice-shootout-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/page_advice_bench.c
	@$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"standalone"' -DBENCH_IMPLEMENTATION='"nelibc"' tools/page_advice_bench.c -o $(OUT)/page-advice-standalone-zig
	@$(OUT)/page-advice-standalone-zig > $(OUT)/page-advice-shootout-standalone-zig.csv

page-advice-shootout-matrix: page-advice-shootout-gcc page-advice-shootout-zig-musl page-advice-shootout-standalone-gcc page-advice-shootout-standalone-zig
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/page-advice-shootout-gcc.csv $(OUT)/page-advice-shootout-zig-musl.csv $(OUT)/page-advice-shootout-standalone-gcc.csv $(OUT)/page-advice-shootout-standalone-zig.csv > $(OUT)/page-advice-shootout-matrix.csv
	@cat $(OUT)/page-advice-shootout-matrix.csv

.PHONY: page-advice-shootout-gcc page-advice-shootout-zig-musl page-advice-shootout-standalone-gcc page-advice-shootout-standalone-zig page-advice-shootout-matrix

shootout-matrix: shootout-zig shootout-gcc shootout-zig-musl shootout-tcc strstr-shootout-matrix strcasecmp-shootout-matrix strverscmp-shootout-matrix sysconf-shootout-matrix confstr-shootout-matrix pathconf-shootout-matrix float-shootout-matrix int-shootout-matrix rand-r-shootout-matrix qsort-shootout-matrix stdio-shootout-matrix io-shootout-matrix inet-legacy-shootout-matrix resource-shootout-matrix access-lock-shootout-matrix radix64-shootout-matrix page-advice-shootout-matrix priority-limit-shootout-matrix process-lock-shootout-matrix io-barrier-shootout-matrix path-stat-shootout-matrix termios-helper-shootout-matrix tty-window-shootout-matrix termios-attr-shootout inotify-epoll-shootout statfs-sysinfo-shootout cpu-info-shootout process-vm-shootout search-linear-shootout nameser-integer-shootout ether-text-shootout netif-name-shootout ifaddrs-shootout if-nameindex-shootout pty-helper-shootout pty-bridge-shootout
	@awk 'FNR == 1 && NR > 1 { next } { print }' $(OUT)/mem-shootout-zig.csv $(OUT)/mem-shootout-gcc.csv $(OUT)/mem-shootout-zig-musl.csv $(OUT)/mem-shootout-tcc.csv > $(OUT)/mem-shootout-matrix.csv
	@cat $(OUT)/mem-shootout-matrix.csv

memscan-shootout-matrix: bench-zig bench-gcc bench-zig-musl bench-tcc
	@printf 'compiler,libc,implementation,function,size_bytes,iterations,median_ns_per_call\n' > $(OUT)/memscan-shootout-matrix.csv
	@for variant in zig gcc zig-musl tcc; do \
	  for implementation in libc nelibc; do \
	    $(OUT)/mem-bench-$$variant-$$implementation | awk -F, 'NR > 1 && ($$4 == "memchr" || $$4 == "memrchr") { print }' >> $(OUT)/memscan-shootout-matrix.csv; \
	  done; \
	done
	@cat $(OUT)/memscan-shootout-matrix.csv

memscan-threshold-shootout: $(OUT) $(OUT)/memory-x86_64-sse2-baseline.o
	@$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-O2 -fno-builtin' -o $(OUT)/memory-memscan-threshold-zig.o src/memory.nelua
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"libc"' tools/memscan_bench.c -o $(OUT)/memscan-threshold-libc
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc-sse2"' tools/memscan_bench.c $(OUT)/memory-memscan-threshold-zig.o $(OUT)/memory-x86_64-sse2-baseline.o -o $(OUT)/memscan-threshold-sse2
	@for threshold in 2048 4096 8192; do \
	  $(ZIG) cc $(ZIGFLAGS) -c -DNELIBC_MEMSCAN_AVX2_THRESHOLD=$$threshold -DNELIBC_MEMSCAN_AVX2_BLOCK_SIZE=128 src/memory_x86_64.S -o $(OUT)/memory-memscan-avx2-$$threshold.o; \
	  $(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc-avx2-'$$threshold'-128"' tools/memscan_bench.c $(OUT)/memory-memscan-threshold-zig.o $(OUT)/memory-memscan-avx2-$$threshold.o -o $(OUT)/memscan-avx2-$$threshold; \
	done
	@$(ZIG) cc $(ZIGFLAGS) -c -DNELIBC_MEMSCAN_AVX2_THRESHOLD=2048 -DNELIBC_MEMSCAN_AVX2_BLOCK_SIZE=256 src/memory_x86_64.S -o $(OUT)/memory-memscan-avx2-2048-256.o
	@$(ZIG) cc $(ZIGFLAGS) -O2 -Iinclude -fno-builtin -DBENCH_COMPILER='"Zig cc"' -DBENCH_LIBC='"glibc"' -DBENCH_IMPLEMENTATION='"nelibc-avx2-2048-256"' tools/memscan_bench.c $(OUT)/memory-memscan-threshold-zig.o $(OUT)/memory-memscan-avx2-2048-256.o -o $(OUT)/memscan-avx2-2048-256
	@$(OUT)/memscan-threshold-libc > $(OUT)/memscan-threshold-libc.csv
	@$(OUT)/memscan-threshold-sse2 > $(OUT)/memscan-threshold-sse2.csv
	@for threshold in 2048 4096 8192; do $(OUT)/memscan-avx2-$$threshold > $(OUT)/memscan-avx2-$$threshold.csv; done
	@$(OUT)/memscan-avx2-2048-256 > $(OUT)/memscan-avx2-2048-256.csv
	@{ cat $(OUT)/memscan-threshold-libc.csv; tail -n +2 $(OUT)/memscan-threshold-sse2.csv; tail -n +2 $(OUT)/memscan-avx2-2048.csv; tail -n +2 $(OUT)/memscan-avx2-4096.csv; tail -n +2 $(OUT)/memscan-avx2-8192.csv; tail -n +2 $(OUT)/memscan-avx2-2048-256.csv; } > $(OUT)/memscan-threshold-shootout.csv
	@cat $(OUT)/memscan-threshold-shootout.csv

syscall-zig: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/memory-syscall-zig.o src/memory.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/string-syscall-zig.o src/string.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdlib-syscall-zig.o src/stdlib.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/sys-linux-x86_64-zig.o src/sys/linux_x86_64.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/errno-host-zig.o src/errno/host.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/alloc-zig.o src/alloc.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/unistd-zig.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-zig.o $(OUT)/unistd-zig.o.host && mv $(OUT)/unistd-zig.o.host $(OUT)/unistd-zig.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -D NELIBC_TESTING=true -o $(OUT)/unistd-smoke-zig.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-smoke-zig.o $(OUT)/unistd-smoke-zig.o.host && mv $(OUT)/unistd-smoke-zig.o.host $(OUT)/unistd-smoke-zig.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/stdio-hybrid-zig.o src/stdio_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/open-memstream-hybrid-zig.o src/open_memstream_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags=-fno-builtin -o $(OUT)/fmemopen-hybrid-zig.o src/fmemopen_hybrid.nelua
	$(ZIG) cc $(ZIGFLAGS) -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-zig-asm.o
	$(ZIG) cc $(ZIGFLAGS) -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-zig.o
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin -DNELIBC_TESTING tools/syscall_smoke.c $(OUT)/string-locale-zig.o $(OUT)/string-locale-lock-zig.o src/fcntl_adapter.c src/credential_adapter.c src/stdio_host_adapter.c src/alloc_hybrid_adapter.c tools/syscall_interpose_smoke.c $(OUT)/string-syscall-zig.o $(OUT)/stdlib-syscall-zig.o $(OUT)/memory-syscall-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/unistd-smoke-zig.o $(OUT)/stdio-hybrid-zig.o $(OUT)/open-memstream-hybrid-zig.o $(OUT)/fmemopen-hybrid-zig.o $(OUT)/alloc-zig.o $(OUT)/errno-host-zig.o $(OUT)/sys-linux-x86_64-zig.o $(OUT)/sys-linux-x86_64-zig-asm.o $(OUT)/sys-ops-zig.o src/environment_adapter.c -o $(OUT)/syscall-smoke-zig

smoke-syscall-zig: syscall-zig
	NELIBC_GETENV_PROBE=visible $(OUT)/syscall-smoke-zig

syscall-gcc: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/memory-syscall-gcc.o src/memory.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/string-syscall-gcc.o src/string.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/stdlib-syscall-gcc.o src/stdlib.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/sys-linux-x86_64-gcc.o src/sys/linux_x86_64.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/errno-host-gcc.o src/errno/host.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/alloc-gcc.o src/alloc.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/unistd-gcc.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-gcc.o $(OUT)/unistd-gcc.o.host && mv $(OUT)/unistd-gcc.o.host $(OUT)/unistd-gcc.o
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -D NELIBC_TESTING=true -o $(OUT)/unistd-smoke-gcc.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-smoke-gcc.o $(OUT)/unistd-smoke-gcc.o.host && mv $(OUT)/unistd-smoke-gcc.o.host $(OUT)/unistd-smoke-gcc.o
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/stdio-hybrid-gcc.o src/stdio_hybrid.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/open-memstream-hybrid-gcc.o src/open_memstream_hybrid.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/fmemopen-hybrid-gcc.o src/fmemopen_hybrid.nelua
	gcc -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-gcc-asm.o
	gcc -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-gcc.o
	gcc -pthread -Iinclude -fno-builtin -DNELIBC_TESTING tools/syscall_smoke.c $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o src/fcntl_adapter.c src/credential_adapter.c src/stdio_host_adapter.c src/alloc_hybrid_adapter.c tools/syscall_interpose_smoke.c $(OUT)/string-syscall-gcc.o $(OUT)/stdlib-syscall-gcc.o $(OUT)/memory-syscall-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/unistd-smoke-gcc.o $(OUT)/stdio-hybrid-gcc.o $(OUT)/open-memstream-hybrid-gcc.o $(OUT)/fmemopen-hybrid-gcc.o $(OUT)/alloc-gcc.o $(OUT)/errno-host-gcc.o $(OUT)/sys-linux-x86_64-gcc.o $(OUT)/sys-linux-x86_64-gcc-asm.o $(OUT)/sys-ops-gcc.o src/environment_adapter.c -o $(OUT)/syscall-smoke-gcc

smoke-syscall-gcc: syscall-gcc
	NELIBC_GETENV_PROBE=visible $(OUT)/syscall-smoke-gcc

syscall-zig-musl: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/string-locale-zig-musl.o $(OUT)/string-locale-lock-zig-musl.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/memory-syscall-zig-musl.o src/memory.nelua
	$(NELUA) $(MUSL_SIGNALS) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/string-syscall-zig-musl.o src/string.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/stdlib-syscall-zig-musl.o src/stdlib.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/sys-linux-x86_64-zig-musl.o src/sys/linux_x86_64.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/errno-host-zig-musl.o src/errno/host.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/alloc-zig-musl.o src/alloc.nelua
	$(NELUA) $(MUSL_SIGNALS) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/unistd-zig-musl.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-zig-musl.o $(OUT)/unistd-zig-musl.o.host && mv $(OUT)/unistd-zig-musl.o.host $(OUT)/unistd-zig-musl.o
	$(NELUA) $(MUSL_SIGNALS) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -D NELIBC_TESTING=true -o $(OUT)/unistd-smoke-zig-musl.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-smoke-zig-musl.o $(OUT)/unistd-smoke-zig-musl.o.host && mv $(OUT)/unistd-smoke-zig-musl.o.host $(OUT)/unistd-smoke-zig-musl.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/stdio-hybrid-zig-musl.o src/stdio_hybrid_musl.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/open-memstream-hybrid-zig-musl.o src/open_memstream_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/fmemopen-hybrid-zig-musl.o src/fmemopen_hybrid.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin' -o $(OUT)/atexit-musl-hybrid-zig-musl.o src/atexit_musl_hybrid.nelua
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-zig-musl-asm.o
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-zig-musl.o
	$(ZIG) cc $(ZIGFLAGS) -pthread -target x86_64-linux-musl -static -Iinclude -fno-builtin -DNELIBC_STATIC_MUSL $(MUSL_STDIO_WRAP_FLAGS) -DNELIBC_TESTING tools/syscall_smoke.c $(OUT)/string-locale-zig-musl.o $(OUT)/string-locale-lock-zig-musl.o src/fcntl_adapter.c src/credential_adapter.c src/stdio_host_adapter.c src/alloc_hybrid_adapter.c tools/syscall_interpose_smoke.c $(OUT)/string-syscall-zig-musl.o $(OUT)/stdlib-syscall-zig-musl.o $(OUT)/memory-syscall-zig-musl.o $(OUT)/memory-x86_64-simd.o $(OUT)/unistd-smoke-zig-musl.o $(OUT)/stdio-hybrid-zig-musl.o $(OUT)/open-memstream-hybrid-zig-musl.o $(OUT)/fmemopen-hybrid-zig-musl.o $(OUT)/atexit-musl-hybrid-zig-musl.o $(OUT)/alloc-zig-musl.o $(OUT)/errno-host-zig-musl.o $(OUT)/sys-linux-x86_64-zig-musl.o $(OUT)/sys-linux-x86_64-zig-musl-asm.o $(OUT)/sys-ops-zig-musl.o src/environment_adapter.c -o $(OUT)/syscall-smoke-zig-musl

smoke-syscall-zig-musl: syscall-zig-musl
	NELIBC_GETENV_PROBE=visible $(OUT)/syscall-smoke-zig-musl

syscall-tcc: tcc $(OUT)/memory-x86_64-simd.o
	@$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/sys-linux-x86_64-tcc.o src/sys/linux_x86_64.nelua
	@$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/alloc-tcc.o src/alloc.nelua
	@$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/unistd-tcc.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-tcc.o $(OUT)/unistd-tcc.o.host && mv $(OUT)/unistd-tcc.o.host $(OUT)/unistd-tcc.o
	@$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -D NELIBC_TESTING=true -o $(OUT)/unistd-smoke-tcc.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-smoke-tcc.o $(OUT)/unistd-smoke-tcc.o.host && mv $(OUT)/unistd-smoke-tcc.o.host $(OUT)/unistd-smoke-tcc.o
	@$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/open-memstream-hybrid-tcc.o src/open_memstream_hybrid.nelua
	@$(NELUA) -B -r --cc '$(TCC)' --cflags=-fno-builtin -o $(OUT)/fmemopen-hybrid-tcc.o src/fmemopen_hybrid.nelua
	@$(ZIG) cc $(ZIGFLAGS) -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-tcc-asm.o
	@$(ZIG) cc $(ZIGFLAGS) -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-tcc.o
	# TinyCC lacks max_align_t; long double supplies its x86-64 alignment here.
	@$(TCC) -pthread -Iinclude -fno-builtin -Dmax_align_t='long double' -DNELIBC_TESTING -c tools/syscall_smoke.c -o $(OUT)/syscall-smoke-tcc.o
	@$(TCC) -Iinclude -fno-builtin -Dmax_align_t='long double' -DNELIBC_TESTING -c src/fcntl_adapter.c -o $(OUT)/fcntl-adapter-syscall-tcc.o
	@$(TCC) -Iinclude -fno-builtin -Dmax_align_t='long double' -DNELIBC_TESTING -c src/credential_adapter.c -o $(OUT)/credential-adapter-syscall-tcc.o
	@$(TCC) -Iinclude -fno-builtin -Dmax_align_t='long double' -DNELIBC_TESTING -c src/stdio_host_adapter.c -o $(OUT)/stdio-host-adapter-syscall-tcc.o
	@$(TCC) -Iinclude -fno-builtin -Dmax_align_t='long double' -DNELIBC_TESTING -c src/alloc_hybrid_adapter.c -o $(OUT)/alloc-hybrid-adapter-syscall-tcc.o
	@$(TCC) -Iinclude -fno-builtin -Dmax_align_t='long double' -DNELIBC_TESTING -c tools/syscall_interpose_smoke.c -o $(OUT)/syscall-interpose-smoke-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin $(OUT)/syscall-smoke-tcc.o $(OUT)/fcntl-adapter-syscall-tcc.o $(OUT)/credential-adapter-syscall-tcc.o $(OUT)/stdio-host-adapter-syscall-tcc.o $(OUT)/alloc-hybrid-adapter-syscall-tcc.o $(OUT)/syscall-interpose-smoke-tcc.o $(OUT)/string-locale-tcc.o $(OUT)/string-locale-lock-tcc.o $(OUT)/string-tcc.o $(OUT)/stdlib-tcc.o $(OUT)/memory-tcc.o $(OUT)/memory-tcc-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/unistd-smoke-tcc.o $(OUT)/stdio-hybrid-tcc.o $(OUT)/open-memstream-hybrid-tcc.o $(OUT)/fmemopen-hybrid-tcc.o $(OUT)/alloc-tcc.o $(OUT)/errno-host-tcc.o $(OUT)/sys-linux-x86_64-tcc.o $(OUT)/sys-linux-x86_64-tcc-asm.o $(OUT)/sys-ops-tcc.o $(OUT)/environment-adapter-smoke-tcc.o $(TCC_LIBTCC1) -o $(OUT)/syscall-smoke-tcc

smoke-syscall-tcc: syscall-tcc
	NELIBC_GETENV_PROBE=visible $(OUT)/syscall-smoke-tcc

syscall-tls-gcc: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/memory-syscall-tls-gcc.o src/memory.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/string-syscall-tls-gcc.o src/string.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/stdlib-syscall-tls-gcc.o src/stdlib.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/sys-linux-x86_64-tls-gcc.o src/sys/linux_x86_64.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ftls-model=initial-exec' -o $(OUT)/errno-tls-gcc.o src/errno/standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/alloc-tls-gcc.o src/alloc.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/unistd-tls-gcc.o src/unistd.nelua
	$(OBJCOPY) $(HYBRID_HOST_SYMBOLS) $(OUT)/unistd-tls-gcc.o $(OUT)/unistd-tls-gcc.o.host && mv $(OUT)/unistd-tls-gcc.o.host $(OUT)/unistd-tls-gcc.o
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/stdio-hybrid-tls-gcc.o src/stdio_hybrid.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/open-memstream-hybrid-tls-gcc.o src/open_memstream_hybrid.nelua
	$(NELUA) -B -r --cc gcc --cflags=-fno-builtin -o $(OUT)/fmemopen-hybrid-tls-gcc.o src/fmemopen_hybrid.nelua
	gcc -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-tls-gcc-asm.o
	gcc -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-tls-gcc.o
	gcc -pthread -Iinclude -fno-builtin -DNELIBC_WITH_UNISTD tools/syscall_smoke.c $(OUT)/string-locale-gcc.o $(OUT)/string-locale-lock-gcc.o src/fcntl_adapter.c src/credential_adapter.c src/stdio_host_adapter.c tools/syscall_interpose_smoke.c $(OUT)/string-syscall-tls-gcc.o $(OUT)/stdlib-syscall-tls-gcc.o $(OUT)/memory-syscall-tls-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/unistd-tls-gcc.o $(OUT)/stdio-hybrid-tls-gcc.o $(OUT)/open-memstream-hybrid-tls-gcc.o $(OUT)/fmemopen-hybrid-tls-gcc.o $(OUT)/alloc-tls-gcc.o $(OUT)/errno-tls-gcc.o $(OUT)/sys-linux-x86_64-tls-gcc.o $(OUT)/sys-linux-x86_64-tls-gcc-asm.o $(OUT)/sys-ops-tls-gcc.o src/environment_adapter.c -o $(OUT)/syscall-smoke-tls-gcc
	gcc -pthread -fno-builtin tools/errno_tls_smoke.c $(OUT)/errno-tls-gcc.o -o $(OUT)/errno-tls-smoke-gcc

smoke-syscall-tls-gcc: syscall-tls-gcc
	NELIBC_GETENV_PROBE=visible $(OUT)/syscall-smoke-tls-gcc
	$(OUT)/errno-tls-smoke-gcc

smoke-matrix: unistd-header-smoke smoke-netdb-standalone-gcc smoke-netdb-standalone-zig smoke-netdb-standalone-tcc assert-header-smoke-zig smoke-zig smoke-gcc smoke-zig-musl smoke-tcc float-diff-matrix int-diff-matrix collation-diff-matrix smoke-syscall-zig smoke-syscall-gcc smoke-syscall-zig-musl smoke-syscall-tcc smoke-syscall-tls-gcc smoke-freestanding-zig smoke-freestanding-gcc smoke-standalone-zig smoke-standalone-gcc smoke-standalone-tcc spawn-smoke-standalone-matrix exit-smoke-standalone-matrix abort-smoke-matrix lib-smoke-matrix smoke-lib-standalone-matrix lib-consumer-matrix lib-stdio-smoke-matrix atexit-hybrid-smoke-matrix stdio-format-diff-matrix unistd-cancel-matrix unistd-cancel-standalone-matrix lib-consumer-standalone-matrix math-core-diff-matrix math-core-standalone-matrix complex-math-smoke-matrix termios-attr-diff inotify-epoll-diff statfs-sysinfo-diff cpu-info-diff process-vm-diff search-linear-diff nameser-integer-diff ether-text-diff netif-name-diff ifaddrs-diff if-nameindex-diff pty-helper-diff pty-bridge-diff

errno-tls-zig-musl: $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-target x86_64-linux-musl -fno-builtin -ftls-model=initial-exec' -o $(OUT)/errno-tls-zig-musl.o src/errno/standalone.nelua

freestanding-zig: $(OUT) $(OUT)/memory-x86_64-simd.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector -ffunction-sections -DNELIBC_STANDALONE' -o $(OUT)/string-freestanding-zig.o src/string.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/string-locale-freestanding-zig.o src/string_locale_freestanding.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector -ffunction-sections' -o $(OUT)/memory-freestanding-zig.o src/memory.nelua
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_FREESTANDING -ffreestanding -fno-builtin -fno-stack-protector -c src/string_locale_lock.c -o $(OUT)/string-tls-freestanding-zig.o
	$(ZIG) cc $(ZIGFLAGS) -c src/sys/start_linux_x86_64.S -o $(OUT)/start-linux-x86_64-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--gc-sections -Wl,--build-id=none -Iinclude tools/freestanding_smoke.c src/stdio_startup_stub.c $(OUT)/string-locale-freestanding-zig.o $(OUT)/string-tls-freestanding-zig.o $(OUT)/string-freestanding-zig.o $(OUT)/memory-freestanding-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/start-linux-x86_64-zig.o -o $(OUT)/freestanding-zig
	@test -z "$$(nm -u $(OUT)/freestanding-zig)"

smoke-freestanding-zig: freestanding-zig
	$(OUT)/freestanding-zig

freestanding-gcc: $(OUT) $(OUT)/memory-x86_64-simd.o
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns -ffunction-sections -DNELIBC_STANDALONE' -o $(OUT)/string-freestanding-gcc.o src/string.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/string-locale-freestanding-gcc.o src/string_locale_freestanding.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns -ffunction-sections' -o $(OUT)/memory-freestanding-gcc.o src/memory.nelua
	gcc -DNELIBC_FREESTANDING -ffreestanding -fno-builtin -fno-stack-protector -fno-tree-loop-distribute-patterns -c src/string_locale_lock.c -o $(OUT)/string-tls-freestanding-gcc.o
	gcc -c src/sys/start_linux_x86_64.S -o $(OUT)/start-linux-x86_64-gcc.o
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--gc-sections -Wl,--build-id=none -Iinclude tools/freestanding_smoke.c src/stdio_startup_stub.c $(OUT)/string-locale-freestanding-gcc.o $(OUT)/string-tls-freestanding-gcc.o $(OUT)/string-freestanding-gcc.o $(OUT)/memory-freestanding-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/start-linux-x86_64-gcc.o -o $(OUT)/freestanding-gcc
	@test -z "$$(nm -u $(OUT)/freestanding-gcc)"

smoke-freestanding-gcc: freestanding-gcc
	$(OUT)/freestanding-gcc

standalone-zig: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/setjmp-x86_64.o $(OUT)/dns-name-standalone-zig.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector -DNELIBC_STANDALONE' -o $(OUT)/string-standalone-zig.o src/string.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/string-locale-standalone-zig.o src/string_locale_standalone.nelua
	$(NELUA) -C -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/memory-standalone-zig.o src/memory.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/ctype-standalone-zig.o src/ctype.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector -ftls-model=local-exec' -o $(OUT)/stdlib-standalone-zig.o src/stdlib.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/locale-standalone-zig.o src/locale_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/stdlib-exit-standalone-zig.o src/stdlib_exit_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/search-standalone-zig.o src/search_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/regex-standalone-zig.o src/regex_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/pwd-standalone-zig.o src/pwd_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/termios-standalone-zig.o src/termios_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/wordexp-standalone-zig.o src/wordexp_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/crypt-standalone-zig.o src/crypt_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/extras-standalone-zig.o src/extras_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/iconv-standalone-zig.o src/iconv_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -D NELIBC_TESTING=true -o $(OUT)/pwd-standalone-smoke-zig.o src/pwd_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/stdlib-float-standalone-zig.o src/stdlib_float.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/sys-linux-x86_64-standalone-zig.o src/sys/linux_x86_64.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector -ftls-model=local-exec' -o $(OUT)/errno-standalone-zig.o src/errno/standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector -ftls-model=local-exec' -o $(OUT)/tls-fixture-standalone-zig.o tools/tls_fixture.nelua
	$(ZIG) cc $(ZIGFLAGS) -c -std=c11 -ffreestanding -fno-stack-protector -fno-builtin -fno-sanitize=all -ftls-model=local-exec tools/tls_alignment_fixture.c -o $(OUT)/tls-alignment-fixture-standalone-zig.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector $(THREAD_NELUA_CPPFLAGS)' -o $(OUT)/thread-standalone-zig.o src/thread.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/alloc-standalone-zig.o src/alloc.nelua
	$(ZIG) cc $(ZIGFLAGS) -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/alloc/standalone_exports.c -o $(OUT)/alloc-exports-standalone-zig.o
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/spawn-standalone-zig.o src/spawn_standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -D NELIBC_STANDALONE=true -o $(OUT)/unistd-standalone-zig.o src/unistd.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -D NELIBC_STANDALONE=true -D NELIBC_TESTING=true -o $(OUT)/unistd-standalone-smoke-zig.o src/unistd.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -D NELIBC_STANDALONE=true -o $(OUT)/stdio-standalone-zig.o src/stdio.nelua
	$(ZIG) cc $(ZIGFLAGS) -c -std=c11 -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all src/stdio_varargs.c -o $(OUT)/stdio-varargs-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-standalone-zig-asm.o
	$(ZIG) cc $(ZIGFLAGS) -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -c src/sys/start_linux_x86_64_standalone.S -o $(OUT)/start-linux-x86_64-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Iinclude -DNELIBC_TESTING tools/syscall_smoke.c src/stdio_startup_stub.c src/fcntl_adapter.c src/credential_adapter.c src/stdio_lock_standalone.c tools/syscall_interpose_smoke.c $(OUT)/string-locale-standalone-zig.o $(OUT)/string-standalone-zig.o $(OUT)/memory-standalone-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/ctype-standalone-zig.o $(OUT)/stdlib-standalone-zig.o $(OUT)/locale-standalone-zig.o $(OUT)/stdlib-exit-standalone-zig.o $(OUT)/search-standalone-zig.o $(OUT)/regex-standalone-zig.o $(OUT)/pwd-standalone-smoke-zig.o $(OUT)/termios-standalone-zig.o $(OUT)/extras-standalone-zig.o $(OUT)/iconv-standalone-zig.o $(OUT)/stdlib-float-standalone-zig.o $(OUT)/sys-linux-x86_64-standalone-zig.o $(OUT)/sys-linux-x86_64-standalone-zig-asm.o $(OUT)/sys-ops-standalone-zig.o $(OUT)/start-linux-x86_64-standalone-zig.o $(OUT)/errno-standalone-zig.o $(OUT)/tls-fixture-standalone-zig.o $(OUT)/tls-alignment-fixture-standalone-zig.o $(OUT)/thread-standalone-zig.o $(OUT)/alloc-standalone-zig.o $(OUT)/alloc-exports-standalone-zig.o $(OUT)/spawn-standalone-zig.o $(OUT)/unistd-standalone-smoke-zig.o $(OUT)/stdio-standalone-zig.o $(OUT)/stdio-varargs-standalone-zig.o $(OUT)/setjmp-x86_64.o src/exec_adapter.c src/syscall_adapter.c src/auxv_linux.c src/dl_standalone.c src/inet_globals.c src/ipc_adapter.c src/stdio_extras_adapter.c $(OUT)/dns-name-standalone-zig.o src/environment_adapter.c -o $(OUT)/standalone-zig
	@test -z "$$(nm -u $(OUT)/standalone-zig)"

smoke-standalone-zig: standalone-zig
	NELIBC_GETENV_PROBE=visible $(OUT)/standalone-zig

standalone-gcc: $(OUT) $(OUT)/memory-x86_64-simd.o $(OUT)/setjmp-x86_64.o $(OUT)/dns-name-standalone-gcc.o
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns -DNELIBC_STANDALONE' -o $(OUT)/string-standalone-gcc.o src/string.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/string-locale-standalone-gcc.o src/string_locale_standalone.nelua
	$(NELUA) -C -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/memory-standalone-gcc.o src/memory.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/ctype-standalone-gcc.o src/ctype.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns -ftls-model=local-exec' -o $(OUT)/stdlib-standalone-gcc.o src/stdlib.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/locale-standalone-gcc.o src/locale_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/stdlib-exit-standalone-gcc.o src/stdlib_exit_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/search-standalone-gcc.o src/search_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/regex-standalone-gcc.o src/regex_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/pwd-standalone-gcc.o src/pwd_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/termios-standalone-gcc.o src/termios_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/wordexp-standalone-gcc.o src/wordexp_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/crypt-standalone-gcc.o src/crypt_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/extras-standalone-gcc.o src/extras_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/iconv-standalone-gcc.o src/iconv_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -D NELIBC_TESTING=true -o $(OUT)/pwd-standalone-smoke-gcc.o src/pwd_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/stdlib-float-standalone-gcc.o src/stdlib_float.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/sys-linux-x86_64-standalone-gcc.o src/sys/linux_x86_64.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -ftls-model=local-exec' -o $(OUT)/errno-standalone-gcc.o src/errno/standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -ftls-model=local-exec' -o $(OUT)/tls-fixture-standalone-gcc.o tools/tls_fixture.nelua
	gcc -c -std=c11 -ffreestanding -fno-stack-protector -fno-builtin -fno-sanitize=all -ftls-model=local-exec tools/tls_alignment_fixture.c -o $(OUT)/tls-alignment-fixture-standalone-gcc.o
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector $(THREAD_NELUA_CPPFLAGS)' -o $(OUT)/thread-standalone-gcc.o src/thread.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/alloc-standalone-gcc.o src/alloc.nelua
	gcc -U_FORTIFY_SOURCE -ffreestanding -fno-builtin -fno-stack-protector -fno-tree-loop-distribute-patterns -c src/alloc/standalone_exports.c -o $(OUT)/alloc-exports-standalone-gcc.o
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -o $(OUT)/spawn-standalone-gcc.o src/spawn_standalone.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -D NELIBC_STANDALONE=true -o $(OUT)/unistd-standalone-gcc.o src/unistd.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -D NELIBC_STANDALONE=true -D NELIBC_TESTING=true -o $(OUT)/unistd-standalone-smoke-gcc.o src/unistd.nelua
	$(NELUA) -B -r --cc gcc --cflags='-U_FORTIFY_SOURCE -fno-builtin -ffreestanding -fno-stack-protector -fno-tree-loop-distribute-patterns' -D NELIBC_STANDALONE=true -o $(OUT)/stdio-standalone-gcc.o src/stdio.nelua
	gcc -c -std=c11 -ffreestanding -fno-builtin -fno-sanitize=all src/stdio_varargs.c -o $(OUT)/stdio-varargs-standalone-gcc.o
	gcc -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-standalone-gcc-asm.o
	gcc -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-standalone-gcc.o
	gcc -c src/sys/start_linux_x86_64_standalone.S -o $(OUT)/start-linux-x86_64-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Iinclude -DNELIBC_TESTING tools/syscall_smoke.c src/stdio_startup_stub.c src/fcntl_adapter.c src/credential_adapter.c src/stdio_lock_standalone.c tools/syscall_interpose_smoke.c $(OUT)/string-locale-standalone-gcc.o $(OUT)/string-standalone-gcc.o $(OUT)/memory-standalone-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/ctype-standalone-gcc.o $(OUT)/stdlib-standalone-gcc.o $(OUT)/locale-standalone-gcc.o $(OUT)/stdlib-exit-standalone-gcc.o $(OUT)/search-standalone-gcc.o $(OUT)/regex-standalone-gcc.o $(OUT)/pwd-standalone-smoke-gcc.o $(OUT)/termios-standalone-gcc.o $(OUT)/extras-standalone-gcc.o $(OUT)/iconv-standalone-gcc.o $(OUT)/stdlib-float-standalone-gcc.o $(OUT)/sys-linux-x86_64-standalone-gcc.o $(OUT)/sys-linux-x86_64-standalone-gcc-asm.o $(OUT)/sys-ops-standalone-gcc.o $(OUT)/start-linux-x86_64-standalone-gcc.o $(OUT)/errno-standalone-gcc.o $(OUT)/tls-fixture-standalone-gcc.o $(OUT)/tls-alignment-fixture-standalone-gcc.o $(OUT)/thread-standalone-gcc.o $(OUT)/alloc-standalone-gcc.o $(OUT)/alloc-exports-standalone-gcc.o $(OUT)/spawn-standalone-gcc.o $(OUT)/unistd-standalone-smoke-gcc.o $(OUT)/stdio-standalone-gcc.o $(OUT)/stdio-varargs-standalone-gcc.o $(OUT)/setjmp-x86_64.o src/exec_adapter.c src/syscall_adapter.c src/auxv_linux.c src/dl_standalone.c src/inet_globals.c src/ipc_adapter.c src/stdio_extras_adapter.c $(OUT)/dns-name-standalone-gcc.o src/environment_adapter.c -o $(OUT)/standalone-gcc
	@test -z "$$(nm -u $(OUT)/standalone-gcc)"

smoke-standalone-gcc: standalone-gcc
	NELIBC_GETENV_PROBE=visible $(OUT)/standalone-gcc

smoke-standalone-tcc: standalone-tcc
	NELIBC_GETENV_PROBE=visible $(OUT)/standalone-tcc

standalone-tcc: $(OUT) $(OUT)/memory-tcc-simd.o $(OUT)/setjmp-x86_64.o $(OUT)/dns-name-standalone-tcc.o
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector -DNELIBC_STANDALONE' -o $(OUT)/string-standalone-tcc.o src/string.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/string-locale-standalone-tcc.o src/string_locale_standalone.nelua
	$(NELUA) -C -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/memory-standalone-tcc.o src/memory.nelua
	$(TCC) -c -ffreestanding -fno-builtin src/memory_tcc_x86_64.c -o $(OUT)/memory-tcc-standalone-helper.o
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/ctype-standalone-tcc.o src/ctype.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector -ftls-model=local-exec' -o $(OUT)/stdlib-standalone-tcc.o src/stdlib.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/locale-standalone-tcc.o src/locale_standalone.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/stdlib-exit-standalone-tcc.o src/stdlib_exit_standalone.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/search-standalone-tcc.o src/search_standalone.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/regex-standalone-tcc.o src/regex_standalone.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/pwd-standalone-tcc.o src/pwd_standalone.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/termios-standalone-tcc.o src/termios_standalone.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/wordexp-standalone-tcc.o src/wordexp_standalone.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/crypt-standalone-tcc.o src/crypt_standalone.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/extras-standalone-tcc.o src/extras_standalone.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/iconv-standalone-tcc.o src/iconv_standalone.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/stdlib-float-standalone-tcc.o src/stdlib_float.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/sys-linux-x86_64-standalone-tcc.o src/sys/linux_x86_64.nelua
	# TinyCC emits ordinary RIP-relative references for Nelua TLS globals; use Zig cc for these TLS-bearing objects.
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector -ftls-model=local-exec' -o $(OUT)/errno-standalone-tcc.o src/errno/standalone.nelua
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector -ftls-model=local-exec' -o $(OUT)/tls-fixture-standalone-tcc.o tools/tls_fixture.nelua
	# TinyCC does not parse C TLS declarations; use Zig cc for the TLS alignment fixture.
	$(ZIG) cc $(ZIGFLAGS) -c -std=c11 -ffreestanding -fno-stack-protector -fno-builtin -fno-sanitize=all -ftls-model=local-exec tools/tls_alignment_fixture.c -o $(OUT)/tls-alignment-fixture-standalone-tcc.o
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector $(THREAD_NELUA_CPPFLAGS)' -o $(OUT)/thread-standalone-tcc.o src/thread.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/alloc-standalone-tcc.o src/alloc.nelua
	$(TCC) -ffreestanding -fno-builtin -fno-stack-protector -c src/alloc/standalone_exports.c -o $(OUT)/alloc-exports-standalone-tcc.o
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -o $(OUT)/spawn-standalone-tcc.o src/spawn_standalone.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -D NELIBC_STANDALONE=true -o $(OUT)/unistd-standalone-tcc.o src/unistd.nelua
	$(NELUA) -B -r --cc '$(TCC)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector' -D NELIBC_STANDALONE=true -o $(OUT)/stdio-standalone-tcc.o src/stdio.nelua
	$(TCC) -c -std=c11 -ffreestanding -fno-builtin -fno-sanitize=all src/stdio_varargs.c -o $(OUT)/stdio-varargs-standalone-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -c src/sys/linux_x86_64.S -o $(OUT)/sys-linux-x86_64-standalone-tcc-asm.o
	$(ZIG) cc $(ZIGFLAGS) -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/sys/linux_x86_64_ops.c -o $(OUT)/sys-ops-standalone-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -c src/sys/start_linux_x86_64_standalone.S -o $(OUT)/start-linux-x86_64-standalone-tcc.o
	$(TCC) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/fcntl_adapter.c -o $(OUT)/fcntl-adapter-standalone-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/credential_adapter.c -o $(OUT)/credential-adapter-standalone-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/stdio_lock_standalone.c -o $(OUT)/stdio-lock-standalone-tcc.o
	$(TCC) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/stdio_startup_stub.c -o $(OUT)/stdio-startup-stub-standalone-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/environment_adapter.c -o $(OUT)/environment-adapter-standalone-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -Iinclude -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c tools/syscall_smoke.c -o $(OUT)/syscall-smoke-standalone-tcc.o
	$(TCC) -DNELIBC_STANDALONE -Iinclude -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c tools/syscall_interpose_smoke.c -o $(OUT)/syscall-interpose-smoke-standalone-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Iinclude $(OUT)/syscall-smoke-standalone-tcc.o $(OUT)/stdio-startup-stub-standalone-tcc.o $(OUT)/fcntl-adapter-standalone-tcc.o $(OUT)/credential-adapter-standalone-tcc.o $(OUT)/stdio-lock-standalone-tcc.o $(OUT)/syscall-interpose-smoke-standalone-tcc.o $(OUT)/string-locale-standalone-tcc.o $(OUT)/string-standalone-tcc.o $(OUT)/memory-standalone-tcc.o $(OUT)/memory-tcc-standalone-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/ctype-standalone-tcc.o $(OUT)/stdlib-standalone-tcc.o $(OUT)/locale-standalone-tcc.o $(OUT)/stdlib-exit-standalone-tcc.o $(OUT)/search-standalone-tcc.o $(OUT)/regex-standalone-tcc.o $(OUT)/pwd-standalone-tcc.o $(OUT)/termios-standalone-tcc.o $(OUT)/extras-standalone-tcc.o $(OUT)/iconv-standalone-tcc.o $(OUT)/stdlib-float-standalone-tcc.o $(OUT)/sys-linux-x86_64-standalone-tcc.o $(OUT)/sys-linux-x86_64-standalone-tcc-asm.o $(OUT)/sys-ops-standalone-tcc.o $(OUT)/start-linux-x86_64-standalone-tcc.o $(OUT)/errno-standalone-tcc.o $(OUT)/tls-fixture-standalone-tcc.o $(OUT)/tls-alignment-fixture-standalone-tcc.o $(OUT)/thread-standalone-tcc.o $(OUT)/alloc-standalone-tcc.o $(OUT)/alloc-exports-standalone-tcc.o $(OUT)/spawn-standalone-tcc.o $(OUT)/unistd-standalone-tcc.o $(OUT)/stdio-standalone-tcc.o $(OUT)/stdio-varargs-standalone-tcc.o $(OUT)/environment-adapter-standalone-tcc.o $(OUT)/setjmp-x86_64.o src/exec_adapter.c src/syscall_adapter.c src/auxv_linux.c src/dl_standalone.c src/inet_globals.c src/ipc_adapter.c src/stdio_extras_adapter.c $(OUT)/dns-name-standalone-tcc.o $(TCC_LIBTCC1) -o $(OUT)/standalone-tcc
	@test -z "$$(nm -u $(OUT)/standalone-tcc)"

exit-smoke-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/exit_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/exit_smoke.c -o $(OUT)/exit-smoke-standalone-zig
	@test -z "$$(nm -u $(OUT)/exit-smoke-standalone-zig)"
	@$(OUT)/exit-smoke-standalone-zig > $(OUT)/exit-smoke-standalone-zig.out
	@test "$$(cat $(OUT)/exit-smoke-standalone-zig.out)" = CBAF
	@$(OUT)/exit-smoke-standalone-zig --return > $(OUT)/exit-smoke-standalone-zig.out
	@test "$$(cat $(OUT)/exit-smoke-standalone-zig.out)" = CBAF
	@status=0; $(OUT)/exit-smoke-standalone-zig --_Exit > $(OUT)/exit-smoke-standalone-zig.out || status=$$?; test $$status -eq 42 && test ! -s $(OUT)/exit-smoke-standalone-zig.out
	@$(OUT)/exit-smoke-standalone-zig --capacity > $(OUT)/exit-smoke-standalone-zig.out
	@test ! -s $(OUT)/exit-smoke-standalone-zig.out
	@$(OUT)/exit-smoke-standalone-zig --abort

exit-smoke-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/exit_smoke.c
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/exit_smoke.c -o $(OUT)/exit-smoke-standalone-gcc
	@test -z "$$(nm -u $(OUT)/exit-smoke-standalone-gcc)"
	@$(OUT)/exit-smoke-standalone-gcc > $(OUT)/exit-smoke-standalone-gcc.out
	@test "$$(cat $(OUT)/exit-smoke-standalone-gcc.out)" = CBAF
	@$(OUT)/exit-smoke-standalone-gcc --return > $(OUT)/exit-smoke-standalone-gcc.out
	@test "$$(cat $(OUT)/exit-smoke-standalone-gcc.out)" = CBAF
	@status=0; $(OUT)/exit-smoke-standalone-gcc --_Exit > $(OUT)/exit-smoke-standalone-gcc.out || status=$$?; test $$status -eq 42 && test ! -s $(OUT)/exit-smoke-standalone-gcc.out
	@$(OUT)/exit-smoke-standalone-gcc --capacity > $(OUT)/exit-smoke-standalone-gcc.out
	@test ! -s $(OUT)/exit-smoke-standalone-gcc.out
	@$(OUT)/exit-smoke-standalone-gcc --abort

exit-smoke-standalone-matrix: exit-smoke-standalone-zig exit-smoke-standalone-gcc

abort-smoke-zig: $(OUT)/libnelibc-zig.a tools/abort_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin tools/abort_smoke.c $(OUT)/libnelibc-zig.a -o $(OUT)/abort-smoke-zig
	$(OUT)/abort-smoke-zig

abort-smoke-gcc: $(OUT)/libnelibc-gcc.a tools/abort_smoke.c
	gcc -pthread -Iinclude -fno-builtin tools/abort_smoke.c $(OUT)/libnelibc-gcc.a -o $(OUT)/abort-smoke-gcc
	$(OUT)/abort-smoke-gcc

abort-smoke-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/abort_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/abort_smoke.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/abort-smoke-zig-musl
	$(OUT)/abort-smoke-zig-musl

abort-smoke-tcc: $(OUT)/libnelibc-tcc.a tools/abort_smoke.c
	$(TCC) -pthread -Iinclude -fno-builtin -c tools/abort_smoke.c -o $(OUT)/abort-smoke-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -fsanitize=undefined -pthread -Iinclude -fno-builtin $(OUT)/abort-smoke-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/abort-smoke-tcc
	$(OUT)/abort-smoke-tcc

abort-smoke-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/abort_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/abort_smoke.c -o $(OUT)/abort-smoke-standalone-zig
	@test -z "$$($(NM) -u $(OUT)/abort-smoke-standalone-zig)"
	@ulimit -c 0; $(OUT)/abort-smoke-standalone-zig

abort-smoke-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/abort_smoke.c
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/abort_smoke.c -o $(OUT)/abort-smoke-standalone-gcc
	@test -z "$$($(NM) -u $(OUT)/abort-smoke-standalone-gcc)"
	@ulimit -c 0; $(OUT)/abort-smoke-standalone-gcc

abort-smoke-matrix: abort-smoke-zig abort-smoke-gcc abort-smoke-zig-musl abort-smoke-tcc abort-smoke-standalone-zig abort-smoke-standalone-gcc

standalone-adapters = $(addprefix $(OUT)/,$(addsuffix -standalone-$(1).o,$(STANDALONE_ADAPTERS)))
STANDALONE_ADAPTER_DEPS := Makefile src/sys/auxv_linux.h src/netdb_internal.h include/netdb.h include/net/if.h \
	include/ifaddrs.h include/netinet/in.h include/pty.h include/utmp.h include/unistd.h
STANDALONE_ADAPTER_FLAGS := -O2 -DNELIBC_STANDALONE -ffreestanding -fno-builtin \
	-fno-stack-protector -fno-sanitize=all -Iinclude

$(call standalone-adapters,zig): $(OUT)/%-standalone-zig.o: src/%.c $(STANDALONE_ADAPTER_DEPS) | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) $(STANDALONE_ADAPTER_FLAGS) -c $< -o $@

$(OUT)/libnelibc-standalone-zig.a: standalone-zig $(OUT)/dl_standalone-standalone-zig.o $(call standalone-adapters,zig) $(OUT)/dns-name-standalone-zig.o $(call standalone-objs,zig) src/spawn_standalone.nelua src/fcntl_adapter.c src/credential_adapter.c src/stdio_lock_standalone.c src/stdio_startup_stub.c src/environment_adapter.c src/semaphore_adapter.c src/fenv_standalone.nelua include/fenv.h $(OUT)/fenv-standalone-zig.o $(OUT)/complex-abi-x86_64.o $(OUT)/mqueue-adapter-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/fcntl_adapter.c -o $(OUT)/fcntl-adapter-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/credential_adapter.c -o $(OUT)/credential-adapter-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/stdio_lock_standalone.c -o $(OUT)/stdio-lock-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/stdio_startup_stub.c -o $(OUT)/stdio-startup-stub-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -c src/environment_adapter.c -o $(OUT)/environment-adapter-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/semaphore_adapter.c -o $(OUT)/semaphore-adapter-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/exec_adapter.c -o $(OUT)/exec-adapter-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/ipc_adapter.c -o $(OUT)/ipc-adapter-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/stdio_extras_adapter.c -o $(OUT)/stdio-extras-adapter-standalone-zig.o
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/syscall_adapter.c -o $(OUT)/syscall-adapter-standalone-zig.o
	rm -f $@
	$(AR) rcs $@ $(OUT)/string-locale-standalone-zig.o $(OUT)/string-standalone-zig.o $(call standalone-objs,zig) $(OUT)/memory-standalone-zig.o $(OUT)/memory-x86_64-simd.o $(OUT)/ctype-standalone-zig.o $(OUT)/stdlib-standalone-zig.o $(OUT)/locale-standalone-zig.o $(OUT)/stdlib-exit-standalone-zig.o $(OUT)/search-standalone-zig.o $(OUT)/regex-standalone-zig.o $(OUT)/pwd-standalone-zig.o $(OUT)/termios-standalone-zig.o $(OUT)/wordexp-standalone-zig.o $(OUT)/crypt-standalone-zig.o $(OUT)/extras-standalone-zig.o $(OUT)/iconv-standalone-zig.o $(OUT)/stdlib-float-standalone-zig.o $(OUT)/sys-linux-x86_64-standalone-zig.o $(OUT)/sys-linux-x86_64-standalone-zig-asm.o $(OUT)/sys-ops-standalone-zig.o $(OUT)/start-linux-x86_64-standalone-zig.o $(OUT)/errno-standalone-zig.o $(OUT)/thread-standalone-zig.o $(OUT)/alloc-standalone-zig.o $(OUT)/alloc-exports-standalone-zig.o $(OUT)/spawn-standalone-zig.o $(OUT)/unistd-standalone-zig.o $(OUT)/stdio-standalone-zig.o $(OUT)/stdio-varargs-standalone-zig.o $(OUT)/fcntl-adapter-standalone-zig.o $(OUT)/credential-adapter-standalone-zig.o $(OUT)/stdio-lock-standalone-zig.o $(OUT)/stdio-startup-stub-standalone-zig.o $(OUT)/environment-adapter-standalone-zig.o $(OUT)/mqueue-adapter-standalone-zig.o $(OUT)/semaphore-adapter-standalone-zig.o
	$(AR) rcs $@ $(OUT)/math-core-zig.o $(OUT)/fenv-standalone-zig.o
	$(AR) rcs $@ $(OUT)/math-core-x86_64.o
	$(AR) rcs $@ $(OUT)/exec-adapter-standalone-zig.o $(OUT)/syscall-adapter-standalone-zig.o $(OUT)/ipc-adapter-standalone-zig.o $(OUT)/stdio-extras-adapter-standalone-zig.o $(call standalone-adapters,zig) $(OUT)/dns-name-standalone-zig.o $(OUT)/dl_standalone-standalone-zig.o
	$(AR) rcs $@ $(OUT)/setjmp-x86_64.o
	$(AR) rcs $@ $(OUT)/complex-abi-x86_64.o

$(call standalone-adapters,gcc): $(OUT)/%-standalone-gcc.o: src/%.c $(STANDALONE_ADAPTER_DEPS) | $(OUT)
	gcc -fno-tree-loop-distribute-patterns $(STANDALONE_ADAPTER_FLAGS) -c $< -o $@

$(OUT)/libnelibc-standalone-gcc.a: standalone-gcc $(OUT)/dl_standalone-standalone-gcc.o $(call standalone-adapters,gcc) $(OUT)/dns-name-standalone-gcc.o $(call standalone-objs,gcc) src/spawn_standalone.nelua src/fcntl_adapter.c src/credential_adapter.c src/stdio_lock_standalone.c src/stdio_startup_stub.c src/environment_adapter.c src/semaphore_adapter.c src/fenv_standalone.nelua include/fenv.h $(OUT)/fenv-standalone-gcc.o $(OUT)/complex-abi-x86_64.o $(OUT)/mqueue-adapter-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -c src/fcntl_adapter.c -o $(OUT)/fcntl-adapter-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -c src/credential_adapter.c -o $(OUT)/credential-adapter-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -c src/stdio_lock_standalone.c -o $(OUT)/stdio-lock-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -c src/stdio_startup_stub.c -o $(OUT)/stdio-startup-stub-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -c src/environment_adapter.c -o $(OUT)/environment-adapter-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -Iinclude -c src/semaphore_adapter.c -o $(OUT)/semaphore-adapter-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -Iinclude -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -Iinclude -c src/exec_adapter.c -o $(OUT)/exec-adapter-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -Iinclude -c src/ipc_adapter.c -o $(OUT)/ipc-adapter-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -Iinclude -c src/stdio_extras_adapter.c -o $(OUT)/stdio-extras-adapter-standalone-gcc.o
	gcc -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -fno-tree-loop-distribute-patterns -Iinclude -c src/syscall_adapter.c -o $(OUT)/syscall-adapter-standalone-gcc.o
	rm -f $@
	$(AR) rcs $@ $(OUT)/string-locale-standalone-gcc.o $(OUT)/string-standalone-gcc.o $(call standalone-objs,gcc) $(OUT)/memory-standalone-gcc.o $(OUT)/memory-x86_64-simd.o $(OUT)/ctype-standalone-gcc.o $(OUT)/stdlib-standalone-gcc.o $(OUT)/locale-standalone-gcc.o $(OUT)/stdlib-exit-standalone-gcc.o $(OUT)/search-standalone-gcc.o $(OUT)/regex-standalone-gcc.o $(OUT)/pwd-standalone-gcc.o $(OUT)/termios-standalone-gcc.o $(OUT)/wordexp-standalone-gcc.o $(OUT)/crypt-standalone-gcc.o $(OUT)/extras-standalone-gcc.o $(OUT)/iconv-standalone-gcc.o $(OUT)/stdlib-float-standalone-gcc.o $(OUT)/sys-linux-x86_64-standalone-gcc.o $(OUT)/sys-linux-x86_64-standalone-gcc-asm.o $(OUT)/sys-ops-standalone-gcc.o $(OUT)/start-linux-x86_64-standalone-gcc.o $(OUT)/errno-standalone-gcc.o $(OUT)/thread-standalone-gcc.o $(OUT)/alloc-standalone-gcc.o $(OUT)/alloc-exports-standalone-gcc.o $(OUT)/spawn-standalone-gcc.o $(OUT)/unistd-standalone-gcc.o $(OUT)/stdio-standalone-gcc.o $(OUT)/stdio-varargs-standalone-gcc.o $(OUT)/fcntl-adapter-standalone-gcc.o $(OUT)/credential-adapter-standalone-gcc.o $(OUT)/stdio-lock-standalone-gcc.o $(OUT)/stdio-startup-stub-standalone-gcc.o $(OUT)/environment-adapter-standalone-gcc.o $(OUT)/mqueue-adapter-standalone-gcc.o $(OUT)/semaphore-adapter-standalone-gcc.o
	$(AR) rcs $@ $(OUT)/math-core-gcc.o $(OUT)/fenv-standalone-gcc.o
	$(AR) rcs $@ $(OUT)/math-core-x86_64.o
	$(AR) rcs $@ $(OUT)/exec-adapter-standalone-gcc.o $(OUT)/syscall-adapter-standalone-gcc.o $(OUT)/ipc-adapter-standalone-gcc.o $(OUT)/stdio-extras-adapter-standalone-gcc.o $(call standalone-adapters,gcc) $(OUT)/dns-name-standalone-gcc.o $(OUT)/dl_standalone-standalone-gcc.o
	$(AR) rcs $@ $(OUT)/setjmp-x86_64.o
	$(AR) rcs $@ $(OUT)/complex-abi-x86_64.o

$(OUT)/tcc-runtime-standalone: $(TCC_LIBTCC1)
	mkdir -p $@
	cd $@ && $(AR) x $(abspath $(TCC_LIBTCC1)) libtcc1.o va_list.o

$(call standalone-adapters,tcc): $(OUT)/%-standalone-tcc.o: src/%.c $(STANDALONE_ADAPTER_DEPS) | $(OUT)
	$(TCC) $(STANDALONE_ADAPTER_FLAGS) -c $< -o $@

$(OUT)/libnelibc-standalone-tcc.a: standalone-tcc $(OUT)/dl_standalone-standalone-tcc.o $(call standalone-adapters,tcc) $(OUT)/dns-name-standalone-tcc.o $(call standalone-objs,tcc) $(OUT)/tcc-runtime-standalone src/spawn_standalone.nelua src/semaphore_adapter.c src/fenv_standalone.nelua include/fenv.h $(OUT)/fenv-standalone-tcc.o $(OUT)/complex-abi-x86_64.o $(OUT)/mqueue-adapter-standalone-tcc.o
	rm -f $@
	$(TCC) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/semaphore_adapter.c -o $(OUT)/semaphore-adapter-standalone-tcc.o
	$(TCC) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/mqueue_adapter.c -o $(OUT)/mqueue-adapter-standalone-tcc.o
	$(TCC) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/exec_adapter.c -o $(OUT)/exec-adapter-standalone-tcc.o
	$(TCC) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/ipc_adapter.c -o $(OUT)/ipc-adapter-standalone-tcc.o
	$(TCC) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/stdio_extras_adapter.c -o $(OUT)/stdio-extras-adapter-standalone-tcc.o
	$(TCC) -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector -fno-sanitize=all -Iinclude -c src/syscall_adapter.c -o $(OUT)/syscall-adapter-standalone-tcc.o
	$(AR) rcs $@ $(OUT)/string-locale-standalone-tcc.o $(OUT)/string-standalone-tcc.o $(call standalone-objs,tcc) $(OUT)/memory-standalone-tcc.o $(OUT)/memory-tcc-standalone-helper.o $(OUT)/memory-tcc-simd.o $(OUT)/ctype-standalone-tcc.o $(OUT)/stdlib-standalone-tcc.o $(OUT)/locale-standalone-tcc.o $(OUT)/stdlib-exit-standalone-tcc.o $(OUT)/search-standalone-tcc.o $(OUT)/regex-standalone-tcc.o $(OUT)/pwd-standalone-tcc.o $(OUT)/termios-standalone-tcc.o $(OUT)/wordexp-standalone-tcc.o $(OUT)/crypt-standalone-tcc.o $(OUT)/extras-standalone-tcc.o $(OUT)/iconv-standalone-tcc.o $(OUT)/stdlib-float-standalone-tcc.o $(OUT)/sys-linux-x86_64-standalone-tcc.o $(OUT)/sys-linux-x86_64-standalone-tcc-asm.o $(OUT)/sys-ops-standalone-tcc.o $(OUT)/start-linux-x86_64-standalone-tcc.o $(OUT)/errno-standalone-tcc.o $(OUT)/thread-standalone-tcc.o $(OUT)/alloc-standalone-tcc.o $(OUT)/alloc-exports-standalone-tcc.o $(OUT)/spawn-standalone-tcc.o $(OUT)/unistd-standalone-tcc.o $(OUT)/stdio-standalone-tcc.o $(OUT)/stdio-varargs-standalone-tcc.o $(OUT)/fcntl-adapter-standalone-tcc.o $(OUT)/credential-adapter-standalone-tcc.o $(OUT)/stdio-lock-standalone-tcc.o $(OUT)/stdio-startup-stub-standalone-tcc.o $(OUT)/environment-adapter-standalone-tcc.o $(OUT)/mqueue-adapter-standalone-tcc.o $(OUT)/semaphore-adapter-standalone-tcc.o $(OUT)/tcc-runtime-standalone/libtcc1.o $(OUT)/tcc-runtime-standalone/va_list.o
	$(AR) rcs $@ $(OUT)/math-core-tcc.o $(OUT)/fenv-standalone-tcc.o
	$(AR) rcs $@ $(OUT)/math-core-x86_64.o
	$(AR) rcs $@ $(OUT)/exec-adapter-standalone-tcc.o $(OUT)/syscall-adapter-standalone-tcc.o $(OUT)/ipc-adapter-standalone-tcc.o $(OUT)/stdio-extras-adapter-standalone-tcc.o $(call standalone-adapters,tcc) $(OUT)/dns-name-standalone-tcc.o $(OUT)/dl_standalone-standalone-tcc.o
	$(AR) rcs $@ $(OUT)/setjmp-x86_64.o
	$(AR) rcs $@ $(OUT)/complex-abi-x86_64.o

lib-standalone-zig: $(OUT)/libnelibc-standalone-zig.a
lib-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a
lib-standalone-tcc: $(OUT)/libnelibc-standalone-tcc.a

NETDB_SMOKE_FLAGS := -DNELIBC_STANDALONE -ffreestanding -fno-builtin -fno-stack-protector \
	-nostdlib -static -no-pie -fno-pie -fno-sanitize=all -Iinclude \
	-Wl,-e,_start,--wrap=fopen,--wrap=connect,--wrap=getifaddrs,--wrap=freeifaddrs

$(OUT)/netdb-smoke-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/netdb_smoke.c
	gcc $(NETDB_SMOKE_FLAGS) tools/netdb_smoke.c $< -o $@

$(OUT)/netdb-smoke-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/netdb_smoke.c
	$(ZIG) cc $(ZIGFLAGS) $(NETDB_SMOKE_FLAGS) tools/netdb_smoke.c $< -o $@

$(OUT)/netdb-smoke-standalone-tcc: $(OUT)/libnelibc-standalone-tcc.a tools/netdb_smoke.c
	$(ZIG) cc $(ZIGFLAGS) $(NETDB_SMOKE_FLAGS) tools/netdb_smoke.c $< -o $@

.PHONY: smoke-netdb-standalone-gcc smoke-netdb-standalone-zig smoke-netdb-standalone-tcc
smoke-netdb-standalone-tcc: $(OUT)/netdb-smoke-standalone-tcc
	python3 tools/netdb_dns_fixture.py $<

smoke-netdb-standalone-gcc: $(OUT)/netdb-smoke-standalone-gcc
	python3 tools/netdb_dns_fixture.py $<

smoke-netdb-standalone-zig: $(OUT)/netdb-smoke-standalone-zig
	python3 tools/netdb_dns_fixture.py $<

SOCKET_BENCH_CPU ?=
SOCKET_BENCH_FLAGS := -O2 -fno-builtin
SOCKET_BENCH_STATIC_FLAGS := -DNELIBC_STANDALONE -ffreestanding -fno-stack-protector \
	-fno-pie -nostdlib -static -no-pie -Wl,-e,_start -Iinclude

$(OUT)/socket-batch-glibc: tools/socket_batch_bench.c | $(OUT)
	gcc $(SOCKET_BENCH_FLAGS) $< -o $@

$(OUT)/socket-batch-gcc $(OUT)/socket-batch-zig: $(OUT)/socket-batch-%: tools/socket_batch_bench.c $(OUT)/libnelibc-standalone-%.a
	gcc $(SOCKET_BENCH_FLAGS) $(SOCKET_BENCH_STATIC_FLAGS) $^ -o $@

.PHONY: shootout-socket-batch
shootout-socket-batch: $(OUT)/socket-batch-glibc $(OUT)/socket-batch-gcc $(OUT)/socket-batch-zig
	python3 tools/socket_batch_shootout.py $(if $(SOCKET_BENCH_CPU),--cpu $(SOCKET_BENCH_CPU)) \
		$(OUT)/socket-batch-samples.csv glibc=$(OUT)/socket-batch-glibc \
		nelibc-gcc=$(OUT)/socket-batch-gcc nelibc-zig=$(OUT)/socket-batch-zig

smoke-lib-standalone-zig: $(OUT)/libnelibc-standalone-zig.a
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/syscall_smoke.c tools/syscall_interpose_smoke.c $(OUT)/tls-fixture-standalone-zig.o $(OUT)/tls-alignment-fixture-standalone-zig.o -o $(OUT)/smoke-lib-standalone-zig
	@test -z "$$(nm -u $(OUT)/smoke-lib-standalone-zig)"
	NELIBC_GETENV_PROBE=visible $(OUT)/smoke-lib-standalone-zig

smoke-lib-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/syscall_smoke.c tools/syscall_interpose_smoke.c $(OUT)/tls-fixture-standalone-gcc.o $(OUT)/tls-alignment-fixture-standalone-gcc.o -o $(OUT)/smoke-lib-standalone-gcc
	@test -z "$$(nm -u $(OUT)/smoke-lib-standalone-gcc)"
	NELIBC_GETENV_PROBE=visible $(OUT)/smoke-lib-standalone-gcc

lib-consumer-standalone-zig: $(OUT)/libnelibc-standalone-zig.a
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/lib_consumer_smoke.c -o $(OUT)/lib-consumer-standalone-zig
	@test -z "$$(nm -u $(OUT)/lib-consumer-standalone-zig)"
	$(OUT)/lib-consumer-standalone-zig

lib-consumer-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/lib_consumer_smoke.c -o $(OUT)/lib-consumer-standalone-gcc
	@test -z "$$(nm -u $(OUT)/lib-consumer-standalone-gcc)"
	$(OUT)/lib-consumer-standalone-gcc

lib-consumer-standalone-tcc: $(OUT)/libnelibc-standalone-tcc.a
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-tcc.a -Wl,--no-whole-archive -Iinclude tools/lib_consumer_smoke.c -o $(OUT)/lib-consumer-standalone-tcc
	@test -z "$$(nm -u $(OUT)/lib-consumer-standalone-tcc)"
	$(OUT)/lib-consumer-standalone-tcc

lib-consumer-link-standalone-tcc: lib-consumer-standalone-tcc

# The application replaces malloc/realloc/free (then also aligned_alloc) while
# the archive is linked with --whole-archive; see docs/implementation-catalog.md.
malloc-replace-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/malloc_replace_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/malloc_replace_smoke.c -o $(OUT)/malloc-replace-standalone-zig
	@test -z "$$(nm -u $(OUT)/malloc-replace-standalone-zig)"
	$(OUT)/malloc-replace-standalone-zig
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -DREPLACE_ALIGNED -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/malloc_replace_smoke.c -o $(OUT)/malloc-replace-standalone-zig-aligned
	@test -z "$$(nm -u $(OUT)/malloc-replace-standalone-zig-aligned)"
	$(OUT)/malloc-replace-standalone-zig-aligned

malloc-replace-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/malloc_replace_smoke.c
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/malloc_replace_smoke.c -o $(OUT)/malloc-replace-standalone-gcc
	@test -z "$$(nm -u $(OUT)/malloc-replace-standalone-gcc)"
	$(OUT)/malloc-replace-standalone-gcc
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -DREPLACE_ALIGNED -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/malloc_replace_smoke.c -o $(OUT)/malloc-replace-standalone-gcc-aligned
	@test -z "$$(nm -u $(OUT)/malloc-replace-standalone-gcc-aligned)"
	$(OUT)/malloc-replace-standalone-gcc-aligned

malloc-replace-standalone-tcc: $(OUT)/libnelibc-standalone-tcc.a tools/malloc_replace_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-tcc.a -Wl,--no-whole-archive -Iinclude tools/malloc_replace_smoke.c -o $(OUT)/malloc-replace-standalone-tcc
	@test -z "$$(nm -u $(OUT)/malloc-replace-standalone-tcc)"
	$(OUT)/malloc-replace-standalone-tcc
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -DREPLACE_ALIGNED -Wl,--whole-archive $(OUT)/libnelibc-standalone-tcc.a -Wl,--no-whole-archive -Iinclude tools/malloc_replace_smoke.c -o $(OUT)/malloc-replace-standalone-tcc-aligned
	@test -z "$$(nm -u $(OUT)/malloc-replace-standalone-tcc-aligned)"
	$(OUT)/malloc-replace-standalone-tcc-aligned

malloc-replace-standalone-matrix: malloc-replace-standalone-zig malloc-replace-standalone-gcc malloc-replace-standalone-tcc

.PHONY: malloc-replace-standalone-zig malloc-replace-standalone-gcc malloc-replace-standalone-tcc malloc-replace-standalone-matrix

$(OUT)/pthread-tls-fixture.o: tools/tls_fixture.nelua | $(OUT)
	$(NELUA) -B -r --cc '$(ZIG) cc $(ZIGFLAGS)' --cflags='-fno-builtin -ffreestanding -fno-stack-protector -ftls-model=local-exec' -o $@ $<

$(OUT)/pthread-tls-alignment-fixture.o: tools/tls_alignment_fixture.c | $(OUT)
	$(ZIG) cc $(ZIGFLAGS) -c -std=c11 -ffreestanding -fno-stack-protector -fno-builtin -fno-sanitize=all -ftls-model=local-exec $< -o $@

pthread-standalone-zig: $(OUT)/libnelibc-standalone-zig.a $(OUT)/pthread-tls-fixture.o $(OUT)/pthread-tls-alignment-fixture.o tools/pthread_standalone_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/pthread_standalone_smoke.c $(OUT)/pthread-tls-fixture.o $(OUT)/pthread-tls-alignment-fixture.o -o $(OUT)/pthread-smoke-standalone-zig
	@test -z "$$(nm -u $(OUT)/pthread-smoke-standalone-zig)"
	$(OUT)/pthread-smoke-standalone-zig

pthread-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a $(OUT)/pthread-tls-fixture.o $(OUT)/pthread-tls-alignment-fixture.o tools/pthread_standalone_smoke.c
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/pthread_standalone_smoke.c $(OUT)/pthread-tls-fixture.o $(OUT)/pthread-tls-alignment-fixture.o -o $(OUT)/pthread-smoke-standalone-gcc
	@test -z "$$(nm -u $(OUT)/pthread-smoke-standalone-gcc)"
	$(OUT)/pthread-smoke-standalone-gcc

pthread-standalone-tcc: $(OUT)/libnelibc-standalone-tcc.a $(OUT)/pthread-tls-fixture.o $(OUT)/pthread-tls-alignment-fixture.o tools/pthread_standalone_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-tcc.a -Wl,--no-whole-archive -Iinclude tools/pthread_standalone_smoke.c $(OUT)/pthread-tls-fixture.o $(OUT)/pthread-tls-alignment-fixture.o -o $(OUT)/pthread-smoke-standalone-tcc
	@test -z "$$(nm -u $(OUT)/pthread-smoke-standalone-tcc)"
	$(OUT)/pthread-smoke-standalone-tcc

pthread-standalone-matrix: pthread-standalone-zig pthread-standalone-gcc pthread-standalone-tcc

pthread-exit-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/pthread_exit_tsd_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/pthread_exit_tsd_smoke.c -o $(OUT)/pthread-exit-tsd-standalone-zig
	@test -z "$$($(NM) -u $(OUT)/pthread-exit-tsd-standalone-zig)"
	$(OUT)/pthread-exit-tsd-standalone-zig

pthread-exit-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/pthread_exit_tsd_smoke.c
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/pthread_exit_tsd_smoke.c -o $(OUT)/pthread-exit-tsd-standalone-gcc
	@test -z "$$($(NM) -u $(OUT)/pthread-exit-tsd-standalone-gcc)"
	$(OUT)/pthread-exit-tsd-standalone-gcc

pthread-exit-standalone-tcc: $(OUT)/libnelibc-standalone-tcc.a tools/pthread_exit_tsd_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-tcc.a -Wl,--no-whole-archive -Iinclude tools/pthread_exit_tsd_smoke.c -o $(OUT)/pthread-exit-tsd-standalone-tcc
	@test -z "$$($(NM) -u $(OUT)/pthread-exit-tsd-standalone-tcc)"
	$(OUT)/pthread-exit-tsd-standalone-tcc

pthread-exit-standalone-matrix: pthread-exit-standalone-zig pthread-exit-standalone-gcc pthread-exit-standalone-tcc

.PHONY: pthread-standalone-zig pthread-standalone-gcc pthread-standalone-tcc pthread-standalone-matrix pthread-exit-standalone-zig pthread-exit-standalone-gcc pthread-exit-standalone-tcc pthread-exit-standalone-matrix

sem-clockwait-musl-smoke: $(OUT)/libnelibc-zig-musl.a tools/sem_clockwait_musl_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/sem_clockwait_musl_smoke.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/sem-clockwait-musl-smoke
	$(OUT)/sem-clockwait-musl-smoke

.PHONY: sem-clockwait-musl-smoke

sem-clockwait-shootout-zig: $(OUT)/libnelibc-zig.a tools/sem_clockwait_shootout.c
	$(ZIG) cc $(ZIGFLAGS) -pthread -ldl -Iinclude -fno-builtin tools/sem_clockwait_shootout.c $(OUT)/libnelibc-zig.a -o $(OUT)/sem-clockwait-shootout-zig
	$(OUT)/sem-clockwait-shootout-zig | tee $(OUT)/sem-clockwait-shootout-zig.csv

.PHONY: sem-clockwait-shootout-zig

rand-r-diff-standalone-zig: $(OUT)/libnelibc-standalone-zig.a
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/rand_r_diff.c -o $(OUT)/rand-r-diff-standalone-zig
	@test -z "$$(nm -u $(OUT)/rand-r-diff-standalone-zig)"
	$(OUT)/rand-r-diff-standalone-zig

rand-r-diff-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/rand_r_diff.c -o $(OUT)/rand-r-diff-standalone-gcc
	@test -z "$$(nm -u $(OUT)/rand-r-diff-standalone-gcc)"
	$(OUT)/rand-r-diff-standalone-gcc

rand-r-diff-standalone-matrix: rand-r-diff-standalone-zig rand-r-diff-standalone-gcc

lib-consumer-standalone-matrix: lib-consumer-standalone-zig lib-consumer-standalone-gcc lib-consumer-standalone-tcc malloc-replace-standalone-matrix rand-r-diff-standalone-matrix pthread-standalone-matrix

smoke-lib-standalone-matrix: smoke-lib-standalone-zig smoke-lib-standalone-gcc

locale-format-diff-zig: $(OUT)/libnelibc-standalone-zig.a
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/locale_format_diff.c -o $(OUT)/locale-format-host-zig
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/locale_format_diff.c -o $(OUT)/locale-format-nelibc-zig
	$(OUT)/locale-format-host-zig > $(OUT)/locale-format-host-zig.txt
	$(OUT)/locale-format-nelibc-zig > $(OUT)/locale-format-nelibc-zig.txt
	diff -u $(OUT)/locale-format-host-zig.txt $(OUT)/locale-format-nelibc-zig.txt

locale-format-diff-gcc: $(OUT)/libnelibc-standalone-gcc.a
	gcc -Iinclude -fno-builtin tools/locale_format_diff.c -o $(OUT)/locale-format-host-gcc
	gcc -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -fno-tree-loop-distribute-patterns -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/locale_format_diff.c -o $(OUT)/locale-format-nelibc-gcc
	$(OUT)/locale-format-host-gcc > $(OUT)/locale-format-host-gcc.txt
	$(OUT)/locale-format-nelibc-gcc > $(OUT)/locale-format-nelibc-gcc.txt
	diff -u $(OUT)/locale-format-host-gcc.txt $(OUT)/locale-format-nelibc-gcc.txt

locale-format-diff-tcc: $(OUT)/libnelibc-standalone-tcc.a
	$(TCC) -Iinclude -fno-builtin tools/locale_format_diff.c -o $(OUT)/locale-format-host-tcc
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-tcc.a -Wl,--no-whole-archive -Iinclude tools/locale_format_diff.c -o $(OUT)/locale-format-nelibc-tcc
	$(OUT)/locale-format-host-tcc > $(OUT)/locale-format-host-tcc.txt
	$(OUT)/locale-format-nelibc-tcc > $(OUT)/locale-format-nelibc-tcc.txt
	diff -u $(OUT)/locale-format-host-tcc.txt $(OUT)/locale-format-nelibc-tcc.txt

locale-format-diff-matrix: locale-format-diff-zig locale-format-diff-gcc locale-format-diff-tcc

locale-format-hybrid-diff-zig: $(OUT)/libnelibc-zig.a
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/locale_format_diff.c -o $(OUT)/locale-format-hybrid-host-zig
	$(ZIG) cc $(ZIGFLAGS) -Iinclude -fno-builtin tools/locale_format_diff.c $(OUT)/libnelibc-zig.a -o $(OUT)/locale-format-hybrid-nelibc-zig
	$(OUT)/locale-format-hybrid-host-zig > $(OUT)/locale-format-hybrid-host-zig.txt
	$(OUT)/locale-format-hybrid-nelibc-zig > $(OUT)/locale-format-hybrid-nelibc-zig.txt
	diff -u $(OUT)/locale-format-hybrid-host-zig.txt $(OUT)/locale-format-hybrid-nelibc-zig.txt

locale-format-hybrid-diff-gcc: $(OUT)/libnelibc-gcc.a
	gcc -Iinclude -fno-builtin tools/locale_format_diff.c -o $(OUT)/locale-format-hybrid-host-gcc
	gcc -Iinclude -fno-builtin tools/locale_format_diff.c $(OUT)/libnelibc-gcc.a -o $(OUT)/locale-format-hybrid-nelibc-gcc
	$(OUT)/locale-format-hybrid-host-gcc > $(OUT)/locale-format-hybrid-host-gcc.txt
	$(OUT)/locale-format-hybrid-nelibc-gcc > $(OUT)/locale-format-hybrid-nelibc-gcc.txt
	diff -u $(OUT)/locale-format-hybrid-host-gcc.txt $(OUT)/locale-format-hybrid-nelibc-gcc.txt

locale-format-hybrid-diff-zig-musl: $(OUT)/libnelibc-zig-musl.a
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin tools/locale_format_diff.c -o $(OUT)/locale-format-hybrid-host-zig-musl
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/locale_format_diff.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/locale-format-hybrid-nelibc-zig-musl
	$(OUT)/locale-format-hybrid-host-zig-musl > $(OUT)/locale-format-hybrid-host-zig-musl.txt
	$(OUT)/locale-format-hybrid-nelibc-zig-musl > $(OUT)/locale-format-hybrid-nelibc-zig-musl.txt
	diff -u $(OUT)/locale-format-hybrid-host-zig-musl.txt $(OUT)/locale-format-hybrid-nelibc-zig-musl.txt

locale-format-hybrid-diff-tcc: $(OUT)/libnelibc-tcc.a
	$(TCC) -Iinclude -fno-builtin tools/locale_format_diff.c -o $(OUT)/locale-format-hybrid-host-tcc
	$(TCC) -Iinclude -fno-builtin tools/locale_format_diff.c $(OUT)/libnelibc-tcc.a -o $(OUT)/locale-format-hybrid-nelibc-tcc
	$(OUT)/locale-format-hybrid-host-tcc > $(OUT)/locale-format-hybrid-host-tcc.txt
	$(OUT)/locale-format-hybrid-nelibc-tcc > $(OUT)/locale-format-hybrid-nelibc-tcc.txt
	diff -u $(OUT)/locale-format-hybrid-host-tcc.txt $(OUT)/locale-format-hybrid-nelibc-tcc.txt

locale-format-hybrid-diff-matrix: locale-format-hybrid-diff-zig locale-format-hybrid-diff-gcc locale-format-hybrid-diff-zig-musl locale-format-hybrid-diff-tcc

spawn-smoke-standalone-zig: $(OUT)/libnelibc-standalone-zig.a tools/spawn_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -Iinclude tools/spawn_smoke.c -o $(OUT)/spawn-smoke-standalone-zig
	@test -z "$$($(NM) -u $(OUT)/spawn-smoke-standalone-zig)"
	$(OUT)/spawn-smoke-standalone-zig

spawn-smoke-standalone-gcc: $(OUT)/libnelibc-standalone-gcc.a tools/spawn_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -Iinclude tools/spawn_smoke.c -o $(OUT)/spawn-smoke-standalone-gcc
	@test -z "$$($(NM) -u $(OUT)/spawn-smoke-standalone-gcc)"
	$(OUT)/spawn-smoke-standalone-gcc

spawn-smoke-standalone-tcc: $(OUT)/libnelibc-standalone-tcc.a tools/spawn_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -fno-sanitize=all -Wl,-e,_start -Wl,--build-id=none -Wl,--whole-archive $(OUT)/libnelibc-standalone-tcc.a -Wl,--no-whole-archive -Iinclude tools/spawn_smoke.c -o $(OUT)/spawn-smoke-standalone-tcc
	@test -z "$$($(NM) -u $(OUT)/spawn-smoke-standalone-tcc)"
	$(OUT)/spawn-smoke-standalone-tcc

spawn-smoke-resetids-userns: spawn-smoke-standalone-zig tools/spawn_resetids_userns.sh
	sh tools/spawn_resetids_userns.sh $(OUT)/spawn-smoke-standalone-zig

spawn-smoke-standalone-matrix: spawn-smoke-standalone-zig spawn-smoke-standalone-gcc spawn-smoke-standalone-tcc spawn-smoke-resetids-userns

spawn-hybrid-smoke-zig: $(OUT)/libnelibc-zig.a tools/spawn_hybrid_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin tools/spawn_hybrid_smoke.c $(OUT)/libnelibc-zig.a -o $(OUT)/spawn-hybrid-smoke-zig
	$(OUT)/spawn-hybrid-smoke-zig

spawn-hybrid-smoke-gcc: $(OUT)/libnelibc-gcc.a tools/spawn_hybrid_smoke.c
	gcc -pthread -Iinclude -fno-builtin tools/spawn_hybrid_smoke.c $(OUT)/libnelibc-gcc.a -o $(OUT)/spawn-hybrid-smoke-gcc
	$(OUT)/spawn-hybrid-smoke-gcc

spawn-hybrid-smoke-zig-musl: $(OUT)/libnelibc-zig-musl.a tools/spawn_hybrid_smoke.c
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -pthread -Iinclude -fno-builtin $(MUSL_STDIO_WRAP_FLAGS) tools/spawn_hybrid_smoke.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/spawn-hybrid-smoke-zig-musl
	$(OUT)/spawn-hybrid-smoke-zig-musl

spawn-hybrid-smoke-tcc: $(OUT)/libnelibc-tcc.a tools/spawn_hybrid_smoke.c
	$(TCC) -pthread -Iinclude -fno-builtin -c tools/spawn_hybrid_smoke.c -o $(OUT)/spawn-hybrid-smoke-tcc.o
	$(ZIG) cc $(ZIGFLAGS) -pthread -Iinclude -fno-builtin $(OUT)/spawn-hybrid-smoke-tcc.o $(OUT)/libnelibc-tcc.a $(TCC_LIBTCC1) -o $(OUT)/spawn-hybrid-smoke-tcc
	$(OUT)/spawn-hybrid-smoke-tcc

spawn-hybrid-smoke-matrix: spawn-hybrid-smoke-zig spawn-hybrid-smoke-gcc spawn-hybrid-smoke-zig-musl spawn-hybrid-smoke-tcc


.PHONY: spawn-hybrid-smoke-zig spawn-hybrid-smoke-gcc spawn-hybrid-smoke-zig-musl spawn-hybrid-smoke-tcc spawn-hybrid-smoke-matrix
.PHONY: lib-standalone-zig lib-standalone-gcc lib-standalone-tcc smoke-lib-standalone-zig smoke-lib-standalone-gcc smoke-lib-standalone-matrix lib-consumer-standalone-zig lib-consumer-standalone-gcc lib-consumer-link-standalone-tcc lib-consumer-standalone-matrix rand-r-diff-standalone-zig rand-diff-standalone-gcc rand-diff-standalone-matrix exit-smoke-standalone-zig exit-smoke-standalone-gcc exit-smoke-standalone-matrix abort-smoke-zig abort-smoke-gcc abort-smoke-zig-musl abort-smoke-tcc abort-smoke-standalone-zig abort-smoke-standalone-gcc abort-smoke-matrix locale-format-diff-zig locale-format-diff-gcc locale-format-diff-tcc locale-format-diff-matrix spawn-smoke-standalone-zig spawn-smoke-standalone-gcc spawn-smoke-standalone-tcc spawn-smoke-standalone-matrix spawn-smoke-resetids-userns

clean:
	rm -rf $(OUT)

.PHONY: memory-size-shootout-matrix memcmp-size-shootout-matrix

# Compare shared termios attributes with each host ABI and standalone's musl ABI.
.PHONY: termios-attr-diff
termios-attr-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/termios_attr_probe.c
	gcc -O2 -fno-builtin tools/termios_attr_probe.c -o $(OUT)/termios-attr-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/termios_attr_probe.c -o $(OUT)/termios-attr-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/termios_attr_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/termios-attr-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/termios_attr_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/termios-attr-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/termios_attr_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/termios-attr-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/termios_attr_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/termios-attr-standalone-zig
	$(OUT)/termios-attr-host-gcc > $(OUT)/termios-attr-host-gcc.csv
	$(OUT)/termios-attr-host-musl > $(OUT)/termios-attr-host-musl.csv
	$(OUT)/termios-attr-nelibc-gcc > $(OUT)/termios-attr-nelibc-gcc.csv
	$(OUT)/termios-attr-nelibc-musl > $(OUT)/termios-attr-nelibc-musl.csv
	$(OUT)/termios-attr-standalone-gcc > $(OUT)/termios-attr-standalone-gcc.csv
	$(OUT)/termios-attr-standalone-zig > $(OUT)/termios-attr-standalone-zig.csv
	diff -u $(OUT)/termios-attr-host-gcc.csv $(OUT)/termios-attr-nelibc-gcc.csv
	diff -u $(OUT)/termios-attr-host-musl.csv $(OUT)/termios-attr-nelibc-musl.csv
	diff -u $(OUT)/termios-attr-host-musl.csv $(OUT)/termios-attr-standalone-gcc.csv
	diff -u $(OUT)/termios-attr-host-musl.csv $(OUT)/termios-attr-standalone-zig.csv

.PHONY: termios-attr-shootout
TERM_BENCH_CPU ?= 0
termios-attr-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/termios_attr_bench.c tools/termios_attr_summary.py
	gcc -O2 -fno-builtin tools/termios_attr_bench.c -o $(OUT)/termios-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/termios_attr_bench.c -o $(OUT)/termios-bench-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/termios_attr_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/termios-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/termios_attr_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/termios-bench-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/termios_attr_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/termios-bench-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/termios_attr_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/termios-bench-standalone-zig
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/termios-attr-shootout.csv
	taskset -c $(TERM_BENCH_CPU) $(OUT)/termios-bench-host-gcc host-gcc >> $(OUT)/termios-attr-shootout.csv
	taskset -c $(TERM_BENCH_CPU) $(OUT)/termios-bench-host-musl host-musl >> $(OUT)/termios-attr-shootout.csv
	taskset -c $(TERM_BENCH_CPU) $(OUT)/termios-bench-nelibc-gcc nelibc-gcc >> $(OUT)/termios-attr-shootout.csv
	taskset -c $(TERM_BENCH_CPU) $(OUT)/termios-bench-nelibc-musl nelibc-musl >> $(OUT)/termios-attr-shootout.csv
	taskset -c $(TERM_BENCH_CPU) $(OUT)/termios-bench-standalone-gcc standalone-gcc >> $(OUT)/termios-attr-shootout.csv
	taskset -c $(TERM_BENCH_CPU) $(OUT)/termios-bench-standalone-zig standalone-zig >> $(OUT)/termios-attr-shootout.csv
	python3 tools/termios_attr_summary.py $(OUT)/termios-attr-shootout.csv > $(OUT)/termios-attr-shootout.md

.PHONY: inotify-epoll-diff
inotify-epoll-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/inotify_epoll_probe.c
	gcc -O2 -fno-builtin tools/inotify_epoll_probe.c -o $(OUT)/inotify-epoll-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/inotify_epoll_probe.c -o $(OUT)/inotify-epoll-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/inotify_epoll_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/inotify-epoll-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/inotify_epoll_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/inotify-epoll-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/inotify_epoll_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/inotify-epoll-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/inotify_epoll_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/inotify-epoll-standalone-zig
	$(OUT)/inotify-epoll-host-gcc > $(OUT)/inotify-epoll-host-gcc.csv
	$(OUT)/inotify-epoll-host-musl > $(OUT)/inotify-epoll-host-musl.csv
	$(OUT)/inotify-epoll-nelibc-gcc > $(OUT)/inotify-epoll-nelibc-gcc.csv
	$(OUT)/inotify-epoll-nelibc-musl > $(OUT)/inotify-epoll-nelibc-musl.csv
	$(OUT)/inotify-epoll-standalone-gcc > $(OUT)/inotify-epoll-standalone-gcc.csv
	$(OUT)/inotify-epoll-standalone-zig > $(OUT)/inotify-epoll-standalone-zig.csv
	diff -u $(OUT)/inotify-epoll-host-gcc.csv $(OUT)/inotify-epoll-nelibc-gcc.csv
	diff -u $(OUT)/inotify-epoll-host-musl.csv $(OUT)/inotify-epoll-nelibc-musl.csv
	diff -u $(OUT)/inotify-epoll-host-musl.csv $(OUT)/inotify-epoll-standalone-gcc.csv
	diff -u $(OUT)/inotify-epoll-host-musl.csv $(OUT)/inotify-epoll-standalone-zig.csv

.PHONY: inotify-epoll-shootout
INOTIFY_BENCH_CPU ?= 0
inotify-epoll-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/inotify_epoll_bench.c tools/inotify_epoll_summary.py
	gcc -O2 -fno-builtin tools/inotify_epoll_bench.c -o $(OUT)/inotify-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/inotify_epoll_bench.c -o $(OUT)/inotify-bench-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/inotify_epoll_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/inotify-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/inotify_epoll_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/inotify-bench-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/inotify_epoll_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/inotify-bench-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/inotify_epoll_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/inotify-bench-standalone-zig
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/inotify-epoll-shootout.csv
	taskset -c $(INOTIFY_BENCH_CPU) $(OUT)/inotify-bench-host-gcc host-gcc >> $(OUT)/inotify-epoll-shootout.csv
	taskset -c $(INOTIFY_BENCH_CPU) $(OUT)/inotify-bench-host-musl host-musl >> $(OUT)/inotify-epoll-shootout.csv
	taskset -c $(INOTIFY_BENCH_CPU) $(OUT)/inotify-bench-nelibc-gcc nelibc-gcc >> $(OUT)/inotify-epoll-shootout.csv
	taskset -c $(INOTIFY_BENCH_CPU) $(OUT)/inotify-bench-nelibc-musl nelibc-musl >> $(OUT)/inotify-epoll-shootout.csv
	taskset -c $(INOTIFY_BENCH_CPU) $(OUT)/inotify-bench-standalone-gcc standalone-gcc >> $(OUT)/inotify-epoll-shootout.csv
	taskset -c $(INOTIFY_BENCH_CPU) $(OUT)/inotify-bench-standalone-zig standalone-zig >> $(OUT)/inotify-epoll-shootout.csv
	python3 tools/inotify_epoll_summary.py $(OUT)/inotify-epoll-shootout.csv > $(OUT)/inotify-epoll-shootout.md

.PHONY: statfs-sysinfo-diff
statfs-sysinfo-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/statfs_sysinfo_probe.c
	gcc -O2 -fno-builtin tools/statfs_sysinfo_probe.c -o $(OUT)/statfs-sysinfo-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/statfs_sysinfo_probe.c -o $(OUT)/statfs-sysinfo-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/statfs_sysinfo_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/statfs-sysinfo-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/statfs_sysinfo_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/statfs-sysinfo-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/statfs_sysinfo_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/statfs-sysinfo-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/statfs_sysinfo_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/statfs-sysinfo-standalone-zig
	$(OUT)/statfs-sysinfo-host-gcc > $(OUT)/statfs-sysinfo-host-gcc.csv
	$(OUT)/statfs-sysinfo-host-musl > $(OUT)/statfs-sysinfo-host-musl.csv
	$(OUT)/statfs-sysinfo-nelibc-gcc > $(OUT)/statfs-sysinfo-nelibc-gcc.csv
	$(OUT)/statfs-sysinfo-nelibc-musl > $(OUT)/statfs-sysinfo-nelibc-musl.csv
	$(OUT)/statfs-sysinfo-standalone-gcc > $(OUT)/statfs-sysinfo-standalone-gcc.csv
	$(OUT)/statfs-sysinfo-standalone-zig > $(OUT)/statfs-sysinfo-standalone-zig.csv
	diff -u $(OUT)/statfs-sysinfo-host-gcc.csv $(OUT)/statfs-sysinfo-nelibc-gcc.csv
	diff -u $(OUT)/statfs-sysinfo-host-musl.csv $(OUT)/statfs-sysinfo-nelibc-musl.csv
	diff -u $(OUT)/statfs-sysinfo-host-musl.csv $(OUT)/statfs-sysinfo-standalone-gcc.csv
	diff -u $(OUT)/statfs-sysinfo-host-musl.csv $(OUT)/statfs-sysinfo-standalone-zig.csv

.PHONY: statfs-sysinfo-shootout
STATFS_BENCH_CPU ?= 0
statfs-sysinfo-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/statfs_sysinfo_bench.c tools/statfs_sysinfo_summary.py
	gcc -O2 -fno-builtin tools/statfs_sysinfo_bench.c -o $(OUT)/statfs-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/statfs_sysinfo_bench.c -o $(OUT)/statfs-bench-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/statfs_sysinfo_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/statfs-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/statfs_sysinfo_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/statfs-bench-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/statfs_sysinfo_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/statfs-bench-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/statfs_sysinfo_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/statfs-bench-standalone-zig
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/statfs-sysinfo-shootout.csv
	taskset -c $(STATFS_BENCH_CPU) $(OUT)/statfs-bench-host-gcc host-gcc >> $(OUT)/statfs-sysinfo-shootout.csv
	taskset -c $(STATFS_BENCH_CPU) $(OUT)/statfs-bench-host-musl host-musl >> $(OUT)/statfs-sysinfo-shootout.csv
	taskset -c $(STATFS_BENCH_CPU) $(OUT)/statfs-bench-nelibc-gcc nelibc-gcc >> $(OUT)/statfs-sysinfo-shootout.csv
	taskset -c $(STATFS_BENCH_CPU) $(OUT)/statfs-bench-nelibc-musl nelibc-musl >> $(OUT)/statfs-sysinfo-shootout.csv
	taskset -c $(STATFS_BENCH_CPU) $(OUT)/statfs-bench-standalone-gcc standalone-gcc >> $(OUT)/statfs-sysinfo-shootout.csv
	taskset -c $(STATFS_BENCH_CPU) $(OUT)/statfs-bench-standalone-zig standalone-zig >> $(OUT)/statfs-sysinfo-shootout.csv
	python3 tools/statfs_sysinfo_summary.py $(OUT)/statfs-sysinfo-shootout.csv > $(OUT)/statfs-sysinfo-shootout.md

.PHONY: cpu-info-diff cpu-info-shootout
CPU_INFO_BENCH_CPU ?= 0
cpu-info-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/cpu_info_probe.c
	gcc -O2 -fno-builtin tools/cpu_info_probe.c -o $(OUT)/cpu-info-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/cpu_info_probe.c -o $(OUT)/cpu-info-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/cpu_info_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/cpu-info-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/cpu_info_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/cpu-info-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/cpu_info_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/cpu-info-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/cpu_info_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/cpu-info-standalone-zig
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl standalone-gcc standalone-zig; do taskset -c $(CPU_INFO_BENCH_CPU) $(OUT)/cpu-info-$$profile > $(OUT)/cpu-info-$$profile.csv || exit; done
	diff -u $(OUT)/cpu-info-host-gcc.csv $(OUT)/cpu-info-nelibc-gcc.csv
	diff -u $(OUT)/cpu-info-host-musl.csv $(OUT)/cpu-info-nelibc-musl.csv
	diff -u $(OUT)/cpu-info-host-musl.csv $(OUT)/cpu-info-standalone-gcc.csv
	diff -u $(OUT)/cpu-info-host-musl.csv $(OUT)/cpu-info-standalone-zig.csv

cpu-info-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/cpu_info_bench.c tools/cpu_info_summary.py
	gcc -O2 -fno-builtin tools/cpu_info_bench.c -o $(OUT)/cpu-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/cpu_info_bench.c -o $(OUT)/cpu-bench-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/cpu_info_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/cpu-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/cpu_info_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/cpu-bench-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/cpu_info_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/cpu-bench-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/cpu_info_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/cpu-bench-standalone-zig
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/cpu-info-shootout.csv
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl standalone-gcc standalone-zig; do taskset -c $(CPU_INFO_BENCH_CPU) $(OUT)/cpu-bench-$$profile $$profile >> $(OUT)/cpu-info-shootout.csv || exit; done
	python3 tools/cpu_info_summary.py $(OUT)/cpu-info-shootout.csv > $(OUT)/cpu-info-shootout.md

.PHONY: process-vm-diff process-vm-shootout
PROCESS_VM_BENCH_CPU ?= 0
process-vm-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/process_vm_probe.c
	gcc -O2 -fno-builtin tools/process_vm_probe.c -o $(OUT)/process-vm-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/process_vm_probe.c -o $(OUT)/process-vm-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/process_vm_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/process-vm-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/process_vm_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/process-vm-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/process_vm_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/process-vm-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/process_vm_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/process-vm-standalone-zig
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl standalone-gcc standalone-zig; do $(OUT)/process-vm-$$profile > $(OUT)/process-vm-$$profile.csv || exit; done
	diff -u $(OUT)/process-vm-host-gcc.csv $(OUT)/process-vm-nelibc-gcc.csv
	diff -u $(OUT)/process-vm-host-musl.csv $(OUT)/process-vm-nelibc-musl.csv
	diff -u $(OUT)/process-vm-host-musl.csv $(OUT)/process-vm-standalone-gcc.csv
	diff -u $(OUT)/process-vm-host-musl.csv $(OUT)/process-vm-standalone-zig.csv

process-vm-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/process_vm_bench.c tools/process_vm_summary.py
	gcc -O2 -fno-builtin tools/process_vm_bench.c -o $(OUT)/process-vm-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/process_vm_bench.c -o $(OUT)/process-vm-bench-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/process_vm_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/process-vm-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/process_vm_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/process-vm-bench-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/process_vm_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/process-vm-bench-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/process_vm_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/process-vm-bench-standalone-zig
	printf 'implementation,case,bytes,sample,ns_per_op\n' > $(OUT)/process-vm-shootout.csv
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl standalone-gcc standalone-zig; do taskset -c $(PROCESS_VM_BENCH_CPU) $(OUT)/process-vm-bench-$$profile $$profile >> $(OUT)/process-vm-shootout.csv || exit; done
	python3 tools/process_vm_summary.py $(OUT)/process-vm-shootout.csv > $(OUT)/process-vm-shootout.md

.PHONY: search-linear-diff search-linear-shootout
SEARCH_LINEAR_BENCH_CPU ?= 0
search-linear-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/search_linear_probe.c
	gcc -O2 -fno-builtin tools/search_linear_probe.c -o $(OUT)/search-linear-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/search_linear_probe.c -o $(OUT)/search-linear-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/search_linear_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/search-linear-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/search_linear_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/search-linear-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/search_linear_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/search-linear-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/search_linear_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/search-linear-standalone-zig
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl standalone-gcc standalone-zig; do $(OUT)/search-linear-$$profile > $(OUT)/search-linear-$$profile.csv || exit; done
	diff -u $(OUT)/search-linear-host-gcc.csv $(OUT)/search-linear-nelibc-gcc.csv
	diff -u $(OUT)/search-linear-host-musl.csv $(OUT)/search-linear-nelibc-musl.csv
	diff -u $(OUT)/search-linear-host-musl.csv $(OUT)/search-linear-standalone-gcc.csv
	diff -u $(OUT)/search-linear-host-musl.csv $(OUT)/search-linear-standalone-zig.csv

search-linear-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/search_linear_bench.c tools/search_linear_summary.py
	gcc -O2 -fno-builtin tools/search_linear_bench.c -o $(OUT)/search-linear-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/search_linear_bench.c -o $(OUT)/search-linear-bench-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/search_linear_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/search-linear-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/search_linear_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/search-linear-bench-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/search_linear_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/search-linear-bench-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/search_linear_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/search-linear-bench-standalone-zig
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/search-linear-shootout.csv
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl standalone-gcc standalone-zig; do taskset -c $(SEARCH_LINEAR_BENCH_CPU) $(OUT)/search-linear-bench-$$profile $$profile >> $(OUT)/search-linear-shootout.csv || exit; done
	python3 tools/search_linear_summary.py $(OUT)/search-linear-shootout.csv > $(OUT)/search-linear-shootout.md

.PHONY: nameser-integer-diff nameser-integer-shootout
NAMESER_INTEGER_BENCH_CPU ?= 0
nameser-integer-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/nameser_integer_probe.c include/arpa/nameser.h
	gcc -O2 -fno-builtin tools/nameser_integer_probe.c -lresolv -o $(OUT)/nameser-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/nameser_integer_probe.c -o $(OUT)/nameser-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/nameser_integer_probe.c $(OUT)/libnelibc-gcc.a -lresolv -o $(OUT)/nameser-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/nameser_integer_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/nameser-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/nameser_integer_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/nameser-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/nameser_integer_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/nameser-standalone-zig
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl standalone-gcc standalone-zig; do $(OUT)/nameser-$$profile > $(OUT)/nameser-$$profile.csv || exit; done
	diff -u $(OUT)/nameser-host-gcc.csv $(OUT)/nameser-nelibc-gcc.csv
	diff -u $(OUT)/nameser-host-musl.csv $(OUT)/nameser-nelibc-musl.csv
	diff -u $(OUT)/nameser-host-musl.csv $(OUT)/nameser-standalone-gcc.csv
	diff -u $(OUT)/nameser-host-musl.csv $(OUT)/nameser-standalone-zig.csv

nameser-integer-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/nameser_integer_bench.c tools/nameser_integer_summary.py include/arpa/nameser.h
	gcc -O2 -fno-builtin tools/nameser_integer_bench.c -lresolv -o $(OUT)/nameser-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/nameser_integer_bench.c -o $(OUT)/nameser-bench-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/nameser_integer_bench.c $(OUT)/libnelibc-gcc.a -lresolv -o $(OUT)/nameser-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/nameser_integer_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/nameser-bench-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/nameser_integer_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/nameser-bench-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/nameser_integer_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/nameser-bench-standalone-zig
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/nameser-integer-shootout.csv
	for sample in 1 2 3 4 5; do for profile in host-gcc nelibc-gcc host-musl nelibc-musl standalone-gcc standalone-zig; do taskset -c $(NAMESER_INTEGER_BENCH_CPU) $(OUT)/nameser-bench-$$profile $$profile $$sample >> $(OUT)/nameser-integer-shootout.csv || exit; done; done
	python3 tools/nameser_integer_summary.py $(OUT)/nameser-integer-shootout.csv > $(OUT)/nameser-integer-shootout.md

.PHONY: ether-text-diff ether-text-shootout
ETHER_TEXT_BENCH_CPU ?= 0
ether-text-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/ether_text_probe.c include/netinet/ether.h
	gcc -O2 -fno-builtin tools/ether_text_probe.c -o $(OUT)/ether-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/ether_text_probe.c -o $(OUT)/ether-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/ether_text_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/ether-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/ether_text_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/ether-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/ether_text_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/ether-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/ether_text_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/ether-standalone-zig
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl standalone-gcc standalone-zig; do $(OUT)/ether-$$profile > $(OUT)/ether-$$profile.csv || exit; done
	diff -u $(OUT)/ether-host-gcc.csv $(OUT)/ether-nelibc-gcc.csv
	diff -u $(OUT)/ether-host-musl.csv $(OUT)/ether-nelibc-musl.csv
	diff -u $(OUT)/ether-host-musl.csv $(OUT)/ether-standalone-gcc.csv
	diff -u $(OUT)/ether-host-musl.csv $(OUT)/ether-standalone-zig.csv

ether-text-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/ether_text_bench.c tools/ether_text_summary.py include/netinet/ether.h
	gcc -O2 -fno-builtin tools/ether_text_bench.c -o $(OUT)/ether-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/ether_text_bench.c -o $(OUT)/ether-bench-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/ether_text_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/ether-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/ether_text_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/ether-bench-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/ether_text_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/ether-bench-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/ether_text_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/ether-bench-standalone-zig
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/ether-text-shootout.csv
	for sample in 1 2 3 4 5; do for profile in host-gcc nelibc-gcc host-musl nelibc-musl standalone-gcc standalone-zig; do taskset -c $(ETHER_TEXT_BENCH_CPU) $(OUT)/ether-bench-$$profile $$profile $$sample >> $(OUT)/ether-text-shootout.csv || exit; done; done
	python3 tools/ether_text_summary.py $(OUT)/ether-text-shootout.csv > $(OUT)/ether-text-shootout.md

.PHONY: netif-name-diff netif-name-shootout
NETIF_NAME_BENCH_CPU ?= 0
netif-name-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a tools/netif_name_probe.c
	gcc -O2 -fno-builtin tools/netif_name_probe.c -o $(OUT)/netif-name-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/netif_name_probe.c -o $(OUT)/netif-name-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/netif_name_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/netif-name-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/netif_name_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/netif-name-nelibc-musl
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl; do $(OUT)/netif-name-$$profile > $(OUT)/netif-name-$$profile.csv || exit; done
	diff -u $(OUT)/netif-name-host-gcc.csv $(OUT)/netif-name-nelibc-gcc.csv
	diff -u $(OUT)/netif-name-host-musl.csv $(OUT)/netif-name-nelibc-musl.csv

netif-name-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a tools/netif_name_bench.c tools/netif_name_summary.py
	gcc -O2 -fno-builtin tools/netif_name_bench.c -o $(OUT)/netif-name-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/netif_name_bench.c -o $(OUT)/netif-name-bench-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/netif_name_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/netif-name-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/netif_name_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/netif-name-bench-nelibc-musl
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/netif-name-shootout.csv
	for sample in 1 2 3 4 5; do for profile in host-gcc nelibc-gcc host-musl nelibc-musl; do taskset -c $(NETIF_NAME_BENCH_CPU) $(OUT)/netif-name-bench-$$profile $$profile $$sample >> $(OUT)/netif-name-shootout.csv || exit; done; done
	python3 tools/netif_name_summary.py $(OUT)/netif-name-shootout.csv > $(OUT)/netif-name-shootout.md

.PHONY: ifaddrs-diff ifaddrs-shootout
IFADDRS_BENCH_CPU ?= 0
ifaddrs-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a tools/ifaddrs_probe.c src/ifaddrs.c
	gcc -O2 -fno-builtin tools/ifaddrs_probe.c -o $(OUT)/ifaddrs-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/ifaddrs_probe.c -o $(OUT)/ifaddrs-host-musl
	gcc -O2 -pthread -fno-builtin -Iinclude tools/ifaddrs_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/ifaddrs-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -pthread -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/ifaddrs_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/ifaddrs-nelibc-musl
	gcc -O2 -pthread -fno-builtin -Iinclude -DNELIBC_IFADDRS_CHUNK_BYTES=128 tools/ifaddrs_probe.c src/ifaddrs.c -o $(OUT)/ifaddrs-small-chunks-gcc
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl small-chunks-gcc; do $(OUT)/ifaddrs-$$profile > $(OUT)/ifaddrs-$$profile.raw || exit; LC_ALL=C sort $(OUT)/ifaddrs-$$profile.raw > $(OUT)/ifaddrs-$$profile.csv || exit; done
	diff -u $(OUT)/ifaddrs-host-gcc.csv $(OUT)/ifaddrs-nelibc-gcc.csv
	diff -u $(OUT)/ifaddrs-host-musl.csv $(OUT)/ifaddrs-nelibc-musl.csv
	diff -u $(OUT)/ifaddrs-host-gcc.csv $(OUT)/ifaddrs-small-chunks-gcc.csv

ifaddrs-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a tools/ifaddrs_bench.c tools/ifaddrs_summary.py
	gcc -O2 -fno-builtin tools/ifaddrs_bench.c -o $(OUT)/ifaddrs-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/ifaddrs_bench.c -o $(OUT)/ifaddrs-bench-host-musl
	gcc -O2 -pthread -fno-builtin -Iinclude tools/ifaddrs_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/ifaddrs-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -pthread -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/ifaddrs_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/ifaddrs-bench-nelibc-musl
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/ifaddrs-shootout.csv
	for sample in 1 2 3 4 5; do for profile in host-gcc nelibc-gcc host-musl nelibc-musl; do taskset -c $(IFADDRS_BENCH_CPU) $(OUT)/ifaddrs-bench-$$profile $$profile $$sample >> $(OUT)/ifaddrs-shootout.csv || exit; done; done
	python3 tools/ifaddrs_summary.py $(OUT)/ifaddrs-shootout.csv > $(OUT)/ifaddrs-shootout.md

.PHONY: if-nameindex-diff if-nameindex-shootout
IF_NAMEINDEX_BENCH_CPU ?= 0
if-nameindex-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/if_nameindex_probe.c include/net/if.h
	gcc -O2 -fno-builtin tools/if_nameindex_probe.c -o $(OUT)/if-nameindex-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/if_nameindex_probe.c -o $(OUT)/if-nameindex-host-musl
	gcc -O2 -pthread -fno-builtin -Iinclude tools/if_nameindex_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/if-nameindex-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -pthread -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/if_nameindex_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/if-nameindex-nelibc-musl
	gcc -O2 -pthread -fno-builtin -Iinclude -DNELIBC_IFADDRS_CHUNK_BYTES=128 tools/if_nameindex_probe.c src/ifaddrs.c -o $(OUT)/if-nameindex-small-chunks-gcc
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/if_nameindex_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/if-nameindex-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/if_nameindex_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/if-nameindex-standalone-zig
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl standalone-gcc standalone-zig small-chunks-gcc; do $(OUT)/if-nameindex-$$profile > $(OUT)/if-nameindex-$$profile.raw || exit; LC_ALL=C sort $(OUT)/if-nameindex-$$profile.raw > $(OUT)/if-nameindex-$$profile.csv || exit; done
	diff -u $(OUT)/if-nameindex-host-gcc.csv $(OUT)/if-nameindex-nelibc-gcc.csv
	diff -u $(OUT)/if-nameindex-host-musl.csv $(OUT)/if-nameindex-nelibc-musl.csv
	diff -u $(OUT)/if-nameindex-host-musl.csv $(OUT)/if-nameindex-standalone-gcc.csv
	diff -u $(OUT)/if-nameindex-host-musl.csv $(OUT)/if-nameindex-standalone-zig.csv
	diff -u $(OUT)/if-nameindex-host-gcc.csv $(OUT)/if-nameindex-small-chunks-gcc.csv

if-nameindex-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/if_nameindex_bench.c tools/if_nameindex_summary.py
	gcc -O2 -fno-builtin tools/if_nameindex_bench.c -o $(OUT)/if-nameindex-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/if_nameindex_bench.c -o $(OUT)/if-nameindex-bench-host-musl
	gcc -O2 -pthread -fno-builtin -Iinclude tools/if_nameindex_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/if-nameindex-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -pthread -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/if_nameindex_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/if-nameindex-bench-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/if_nameindex_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/if-nameindex-bench-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/if_nameindex_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/if-nameindex-bench-standalone-zig
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/if-nameindex-shootout.csv
	for sample in 1 2 3 4 5; do for profile in host-gcc nelibc-gcc host-musl nelibc-musl standalone-gcc standalone-zig; do taskset -c $(IF_NAMEINDEX_BENCH_CPU) $(OUT)/if-nameindex-bench-$$profile $$profile $$sample >> $(OUT)/if-nameindex-shootout.csv || exit; done; done
	python3 tools/if_nameindex_summary.py $(OUT)/if-nameindex-shootout.csv > $(OUT)/if-nameindex-shootout.md

.PHONY: pty-helper-diff pty-helper-shootout pty-bridge-diff pty-bridge-shootout
pty-helper-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/pty_helper_probe.c
	gcc -O2 -fno-builtin tools/pty_helper_probe.c -o $(OUT)/pty-helper-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/pty_helper_probe.c -o $(OUT)/pty-helper-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/pty_helper_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/pty-helper-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/pty_helper_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/pty-helper-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/pty_helper_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/pty-helper-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/pty_helper_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/pty-helper-standalone-zig
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl standalone-gcc standalone-zig; do $(OUT)/pty-helper-$$profile > $(OUT)/pty-helper-$$profile.csv || exit; done
	diff -u $(OUT)/pty-helper-host-gcc.csv $(OUT)/pty-helper-nelibc-gcc.csv
	diff -u $(OUT)/pty-helper-host-musl.csv $(OUT)/pty-helper-nelibc-musl.csv
	diff -u $(OUT)/pty-helper-host-musl.csv $(OUT)/pty-helper-standalone-gcc.csv
	diff -u $(OUT)/pty-helper-host-musl.csv $(OUT)/pty-helper-standalone-zig.csv

PTY_HELPER_BENCH_CPU ?= 0
pty-helper-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/pty_helper_bench.c tools/pty_helper_summary.py
	gcc -O2 -fno-builtin tools/pty_helper_bench.c -o $(OUT)/pty-helper-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/pty_helper_bench.c -o $(OUT)/pty-helper-bench-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/pty_helper_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/pty-helper-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/pty_helper_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/pty-helper-bench-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/pty_helper_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/pty-helper-bench-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/pty_helper_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/pty-helper-bench-standalone-zig
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/pty-helper-shootout.csv
	for sample in 1 2 3 4 5; do for profile in host-gcc nelibc-gcc host-musl nelibc-musl standalone-gcc standalone-zig; do taskset -c $(PTY_HELPER_BENCH_CPU) $(OUT)/pty-helper-bench-$$profile $$profile $$sample >> $(OUT)/pty-helper-shootout.csv || exit; done; done
	python3 tools/pty_helper_summary.py $(OUT)/pty-helper-shootout.csv > $(OUT)/pty-helper-shootout.md

pty-bridge-diff: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/pty_bridge_probe.c
	gcc -O2 -fno-builtin tools/pty_bridge_probe.c -o $(OUT)/pty-bridge-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/pty_bridge_probe.c -o $(OUT)/pty-bridge-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/pty_bridge_probe.c $(OUT)/libnelibc-gcc.a -o $(OUT)/pty-bridge-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/pty_bridge_probe.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/pty-bridge-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/pty_bridge_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/pty-bridge-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/pty_bridge_probe.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/pty-bridge-standalone-zig
	for profile in host-gcc host-musl nelibc-gcc nelibc-musl standalone-gcc standalone-zig; do $(OUT)/pty-bridge-$$profile > $(OUT)/pty-bridge-$$profile.csv || exit; done
	diff -u $(OUT)/pty-bridge-host-gcc.csv $(OUT)/pty-bridge-nelibc-gcc.csv
	diff -u $(OUT)/pty-bridge-host-musl.csv $(OUT)/pty-bridge-nelibc-musl.csv
	diff -u $(OUT)/pty-bridge-host-musl.csv $(OUT)/pty-bridge-standalone-gcc.csv
	diff -u $(OUT)/pty-bridge-host-musl.csv $(OUT)/pty-bridge-standalone-zig.csv

PTY_BRIDGE_BENCH_CPU ?= 0
pty-bridge-shootout: $(OUT)/libnelibc-gcc.a $(OUT)/libnelibc-zig-musl.a $(OUT)/libnelibc-standalone-gcc.a $(OUT)/libnelibc-standalone-zig.a tools/pty_bridge_bench.c tools/pty_bridge_summary.py
	gcc -O2 -fno-builtin tools/pty_bridge_bench.c -o $(OUT)/pty-bridge-bench-host-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin tools/pty_bridge_bench.c -o $(OUT)/pty-bridge-bench-host-musl
	gcc -O2 -fno-builtin -Iinclude tools/pty_bridge_bench.c $(OUT)/libnelibc-gcc.a -o $(OUT)/pty-bridge-bench-nelibc-gcc
	$(ZIG) cc $(ZIGFLAGS) -target x86_64-linux-musl -static -O2 -fno-builtin -Iinclude $(MUSL_STDIO_WRAP_FLAGS) tools/pty_bridge_bench.c $(OUT)/libnelibc-zig-musl.a -o $(OUT)/pty-bridge-bench-nelibc-musl
	gcc -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/pty_bridge_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-gcc.a -Wl,--no-whole-archive -o $(OUT)/pty-bridge-bench-standalone-gcc
	$(ZIG) cc $(ZIGFLAGS) -O2 -DNELIBC_STANDALONE -nostdlib -static -no-pie -fno-pie -fno-stack-protector -ffreestanding -fno-builtin -Wl,-e,_start -Wl,--build-id=none -Iinclude tools/pty_bridge_bench.c -Wl,--whole-archive $(OUT)/libnelibc-standalone-zig.a -Wl,--no-whole-archive -o $(OUT)/pty-bridge-bench-standalone-zig
	printf 'implementation,case,sample,ns_per_op\n' > $(OUT)/pty-bridge-shootout.csv
	for sample in 1 2 3 4 5; do for profile in host-gcc nelibc-gcc host-musl nelibc-musl standalone-gcc standalone-zig; do taskset -c $(PTY_BRIDGE_BENCH_CPU) $(OUT)/pty-bridge-bench-$$profile $$profile $$sample >> $(OUT)/pty-bridge-shootout.csv || exit; done; done
	python3 tools/pty_bridge_summary.py $(OUT)/pty-bridge-shootout.csv > $(OUT)/pty-bridge-shootout.md
