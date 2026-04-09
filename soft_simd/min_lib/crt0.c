#include <stdint.h>

/* Linker-provided symbols (absolute addresses) */
extern uint8_t __bss_start;
extern uint8_t __bss_end;
extern uint8_t __stack_top;

extern void (*__preinit_array_start[])(void);
extern void (*__preinit_array_end[])(void);
extern void (*__init_array_start[])(void);
extern void (*__init_array_end[])(void);

extern int main(void);

static void run_array(void (**begin)(void), void (**end)(void)) {
  for (void (**p)(void) = begin; p < end; ++p) {
    if (*p) {
      (*p)();
    }
  }
}

__attribute__((noreturn, section(".text.init")))
void _start(void) {
  /* Set SP to the top of RAM. Using `la` is robust for absolute linker symbols. */
  __asm__ volatile ("la sp, __stack_top");

  /* Zero BSS (byte-wise to avoid alignment assumptions). */
  for (uint8_t* p = &__bss_start; p < &__bss_end; ++p) {
    *p = 0;
  }

  /* Run C++ constructors. */
  run_array(__preinit_array_start, __preinit_array_end);
  run_array(__init_array_start, __init_array_end);

  /* Enter main. */
  (void)main();

  /* Halt. */
  for (;;) {
    __asm__ volatile ("nop");
  }
}