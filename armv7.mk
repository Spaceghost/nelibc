# Opt-in Linux armhf profile. Build tools may run natively or on a cross host.
ARMV7_CC ?= arm-linux-gnueabihf-gcc
ARMV7_RUN ?=
ARMV7_FLAGS := -U_FORTIFY_SOURCE -ffreestanding -fno-builtin -fno-stack-protector \
	-fno-tree-loop-distribute-patterns -fno-pie -ffunction-sections -fdata-sections
ARMV7_CFLAGS := -O2 -Wall -Wextra -Werror $(ARMV7_FLAGS) -DNELIBC_STANDALONE -Iinclude
ARMV7_NELUA := $(addprefix $(OUT)/,$(addsuffix -armv7.o,bitsets cmsg sysmacros memory string ctype $(NETWORK_MODULES) inet_globals auxv_linux getenv stdlib_int))
ARMV7_SYSTEM := $(OUT)/boot-linux-armv7.o $(OUT)/linux-armv7.o $(OUT)/errno-armv7.o
ARMV7_OBJS := $(OUT)/start-linux-armv7.o $(ARMV7_SYSTEM) $(ARMV7_NELUA)
ARMV7_LIB := $(OUT)/libnelibc-standalone-armv7-gcc.a

.PHONY: lib-standalone-armv7-gcc smoke-standalone-armv7-gcc
lib-standalone-armv7-gcc: $(ARMV7_LIB)

$(OUT)/start-linux-armv7.o: src/sys/start_linux_armv7.S armv7.mk | $(OUT)
	$(ARMV7_CC) -c $< -o $@

$(OUT)/boot-linux-armv7.o: src/sys/boot_linux_armv7.nelua src/sys/arm_tls.nelua
$(OUT)/linux-armv7.o: src/sys/linux_armv7.nelua
$(OUT)/errno-armv7.o: src/errno/standalone.nelua
$(ARMV7_SYSTEM): armv7.mk | $(OUT)
	$(NELUA) -B -r -D NELIBC_STANDALONE=true --cc '$(ARMV7_CC)' --cflags='$(ARMV7_FLAGS) -ftls-model=local-exec' -o $@ $(firstword $(filter %.nelua,$^))

$(ARMV7_NELUA): $(OUT)/%-armv7.o: src/%.nelua armv7.mk | $(OUT)
	$(NELUA) -B -r --cc '$(ARMV7_CC)' --cflags='$(ARMV7_FLAGS)' -o $@ $<

$(ARMV7_LIB): $(ARMV7_OBJS)
	$(RM) $@.tmp
	$(AR) rcsD $@.tmp $^
	mv $@.tmp $@

ARMV7_SMOKES := $(addprefix $(OUT)/,$(addsuffix -armv7-gcc,standalone integer dns-name dns-packet socket))
$(OUT)/standalone-armv7-gcc: tools/standalone_armv7_smoke.c
$(OUT)/integer-armv7-gcc: tools/integer_smoke.c
$(OUT)/dns-name-armv7-gcc: tools/dns_name_smoke.c
$(OUT)/dns-packet-armv7-gcc: tools/dns_packet_smoke.c
$(OUT)/socket-armv7-gcc: tools/socket_smoke.c include/sys/socket.h
$(ARMV7_SMOKES): $(ARMV7_LIB) armv7.mk
	$(ARMV7_CC) $(ARMV7_CFLAGS) -MMD -MP -nostdlib -static -no-pie \
		-Wl,-u,_start,-e,_start,--gc-sections $(filter %.c,$^) \
		-Wl,--start-group $(ARMV7_LIB) -lgcc -Wl,--end-group -o $@

smoke-standalone-armv7-gcc: $(ARMV7_SMOKES)
	@set -e; for exe in $^; do \
		undefined=$$($(NM) -u "$$exe"); test -z "$$undefined"; \
		echo "Running $$exe"; NELIBC_ARMV7_PROBE=visible $(ARMV7_RUN) "$$exe" probe; \
	done

-include $(addsuffix .d,$(ARMV7_SMOKES))
