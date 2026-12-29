//------------------------------------------------------------------------------
// i2c_clkmon : limit of the wait for the I2C_CLK domain, background check of I2C_CLK (14.6)
//              Only with ASYNC_CLK = 1. Not under any ICG, not affected by SWRST.
//------------------------------------------------------------------------------
module i2c_clkmon
  import apb_i2c_pkg::*;
(
  input  logic        clk, rst_n,
  input  logic        cfg_busy, srst_busy, cfg_en, bg_en, lost_clr,
  input  logic [15:0] lim,
  input  logic        bg_ack_s, inj_bg,                    // inj_bg: one answer is not seen
  output logic        bg_req_t, bg_req_n,
  output logic        x_stall, lost, lost_set
);
  logic        r_x_stall, x_busy, r_x_busy_d, w_hit, bg_run, r_bg_run_d, bg_busy, b_tick, bg_lost, r_bg_dead;
  logic [19:0] r_w_cnt, w_now, r_b_cnt, b_now, load;
  assign load    = {min1(lim), 4'h0};
  assign x_busy  = cfg_busy | srst_busy;
  assign w_now   = (x_busy & ~r_x_busy_d) ? load : r_w_cnt;
  assign w_hit   = x_busy & ~r_x_stall & (w_now == 20'd1);
  assign bg_run  = bg_en & cfg_en;
  assign bg_busy = (bg_req_t ^ bg_ack_s) | inj_bg;
  assign b_now   = (bg_run & ~r_bg_run_d) ? load : r_b_cnt;
  assign b_tick  = bg_run & (b_now == 20'd1);
  assign bg_lost = b_tick & bg_busy & ~r_bg_dead;
  assign lost_set = w_hit | bg_lost;
  // STALL also while the background check has no answer: 6.27 step 1 reads it after every CLK_LOST
  assign x_stall  = r_x_stall | (r_bg_dead & bg_busy);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      r_x_busy_d <= 1'b0; r_w_cnt <= '0; r_x_stall <= 1'b0; lost <= 1'b0; r_bg_run_d <= 1'b0; r_b_cnt <= '0;
      bg_req_t <= 1'b0; bg_req_n <= 1'b1; r_bg_dead <= 1'b0;
    end else begin
      r_x_busy_d <= x_busy;
      if (x_busy & ~r_x_stall & ~w_hit) r_w_cnt <= w_now - 20'd1;
      if (~x_busy)     r_x_stall <= 1'b0;
      else if (w_hit)  r_x_stall <= 1'b1;
      if (lost_set)      lost <= 1'b1;
      else if (lost_clr) lost <= 1'b0;
      r_bg_run_d <= bg_run;
      if (b_tick)      r_b_cnt <= load;
      else if (bg_run) r_b_cnt <= b_now - 20'd1;
      if (b_tick & ~bg_busy) begin bg_req_t <= ~bg_req_t; bg_req_n <= bg_req_t; end
      if (~bg_busy | ~bg_run) r_bg_dead <= 1'b0;
      else if (bg_lost)       r_bg_dead <= 1'b1;
    end
endmodule
