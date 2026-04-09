PROJ := hello

RV_PATH = /opt/riscv
RISCV   := $(RV_PATH)/bin/riscv32-unknown-elf

CC      := $(RISCV)-gcc
CXX     := $(RISCV)-g++
AR      := $(RISCV)-ar
OBJDUMP := $(RISCV)-objdump
OBJCOPY := $(RISCV)-objcopy
STRIP   := $(RISCV)-strip
SIZE    := $(RISCV)-size

LIBC      := ./min_lib
LIBC_OBJS := $(LIBC)/crt0.o $(LIBC)/stdlib.o $(LIBC)/stdio.o $(LIBC)/string.o $(LIBC)/time.o $(LIBC)/other.o

OBJS := $(PROJ).o

TEST_FLAGS := -DNEW_INST

MACHINE_FLAGS := -march=rv32ima_zicsr -mstrict-align -mabi=ilp32
WARNING_FLAGS := -Wall -Wno-unused-variable -Wno-write-strings -Wno-unused-function -Wno-discarded-qualifiers

STACK_SIZE ?= 0x00008000

CFLAGS := -O2 $(TEST_FLAGS) $(WARNING_FLAGS) $(MACHINE_FLAGS) \
          -I$(LIBC) -ffreestanding -fno-builtin \
          -ffunction-sections -fdata-sections

CXXFLAGS := $(CFLAGS)

LDSCRIPT := linker.ld

LDFLAGS := $(MACHINE_FLAGS) -nostdlib -nostartfiles \
          -Wl,-T,$(LDSCRIPT) \
          -Wl,-Map,$(PROJ).map \
          -Wl,--gc-sections \
          -Wl,--defsym=__stack_size=$(STACK_SIZE)

LDLIBS := -lmin -lgcc

all: MEM_PRELOAD.mem

clean:
	rm -f *.elf *.mem *.bin *.objdump *.o *.map $(LIBC)/*.o *.a

.SILENT:

%.o: %.c
	$(CC) $(CFLAGS) -c $< -o $@

%.o: %.cc
	$(CC) $(CXXFLAGS) -c $< -o $@

%.o: %.cpp
	$(CXX) $(CXXFLAGS) -c $< -o $@

libmin.a : $(LIBC_OBJS)
	$(AR) rcs $@ $(LIBC_OBJS)

%.elf: $(OBJS) libmin.a $(LDSCRIPT)
	$(CC) $(LDFLAGS) $(OBJS) -L. $(LDLIBS) -o $@
	$(OBJDUMP) -d $@ | c++filt > $*.objdump
	$(SIZE) $@
	$(STRIP) -g $@

$(PROJ).bin: $(PROJ).elf
	$(OBJCOPY) -O binary $< $@

MEM_PRELOAD.mem: $(PROJ).bin
	xxd -b -c 1 $< | awk '{print $$2}' > $@
	rm $<
