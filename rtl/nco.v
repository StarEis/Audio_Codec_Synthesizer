`default_nettype none

module nco #(
  parameter G_CLK_FREQ = 48_000
) ( 
  input wire clk_i,
  input wire rst_n_i,

  input wire [$clog2(G_CLK_FREQ / 2) - 1:0] control_word_i,

  output reg [$clog2(G_CLK_FREQ / 2) - 1:0] freq_o
);



reg [$clog2(G_CLK_FREQ / 2) - 1:0] cnt_s;

reg [$clog2(G_CLK_FREQ / 2) - 1:0] current_word_s;

always @(posedge clk_i) begin
  if(!rst_n_i) begin
    freq_o <= 0;
    cnt_s <= 0;
    current_word_s <= 0;
  end else begin
    if(current_word_s != control_word_i) begin
      cnt_s <= 0;
      current_word_s <= control_word_i;
    end else begin
      cnt_s <= cnt_s + current_word_s;
    end
    freq_o <= cnt_s;
  end
end

endmodule

`default_nettype wire