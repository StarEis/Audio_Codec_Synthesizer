`timescale 1ns / 1ps
`default_nettype none

module square_gen_tb();

localparam C_CLK_FREQ = 4800;
localparam C_CLK_PERIOD = 1_000_000_000 / C_CLK_FREQ;
localparam C_SIZE = $clog2(C_CLK_FREQ);

reg clk_s = 0;
reg rst_n_s = 0;
reg [C_SIZE - 1:0] word_s;
wire [C_SIZE-1:0] sqr_s;

always #(C_CLK_PERIOD / 2) clk_s = ~clk_s;


square_gen #(C_CLK_FREQ) u_dut (
  .clk_i(clk_s),
  .rst_n_i(rst_n_s),
  .word_i(word_s),
  .sqr_o(sqr_s)
);

initial begin
  repeat(2) @(posedge clk_s);
  word_s = 48; rst_n_s = 1;
  repeat(20) @(posedge clk_s);
  word_s =  2398;
  repeat(20) @(posedge clk_s);
  word_s =  2399;
  repeat(20) @(posedge clk_s);
  word_s =  3000;
  repeat(20) @(posedge clk_s);
  word_s =  4000;
  repeat(20) @(posedge clk_s);
  word_s =  4300;
  repeat(20) @(posedge clk_s);
  word_s =  4325;
  repeat(20) @(posedge clk_s);
  word_s =  4350;
  repeat(20) @(posedge clk_s);
  word_s =  4375;
  repeat(20) @(posedge clk_s);
  word_s =  4399;
  repeat(20) @(posedge clk_s);
  word_s =  0;
  repeat(20) @(posedge clk_s);
  word_s =  1000;
  repeat(20) @(posedge clk_s);
  $finish;
end

endmodule

`default_nettype wire