//------------------------------------------------------------------------------
// i2c_sf_clkchk : clock ratio window and reset monitor (20.8). Only with ASYNC_CLK = 1.
//                 This block contains its own synchronizers.
//------------------------------------------------------------------------------
module i2c_sf_clkchk
  import apb_i2c_pkg::*;
#(parameter int SYNC_STAGES = 2) (
  input  logic        clk_p, rst_p_n, clk_i, rst_i_n,
  input  logic        win_en,                              // clk_p: CLK_EN & EN
  input  logic [15:0] win,
  input  logic        ck_run,                              // clk_i: CLK_EN & EN
  input  logic [31:0] lim,                                 // {MAX, MIN}
  input  logic [1:0]  inj_ratio,                           // clk_i
  output logic        inj_ratio_used,
  input  logic        inj_rst_p, inj_rst_i,
  output logic        f_ratio, f_ratio_max,                // clk_i
  output logic        f_rst_p, f_rst_i
);
  // ---- clk_p ----
  logic [15:0] r_win_cnt;
  logic        r_win_t, r_alive_p, r_seen_p, alive_i_s, seen_i_s;
  logic win_end, win_ld;
  assign win_end = (r_win_cnt == 16'd1);
  assign win_ld  = ~win_en | win_end;
  always_ff @(posedge clk_p or negedge rst_p_n)            // while the check is off, the counter follows WIN
    if (!rst_p_n)                                       r_win_cnt <= 16'd1;
    else if (win_en | (r_win_cnt != min1(win)))         r_win_cnt <= win_ld ? min1(win) : r_win_cnt - 16'd1;
  always_ff @(posedge clk_p or negedge rst_p_n)
    if (!rst_p_n)              r_win_t <= 1'b0;
    else if (win_en & win_end) r_win_t <= ~r_win_t;
  always_ff @(posedge clk_p or negedge rst_p_n)            // both only rise
    if (!rst_p_n)       r_alive_p <= 1'b0;
    else if (~seen_i_s) r_alive_p <= 1'b1;
  always_ff @(posedge clk_p or negedge rst_p_n)
    if (!rst_p_n)       r_seen_p <= 1'b0;
    else if (alive_i_s) r_seen_p <= 1'b1;
  assign f_rst_p = r_seen_p & ~(alive_i_s & ~inj_rst_p);

  // ---- clk_i ----
  logic [15:0] r_ck_cnt, cnt_inc;
  logic        ck_clr, min_nxt, arm_nxt, extra_nxt;
  logic        r_alive_i, r_seen_i, alive_p_s, seen_p_s, win_s, r_win_d, r_ck_min, r_ck_arm, w_real, w_edge, r_extra, cnt_en;
  i2c_sync2 #(.STAGES(SYNC_STAGES), .RST_VAL(1'b0)) u_al_p (.clk(clk_p), .rst_n(rst_p_n), .d(r_alive_i), .q(alive_i_s));
  i2c_sync2 #(.STAGES(SYNC_STAGES), .RST_VAL(1'b1)) u_se_p (.clk(clk_p), .rst_n(rst_p_n), .d(r_seen_i),  .q(seen_i_s));
  i2c_sync2 #(.STAGES(SYNC_STAGES), .RST_VAL(1'b0)) u_al_i (.clk(clk_i), .rst_n(rst_i_n), .d(r_alive_p), .q(alive_p_s));
  i2c_sync2 #(.STAGES(SYNC_STAGES), .RST_VAL(1'b1)) u_se_i (.clk(clk_i), .rst_n(rst_i_n), .d(r_seen_p),  .q(seen_p_s));
  i2c_sync2 #(.STAGES(SYNC_STAGES), .RST_VAL(1'b0)) u_win  (.clk(clk_i), .rst_n(rst_i_n), .d(r_win_t),   .q(win_s));
  assign w_real = win_s ^ r_win_d;
  assign w_edge = (w_real & ~(inj_ratio[0] & r_ck_arm)) | r_extra;
  assign cnt_en = ck_run & r_ck_arm & ~w_edge & (r_ck_cnt != lim[31:16]);
  assign ck_clr      = ~ck_run | w_edge;
  assign cnt_inc     = r_ck_cnt + 16'd1;
  assign f_ratio_max = cnt_en & (cnt_inc == lim[31:16]);
  assign f_ratio        = ck_run & r_ck_arm & ((w_edge & ~r_ck_min) | f_ratio_max);
  assign inj_ratio_used = ck_run & r_ck_arm & w_real;
  assign min_nxt   = ~ck_clr & (r_ck_min | (cnt_en & (cnt_inc == lim[15:0])));
  assign arm_nxt   = ck_run & (r_ck_arm | w_edge);
  assign extra_nxt = inj_ratio[1] & inj_ratio_used;
  always_ff @(posedge clk_i or negedge rst_i_n)
    if (!rst_i_n)                                     r_ck_cnt <= '0;
    else if (cnt_en | (ck_clr & (r_ck_cnt != 16'd0))) r_ck_cnt <= cnt_en ? cnt_inc : 16'd0;
  always_ff @(posedge clk_i or negedge rst_i_n)
    if (!rst_i_n)
      {r_win_d, r_ck_min, r_ck_arm, r_extra} <= '0;
    else if ({win_s, min_nxt, arm_nxt, extra_nxt} != {r_win_d, r_ck_min, r_ck_arm, r_extra})
      {r_win_d, r_ck_min, r_ck_arm, r_extra} <= {win_s, min_nxt, arm_nxt, extra_nxt};
  always_ff @(posedge clk_i or negedge rst_i_n)
    if (!rst_i_n)       r_alive_i <= 1'b0;
    else if (~seen_p_s) r_alive_i <= 1'b1;
  always_ff @(posedge clk_i or negedge rst_i_n)
    if (!rst_i_n)       r_seen_i <= 1'b0;
    else if (alive_p_s) r_seen_i <= 1'b1;
  assign f_rst_i = r_seen_i & ~(alive_p_s & ~inj_rst_i);
endmodule
