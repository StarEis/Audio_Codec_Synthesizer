`default_nettype none

module square_gen #(
  parameter G_CLK_FREQ = 4_800
) (
  input wire clk_i,
  input wire rst_n_i,

  input wire [$clog2(G_CLK_FREQ) - 1:0] word_i,

  output reg signed [$clog2(G_CLK_FREQ) - 1:0] sqr_o

);

always @(posedge clk_i) begin
  if(!rst_n_i) begin
    sqr_o <= 0;
  end else begin
    sqr_o <= (word_i >= 2**($clog2(G_CLK_FREQ / 2)) / 2) ? 2**$clog2(G_CLK_FREQ/2) - 1 : -2 ** $clog2(G_CLK_FREQ/2);
  end
end


endmodule

`default_nettype wire