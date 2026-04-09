// ACTUAL_MEM_ENTRY is the size of the ram in bytes.
// (0x100_000 bytes = 1 MB)
`define ACTUAL_MEM_ENTRY            32'h100_000

`define CPU_CLK                     20_000_000
`define UART_BAUD_RATE              115200
`define SEVEN_SEG_MUX_REFRESH_RATE  320

// The absolute path to the memory preload file
`define MEM_PATH "/home/li-chih-hsuan/Downloads/P-QNN/soft/MEM_PRELOAD.mem"
