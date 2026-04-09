`timescale 1ns / 1ps
`include "parameters.vh"

module cpu_top
(
    input           CLK100MHZ,
    input           CPU_RESETN,

    input           UART_RX,
    output          UART_TX,    
    output [7:0]    seg,
    output [3:0]    AN,
    output [3:0]    BN,
    output reg [15:0] LED
// Micro SD Connector SPI
    ,output SD_RESET
    ,output SD_SSN
    ,output SD_SCK
    ,output SD_MOSI
    ,input  SD_MISO
);
// SD spi
wire [1:0] card_type;
wire [3:0] card_stat;
reg read_start;
reg [31:0] read_sector_no=0;
wire rvalid, read_done;
reg read_done_reg;
wire [8:0] raddr;
wire [7:0] rdata;

reg [7:0] sd_rd_buffer [0:511];

assign SD_RESET = 0;
sd_spi_sector_reader #(
    .SPI_CLK_DIV ( 100            )
) u_sd_spi_sector_reader (
    .rstn        ( CPU_RESETN     ),
    .clk         ( CLK100MHZ      ),
    .spi_ssn     ( SD_SSN         ),
    .spi_sck     ( SD_SCK         ),
    .spi_mosi    ( SD_MOSI        ),
    .spi_miso    ( SD_MISO        ),
    .card_type   ( card_type      ),
    .card_stat   ( card_stat      ),
    
    .start       ( read_start     ),
    .sector_no   ( read_sector_no ),
    .done        ( read_done      ),
    .rvalid      ( rvalid         ),
    .raddr       ( raddr          ),
    .rdata       ( rdata          )
);
always @(posedge CLK100MHZ) if(rvalid) sd_rd_buffer[raddr]<=rdata;

wire        cp0_clk;
reg         rst;
reg  [5 :0] sync_rst_sr;

wire [3 :0] cp0_d_rd_mode;
wire        cp0_d_wr_valid;
wire        cp0_d_rd_en;
wire [31:0] cp0_d_addr;
wire [31:0] cp0_d_wr_data;
reg  [31:0] cp0_d_rd_data;
wire [31:0] cp0_i_addr;
wire [31:0] cp0_i_data;

wire [31:0] tcm_d_rd_data;
wire        uart_tx_stat;

wire [7 :0] uart_rx_data;
wire        uart_rx_stat;


clk_wiz_0 
cpu_clock_gen(
    .clk_in1  (CLK100MHZ),
    .clk_out1 (cp0_clk)
);


wire d_mem_available;
wire i_mem_available;

PipelineCPU 
CPU_core(
    .clk       (cp0_clk),
    .rst_n     (~rst),

    .d_mem_ctrl    (cp0_d_rd_mode),
    .d_mem_wr_en   (cp0_d_wr_valid),
    .d_mem_rd_en   (cp0_d_rd_en),
    .d_mem_addr    (cp0_d_addr),
    .d_mem_wr_data (cp0_d_wr_data),
    .d_mem_rd_data (cp0_d_rd_data),
    .d_mem_available(d_mem_available),

    .i_mem_addr    (cp0_i_addr),
    .inst          (cp0_i_data),
    .i_mem_available(i_mem_available)
);


DataMemory #(.SIZE(`ACTUAL_MEM_ENTRY))
m_DataMemory(
    .rst_n(~rst),
    .clk(cp0_clk),
    
    .i_addr(cp0_i_addr),
    .inst(cp0_i_data),
    .i_available_o(i_mem_available),
    
    .wr_en(cp0_d_wr_valid),
    .rd_en(cp0_d_rd_en),
    .ctrl(cp0_d_rd_mode),
    .address(cp0_d_addr),
    .data_i(cp0_d_wr_data),
    .data_o(tcm_d_rd_data),
    .available_o(d_mem_available)
);


uart_tx
uart_tx_inst(
    .clk       (cp0_clk),
    .rst       (rst),
    .wr_valid  (cp0_d_wr_valid & (cp0_d_addr[31:28] == 4'hA) & (cp0_d_addr[3:0] == 4'h0)),
    .byte_in   (cp0_d_wr_data[7:0]),
    .wr_ready  (uart_tx_stat),
    .tx_serial (UART_TX)
);


uart_rx
uart_rx_inst(
    .clk       (cp0_clk),
    .rst       (rst),
    .rd_ready  (uart_rx_stat),
    .rd_valid  (cp0_d_wr_valid & (cp0_d_addr[31:28] == 4'hA) & (cp0_d_addr[3:0] == 4'h3)),
    .byte_data (uart_rx_data),
    .uart_rx   (UART_RX)
);

// memory mapping
always @(*) begin
    // uart
    if (cp0_d_addr[31:28] == 4'hA) begin
        if      (cp0_d_addr[3:0] == 4'h0) cp0_d_rd_data = {31'b0, uart_tx_stat};
        else if (cp0_d_addr[3:0] == 4'h2) cp0_d_rd_data = {31'b0, uart_rx_stat};
        else                              cp0_d_rd_data = {24'h0, uart_rx_data};
    end
    // self check
    else if (cp0_d_addr[31:28] == 4'hB)   cp0_d_rd_data = 32'b0;
    // sd card
    else if (cp0_d_addr[31:28] == 4'hD) begin
        if(cp0_d_addr[27:24] == 4'h0) cp0_d_rd_data = {
            sd_rd_buffer[cp0_d_addr[8:0] +3],
            sd_rd_buffer[cp0_d_addr[8:0] +2],
            sd_rd_buffer[cp0_d_addr[8:0] +1],
            sd_rd_buffer[cp0_d_addr[8:0] +0]
        };
        else if(cp0_d_addr[27:24] == 4'h1) case (cp0_d_addr[7:0])
            8'h00: cp0_d_rd_data = {30'b0, card_type};
            8'h04: cp0_d_rd_data = {28'b0, card_stat};
            8'h08: cp0_d_rd_data = {30'b0, read_done_reg};
            8'h0C: cp0_d_rd_data = {30'b0, read_start};
            8'h10: cp0_d_rd_data = read_sector_no;
            default: cp0_d_rd_data = 32'b0;
        endcase
        else cp0_d_rd_data = 32'b0;
    end
    else cp0_d_rd_data = tcm_d_rd_data;
end

always @(posedge cp0_clk, negedge CPU_RESETN) begin
    if(!CPU_RESETN) begin
        read_sector_no <= 0;
        read_start <= 0;
        read_done_reg <= 0;
    end
    else begin
        // read_sector_no
        if(
            cp0_d_wr_valid & 
            (cp0_d_addr[31:28] == 4'hD) &
            (cp0_d_addr[27:24] == 4'h1) &
            (cp0_d_addr[7:0] == 8'h10)
        ) read_sector_no <= cp0_d_wr_data;
        
        // read_start
        if(
            (~read_start) &
            cp0_d_wr_valid & 
            (cp0_d_addr[31:28] == 4'hD) &
            (cp0_d_addr[27:24] == 4'h1) &
            (cp0_d_addr[7:0] == 8'h0C) &
            cp0_d_wr_data[0]
        ) read_start <= 1;
        else if(read_start && read_done) read_start <=0;

        // read_done_reg
        if(read_done) read_done_reg <=1;
        else if(
            read_done_reg &
            cp0_d_wr_valid & 
            (cp0_d_addr[31:28] == 4'hD) &
            (cp0_d_addr[27:24] == 4'h1) &
            (cp0_d_addr[7:0] == 8'h08) &
            ~cp0_d_wr_data[0]
        ) read_done_reg <=0;
    end
end

// ====================================================================
// |        "DebugSevenSegment", "RunningSevenSegment" and            |
// |        "SevenSegMux" are modules for debugging on FPGA.          |
// |        You may comment out them for faster synthesis.            |
// ====================================================================

wire [7:0] seg_digit_0;
wire [7:0] seg_digit_1;
wire [7:0] seg_digit_2;
wire [7:0] seg_digit_3;


//        a         a            a               a    
//      ____       ____        ____            ____
//   f |    | b f |    | b  f |    | b      f |    | b
//     |_g__|     |_g__|      |_g__|          |_g__| 
//   e |    | c e |    | c  e |    | c      e |    | c
//     |____|     |____|      |____|          |____|
//       d          d           d                d
//
//    digit0      digit1      digit2           digit3
//    |=========  ERROR CODE =======|  |== running light ==|


//                         ( CPU CLK  / refresh rate (in Hz) )
SevenSegMux #(.REFRESH_RATE(`CPU_CLK / `SEVEN_SEG_MUX_REFRESH_RATE))
seg_mux(
    .clk         (cp0_clk),
    .rst         (rst),
    .seg_digit_0 (seg_digit_0),
    .seg_digit_1 (seg_digit_1),
    .seg_digit_2 (seg_digit_2),
    .seg_digit_3 (seg_digit_3),
    
    .seg_out     (seg),
    .seg_enable  (AN)
);


SevenSegmentErrorCode 
debug_digit_012(
    .clk         (cp0_clk),
    .rst         (rst),
    .data_in     (cp0_d_wr_data),
    .addr_in     (cp0_d_addr),
    .wr_valid    (cp0_d_wr_valid & (cp0_d_addr[31:28] == 4'hB)),
    .seg_digit_0 (seg_digit_0),
    .seg_digit_1 (seg_digit_1),
    .seg_digit_2 (seg_digit_2)
);

// Cool running 7-segment for your own use.
// assert "Disable" for 1 cycle to stop it from running.
RunningSevenSegment 
debug_digit_3(
    .Clk          (cp0_clk),
    .Reset        (rst),
    .Disable      (0),
    .SevenSegment (seg_digit_3)  
);


always @(posedge cp0_clk) begin
    if (!CPU_RESETN) begin
        sync_rst_sr <= 6'b111_111;
    end
    else begin
        sync_rst_sr <= (sync_rst_sr << 1);
    end
end

always @(posedge cp0_clk) begin
    rst <= sync_rst_sr[5];
end

assign BN = 4'b1111;

// LED
always @(posedge cp0_clk, negedge CPU_RESETN) begin
    if(!CPU_RESETN) begin
        LED <= 0;
    end
    else begin
        // TODO
        // for debugging...
        if(read_start) LED[15] <= 1;
        if(read_done) LED[14] <= 1;
    end
end

endmodule
