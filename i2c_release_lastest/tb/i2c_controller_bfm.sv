/* verilator lint_off IMPURE */  // the tasks of the testbench are marked no_inline_task
//------------------------------------------------------------------------------
// i2c_controller_bfm : external I2C controller seen by the target role of the IP.
//   Bit level tasks; every task that ends with SCL low returns t_hd after the fall.
//   Respects clock stretching and clock synchronization. All waits are bounded.
//------------------------------------------------------------------------------
`timescale 1ns/1ps
module i2c_controller_bfm (
  input  logic scl, sda,                    // level of the bus
  output logic scl_drv, sda_drv             // 1 = pull the line low (open drain)
);

  real t_low, t_high, t_hd, t_hdsta, t_susta, t_susto, t_buf;
  real stretch_limit = 400_000.0;      // give up when SCL is held longer (ns)
  real last_stretch  = 0.0;            // SCL release -> SCL high of the last bit
  bit  tout          = 0;              // stretch_limit was exceeded

  // the tasks write pull_*; an explicit process copies them (see apb_master_bfm)
  logic pull_scl = 0, pull_sda = 0;
  always begin
    scl_drv = pull_scl; sda_drv = pull_sda;
    @(pull_scl or pull_sda);
  end

  initial set_fmp();

  int  mode;                           // for coverage: SM, FM, FMP, HSM, UFM, FST of i2c_tb_pkg

  task automatic set_sm(); /*verilator no_inline_task*/             // about 100 kHz
    mode = 0;
    t_low = 5000; t_high = 4500; t_hd = 300; t_hdsta = 4000; t_susta = 4700; t_susto = 4000; t_buf = 5000;
  endtask

  task automatic set_fm(); /*verilator no_inline_task*/             // about 400 kHz
    mode = 1;
    t_low = 1500; t_high = 800; t_hd = 300; t_hdsta = 600; t_susta = 600; t_susto = 600; t_buf = 1300;
  endtask

  task automatic set_ufm(); /*verilator no_inline_task*/            // 5 MHz, limits of 4.27.4
    mode = 4;
    t_low = 130; t_high = 70; t_hd = 20; t_hdsta = 60; t_susta = 60; t_susto = 60; t_buf = 100;
  endtask

  task automatic set_fmp(); /*verilator no_inline_task*/            // about 1 MHz
    mode = 2;
    t_low = 500; t_high = 300; t_hd = 100; t_hdsta = 260; t_susta = 260; t_susto = 260; t_buf = 500;
  endtask

  task automatic set_hs(); /*verilator no_inline_task*/             // about 3.3 MHz
    mode = 3;
    t_low = 200; t_high = 100; t_hd = 20; t_hdsta = 160; t_susta = 160; t_susto = 160; t_buf = 500;
  endtask

  task automatic set_fst(); /*verilator no_inline_task*/            // about 3.3 MHz, F/S protocol (FST of i2c_tb_pkg)
    mode = 5;
    t_low = 200; t_high = 100; t_hd = 40; t_hdsta = 160; t_susta = 160; t_susto = 160; t_buf = 200;
  endtask

  task automatic reset(); /*verilator no_inline_task*/
    pull_scl = 0; pull_sda = 0; tout = 0; last_stretch = 0;
    set_fmp();
  endtask

  task automatic scl_release(); /*verilator no_inline_task*/
    real t0;
    pull_scl = 0;
    t0 = $realtime;
    #0.1;
    while (scl !== 1'b1 && ($realtime - t0) < stretch_limit) #1;
    if (scl !== 1'b1) tout = 1;
    last_stretch = $realtime - t0;
  endtask

  task automatic start(); /*verilator no_inline_task*/              // from an idle bus
    pull_sda = 1; #(t_hdsta);
    pull_scl = 1; #(t_hd);
  endtask

  // Generate a START together with another controller, for arbitration
  task automatic join_start(input real tmo_ns, output bit ok); /*verilator no_inline_task*/
    real t0;
    t0 = $realtime;
    while (!(sda === 1'b0 && scl === 1'b1) && ($realtime - t0) < tmo_ns) #1;
    ok = (sda === 1'b0 && scl === 1'b1);
    if (ok) start();
  endtask

  task automatic restart(); /*verilator no_inline_task*/
    pull_sda = 0; #(t_low - t_hd);
    scl_release(); #(t_susta);
    pull_sda = 1; #(t_hdsta);
    pull_scl = 1; #(t_hd);
  endtask

  task automatic stop(); /*verilator no_inline_task*/
    pull_sda = 1; #(t_low - t_hd);
    scl_release(); #(t_susto);
    pull_sda = 0; #(t_buf);
  endtask

  task automatic leave(); /*verilator no_inline_task*/              // free both lines without a STOP
    pull_sda = 0; #(t_low - t_hd);
    scl_release();
  endtask

  task automatic bit_io(input logic b, output logic r); /*verilator no_inline_task*/
    real t0;
    pull_sda = ~b; #(t_low - t_hd);
    scl_release();
    t0 = $realtime;
    #(t_high / 2.0) r = sda;
    while (scl === 1'b1 && ($realtime - t0) < t_high) #1;   // clock synchronization
    pull_scl = 1; #(t_hd);
  endtask

  task automatic wr_byte(input logic [7:0] d, output logic nack); /*verilator no_inline_task*/
    logic r;
    for (int i = 7; i >= 0; i--) bit_io(d[i], r);
    bit_io(1'b1, nack);
  endtask

  task automatic rd_byte(input logic nack, output logic [7:0] d); /*verilator no_inline_task*/
    logic r;
    for (int i = 7; i >= 0; i--) begin
      bit_io(1'b1, r);
      d[i] = r;
    end
    bit_io(nack, r);
  endtask

endmodule
