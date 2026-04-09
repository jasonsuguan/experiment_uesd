// For now SIMD_ALU performes only dot-product with zero-point correction
module SIMD_ALU(
    input         clk,
    input         rst_n,
    input         SIMD_ALU_start,

    input  [1:0]  func2,
    input  [2:0]  func3,
    
    input  [31:0] operand_a,
    input  [31:0] operand_b,
    input  [31:0] operand_c,
  
    output [31:0] result_out,
    output        SIMD_ALU_done
);

    wire signed [7:0] in0 = operand_a[7:0];
    wire signed [7:0] in1 = operand_a[15:8];
    wire signed [7:0] in2 = operand_a[23:16];
    wire signed [7:0] in3 = operand_a[31:24];

    wire signed [7:0] w0  = operand_b[7:0];
    wire signed [7:0] w1  = operand_b[15:8];
    wire signed [7:0] w2  = operand_b[23:16];
    wire signed [7:0] w3  = operand_b[31:24];

    wire signed [31:0] dot  = (in0 * w0) + (in1 * w1) + (in2 * w2) + (in3 * w3);
    wire signed [31:0] sumw = (w0 + w1 + w2 + w3);
    wire signed [31:0] corr = operand_c * sumw;

    wire signed [31:0] res  = dot + corr;
    
    assign result_out = res;
    assign SIMD_ALU_done = SIMD_ALU_start;
    
endmodule
