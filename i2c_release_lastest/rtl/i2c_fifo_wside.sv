//------------------------------------------------------------------------------
// i2c_fifo_wside : write side of one FIFO (6, 14.4): pointer, full, level.
//   rgray_s is the read pointer, synchronized (ASYNC_CLK = 1) or direct (ASYNC_CLK = 0).
//   All pointers are 6 bits wide, zero-extended above the AW+1 significant bits.
//------------------------------------------------------------------------------
module i2c_fifo_wside
  import apb_i2c_pkg::*;
#(parameter int DEPTH = 16, parameter bit SF = 1'b0, parameter int CG_MODE = 1) (
  input  logic       clk, rst_n, srst,
  input  logic       l1_grp, cg_dis,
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
  logic [5:0] r_wbin, r_wgray, wptr_inc;
  logic       wptr_en, ck_wptr;

  assign level    = (r_wbin - g2b(rgray_s)) & PM;
  assign full     = (level == 6'(DEPTH));
  assign we       = push & ~full;
  assign wptr_inc = (r_wbin + 6'd1) & PM;
  assign wptr_en  = srst | we;
  assign wbin_nxt = {6{~srst}} & (we ? wptr_inc : r_wbin);

  i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(wptr_en), .clk_o(ck_wptr));
  always_ff @(posedge ck_wptr or negedge rst_n)
    if (!rst_n)      {r_wbin, r_wgray} <= '0;
    else if (l1_grp)
      if (wptr_en)   {r_wbin, r_wgray} <= {wbin_nxt, b2g(wbin_nxt)};
  assign wbin  = r_wbin;
  assign wgray = r_wgray;

`ifdef CG_CHECK
  a_cg_p: assert property (@(posedge clk) disable iff (!rst_n) wptr_en |-> l1_grp);
  a_cg_x: assert property (@(posedge clk) disable iff (!rst_n) !wptr_en |-> wbin_nxt == r_wbin);
`endif

  if (SF) begin : g_sf
    logic r_wbin_p;
    always_ff @(posedge ck_wptr or negedge rst_n)
      if (!rst_n)    r_wbin_p <= 1'b0;
      else if (l1_grp)
        if (wptr_en) r_wbin_p <= ^wbin_nxt;
    assign ptr_err = (^{r_wbin, r_wbin_p} ^ inj_p) | ((^r_wgray) ^ r_wbin[0]);
  end else begin : g_nsf
    assign ptr_err = 1'b0;
  end
endmodule
