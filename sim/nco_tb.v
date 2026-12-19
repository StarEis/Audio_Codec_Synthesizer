`timescale 1ns / 1ps
`default_nettype none

module nco_tb();

localparam C_CLK_FREQ = 4800;
localparam C_CLK_PERIOD = 1_000_000_000 / C_CLK_FREQ;
localparam C_SIZE = $clog2(C_CLK_FREQ / 2);

reg clk_s = 0;
reg rst_n_s = 0;
reg [C_SIZE-1:0]  control_word_s=0;
wire [C_SIZE-1:0] freq_s;

always #(C_CLK_PERIOD / 2) clk_s = ~clk_s;

nco #(.G_CLK_FREQ(C_CLK_FREQ)) u_dut (
  .clk_i(clk_s),
  .rst_n_i(rst_n_s),
  .control_word_i(control_word_s),
  .freq_o(freq_s)
);

initial begin
  repeat(2) @(posedge clk_s);
  control_word_s = 48; rst_n_s = 1;
  repeat(150) @(posedge clk_s);
  control_word_s = 96;
  repeat(75) @(posedge clk_s);
  control_word_s = 480;
  repeat(15) @(posedge clk_s);

  $finish;

end

endmodule

`default_nettype wire