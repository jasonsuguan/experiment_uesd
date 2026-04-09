# Bare-metal RISC-V Minimal Library + Linker

This project provides:
- a small minimal C library for bare-metal RISC-V programs, and
- a linker script + startup code to build and link executables for this [RISC-V core](https://github.com/riscv-collab/riscv-gnu-toolchain.git), but configurable for other implementations.


## Requirements

You need the [RISC-V GNU toolchain](https://github.com/riscv-collab/riscv-gnu-toolchain.git) installed. This project’s `Makefile` expects the toolchain to be installed at `/opt/riscv/` and to support `riscv32ima_zicsr`. If your toolchain is installed elsewhere, update *RV_PATH* in the `Makefile`.


## Build

### Generate the memory preload file
To build and generate the memory file `MEM_PRELOAD.mem`:

```sh
make
````

### Build the minimal library
To build the library only  `libmin.a`:

```sh
make libmin.a
```


## Configuration for other RISC-V platforms

To retarget this project, update *MACHINE_FLAGS* and *STACK_SIZE* in the `Makefile` and `linker.ld` to match your core and memory layout. You may also need to adjust `min_lib/crt0.c`, `stdio.c`, and `time.c`, especially if your platform does not support the `zicsr` extension or uses different I/O or timer mechanisms.
