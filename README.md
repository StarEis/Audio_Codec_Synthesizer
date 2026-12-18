# Audio Codec Synthesizer

Work in progress for Project 5 of the Quark Optical Zybo Z7 training program: configure the on-board SSM2603 audio codec from the PL and build a four-voice synthesizer. This repository currently holds the two reusable interface cores, an I2C master for the codec configuration and an I2S transmitter for the audio data. The codec initialization sequencer, the tone generators and the top level are not here yet.

## Overview

|Item|Value|
|---|---|
|Objective|Reusable I2C master and I2S transmitter for the SSM2603 codec (Project 5, reused in Projects 7, 8, 12 and 14)|
|Board|Digilent Zybo Z7 (XC7Z010 / XC7Z020)|
|Tools|Vivado 2025.2 (XSim), Icarus Verilog 12 for quick runs|
|Status|I2C master verified with a self-checking testbench; I2S transmitter checked in simulation, self-checking testbench to do|

## Repository Structure

```
README.md
rtl/      Verilog sources (i2c_master.v, i2s_tx.v)
sim/      testbench and I2C slave model
scripts/  Tcl simulation script
```

## Modules

### `i2c_master`

Single-master I2C controller with open-drain SDA and SCL (both lines are only pulled low or released, so external or board pull-ups are required).

|Parameter|Default|Description|
|---|---|---|
|`G_CLK_FREQ`|125 000 000|System clock in Hz|
|`G_I2C_FREQ`|400 000|SCL frequency in Hz|

|Port|Direction|Description|
|---|---|---|
|`addr_i[6:0]`, `w_or_r_i`|in|7-bit slave address and direction (0 write, 1 read), taken at the start|
|`write_data_i[7:0]`|in|Byte to write. The first byte is taken at the start, every next byte at the end of the previous byte's ACK|
|`start_i`|in|Starts a transfer from idle. At the end of every byte it also decides whether another byte follows (1 continue, 0 STOP)|
|`scl_o`, `sda_io`|out / inout|I2C bus, open-drain|
|`read_data_o[7:0]`, `read_ready_o`|out|Received byte and a one-clock pulse when it is valid|
|`write_done_o`|out|One-clock pulse when a written byte has been shifted out; the next byte and the continue decision are expected before the ACK ends|
|`busy_o`|out|High from START to the end of STOP|
|`error_o`|out|Set on a NACK, cleared by the next ACK|

Usage for a two-byte register write (as for the SSM2603): put byte 1 on `write_data_i` and raise `start_i`; on the first `write_done_o` pulse put byte 2 on `write_data_i` and lower `start_i`; wait for `busy_o` to fall and check `error_o`.

### `i2s_tx`

I2S transmitter that runs on MCLK and generates BCLK and LRCLK itself (FPGA is the I2S master). BCLK = MCLK / 4 and 32 BCLK per channel by default, so 12.288 MHz MCLK gives 48 kHz LRCLK. Data is sent MSB first, one BCLK after the LRCLK edge, and changes on the falling BCLK edge.

|Parameter|Default|Description|
|---|---|---|
|`G_BIT_LEN`|32|Sample width; must not exceed the channel slot (`C_BLR_RATIO / 2`). Shorter samples are left-aligned in the 32-bit slot and padded with zeros|
|`G_MCLK_FREQ`|12 288 000|MCLK in Hz|
|`G_BCLK_FREQ`|MCLK / 4|BCLK in Hz|
|`G_LRCLK_FREQ`|BCLK / 64|LRCLK (sample rate) in Hz|

|Port|Direction|Description|
|---|---|---|
|`m_clk_i`|in|MCLK|
|`lcd_i`, `rcd_i`|in|Left and right samples, taken at the LRCLK edge before each channel|
|`start_i`|in|Enables the transmitter; low clears counters and output|
|`bclk_o`, `ws_o`, `sda_o`|out|BCLK, LRCLK (0 left, 1 right) and serial data|

## Verification

|Item|Method|Result|
|---|---|---|
|`i2c_master`|`sim/i2c_master_tb.v` with `sim/i2c_slave_model.v`: 1, 2 and 3-byte writes, 1 and 2-byte reads, wrong address, data NACK, write after an error. Checks every byte, START/STOP counts, master ACK/NACK, `error_o` and `busy_o`, and reports SCL timing|PASS, 8 tests, 0 errors|
|`i2s_tx`|I2S receiver model sampling on the rising BCLK edge, 32, 24 and 16-bit samples|36 words per width, 0 errors, LRCLK 48 kHz; to be turned into a self-checking testbench|

Run the testbenches with `vivado -mode batch -source scripts/sim.tcl` from the repository root, in the Vivado GUI (add `rtl/` and `sim/`, set `i2c_master_tb` as simulation top, `run all`) or with Icarus Verilog:

```
iverilog -g2005 -o i2c_tb rtl/i2c_master.v sim/i2c_slave_model.v sim/i2c_master_tb.v
vvp i2c_tb
```

## Known Limitations

- I2C: at 400 kHz the SCL low time is 1256 ns, below the 1300 ns fast-mode minimum.
- I2C: if the slave NACKs while `start_i` is still high, the master starts a new transfer right after the STOP.
- I2S: `lcd_i` and `rcd_i` are sampled in the MCLK domain; samples coming from another clock domain need a synchronizer (XPM) or must be produced in the MCLK domain.
- Coding rules still open: moving the data registers to their own process.
