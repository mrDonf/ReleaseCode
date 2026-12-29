/* verilator lint_off IMPURE */  // the tasks of the testbench are marked no_inline_task
//------------------------------------------------------------------------------
// i2c_bus_monitor : decodes SCL/SDA into S, Sr, P and byte+ACK events, and measures
//                   the bus timing of 4.11. It never looks at the state of the IP;
//                   the two OE inputs are used only to attribute edges to the IP.
//------------------------------------------------------------------------------
`timescale 1ns/1ps
module i2c_bus_monitor
  import i2c_tb_pkg::*;
(
  input logic scl,
  input logic sda,
  input logic dut_scl_oe,
  input logic dut_sda_oe
);
  int  ev [0:4095];
  int  n_ev = 0;
  int  n_fall = 0, n_rise = 0, n_start = 0, n_stop = 0;
  bit  first_byte = 0;                 // the byte being received is an address byte
  bit  last_rw = 0;                    // R/W bit of the last address byte

  // timing statistics in ns
  real low_min, low_max, high_min, high_max, per_min;
  real hdsta_min, susta_min, susto_min, buf_min, sudat_min, hddat_min, hddat_max;
  real relsu_min;                      // SDA update -> SCL release at the end of a stretch
  real strdly_min, strdly_max;         // SCL fall at the pad -> scl_oe_o = 1 of a stretch
  int  n_meas_sr, n_meas_buf, n_meas_hd, n_meas_rel, n_meas_str;

  real t_fall = -1, t_rise = -1, t_start = -1, t_stop = -1;
  real t_dsda = -1, t_dscl = -1;
  bit  in_xfer = 0, last_was_s = 0, sp_in_high = 0, hd_done = 0;
  int  nbit = 0;
  logic [8:0] sh = 0;
  logic p_scl = 1, p_sda = 1, c_scl, c_sda;

  initial begin clear(); reset_timing(); end

  function automatic real rmin(input real a, input real b); /*verilator no_inline_task*/ return (a < b) ? a : b; endfunction
  function automatic real rmax(input real a, input real b); /*verilator no_inline_task*/ return (a > b) ? a : b; endfunction

  task automatic clear(); /*verilator no_inline_task*/
    n_ev = 0; n_fall = 0; n_rise = 0; n_start = 0; n_stop = 0;
  endtask

  task automatic reset_state(); /*verilator no_inline_task*/        // after a hardware reset of the environment
    in_xfer = 0; nbit = 0; t_stop = -1;
    clear();
  endtask

  task automatic reset_timing(); /*verilator no_inline_task*/
    low_min = 1e9;   low_max = 0;     high_min = 1e9;  high_max = 0;  per_min = 1e9;
    hdsta_min = 1e9; susta_min = 1e9; susto_min = 1e9; buf_min = 1e9;
    sudat_min = 1e9; hddat_min = 1e9; hddat_max = 0;   relsu_min = 1e9;
    strdly_min = 1e9; strdly_max = 0;
    n_meas_sr = 0; n_meas_buf = 0; n_meas_hd = 0; n_meas_rel = 0; n_meas_str = 0;
  endtask

  function automatic void push(input int e); /*verilator no_inline_task*/
    if (n_ev < 4096) begin ev[n_ev] = e; n_ev++; end
  endfunction

  // ---- S / P / bit decoding ----
  always begin
    if (scl === p_scl && sda === p_sda) @(scl or sda);
    #0.1;                              // merge edges that occur at the same time
    c_scl = scl; c_sda = sda;
    if (p_scl === 1'b1 && c_scl === 1'b1 && p_sda !== c_sda) begin
      if (nbit >= 2) push(EV_PART | (nbit - 1));     // S/P in the middle of a byte
      nbit = 0;
      sp_in_high = 1;
      if (c_sda === 1'b0) begin
        n_start++;
        push(in_xfer ? EV_SR : EV_S);
        if (in_xfer) begin susta_min = rmin(susta_min, $realtime - t_rise); n_meas_sr++; end
        else if (t_stop >= 0) begin buf_min = rmin(buf_min, $realtime - t_stop); n_meas_buf++; end
        in_xfer = 1; last_was_s = 1; first_byte = 1; t_start = $realtime;
      end else begin
        n_stop++;
        push(EV_P);
        susto_min = rmin(susto_min, $realtime - t_rise);
        in_xfer = 0; last_was_s = 0; t_stop = $realtime;
      end
    end else if (p_scl === 1'b1 && c_scl === 1'b0) begin
      n_fall++;
      if (last_was_s) hdsta_min = rmin(hdsta_min, $realtime - t_start);
      else if (!sp_in_high && in_xfer) begin
        high_min = rmin(high_min, $realtime - t_rise);
        high_max = rmax(high_max, $realtime - t_rise);
        per_min  = rmin(per_min,  $realtime - t_fall);
      end
      last_was_s = 0; t_fall = $realtime; hd_done = 0;
    end else if (p_scl === 1'b0 && c_scl === 1'b1) begin
      n_rise++;
      low_min = rmin(low_min, $realtime - t_fall);
      low_max = rmax(low_max, $realtime - t_fall);
      if (t_dsda > t_fall) sudat_min = rmin(sudat_min, $realtime - t_dsda);
      sp_in_high = 0; t_rise = $realtime;
      sh = {sh[7:0], c_sda};
      nbit++;
      if (nbit == 9) begin
        push(int'({sh[0], sh[8:1]}));
        if (first_byte) last_rw = sh[1];
        first_byte = 0;
        nbit = 0;
      end
    end
    p_scl = c_scl; p_sda = c_sda;
  end

  // ---- SDA edges made by the IP while SCL is low: tHD;DAT ----
  always @(dut_sda_oe) begin
    #0.2;
    if (scl === 1'b0) begin
      if (!hd_done && !(dut_scl_oe === 1'b1 && t_dscl > t_fall && n_meas_str > 0)) begin
        hddat_min = rmin(hddat_min, $realtime - 0.1 - t_fall);
        hddat_max = rmax(hddat_max, $realtime - 0.1 - t_fall);
        n_meas_hd++;
      end
      hd_done = 1;
    end
    t_dsda = $realtime - 0.1;
  end

  // ---- clock stretching by the target role: R1, R10 ----
  always @(posedge dut_scl_oe) begin
    #0.2;
    t_dscl = $realtime - 0.1;
    if (t_dscl - t_fall > 1.0) begin   // SCL was already low: this is a stretch
      strdly_min = rmin(strdly_min, t_dscl - t_fall);
      strdly_max = rmax(strdly_max, t_dscl - t_fall);
      n_meas_str++;
    end
  end
  always @(negedge dut_scl_oe) begin
    #0.2;
    if (t_dscl > t_fall + 1.0 && t_dsda > t_dscl) begin
      relsu_min = rmin(relsu_min, $realtime - 0.1 - t_dsda);
      n_meas_rel++;
    end
  end

endmodule
