`timescale 1ns / 1ps
`default_nettype none

module i2c_master #( 
  parameter G_CLK_FREQ = 125_000_000,
  parameter G_I2C_FREQ = 400_000
) (
  input wire clk_i,
  input wire rst_n_i,

  input wire [6:0] addr_i,
  input wire w_or_r_i,

  input wire [7:0] write_data_i,
  input wire start_i,

  output wire scl_o,
  inout wire sda_io,

  output reg [7:0] read_data_o,
  output reg read_ready_o,

  output reg write_done_o,

  output wire busy_o,

  output wire error_o

);

localparam C_I2C_RATE = $floor((G_CLK_FREQ + 0.5 * G_I2C_FREQ)/ G_I2C_FREQ); 
localparam C_HALF_I2C_RATE = $floor((C_I2C_RATE + 1) / 2);
localparam C_STOP_WAIT = $floor(1400 /( 1_000_000_000 / G_CLK_FREQ)); 
reg [$clog2(G_CLK_FREQ)-1:0] cnt_s;

reg sda_s;

assign sda_io = sda_s ? 1'bz : 1'b0;

reg scl_s;

assign scl_o = scl_s ? 1'bz : 1'b0;

reg [2:0] state_s;
localparam IDLE = 0, START = 1, PROCESS = 2, ACK = 3, STOP = 4;

reg addr_sent_s;

reg [2:0] index_s;

reg [7:0] addr_data_s;
reg [7:0] current_data_s;

reg nack_s;
reg ack_s;

assign error_o = nack_s;

assign busy_o = (state_s != IDLE);

reg w_or_r_s;

reg continue_s;

reg sda_synch_1_s;
reg sda_synched_s;

always @(posedge clk_i) begin
  sda_synch_1_s <= sda_io;
  sda_synched_s <= sda_synch_1_s;
end

always @(posedge clk_i) begin
  if(!rst_n_i) begin
    state_s <= IDLE;
    sda_s <= 1'b1;
    scl_s <= 1'b1;
    cnt_s <= 0;
    index_s <= 0;
    addr_sent_s <= 1'b0;
    w_or_r_s <= 1'b0;
    continue_s <= 1'b0;
    ack_s <= 1'b0;
    nack_s <= 1'b0;
    read_ready_o <= 1'b0;
    write_done_o <= 1'b0;
  end else begin
    
    case (state_s)

      /*
      In this state we pull high our data and clk,
      if start signal is recieved to signal that sda is pulled low and state is transitioned to START
      */
      IDLE: begin
        sda_s <= 1'b1;
        scl_s <= 1'b1;
        if(start_i) begin
          sda_s <= 1'b0;
          state_s <= START;
          cnt_s <= 0;
          addr_sent_s <= 0;
          w_or_r_s <= w_or_r_i;
          read_data_o <= 0;
        end 
      end

      /*
      In this state we setup the parameters that we will need,
      along with that we check whether the slave has recieved the start
      and start our clk by pulling it low
      */
      START: begin
        cnt_s <= cnt_s + 1;

        if(cnt_s == C_I2C_RATE - 1) begin
          cnt_s <= 0;    
          if(scl_s == 1'b1) begin
            scl_s <= 1'b0;
          end else begin
            index_s <= 3'd0;
            sda_s <= 1'b0;
            state_s <= PROCESS;
            if(!w_or_r_s) begin
              current_data_s <= write_data_i;
            end else begin
              current_data_s <= 8'd0;
            end

            addr_data_s <= {addr_i, w_or_r_s};
          end
        end
      end


      /*
      here we PROCESS the parameters
      when transitioning here from START and addr must be written first 
      so the device with that addr can realize it is being talked to

      after the initial addr write, the normal write or normal read operation can be done
      */
      PROCESS: begin
        cnt_s <= cnt_s + 1;

        if(!addr_sent_s) begin //initial write
          sda_s <= addr_data_s[7];

          if(cnt_s == C_HALF_I2C_RATE - 1) begin
            scl_s <= 1'b1;
          end

          if(cnt_s == C_I2C_RATE - 1) begin
            cnt_s <= 0;
            index_s <= index_s + 1;
            scl_s <= 1'b0;
            addr_data_s <= addr_data_s << 1;

            if(index_s == 3'd7) begin
              index_s <= 3'd0;
              continue_s <= start_i;
              state_s <= ACK;
            end
          end
        end else begin
          case(w_or_r_s) 
            1'b0: begin //write
              sda_s <= current_data_s[7];

              if(cnt_s == C_HALF_I2C_RATE - 1) begin
                scl_s <= 1'b1;
              end 

              if(cnt_s == C_I2C_RATE - 1) begin
                cnt_s <= 0;
                scl_s <= 1'b0;
                current_data_s <= current_data_s << 1;
                index_s <= index_s + 1;
                if(index_s == 3'd7) begin
                  index_s <= 0;
                  continue_s <= start_i;
                  state_s <= ACK;
                  write_done_o <= 1'b1;
                end 
              end
              
            end

            1'b1: begin //read
              sda_s <= 1;

              if(cnt_s == C_HALF_I2C_RATE - 1) begin
                scl_s <= 1'b1;
                read_data_o[0] <= sda_synched_s;
              end

              if(cnt_s == C_I2C_RATE - 1) begin
                cnt_s <= 0;
                scl_s <= 0;
                index_s <= index_s + 1;
                if(index_s == 3'd7) begin
                  index_s <= 0;
                  state_s <= ACK;
                  continue_s <= start_i;
                  read_ready_o <= 1;
                end else begin
                  read_data_o <= read_data_o << 1;
                end
              end
              
            end
          endcase
        end
        
      end

      /*
      here we will recieve or send ack bits according to the stage of communication we are at
      be it initial write or normal write/read
      */
      ACK: begin
        cnt_s <= cnt_s + 1;
        read_ready_o <= 1'b0;
        write_done_o <= 1'b0;
        

        if(!w_or_r_s || !addr_sent_s) begin //read ack and write ack
          sda_s <= 1;

          if(cnt_s == C_HALF_I2C_RATE - 1) begin
            scl_s <= 1'b1;
            if(!sda_synched_s) begin
              ack_s <= 1'b1;
              nack_s <= 1'b0;
            end
          end

          if(cnt_s == C_I2C_RATE - 1) begin
            scl_s <= 0;

            if(ack_s) begin
              if(!addr_sent_s) begin
                state_s <= PROCESS;
                addr_sent_s <= 1'b1;
                cnt_s <= 0;
                ack_s <= 0;
              end else begin 
                if(continue_s) begin
                  state_s <= PROCESS;
                end else begin
                  state_s <= STOP;
                end
                current_data_s <= write_data_i;
                ack_s <= 0;
                cnt_s <= 0;
              end
              
            end else begin
              state_s <= STOP;
              cnt_s <= 0;
              nack_s <= 1'b1;
            end
          end
        end else if(w_or_r_s) begin
          sda_s <= !continue_s;

          if(cnt_s == C_HALF_I2C_RATE - 1) begin
            scl_s <= 1'b1;
          end

          if(cnt_s == C_I2C_RATE - 1) begin
            cnt_s <= 1'b0;
            scl_s <= 0;
            if(continue_s) begin
              state_s <= PROCESS;
              sda_s <= 1'b0;
            end else begin
              state_s <= STOP;
            end
          end
        end


        
      end

      STOP: begin
        cnt_s <= cnt_s + 1;
        sda_s <= 0;

    
        if(cnt_s == C_HALF_I2C_RATE - 1) begin
          scl_s <= 1'b1;
        end

        if(cnt_s >= C_I2C_RATE - 1) begin
          sda_s <= 1'b1;
        end

        if(cnt_s == C_I2C_RATE + C_STOP_WAIT) begin
          state_s <= IDLE;
          cnt_s <= 0;

          index_s <= 0;
          addr_sent_s <= 1'b0;
          continue_s <= 1'b0;
          ack_s <= 1'b0;
          read_ready_o <= 1'b0;
        end
        
      end


      default: state_s <= IDLE;
    endcase
  end
end

endmodule

`default_nettype wire