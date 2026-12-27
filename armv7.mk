# Opt-in Linux armhf profile. Build tools may run natively or on a cross host.
ARMV7_CC ?= arm-linux-gnueabihf-gcc
ARMV7_RUN ?=
ARMV7_FLAGS := -U_FORTIFY_SOURCE -ffreestanding -fno-builtin -fno-stack-protector \
	-fno-tree-loop-distribute-patterns -fno-pie -ffunction-sections -fdata-sections
ARMV7_CFLAGS := -O2 -Wall -Wextra -Werror $(ARMV7_FLAGS) -DNELIBC_STANDALONE -Iinclude
ARMV7_OBJS := $(addprefix $(OUT)/,start-linux-armv7.o boot-linux-armv7.o \
	linux-armv7.o memory-armv7.o string-armv7.o)
ARMV7_LIB := $(OUT)/libnelibc-standalone-armv7-gcc.a

.PHONY: lib-standalone-armv7-gcc smoke-standalone-armv7-gcc
lib-standalone-armv7-gcc: $(ARMV7_LIB)

$(OUT)/start-linux-armv7.o: src/sys/start_linux_armv7.S armv7.mk | $(OUT)
	$(ARMV7_CC) -c $< -o $@

$(OUT)/boot-linux-armv7.o: src/sys/boot_linux_armv7.c
$(OUT)/linux-armv7.o: src/sys/linux_armv7.c
$(OUT)/boot-linux-armv7.o $(OUT)/linux-armv7.o: armv7.mk | $(OUT)
	$(ARMV7_CC) $(ARMV7_CFLAGS) -MMD -MP -c $(filter %.c,$^) -o $@

$(OUT)/memory-armv7.o $(OUT)/string-armv7.o: $(OUT)/%-armv7.o: src/%.nelua armv7.mk | $(OUT)
	$(NELUA) -B -r --cc '$(ARMV7_CC)' --cflags='$(ARMV7_FLAGS)' -o $@ $<

$(ARMV7_LIB): $(ARMV7_OBJS)
	$(RM) $@.tmp
	$(AR) rcsD $@.tmp $^
	mv $@.tmp $@

$(OUT)/standalone-armv7-gcc: tools/standalone_armv7_smoke.c $(ARMV7_LIB) armv7.mk
	$(ARMV7_CC) $(ARMV7_CFLAGS) -MMD -MP -nostdlib -static -no-pie \
		-Wl,-u,_start,-e,_start,--gc-sections $< $(ARMV7_LIB) -lgcc -o $@

smoke-standalone-armv7-gcc: $(OUT)/standalone-armv7-gcc
	@undefined=$$($(NM) -u $<) && test -z "$$undefined"
	NELIBC_ARMV7_PROBE=visible $(ARMV7_RUN) $< probe

-include $(OUT)/boot-linux-armv7.d $(OUT)/linux-armv7.d $(OUT)/standalone-armv7-gcc.d
