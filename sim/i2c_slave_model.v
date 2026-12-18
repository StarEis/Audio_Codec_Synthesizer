`timescale 1ns / 1ps
`default_nettype none

module i2c_slave_model #(
  parameter [6:0] G_ADDR      = 7'h1A,
  parameter       G_HOLD_NS   = 100,
  parameter       G_MEM_DEPTH = 16
) (
  input  wire scl_i,
  inout  wire sda_io
);

  localparam C_PH_IDLE  = 0;
  localparam C_PH_ADDR  = 1;
  localparam C_PH_WRITE = 2;
  localparam C_PH_READ  = 3;

  // open-drain SDA driver
  reg sda_drive_s = 1'b0;
  assign sda_io = sda_drive_s ? 1'b0 : 1'bz;

  // controls, written by the testbench
  reg       nack_data_s = 1'b0;
  reg [7:0] tx_mem_s [0:G_MEM_DEPTH-1];
  integer   tx_index_s = 0;

  // records, read by the testbench
  reg [7:0] rx_mem_s [0:G_MEM_DEPTH-1];
  integer   rx_count_s             = 0;
  integer   start_count_s          = 0;
  integer   stop_count_s           = 0;
  integer   addr_ack_count_s       = 0;
  integer   addr_nack_count_s      = 0;
  integer   master_ack_count_s     = 0;
  integer   master_nack_count_s    = 0;
  integer   protocol_error_count_s = 0;

  // transfer state
  integer   phase_s       = C_PH_IDLE;
  integer   bit_cnt_s     = 0;
  reg       ack_phase_s   = 1'b0;
  reg       ack_clocked_s = 1'b0;
  reg [7:0] shift_s       = 8'd0;
  reg       addr_match_s  = 1'b0;
  reg       rw_s          = 1'b0;
  reg       master_ack_s  = 1'b0;
  reg [7:0] tx_byte_s     = 8'd0;

  // drive SDA low (pull = 1) or release it (pull = 0) after the hold time
  task drive_sda(input pull);
    begin
      sda_drive_s <= #(G_HOLD_NS) pull;
    end
  endtask

  task load_tx_byte;
    begin
      tx_byte_s  = tx_mem_s[tx_index_s];
      tx_index_s = tx_index_s + 1;
    end
  endtask

  // START: SDA falls while SCL is high
  always @(negedge sda_io) begin
    if (scl_i === 1'b1) begin
      if (phase_s != C_PH_IDLE) begin
        protocol_error_count_s = protocol_error_count_s + 1;
        $display("%t  SLAVE: unexpected START inside a transfer", $realtime);
      end
      start_count_s = start_count_s + 1;
      phase_s       = C_PH_ADDR;
      bit_cnt_s     = 0;
      ack_phase_s   = 1'b0;
      ack_clocked_s = 1'b0;
      sda_drive_s   <= 1'b0;
    end
  end

  // STOP: SDA rises while SCL is high
  always @(posedge sda_io) begin
    if (scl_i === 1'b1) begin
      // a STOP is legal at a byte boundary: its SCL pulse is counted as bit 1 of a new byte
      if (phase_s != C_PH_IDLE && (bit_cnt_s > 1 || ack_phase_s)) begin
        protocol_error_count_s = protocol_error_count_s + 1;
        $display("%t  SLAVE: STOP in the middle of a byte", $realtime);
      end
      stop_count_s  = stop_count_s + 1;
      phase_s       = C_PH_IDLE;
      bit_cnt_s     = 0;
      ack_phase_s   = 1'b0;
      ack_clocked_s = 1'b0;
      sda_drive_s   <= 1'b0;
    end
  end

  // sample on the rising SCL edge
  always @(posedge scl_i) begin
    if (phase_s != C_PH_IDLE) begin
      if (ack_phase_s) begin
        ack_clocked_s = 1'b1;
        if (phase_s == C_PH_READ) begin
          master_ack_s = (sda_io === 1'b0);
        end
      end else if (bit_cnt_s < 8) begin
        if (phase_s != C_PH_READ) begin
          shift_s = {shift_s[6:0], (sda_io === 1'b0) ? 1'b0 : 1'b1};
        end
        bit_cnt_s = bit_cnt_s + 1;
      end
    end
  end

  // change SDA after the falling SCL edge
  always @(negedge scl_i) begin
    if (phase_s != C_PH_IDLE) begin
      if (ack_phase_s && ack_clocked_s) begin
        // end of the 9th (ACK) bit
        ack_phase_s   = 1'b0;
        ack_clocked_s = 1'b0;
        bit_cnt_s     = 0;
        case (phase_s)
          C_PH_ADDR: begin
            if (addr_match_s && rw_s) begin
              phase_s = C_PH_READ;
              load_tx_byte;
              drive_sda(~tx_byte_s[7]);
            end else if (addr_match_s) begin
              phase_s = C_PH_WRITE;
              drive_sda(1'b0);
            end else begin
              phase_s = C_PH_IDLE;
              drive_sda(1'b0);
            end
          end
          C_PH_WRITE: begin
            drive_sda(1'b0);
          end
          C_PH_READ: begin
            if (master_ack_s) begin
              master_ack_count_s = master_ack_count_s + 1;
              load_tx_byte;
              drive_sda(~tx_byte_s[7]);
            end else begin
              master_nack_count_s = master_nack_count_s + 1;
              phase_s = C_PH_IDLE;
              drive_sda(1'b0);
            end
          end
          default: begin
            drive_sda(1'b0);
          end
        endcase
      end else if (!ack_phase_s && bit_cnt_s == 8) begin
        // eight bits done, start of the 9th (ACK) bit
        ack_phase_s = 1'b1;
        case (phase_s)
          C_PH_ADDR: begin
            addr_match_s = (shift_s[7:1] == G_ADDR);
            rw_s         = shift_s[0];
            if (addr_match_s) begin
              addr_ack_count_s = addr_ack_count_s + 1;
            end else begin
              addr_nack_count_s = addr_nack_count_s + 1;
            end
            drive_sda(addr_match_s);
          end
          C_PH_WRITE: begin
            if (rx_count_s < G_MEM_DEPTH) begin
              rx_mem_s[rx_count_s] = shift_s;
            end
            rx_count_s = rx_count_s + 1;
            drive_sda(~nack_data_s);
          end
          default: begin
            drive_sda(1'b0);
          end
        endcase
      end else if (!ack_phase_s && phase_s == C_PH_READ && bit_cnt_s < 8) begin
        drive_sda(~tx_byte_s[7 - bit_cnt_s]);
      end
    end
  end

endmodule

`default_nettype wire
