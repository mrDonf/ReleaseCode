//------------------------------------------------------------------------------
// i2c_fifo_wside : write side of one FIFO (6, 14.4): pointer, full, level.
//   rgray_s is the read pointer, synchronized (ASYNC_CLK = 1) or direct (ASYNC_CLK = 0).
//   All pointers are 6 bits wide, zero-extended above the AW+1 significant bits.
//------------------------------------------------------------------------------
module i2c_fifo_wside
  import apb_i2c_pkg::*;
#(parameter int DEPTH = 16, parameter bit SF = 1'b0) (
  input  logic       clk, rst_n, srst,
  input  logic       push,
  input  logic [5:0] rgray_s,
  output logic       we,
  output logic [5:0] wbin, wbin_nxt, wgray,
  output logic       full,
  output logic [5:0] level,
  input  logic       inj_p,
  output logic       ptr_err
);
  localparam logic [5:0] PM = 6'(2*DEPTH - 1);
  logic [5:0] r_wbin, r_wgray, rbin_s;

  assign rbin_s   = g2b(rgray_s);
  assign level    = (r_wbin - rbin_s) & PM;
  assign full     = (level == 6'(DEPTH));
  assign we       = push & ~full;
  assign wbin_nxt = srst ? 6'd0 : we ? ((r_wbin + 6'd1) & PM) : r_wbin;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)         begin r_wbin <= 6'd0; r_wgray <= 6'd0; end
    else if (srst | we) begin r_wbin <= wbin_nxt; r_wgray <= b2g(wbin_nxt); end
  assign wbin  = r_wbin;
  assign wgray = r_wgray;

  if (SF) begin : g_sf
    logic r_wbin_p;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)         r_wbin_p <= 1'b0;
      else if (srst | we) r_wbin_p <= ^wbin_nxt;
    assign ptr_err = (^{r_wbin, r_wbin_p} ^ inj_p) | ((^r_wgray) ^ r_wbin[0]);
  end else begin : g_nsf
    assign ptr_err = 1'b0;
  end
endmodule
