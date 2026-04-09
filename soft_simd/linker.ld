ENTRY(_start)

MEMORY {
  RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 0x00100000
}

__stack_size  = 0x00008000;

__ram_start   = ORIGIN(RAM);
__ram_end     = ORIGIN(RAM) + LENGTH(RAM);

__stack_top   = __ram_end;
__stack_limit = __stack_top - __stack_size;

PROVIDE(__tcm_start = __ram_start);
PROVIDE(__tcm_end   = __ram_end);

SECTIONS
{
  . = ORIGIN(RAM);

  .text.init : ALIGN(16) {
    KEEP(*(.text.init))
  } > RAM

  
  .text : ALIGN(16) {
    PROVIDE(__text_start = .);
    *(.text .text.*)
  } > RAM

  
  .rodata : ALIGN(16) {
    *(.rodata .rodata.*)
    *(.srodata .srodata.*)
    *(.eh_frame .eh_frame.*)
    PROVIDE(__text_end = .);
  } > RAM

  
  .preinit_array : ALIGN(8) {
    PROVIDE_HIDDEN(__preinit_array_start = .);
    KEEP(*(.preinit_array))
    KEEP(*(.preinit_array.*))
    PROVIDE_HIDDEN(__preinit_array_end = .);
  } > RAM

  .init_array : ALIGN(8) {
    PROVIDE_HIDDEN(__init_array_start = .);
    KEEP(*(SORT(.init_array.*)))
    KEEP(*(.init_array))
    PROVIDE_HIDDEN(__init_array_end = .);
  } > RAM

  .fini_array : ALIGN(8) {
    PROVIDE_HIDDEN(__fini_array_start = .);
    KEEP(*(.fini_array))
    KEEP(*(.fini_array.*))
    PROVIDE_HIDDEN(__fini_array_end = .);
  } > RAM

  
  .data : ALIGN(16) {
    PROVIDE(__data_start = .);
    *(.data .data.*)
    *(.sdata .sdata.*)
    PROVIDE(__data_end = .);
  } > RAM

  
  .bss (NOLOAD) : ALIGN(16) {
    PROVIDE(__bss_start = .);
    *(.sbss .sbss.*)
    *(.bss .bss.*)
    *(COMMON)
    PROVIDE(__bss_end = .);
  } > RAM

  
  . = ALIGN(16);
  PROVIDE(__heap_start = .);
  PROVIDE(__heap_end   = __stack_limit);

  
  PROVIDE(_end = __heap_start);
  PROVIDE(end  = __heap_start);
}