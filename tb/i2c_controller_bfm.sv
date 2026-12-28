//------------------------------------------------------------------------------
// i2c_controller_bfm : external I2C controller seen by the target role of the IP.
//   Bit level tasks; every task that ends with SCL low returns t_hd after the fall.
//   Respects clock stretching and clock synchronization. All waits are bounded.
//------------------------------------------------------------------------------
`timescale 1ns/1ps
module i2c_controller_bfm (inout wire scl, inout wire sda);

  real t_low, t_high, t_hd, t_hdsta, t_susta, t_susto, t_buf;
  real stretch_limit = 400_000.0;      // give up when SCL is held longer (ns)
  real last_stretch  = 0.0;            // SCL release -> SCL high of the last bit
  bit  tout          = 0;              // stretch_limit was exceeded

  logic scl_drv = 0, sda_drv = 0;
  assign scl = scl_drv ? 1'b0 : 1'bz;
  assign sda = sda_drv ? 1'b0 : 1'bz;

  initial set_fmp();

  task automatic set_fmp();            // about 1 MHz
    t_low = 500; t_high = 300; t_hd = 100; t_hdsta = 260; t_susta = 260; t_susto = 260; t_buf = 500;
  endtask

  task automatic set_hs();             // about 3.3 MHz
    t_low = 200; t_high = 100; t_hd = 20; t_hdsta = 160; t_susta = 160; t_susto = 160; t_buf = 500;
  endtask

  task automatic reset();
    scl_drv = 0; sda_drv = 0; tout = 0; last_stretch = 0;
    set_fmp();
  endtask

  task automatic scl_release();
    real t0;
    scl_drv = 0;
    t0 = $realtime;
    #0.1;
    while (scl !== 1'b1 && ($realtime - t0) < stretch_limit) #1;
    if (scl !== 1'b1) tout = 1;
    last_stretch = $realtime - t0;
  endtask

  task automatic start();              // from an idle bus
    sda_drv = 1; #(t_hdsta);
    scl_drv = 1; #(t_hd);
  endtask

  // Generate a START together with another controller, for arbitration
  task automatic join_start(input real tmo_ns, output bit ok);
    real t0;
    t0 = $realtime;
    while (!(sda === 1'b0 && scl === 1'b1) && ($realtime - t0) < tmo_ns) #1;
    ok = (sda === 1'b0 && scl === 1'b1);
    if (ok) start();
  endtask

  task automatic restart();
    sda_drv = 0; #(t_low - t_hd);
    scl_release(); #(t_susta);
    sda_drv = 1; #(t_hdsta);
    scl_drv = 1; #(t_hd);
  endtask

  task automatic stop();
    sda_drv = 1; #(t_low - t_hd);
    scl_release(); #(t_susto);
    sda_drv = 0; #(t_buf);
  endtask

  task automatic leave();              // free both lines without a STOP
    sda_drv = 0; #(t_low - t_hd);
    scl_release();
  endtask

  task automatic bit_io(input logic b, output logic r);
    real t0;
    sda_drv = ~b; #(t_low - t_hd);
    scl_release();
    t0 = $realtime;
    #(t_high / 2.0) r = sda;
    while (scl === 1'b1 && ($realtime - t0) < t_high) #1;   // clock synchronization
    scl_drv = 1; #(t_hd);
  endtask

  task automatic wr_byte(input logic [7:0] d, output logic nack);
    logic r;
    for (int i = 7; i >= 0; i--) bit_io(d[i], r);
    bit_io(1'b1, nack);
  endtask

  task automatic rd_byte(input logic nack, output logic [7:0] d);
    logic r;
    for (int i = 7; i >= 0; i--) begin
      bit_io(1'b1, r);
      d[i] = r;
    end
    bit_io(nack, r);
  endtask

endmodule
