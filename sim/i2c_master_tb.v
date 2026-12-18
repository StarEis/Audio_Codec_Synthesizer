`timescale 1ns / 1ps
`default_nettype none

module i2c_master_tb;

  localparam C_CLK_FREQ     = 125_000_000;
  localparam C_I2C_FREQ     = 400_000;
  localparam C_CLK_PERIOD   = 8.0;
  localparam [6:0] C_ADDR   = 7'h1A;
  localparam [6:0] C_BAD    = 7'h2B;
  localparam C_TIMEOUT_NS   = 5_000_000.0;
  // fast-mode limits (UM10204), used for warnings only
  localparam C_T_LOW_MIN_NS  = 1300.0;
  localparam C_T_HIGH_MIN_NS = 600.0;
  localparam C_T_BUF_MIN_NS  = 1300.0;

  // DUT interface
  reg        clk_s        = 1'b0;
  reg        rst_n_s      = 1'b0;
  reg  [6:0] addr_s       = 7'd0;
  reg        w_or_r_s     = 1'b0;
  reg  [7:0] write_data_s = 8'd0;
  reg        start_s      = 1'b0;
  wire [7:0] read_data_s;
  wire       read_ready_s;
  wire       write_done_s;
  wire       busy_s;
  wire       error_s;

  // open-drain bus with pull-ups
  tri1 scl_s;
  tri1 sda_s;

  // test bookkeeping
  integer   error_count_s   = 0;
  integer   warning_count_s = 0;
  integer   test_num_s      = 0;
  reg [7:0] wr_buf_s [0:15];
  reg [7:0] rd_buf_s [0:15];
  integer   rd_count_s      = 0;
  integer   k_s;

  // snapshots of the slave records taken before each scenario
  integer   rx0_s, start0_s, stop0_s, mack0_s, mnack0_s, aack0_s, anack0_s, perr0_s;

  always #(C_CLK_PERIOD / 2.0) clk_s = ~clk_s;

  i2c_master #(
    .G_CLK_FREQ (C_CLK_FREQ),
    .G_I2C_FREQ (C_I2C_FREQ)
  ) u_dut (
    .clk_i        (clk_s),
    .rst_n_i      (rst_n_s),
    .addr_i       (addr_s),
    .w_or_r_i     (w_or_r_s),
    .write_data_i (write_data_s),
    .start_i      (start_s),
    .scl_o        (scl_s),
    .sda_io       (sda_s),
    .read_data_o  (read_data_s),
    .read_ready_o (read_ready_s),
    .write_done_o (write_done_s),
    .busy_o       (busy_s),
    .error_o      (error_s)
  );

  i2c_slave_model #(
    .G_ADDR (C_ADDR)
  ) u_slave (
    .scl_i  (scl_s),
    .sda_io (sda_s)
  );

  //----------------------------------------------------------------------------
  // bus timing monitor
  //----------------------------------------------------------------------------
  realtime t_scl_fall_s  = 0.0;
  realtime t_scl_rise_s  = 0.0;
  realtime t_stop_s      = 0.0;
  realtime min_low_s     = 1.0e12;
  realtime min_high_s    = 1.0e12;
  realtime min_buf_s     = 1.0e12;
  reg      scl_valid_s   = 1'b0;
  reg      stop_seen_s   = 1'b0;

  always @(negedge scl_s) begin
    if (scl_valid_s && u_slave.phase_s != 0 && ($realtime - t_scl_rise_s) < min_high_s) begin
      min_high_s = $realtime - t_scl_rise_s;
    end
    t_scl_fall_s = $realtime;
    scl_valid_s  = rst_n_s;
  end

  always @(posedge scl_s) begin
    if (scl_valid_s && ($realtime - t_scl_fall_s) < min_low_s) begin
      min_low_s = $realtime - t_scl_fall_s;
    end
    t_scl_rise_s = $realtime;
  end

  always @(posedge sda_s) begin
    if (scl_s === 1'b1 && rst_n_s) begin
      t_stop_s    = $realtime;
      stop_seen_s = 1'b1;
    end
  end

  always @(negedge sda_s) begin
    if (scl_s === 1'b1 && stop_seen_s && ($realtime - t_stop_s) < min_buf_s) begin
      min_buf_s = $realtime - t_stop_s;
    end
  end

  //----------------------------------------------------------------------------
  // watchdog
  //----------------------------------------------------------------------------
  initial begin
    #(C_TIMEOUT_NS);
    $display("TIMEOUT: simulation did not finish in %0.0f ns (test %0d)", C_TIMEOUT_NS, test_num_s);
    $display("FAIL");
    $finish;
  end

  //----------------------------------------------------------------------------
  // helpers
  //----------------------------------------------------------------------------
  task check(input cond, input [8*64-1:0] msg);
    begin
      if (!cond) begin
        error_count_s = error_count_s + 1;
        $display("%t  ERROR (test %0d): %0s", $realtime, test_num_s, msg);
      end
    end
  endtask

  task check_byte(input [7:0] got, input [7:0] exp, input [8*32-1:0] what);
    begin
      if (got !== exp) begin
        error_count_s = error_count_s + 1;
        $display("%t  ERROR (test %0d): %0s got 0x%02h, expected 0x%02h",
                 $realtime, test_num_s, what, got, exp);
      end
    end
  endtask

  task snapshot;
    begin
      rx0_s    = u_slave.rx_count_s;
      start0_s = u_slave.start_count_s;
      stop0_s  = u_slave.stop_count_s;
      mack0_s  = u_slave.master_ack_count_s;
      mnack0_s = u_slave.master_nack_count_s;
      aack0_s  = u_slave.addr_ack_count_s;
      anack0_s = u_slave.addr_nack_count_s;
      perr0_s  = u_slave.protocol_error_count_s;
    end
  endtask

  task begin_test(input [8*48-1:0] name);
    begin
      test_num_s = test_num_s + 1;
      $display("%t  --- test %0d: %0s", $realtime, test_num_s, name);
      snapshot;
    end
  endtask

  // one START, one STOP and no protocol error since the snapshot
  task check_framing;
    begin
      check(u_slave.start_count_s == start0_s + 1, "expected exactly one START");
      check(u_slave.stop_count_s  == stop0_s  + 1, "expected exactly one STOP");
      check(u_slave.protocol_error_count_s == perr0_s, "protocol error on the bus");
      check(busy_s == 1'b0, "busy_o still high after the transfer");
    end
  endtask

  task wait_idle;
    begin
      while (busy_s) @(posedge clk_s);
    end
  endtask

  // write n bytes from wr_buf_s to addr
  task i2c_write(input [6:0] addr, input integer n);
    integer k;
    reg     running;
    begin
      @(posedge clk_s);
      addr_s       <= addr;
      w_or_r_s     <= 1'b0;
      write_data_s <= wr_buf_s[0];
      start_s      <= 1'b1;
      @(posedge clk_s);
      while (!busy_s) @(posedge clk_s);
      if (n == 1) start_s <= 1'b0;
      k       = 0;
      running = 1'b1;
      while (running && k < n - 1) begin
        @(posedge clk_s);
        if (!busy_s) begin
          running = 1'b0;
        end else if (write_done_s) begin
          write_data_s <= wr_buf_s[k + 1];
          if (k + 1 == n - 1) start_s <= 1'b0;
          k = k + 1;
        end
      end
      wait_idle;
      start_s <= 1'b0;
      @(posedge clk_s);
    end
  endtask

  // read n bytes from addr into rd_buf_s, rd_count_s = bytes received
  task i2c_read(input [6:0] addr, input integer n);
    reg running;
    begin
      rd_count_s = 0;
      @(posedge clk_s);
      addr_s   <= addr;
      w_or_r_s <= 1'b1;
      start_s  <= 1'b1;
      @(posedge clk_s);
      while (!busy_s) @(posedge clk_s);
      if (n == 1) start_s <= 1'b0;
      running = 1'b1;
      while (running) begin
        @(posedge clk_s);
        if (read_ready_s) begin
          rd_buf_s[rd_count_s] = read_data_s;
          rd_count_s = rd_count_s + 1;
          if (rd_count_s == n - 1) start_s <= 1'b0;
        end
        if (!busy_s) running = 1'b0;
      end
      start_s <= 1'b0;
      @(posedge clk_s);
    end
  endtask

  //----------------------------------------------------------------------------
  // scenarios
  //----------------------------------------------------------------------------
  initial begin
    $timeformat(-9, 0, " ns", 12);
    $display("I2C master testbench, %0d Hz clock, %0d Hz SCL", C_CLK_FREQ, C_I2C_FREQ);
    rst_n_s = 1'b0;
    repeat (10) @(posedge clk_s);
    rst_n_s <= 1'b1;
    repeat (10) @(posedge clk_s);

    check(scl_s === 1'b1 && sda_s === 1'b1, "bus not released after reset");
    check(busy_s == 1'b0 && error_s == 1'b0, "busy_o or error_o high after reset");

    // 1. single byte write
    begin_test("single byte write");
    wr_buf_s[0] = 8'hA5;
    i2c_write(C_ADDR, 1);
    check(u_slave.rx_count_s == rx0_s + 1, "slave did not receive one byte");
    check_byte(u_slave.rx_mem_s[rx0_s], 8'hA5, "byte 0");
    check(error_s == 1'b0, "error_o set on a good write");
    check_framing;

    // 2. two byte write, like one SSM2603 register write
    begin_test("two byte write (codec style)");
    wr_buf_s[0] = 8'h0C;
    wr_buf_s[1] = 8'h10;
    i2c_write(C_ADDR, 2);
    check(u_slave.rx_count_s == rx0_s + 2, "slave did not receive two bytes");
    check_byte(u_slave.rx_mem_s[rx0_s],     8'h0C, "byte 0");
    check_byte(u_slave.rx_mem_s[rx0_s + 1], 8'h10, "byte 1");
    check(error_s == 1'b0, "error_o set on a good write");
    check_framing;

    // 3. three byte write
    begin_test("three byte write");
    wr_buf_s[0] = 8'h12;
    wr_buf_s[1] = 8'h34;
    wr_buf_s[2] = 8'hFF;
    i2c_write(C_ADDR, 3);
    check(u_slave.rx_count_s == rx0_s + 3, "slave did not receive three bytes");
    for (k_s = 0; k_s < 3; k_s = k_s + 1) begin
      check_byte(u_slave.rx_mem_s[rx0_s + k_s], wr_buf_s[k_s], "written byte");
    end
    check(error_s == 1'b0, "error_o set on a good write");
    check_framing;

    // 4. single byte read
    begin_test("single byte read");
    u_slave.tx_mem_s[0] = 8'h81;
    u_slave.tx_index_s  = 0;
    i2c_read(C_ADDR, 1);
    check(rd_count_s == 1, "read_ready_o did not pulse once");
    check_byte(rd_buf_s[0], 8'h81, "read byte 0");
    check(u_slave.master_nack_count_s == mnack0_s + 1, "master did not NACK the last byte");
    check(u_slave.master_ack_count_s  == mack0_s, "master ACKed the last byte");
    check(error_s == 1'b0, "error_o set on a good read");
    check_framing;

    // 5. two byte read
    begin_test("two byte read");
    u_slave.tx_mem_s[0] = 8'hC3;
    u_slave.tx_mem_s[1] = 8'h5A;
    u_slave.tx_index_s  = 0;
    i2c_read(C_ADDR, 2);
    check(rd_count_s == 2, "read_ready_o did not pulse twice");
    check_byte(rd_buf_s[0], 8'hC3, "read byte 0");
    check_byte(rd_buf_s[1], 8'h5A, "read byte 1");
    check(u_slave.master_ack_count_s  == mack0_s + 1,  "master did not ACK the first byte");
    check(u_slave.master_nack_count_s == mnack0_s + 1, "master did not NACK the last byte");
    check(error_s == 1'b0, "error_o set on a good read");
    check_framing;

    // 6. wrong address: the slave does not ACK
    begin_test("write to a wrong address");
    wr_buf_s[0] = 8'h55;
    i2c_write(C_BAD, 1);
    check(u_slave.addr_nack_count_s == anack0_s + 1, "slave did not see the wrong address");
    check(u_slave.rx_count_s == rx0_s, "slave received data after an address NACK");
    check(error_s == 1'b1, "error_o not set after an address NACK");
    check_framing;

    // 7. data byte NACKed: the master must stop after the first byte
    begin_test("data byte NACKed by the slave");
    u_slave.nack_data_s = 1'b1;
    wr_buf_s[0] = 8'hDE;
    wr_buf_s[1] = 8'hAD;
    i2c_write(C_ADDR, 2);
    u_slave.nack_data_s = 1'b0;
    check(u_slave.rx_count_s == rx0_s + 1, "master sent a byte after a data NACK");
    check_byte(u_slave.rx_mem_s[rx0_s], 8'hDE, "byte 0");
    check(error_s == 1'b1, "error_o not set after a data NACK");
    check_framing;

    // 8. good write right after an error
    begin_test("write after an error");
    wr_buf_s[0] = 8'h3C;
    i2c_write(C_ADDR, 1);
    check_byte(u_slave.rx_mem_s[rx0_s], 8'h3C, "byte 0");
    check(error_s == 1'b0, "error_o did not clear on the next good transfer");
    check_framing;

    // timing report
    $display("SCL min low  time: %0.1f ns (fast mode >= %0.0f ns)", min_low_s, C_T_LOW_MIN_NS);
    $display("SCL min high time: %0.1f ns (fast mode >= %0.0f ns)", min_high_s, C_T_HIGH_MIN_NS);
    $display("Bus free time    : %0.1f ns (fast mode >= %0.0f ns)", min_buf_s, C_T_BUF_MIN_NS);
    if (min_low_s < C_T_LOW_MIN_NS) begin
      warning_count_s = warning_count_s + 1;
      $display("WARNING: SCL low time below the fast-mode minimum");
    end
    if (min_high_s < C_T_HIGH_MIN_NS) begin
      warning_count_s = warning_count_s + 1;
      $display("WARNING: SCL high time below the fast-mode minimum");
    end
    if (min_buf_s < C_T_BUF_MIN_NS) begin
      warning_count_s = warning_count_s + 1;
      $display("WARNING: bus free time below the fast-mode minimum");
    end

    $display("%0d tests, %0d errors, %0d warnings", test_num_s, error_count_s, warning_count_s);
    if (error_count_s == 0) begin
      $display("PASS");
    end else begin
      $display("FAIL");
    end
    $finish;
  end

endmodule

`default_nettype wire
