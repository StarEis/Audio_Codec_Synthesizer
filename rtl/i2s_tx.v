`default_nettype none

module i2s_tx # (
  parameter G_BIT_LEN = 32,
  parameter G_MCLK_FREQ = 12_288_000,
  parameter G_BCLK_FREQ = G_MCLK_FREQ / 4,
  parameter G_LRCLK_FREQ = G_BCLK_FREQ / 64
) (
  input wire m_clk_i,
  input wire rst_n_i,

  input wire [G_BIT_LEN-1:0] lcd_i,
  input wire [G_BIT_LEN-1:0] rcd_i, 

  input wire start_i,
  output reg ws_o, //1'b0 left, 1'b1 right.

  output reg bclk_o,

  output reg sda_o
);

localparam C_MB_RATIO = G_MCLK_FREQ / G_BCLK_FREQ;
localparam C_BLR_RATIO = G_BCLK_FREQ / G_LRCLK_FREQ;

reg [$clog2(C_MB_RATIO)-1:0] bcnt_s;
reg [$clog2(C_BLR_RATIO)-1:0] lrcnt_s;

reg [G_BIT_LEN-1:0] lr_data_s;

always @(posedge m_clk_i) begin
  if(!rst_n_i) begin
    bcnt_s <= 0;
    lrcnt_s <= 0;
    ws_o <= 1'b0;
    sda_o <= 1'b0;
    bclk_o <= 1'b0;
  end else begin
    if(start_i) begin
      bcnt_s <= bcnt_s + 1;

      if(bcnt_s == C_MB_RATIO / 2 - 1) begin
        bclk_o <= 1'b1;
      end

      if(bcnt_s == C_MB_RATIO - 1) begin
        bclk_o <= 1'b0;
        bcnt_s <= 0;
        lrcnt_s <= lrcnt_s + 1;

        sda_o <= lr_data_s[G_BIT_LEN -1];

        if(lrcnt_s == C_BLR_RATIO / 2 - 1) begin
          lrcnt_s <= 0;
          ws_o <= !ws_o;
          lr_data_s <= !ws_o ? rcd_i : lcd_i;
        end else begin
          lr_data_s <= lr_data_s << 1;
        end
      end
    end else begin
      bcnt_s <= 0;
      lrcnt_s <= 0;
      sda_o <= 0;
      lr_data_s <= 0;
      bclk_o <= 0;
    end
  end
end

endmodule
