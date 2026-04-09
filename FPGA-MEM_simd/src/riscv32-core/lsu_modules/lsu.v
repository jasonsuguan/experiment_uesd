`include"../riscv_defs.v"

module lsu
#(
     parameter LENGTH   = 32
    ,parameter DEPTH    = 8
)
(
     input           clk_i
    ,input           rst_i
    ,input   [31:0]  opcode_opcode_i
    ,input   [31:0]  opcode_ra_data_i
    ,input   [31:0]  opcode_rb_data_i
    ,input   [31:0]  opcode_rc_data_i
    ,input   [31:0]  opcode_fp_data_i
    ,input           opcode_valid_i

    ,input   [31:0]  ex_mem_imm_i
    ,input           ex_mem_rd_i
    ,input           ex_mem_wr_i
    ,input   [ 3:0]  ex_mem_ctrl_i

    ,input   [31:0]  mmu_value_i
    ,input           mmu_valid_i
    ,input           mmu_load_fault
    ,input           mmu_store_fault

    ,output  [31:0]  mmu_addr_o
    ,output  [31:0]  mmu_data_o
    ,output          mmu_rd_o
    ,output          mmu_wr_o
    ,output  [ 3:0]  mmu_mask_o
    ,output          mmu_dflush_o
    ,output          mmu_dinvalidate_o
    ,output          mmu_dwriteback_o

    ,output  [31:0]  writeback_value_o
    ,output          writeback_valid_o

    ,output  [5:0]   exception_o
);

// --------------------------------------------
//  Parameter Declaration
// --------------------------------------------

localparam DATASIZE = 77;

// --------------------------------------------
//  Register / Wire Declaration
// --------------------------------------------

// Opcode
wire is_fp_inst = ex_mem_ctrl_i[3] && ex_mem_wr_i;

wire [31:0] ra_data = opcode_ra_data_i;
wire [31:0] rb_data = (is_fp_inst)?opcode_fp_data_i:opcode_rb_data_i;
wire [31:0] rc_data = opcode_rc_data_i;

// Detect pgld.b (gather-load of 4 bytes)
wire pgld_inst = opcode_valid_i && ex_mem_rd_i &&
                 ((opcode_opcode_i & `INST_PGLDB_MASK) == `INST_PGLDB);

// Memory (standard LSU path)
reg [31:0] mem_addr_r;
reg [31:0] mem_data_wr_r;
reg        mem_rd_r;
reg        mem_wr_r;
reg [ 3:0] mem_mask_r;

// Queue
reg [ DATASIZE-1:0] data_q_i;

// Queue outputs
wire [DATASIZE-1:0] resp_data_o;
wire                resp_accept_o;
wire                resp_valid_o;
wire        [31:0]  resp_addr;
wire        [31:0]  resp_data;
wire                resp_lb;
wire                resp_lh;
wire                resp_lw;
wire                resp_signed;
wire                resp_rd;
wire                resp_wr;
wire        [ 3:0]  resp_mask;
wire        [ 2:0]  resp_u_type;

// --------------------------------------------
//  Opcode (standard LSU) - gate off for pgld.b
// --------------------------------------------

wire lb_inst   = ex_mem_ctrl_i[0] && ex_mem_rd_i && opcode_valid_i && !pgld_inst;
wire lh_inst   = ex_mem_ctrl_i[1] && ex_mem_rd_i && opcode_valid_i && !pgld_inst;
wire lw_inst   = ex_mem_ctrl_i[2] && ex_mem_rd_i && opcode_valid_i && !pgld_inst;

wire sb_inst   = ex_mem_ctrl_i[0] && ex_mem_wr_i && opcode_valid_i && !pgld_inst;
wire sh_inst   = ex_mem_ctrl_i[1] && ex_mem_wr_i && opcode_valid_i && !pgld_inst;
wire sw_inst   = ex_mem_ctrl_i[2] && ex_mem_wr_i && opcode_valid_i && !pgld_inst;

wire sign_inst = ex_mem_ctrl_i[3] && ex_mem_rd_i && !pgld_inst;

wire ld_inst = (lb_inst || lh_inst || lw_inst);
wire st_inst = (sb_inst || sh_inst || sw_inst);

// CSRRW Instruction
wire csrrw_inst = ((opcode_opcode_i & `INST_CSRRW_MASK) == `INST_CSRRW);
wire dflush, dwriteback, dinvalidate;

assign dflush       = opcode_valid_i && (opcode_opcode_i[31:20] == `CSR_DFLUSH);
assign dwriteback   = opcode_valid_i && (opcode_opcode_i[31:20] == `CSR_DWRITEBACK);
assign dinvalidate  = opcode_valid_i && (opcode_opcode_i[31:20] == `CSR_DINVALIDATE);

assign mmu_dflush_o      = dflush && csrrw_inst;
assign mmu_dwriteback_o  = dwriteback && csrrw_inst;
assign mmu_dinvalidate_o = dinvalidate && csrrw_inst;

// --------------------------------------------
//  Error Detection (standard LSU unaligned)
// --------------------------------------------

reg unaligned_1_r;
reg unaligned_2_r;

wire addr_unaligned = unaligned_1_r || unaligned_2_r;

always @(*) begin
    unaligned_1_r = 0;
    unaligned_2_r = 0;

    if(lw_inst || sw_inst)
        unaligned_2_r = (mem_addr_r[1:0] != 2'b0);
    else if (lh_inst || sh_inst)
        unaligned_1_r = (mem_addr_r[1:0] == 2'b11);
end

// --------------------------------------------
//  Unaligned Control (standard LSU)
// --------------------------------------------

reg u_state;
reg u_rd;
reg u_wr;
reg u_sign;
reg u_lh;
reg [31:0] u_addr;
reg [31:0] u_data;
reg [2:0] u_type;

always @(posedge clk_i or negedge rst_i) begin
    if(!rst_i) begin
        u_state <= 0;
        u_rd    <= 0;
        u_wr    <= 0;
        u_type  <= 3'h0;
        u_sign  <= 0;
        u_lh    <= 0;
    end else begin
        if(unaligned_1_r && (mem_addr_r[1:0] == 2'b11)) begin
            u_state <= 1;
            u_rd    <= ld_inst;
            u_wr    <= st_inst;
            u_type  <= 3'h1;
            u_data  <= rb_data;
            u_addr  <= mem_addr_r + 4;
            u_sign  <= sign_inst;
            u_lh    <= 1;
        end else if(unaligned_2_r) begin
            u_state <= 1;
            u_rd    <= ld_inst;
            u_wr    <= st_inst;
            u_data  <= rb_data;
            u_addr  <= mem_addr_r + 4;
            u_sign  <= 0;
            u_lh    <= 0;

            case(mem_addr_r[1:0])
            2'b01:  u_type <= 3'h2;
            2'b10:  u_type <= 3'h3;
            2'b11:  u_type <= 3'h4;
            default:u_type <= 3'h0;
            endcase
        end else begin
            u_state <= 0;
            u_rd    <= 0;
            u_wr    <= 0;
            u_type  <= 3'h0;
            u_sign  <= 0;
            u_lh    <= 0;
        end
    end
end

// --------------------------------------------
//  Input Address & Data Control (standard LSU)
// --------------------------------------------

always @(*) begin
    mem_rd_r      = 0;
    mem_wr_r      = 0;
    mem_mask_r    = 0;
    mem_addr_r    = 32'b0;
    mem_data_wr_r = 32'b0;

    mem_rd_r   = ld_inst || u_rd;
    mem_wr_r   = st_inst || u_wr;
    mem_addr_r = ra_data + ex_mem_imm_i;

    // write setting
    if (sw_inst || lw_inst) begin
        case(mem_addr_r[1:0])
        2'b11:   mem_data_wr_r = {rb_data[7:0],24'h000000};
        2'b10:   mem_data_wr_r = {rb_data[15:0],16'h0000};
        2'b01:   mem_data_wr_r = {rb_data[23:0],8'h00};
        2'b00:   mem_data_wr_r = rb_data;
        endcase

        case(mem_addr_r[1:0])
        2'b11: mem_mask_r = 4'b1000;
        2'b10: mem_mask_r = 4'b1100;
        2'b01: mem_mask_r = 4'b1110;
        2'b00: mem_mask_r = 4'b1111;
        endcase
    end else if (sh_inst || lh_inst) begin
        case(mem_addr_r[1:0])
        2'b11:   mem_data_wr_r  = {rb_data[7:0],24'h0};
        2'b10:   mem_data_wr_r  = {rb_data[15:0],16'h0000};
        2'b01:   mem_data_wr_r  = {8'h00, rb_data[15:0], 8'h00};
        2'b00:   mem_data_wr_r  = {16'h0000,rb_data[15:0]};
        endcase

        case(mem_addr_r[1:0])
        2'b11:   mem_mask_r = 4'b1000;
        2'b10:   mem_mask_r = 4'b1100;
        2'b01:   mem_mask_r = 4'b0110;
        2'b00:   mem_mask_r = 4'b0011;
        endcase
    end else if (sb_inst || lb_inst) begin
        case(mem_addr_r[1:0])
        2'b11:   mem_data_wr_r = {rb_data[7:0],24'h000000};
        2'b10:   mem_data_wr_r = {{8'h00,rb_data[7:0]},16'h0000};
        2'b01:   mem_data_wr_r = {{16'h0000,rb_data[7:0]},8'h00};
        2'b00:   mem_data_wr_r = {24'h000000,rb_data[7:0]};
        endcase

        case(mem_addr_r[1:0])
        2'b11:   mem_mask_r = 4'b1000;
        2'b10:   mem_mask_r = 4'b0100;
        2'b01:   mem_mask_r = 4'b0010;
        2'b00:   mem_mask_r = 4'b0001;
        endcase
    end

    if(u_type == 3'h1) begin
        mem_mask_r    = 4'b0001;
        mem_data_wr_r = {24'h000000,u_data[15:8]};
        mem_addr_r    = u_addr;
    end else if(u_type == 3'h2) begin
        mem_mask_r    = 4'b0001;
        mem_data_wr_r = {24'h000000,u_data[31:24]};
        mem_addr_r    = u_addr;
    end else if(u_type == 3'h3) begin
        mem_mask_r    = 4'b0011;
        mem_data_wr_r = {16'h0000,u_data[31:16]};
        mem_addr_r    = u_addr;
    end else if(u_type == 3'h4) begin
        mem_mask_r    = 4'b0111;
        mem_data_wr_r = {8'h00,u_data[31:8]};
        mem_addr_r    = u_addr;
    end
end

// --------------------------------------------
//  Gather FSM for pgld.b
// --------------------------------------------

localparam [1:0] G_IDLE  = 2'd0,
                 G_ISSUE = 2'd1,
                 G_WAIT  = 2'd2,
                 G_WB    = 2'd3;

reg [31:0] g_base_r;
reg [31:0] g_idx01_r;
reg [31:0] g_idx23_r;
reg [31:0] g_pack_r;
reg [2:0]  g_issue_cnt; // 0..4
reg [2:0]  g_recv_cnt;  // 0..4
reg [1:0]  g_state;

// latched request info (for the byte we are currently waiting on)
reg [1:0]  g_lane_r;
reg [31:0] g_addr_r;

reg [15:0] g_idx16_w;
always @(*) begin
    case (g_issue_cnt[1:0])
      2'd0: g_idx16_w = g_idx01_r[15:0];
      2'd1: g_idx16_w = g_idx01_r[31:16];
      2'd2: g_idx16_w = g_idx23_r[15:0];
      default: g_idx16_w = g_idx23_r[31:16];
    endcase
end

wire [31:0] g_addr_w = g_base_r + {16'b0, g_idx16_w};

function automatic [7:0] sel_byte;
    input [31:0] word;
    input [1:0]  off;
    begin
        case(off)
          2'b00: sel_byte = word[7:0];
          2'b01: sel_byte = word[15:8];
          2'b10: sel_byte = word[23:16];
          default: sel_byte = word[31:24];
        endcase
    end
endfunction

wire pgld_active    = (g_state != G_IDLE);
wire pgld_req_active = (g_state == G_ISSUE) || (g_state == G_WAIT);
wire pgld_wb_pulse  = (g_state == G_WB);

always @(posedge clk_i or negedge rst_i) begin
    if(!rst_i) begin
        g_state     <= G_IDLE;
        g_base_r    <= 32'h0;
        g_idx01_r   <= 32'h0;
        g_idx23_r   <= 32'h0;
        g_pack_r    <= 32'h0;
        g_issue_cnt <= 3'd0;
        g_recv_cnt  <= 3'd0;
        g_lane_r    <= 2'd0;
        g_addr_r    <= 32'h0;
    end else begin
        case (g_state)
        G_IDLE: begin
            if (pgld_inst) begin
                // latch operands once
                g_base_r    <= ra_data; // base pointer
                g_idx01_r   <= rb_data; // idx0/idx1 packed
                g_idx23_r   <= rc_data; // idx2/idx3 packed
                g_pack_r    <= 32'h0;
                g_issue_cnt <= 3'd0;
                g_recv_cnt  <= 3'd0;
                g_state     <= G_ISSUE;
            end
        end

        G_ISSUE: begin
            // latch request info corresponding to g_issue_cnt
            g_lane_r <= g_issue_cnt[1:0];
            g_addr_r <= g_addr_w;

            // advance to wait (mmu_rd_o will be asserted while in ISSUE/WAIT)
            if (!mmu_valid_i) begin
                g_issue_cnt <= g_issue_cnt + 3'd1;
                g_state     <= G_WAIT;
            end
        end

        G_WAIT: begin
            if (mmu_valid_i) begin
                // if fault, abort the gather early but still complete the LSU op
                if (mmu_load_fault) begin
                    g_state <= G_WB;
                end else begin
                    // capture returned byte and pack
                    // pack4_u8(b0,b1,b2,b3): b0 is LSB, b3 is MSB
                    case (g_lane_r)
                      2'd0: g_pack_r[ 7: 0] <= sel_byte(mmu_value_i, g_addr_r[1:0]);
                      2'd1: g_pack_r[15: 8] <= sel_byte(mmu_value_i, g_addr_r[1:0]);
                      2'd2: g_pack_r[23:16] <= sel_byte(mmu_value_i, g_addr_r[1:0]);
                      default: g_pack_r[31:24] <= sel_byte(mmu_value_i, g_addr_r[1:0]);
                    endcase

                    // last byte?
                    if (g_recv_cnt == 3'd3) begin
                        g_recv_cnt <= g_recv_cnt + 3'd1;
                        g_state    <= G_WB;
                    end else begin
                        g_recv_cnt <= g_recv_cnt + 3'd1;
                        g_state    <= G_ISSUE;
                    end
                end
            end
        end

        G_WB: begin
            // one-cycle pulse in this state; then return idle
            g_state <= G_IDLE;
        end

        default: g_state <= G_IDLE;
        endcase
    end
end

// --------------------------------------------
//  Queue (standard LSU) - disabled during pgld.b FSM activity
// --------------------------------------------

wire push_q_std = ((mem_rd_r || mem_wr_r ) && resp_accept_o) || u_state;
wire pop_q_std  = mmu_valid_i && resp_valid_o;

wire push_q = push_q_std && !pgld_active && !pgld_inst;
wire pop_q  = pop_q_std  && !pgld_active;

wire mem_sign = sign_inst || u_sign;
wire mem_lb   = lb_inst || u_lh;

assign {resp_addr, resp_data, resp_lb, resp_lh, resp_lw, resp_signed, resp_rd, resp_wr, resp_mask, resp_u_type} = resp_data_o;

always @(*) begin
    data_q_i = {(DATASIZE){1'b0}};

    if (ld_inst || u_rd)
        data_q_i = {mem_addr_r, 32'b0, mem_lb, lh_inst, lw_inst, mem_sign, mem_rd_r, 1'b0, mem_mask_r, u_type};
    else if (st_inst || u_wr)
        data_q_i = {mem_addr_r, mem_data_wr_r, mem_lb, lh_inst, lw_inst, mem_sign, 1'b0, mem_wr_r, mem_mask_r, u_type};
    else
        data_q_i = {(DATASIZE){1'b0}};
end

lsu_queue #(
    .DATASIZE(DATASIZE),
    .LENGTH(LENGTH),
    .DEPTH(DEPTH)
) LDQ (
    .clk_i(clk_i),
    .rst_i(rst_i),

    .data_i(data_q_i),
    .push_i(push_q),
    .accept_o(resp_accept_o),

    .pop_i(pop_q),
    .data_o(resp_data_o),
    .valid_o(resp_valid_o)
);

// --------------------------------------------
//  MMU interface mux (pgld.b FSM vs standard LSU queue)
// --------------------------------------------

// standard LSU mmu control
wire mmu_rd_std = resp_valid_o && resp_rd && !mmu_valid_i;
wire mmu_wr_std = resp_valid_o && resp_wr && !mmu_valid_i;
wire [31:0] mmu_addr_std = {resp_addr[31:2],2'b00};
wire [31:0] mmu_data_std = resp_data;
wire [3:0]  mmu_mask_std = (mmu_wr_std) ? resp_mask :
                           (mmu_rd_std) ? 4'hf     : 4'h0;

// pgld.b mmu control
wire mmu_rd_pgld = pgld_req_active && !mmu_valid_i;
wire mmu_wr_pgld = 1'b0;
wire [31:0] pgld_req_addr = (g_state == G_ISSUE) ? g_addr_w : g_addr_r;
wire [31:0] mmu_addr_pgld = {pgld_req_addr[31:2],2'b00};
wire [31:0] mmu_data_pgld = 32'h0;
wire [3:0]  mmu_mask_pgld = (mmu_rd_pgld) ? 4'hf : 4'h0;

assign mmu_addr_o = pgld_req_active ? mmu_addr_pgld : mmu_addr_std;
assign mmu_data_o = pgld_req_active ? mmu_data_pgld : mmu_data_std;
assign mmu_rd_o   = pgld_req_active ? mmu_rd_pgld   : mmu_rd_std;
assign mmu_wr_o   = pgld_req_active ? mmu_wr_pgld   : mmu_wr_std;
assign mmu_mask_o = pgld_req_active ? mmu_mask_pgld : mmu_mask_std;

// --------------------------------------------
//  Exceptions (include pgld.b faults)
// --------------------------------------------

wire pgld_fault = pgld_req_active && mmu_valid_i && mmu_load_fault;

assign exception_o =
    (pgld_fault) ? `EXCEPTION_PAGE_FAULT_LOAD :
    (resp_rd && mmu_load_fault) ? `EXCEPTION_PAGE_FAULT_LOAD :
    (resp_wr && mmu_store_fault)? `EXCEPTION_PAGE_FAULT_STORE :
    6'h0;

// --------------------------------------------
//  Writeback (standard LSU) + pgld.b writeback pulse
// --------------------------------------------

reg [31:0] writeback_value_std_r;
reg [31:0] writeback_value_r;
reg [31:0] writeback_value_pre;
reg        resp_valid_pre;

wire writeback_valid_std = ({resp_valid_pre, resp_valid_o} == 2'b10);

// pgld.b returns packed bytes in WB state
assign writeback_valid_o = pgld_wb_pulse ? 1'b1 : writeback_valid_std;
assign writeback_value_o = pgld_wb_pulse ? g_pack_r : writeback_value_std_r;

always @(posedge clk_i or negedge rst_i) begin
    if(!rst_i) begin
        writeback_value_std_r <= 32'h0;
        writeback_value_pre   <= 32'h0;
        resp_valid_pre        <= 1'b0;
    end else begin
        // During pgld FSM activity, keep standard writeback bookkeeping quiescent
        if (pgld_active || pgld_inst) begin
            resp_valid_pre      <= 1'b0;
            writeback_value_pre <= 32'h0;
        end else begin
            case(resp_u_type)
            3'h1: writeback_value_std_r <= {writeback_value_r[23:0], writeback_value_pre[ 7:0]};
            3'h2: writeback_value_std_r <= {writeback_value_r[ 7:0], writeback_value_pre[23:0]};
            3'h3: writeback_value_std_r <= {writeback_value_r[15:0], writeback_value_pre[15:0]};
            3'h4: writeback_value_std_r <= {writeback_value_r[23:0], writeback_value_pre[ 7:0]};
            default: writeback_value_std_r <= writeback_value_r;
            endcase

            resp_valid_pre      <= resp_valid_o;
            writeback_value_pre <= (mmu_valid_i)?writeback_value_r:writeback_value_pre;
        end
    end
end

always @(*) begin
    writeback_value_r = 32'b0;

    case(resp_mask)
    4'b0001: writeback_value_r = {24'b0, mmu_value_i[7:0]};
    4'b0010: writeback_value_r = {24'b0, mmu_value_i[15:8]};
    4'b0100: writeback_value_r = {24'b0, mmu_value_i[23:16]};
    4'b1000: writeback_value_r = {24'b0, mmu_value_i[31:24]};
    4'b0011: writeback_value_r = {16'b0, mmu_value_i[15:0]};
    4'b0110: writeback_value_r = {16'b0, mmu_value_i[23:8]};
    4'b1100: writeback_value_r = {16'b0, mmu_value_i[31:16]};
    4'b0111: writeback_value_r = {8'b0, mmu_value_i[23:0]};
    4'b1110: writeback_value_r = {8'b0, mmu_value_i[31:8]};
    4'b1111: writeback_value_r = mmu_value_i;
    default: writeback_value_r = 32'b0;
    endcase

    if(resp_signed && resp_lh && writeback_value_r[15])
        writeback_value_r = {16'hFFFF, writeback_value_r[15:0]};
    else if(resp_signed && resp_lb && writeback_value_r[7])
        writeback_value_r = {24'hFFFFFF, writeback_value_r[7:0]};
end

endmodule
