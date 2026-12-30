//------------------------------------------------------------------------------
// i2c_clkmon : limit of the wait for the I2C_CLK domain, background check of I2C_CLK (14.6)
//              Only with ASYNC_CLK = 1. Not under any L1 clock gate, not affected by SWRST.
//------------------------------------------------------------------------------
module i2c_clkmon
  import apb_i2c_pkg::*;
#(parameter int CG_MODE = 1) (
  input  logic        clk, rst_n, cg_dis,
  input  logic        cfg_busy, srst_busy, cfg_en, bg_en, lost_clr,
  input  logic [15:0] lim,
  input  logic        bg_ack_s, inj_bg,                    // inj_bg: one answer is not seen
  output logic        bg_req_t, bg_req_n,
  output logic        x_stall, lost, lost_set,
  output logic        x_act                                // a handshake starts, runs or ends: opens cg_sw
);
  logic [19:0] load;
  assign load = {min1(lim), 4'h0};

  // ---- limit of one handshake ----
  logic [19:0] r_w_cnt, w_now, w_nxt;
  logic        r_x_stall, r_x_busy_d, x_busy, x_start, w_hit, w_en, w_hi_en, stall_nxt;
  assign x_busy    = cfg_busy | srst_busy;
  assign x_start   = x_busy & ~r_x_busy_d;
  assign w_now     = x_start ? load : r_w_cnt;
  assign w_hit     = x_busy & ~r_x_stall & (w_now == 20'd1);
  assign w_nxt     = w_now - 20'd1;
  assign w_en      = x_busy & ~r_x_stall & ~w_hit;
  assign w_hi_en   = w_en & (x_start | (r_w_cnt[7:0] == 8'd0));
  assign stall_nxt = x_busy & (r_x_stall | w_hit);
  assign x_act     = (x_busy ^ r_x_busy_d) | (x_busy & ~r_x_stall);

  // ---- background check. r_bg_dead goes back to 0 only when the I2C part answers, whatever EN and BG_EN are ----
  logic [19:0] r_b_cnt, b_now, b_nxt;
  logic        r_bg_run_d, r_bg_dead, bg_run, bg_start, bg_busy, b_tick, bg_lost, b_hi_en, dead_nxt, bg_ask, lost_nxt;
  assign bg_run   = bg_en & cfg_en;
  assign bg_start = bg_run & ~r_bg_run_d;
  assign bg_busy  = (bg_req_t ^ bg_ack_s) | inj_bg;
  assign b_now    = bg_start ? load : r_b_cnt;
  assign b_tick   = bg_run & (b_now == 20'd1);
  assign b_nxt    = b_tick ? load : b_now - 20'd1;
  assign b_hi_en  = bg_run & (bg_start | b_tick | (r_b_cnt[7:0] == 8'd0));
  assign bg_ask   = b_tick & ~bg_busy;
  assign bg_lost  = b_tick & bg_busy & ~r_bg_dead;
  assign dead_nxt = bg_busy & (r_bg_dead | bg_lost);
  assign lost_set = w_hit | bg_lost;
  assign lost_nxt = lost_set | (lost & ~lost_clr);
  assign x_stall  = r_x_stall | r_bg_dead;

  // ---- flops ----
  logic ck_w, ck_w_hi, ck_b, ck_b_hi;
  i2c_cg_tree #(.CG_MODE(CG_MODE), .N(4)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i({w_en, w_hi_en, bg_run, b_hi_en}),
    .clk_o({ck_w, ck_w_hi, ck_b, ck_b_hi}));
  always_ff @(posedge ck_w or negedge rst_n)
    if (!rst_n)       r_w_cnt[7:0] <= '0;
    else if (w_en)    r_w_cnt[7:0] <= w_nxt[7:0];
  always_ff @(posedge ck_w_hi or negedge rst_n)
    if (!rst_n)       r_w_cnt[19:8] <= '0;
    else if (w_hi_en) r_w_cnt[19:8] <= w_nxt[19:8];
  always_ff @(posedge ck_b or negedge rst_n)
    if (!rst_n)       r_b_cnt[7:0] <= '0;
    else if (bg_run)  r_b_cnt[7:0] <= b_nxt[7:0];
  always_ff @(posedge ck_b_hi or negedge rst_n)
    if (!rst_n)       r_b_cnt[19:8] <= '0;
    else if (b_hi_en) r_b_cnt[19:8] <= b_nxt[19:8];
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)       {bg_req_t, bg_req_n} <= 2'b01;
    else if (bg_ask)  {bg_req_t, bg_req_n} <= {~bg_req_t, bg_req_t};
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)
      {r_x_busy_d, r_x_stall, r_bg_run_d, r_bg_dead, lost} <= '0;
    else if ({x_busy, stall_nxt, bg_run, dead_nxt, lost_nxt} != {r_x_busy_d, r_x_stall, r_bg_run_d, r_bg_dead, lost})
      {r_x_busy_d, r_x_stall, r_bg_run_d, r_bg_dead, lost} <= {x_busy, stall_nxt, bg_run, dead_nxt, lost_nxt};
`ifdef CG_CHECK
  a_cg_w: assert property (@(posedge clk) disable iff (!rst_n) w_en   && !w_hi_en |-> w_nxt[19:8] == r_w_cnt[19:8]);
  a_cg_b: assert property (@(posedge clk) disable iff (!rst_n) bg_run && !b_hi_en |-> b_nxt[19:8] == r_b_cnt[19:8]);
`endif
endmodule
