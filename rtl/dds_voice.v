`default_nettype none

module dds_voice# (
  parameter G_CLK_FREQ = 12_288_000 //hz
) (
  input wire clk_i,
  input wire rst_n_i,

  input wire [3:0] note_select_i,
  input wire shape_select_i,

  output reg [$clog2(G_CLK_FREQ) - 1:0] sound_o
);

// (f_desired * 2 ^ N) / f_clk = frequency matching word, N = ceil(log2(maximum word)), maximum word = f_clk / 2
localparam [63:0] C_C4 = (262 * 2 ** $clog2(G_CLK_FREQ) / G_CLK_FREQ ); // 262 hz
localparam [63:0] C_E4 = (330 * 2 ** $clog2(G_CLK_FREQ) / G_CLK_FREQ ); // 330 hz
localparam [63:0] C_G4 = (392 * 2 ** $clog2(G_CLK_FREQ) / G_CLK_FREQ ); // 392 hz
localparam [63:0] C_C5 = (523 * 2 ** $clog2(G_CLK_FREQ) / G_CLK_FREQ ); // 523 hz

reg [$clog2(G_CLK_FREQ) - 1:0] word_s; 
wire [$clog2(G_CLK_FREQ) - 1:0] nco_o_s; 
wire [$clog2(G_CLK_FREQ) - 1:0] square_o_s; 
wire [$clog2(G_CLK_FREQ) - 1:0] sin_o_s; 

nco #(
  .G_CLK_FREQ(G_CLK_FREQ)
) u_nco (
  .clk_i(clk_i),
  .rst_n_i(rst_n_i),
  .control_word_i(word_s),
  .freq_o(nco_o_s)
);

square_gen #(
  .G_CLK_FREQ(G_CLK_FREQ)
) u_square_gen (
  .clk_i(clk_i),
  .rst_n_i(rst_n_i),
  .word_i(nco_o_s),
  .sqr_o(square_o_s)
);

quarter_wave_sine #(
  .G_CLK_FREQ(G_CLK_FREQ)
) u_quarter_wave_sine (
  .clk_i(clk_i),
  .rst_n_i(rst_n_i),
  .degree_i(nco_o_s[$clog2(G_CLK_FREQ) - 1:$clog2(G_CLK_FREQ) - 12]),
  .sine_o(sin_o_s)
);

always @(posedge clk_i) begin
  if(!rst_n_i) begin
    sound_o <= 0;
    word_s <= 0;
  end else begin

    sound_o <= shape_select_i ? square_o_s : sin_o_s; 


    case (note_select_i)
      4'b0001: begin
        word_s <= C_C4;
      end

      4'b0010: begin
        word_s <= C_E4;
      end

      4'b0100: begin
        word_s <= C_G4;
      end

      4'b1000: begin
        word_s <= C_C5;
      end

      default: begin
        word_s <= 0;
      end 
    endcase


    
  end
end
endmodule

`default_nettype wire