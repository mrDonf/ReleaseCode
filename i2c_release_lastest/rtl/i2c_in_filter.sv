//------------------------------------------------------------------------------
// i2c_in_filter : glitch filter after the synchronizer flops (4). Pulses of at most spklen
//                 cycles are removed; latency spklen + 1 cycles after the synchronizer.
//                 Not under any L1 clock gate.
//------------------------------------------------------------------------------
module i2c_in_filter #(
  parameter int CG_MODE = 1
) (
  input  logic       clk, rst_n, cg_dis,
  input  logic       din_s,                     // output of the last synchronizer stage
  input  logic [7:0] spklen,
  output logic       dout, rise, fall
);
  logic       r_run, r_filt, r_filt_d, run_nxt, filt_nxt;
  logic [7:0] r_cnt, cnt_now;
  logic       differ, accept, lvl_en, ck_cnt, ck_lvl;

  assign differ   = din_s ^ r_filt;
  assign cnt_now  = r_run ? r_cnt : spklen;     // the limit is read only in the first cycle of a count
  assign accept   = differ & (cnt_now == 8'd0);
  assign run_nxt  = differ & ~accept;           // also the enable of the counter
  assign filt_nxt = r_filt ^ accept;
  assign lvl_en   = |({run_nxt, filt_nxt, r_filt} ^ {r_run, r_filt, r_filt_d});

  i2c_cg_tree #(.CG_MODE(CG_MODE), .N(2)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i({run_nxt, lvl_en}), .clk_o({ck_cnt, ck_lvl}));

  always_ff @(posedge ck_cnt or negedge rst_n)
    if (!rst_n)       r_cnt <= '0;
    else if (run_nxt) r_cnt <= cnt_now - 8'd1;

  always_ff @(posedge ck_lvl or negedge rst_n)
    if (!rst_n)       {r_run, r_filt, r_filt_d} <= 3'b011;
    else if (lvl_en)  {r_run, r_filt, r_filt_d} <= {run_nxt, filt_nxt, r_filt};

  assign dout = r_filt;
  assign rise = r_filt & ~r_filt_d;
  assign fall = ~r_filt & r_filt_d;
endmodule
