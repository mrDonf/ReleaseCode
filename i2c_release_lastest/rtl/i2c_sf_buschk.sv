//------------------------------------------------------------------------------
// i2c_sf_buschk : bus checker, second PEC computation, SCL phase check, progress watchdog, pad monitor
//                 (20.7). Derives edges, START and STOP itself from scl_f and sda_f. Not under any ICG.
//------------------------------------------------------------------------------
module i2c_sf_buschk
  import apb_i2c_pkg::*;
#(parameter bit SMBUS_EN = 1'b1) (
  input  logic        clk, rst_n,
  input  bchk_t       b,
  input  logic        bus_en, pad_en, wdg_en, zone_pec,
  input  i2c_timing_t tim_fs, tim_hs,
  input  logic [15:0] wdg_val, pad_lim,
  // fault injection
  input  logic [3:0]  inj_dat,                             // [0] sent, [1] received, [2] pulse count, [3] PEC
  input  logic [2:0]  inj_bit,
  input  logic [1:0]  inj_drv,
  input  logic [1:0]  inj_pad,
  input  logic        inj_wdg,
  output logic [3:0]  inj_dat_used,
  // faults
  output logic        f_dat, f_drv, f_scl, f_sda, f_wdg,
  output logic [7:0]  f_dat_ix, f_drv_ix
);
  logic r_scl_d, r_sda_d, rise, fall, start, stop, core_en;
  assign core_en = b.core_en;
  assign rise  = b.scl_f & ~r_scl_d;
  assign fall  = ~b.scl_f & r_scl_d;
  assign start = b.scl_f & r_scl_d & ~b.sda_f & r_sda_d;
  assign stop  = b.scl_f & r_scl_d & b.sda_f & ~r_sda_d;

  // ---- bytes ----
  logic       r_act, r_expc_v, r_expt_v, r_rw_v, r_rw_role;
  logic [3:0] r_cb;
  logic [7:0] r_rx, r_expc, r_expt, r_rw_d, im;
  logic       ld_c, ld_t, ld_r, b8, tx_c, tx_t, f_rx, f_cnt, at9;
  assign im    = 8'd1 << inj_bit;
  assign b8    = fall & (r_cb == 4'd8) & r_act;
  assign at9   = fall & (r_cb == 4'd9) & r_act;
  assign ld_c  = (b.cmd_pop & ~b.cmd_rdata[CM_READ]) | b.f_pec;
  assign ld_t  = b.ttx_pop | b.tgt_ff;
  assign ld_r  = b.crx_push | b.trx_chk;
  assign tx_c  = b8 & r_expc_v & (r_rx != r_expc);
  assign tx_t  = b8 & r_expt_v & (r_rx != r_expt);
  assign f_rx  = r_rw_v & (r_rw_d != r_rx);
  assign f_cnt = at9 & ((b.bit_cnt ^ {2'b00, inj_dat[2], 1'b0}) != 4'd9);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                                      {r_scl_d, r_sda_d} <= 2'b11;
    else if ({b.scl_f, b.sda_f} != {r_scl_d, r_sda_d}) {r_scl_d, r_sda_d} <= {b.scl_f, b.sda_f};

  // ---- byte counter and receive shift register ----
  logic cb_clr, cb_en, rx_en;
  assign cb_clr = start | ~r_act;
  assign cb_en  = cb_clr ? (r_cb != 4'd0) : rise;
  assign rx_en  = rise & (r_cb != 4'd8);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)     r_cb <= '0;
    else if (cb_en) r_cb <= cb_clr ? 4'd0 : (r_cb == 4'd9) ? 4'd1 : r_cb + 4'd1;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)     r_rx <= '0;
    else if (rx_en) r_rx <= {r_rx[6:0], b.sda_f};

  // ---- expected bytes and the byte written to a FIFO ----
  logic [7:0] im_tx, im_rx;
  logic       c_pec;
  assign im_tx = im & {8{inj_dat[0]}};
  assign im_rx = im & {8{inj_dat[1]}};
  assign c_pec = b.f_pec | (b.cmd_rdata[CM_PEC] & ~b.cmd_rdata[CM_CNT] & ~b.cmd_rdata[CM_BLK]);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)    r_expc <= '0;
    else if (ld_c) r_expc <= (c_pec ? b.pec_byte : b.cmd_rdata[7:0]) ^ im_tx;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)    r_expt <= '0;
    else if (ld_t) r_expt <= (b.tx_val | {8{~b.ttx_pop}}) ^ im_tx;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)    {r_rw_d, r_rw_role} <= '0;
    else if (ld_r) {r_rw_d, r_rw_role} <= {(b.crx_push ? b.crx_byte : b.trx_byte) ^ im_rx, ~b.crx_push};

  // ---- valid flags ----
  logic act_nxt, expc_v_nxt, expt_v_nxt;
  assign act_nxt    = core_en & ~stop & ~b.idle_end & ~b.busclr & (start | r_act);
  assign expc_v_nxt = core_en & b.owner & ~b.begin_ms & ~b8
                    & (b.begin_addr | (ld_c & ~(b.cmd_pop & b.cmd_rdata[CM_START])) | r_expc_v);
  assign expt_v_nxt = core_en & ~(b8 | start | stop | b.tarb | b.idle_end | b.tgt_scl_tout | b.tg_tout) & (ld_t | r_expt_v);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)
      {r_act, r_expc_v, r_expt_v, r_rw_v} <= '0;
    else if ({act_nxt, expc_v_nxt, expt_v_nxt, ld_r} != {r_act, r_expc_v, r_expt_v, r_rw_v})
      {r_act, r_expc_v, r_expt_v, r_rw_v} <= {act_nxt, expc_v_nxt, expt_v_nxt, ld_r};

  // ---- second PEC ----
  logic f_pec2;
  logic r_c2_v;
  if (SMBUS_EN) begin : g_pec
    logic [7:0] r_c2;
    logic r_c2_ap, r_c2_seen, r_c2_ok, b_end, c2_adr, c2_rst, c2_sync, c2_end;
    assign b_end   = b.smbus_on & b8;
    assign c2_adr  = (r_rx != 8'h01) & (r_rx[7:3] != 5'b00001);
    assign c2_rst  = r_c2_ap & (~r_c2_seen | ~r_rx[0] | (zone_pec & (r_rx == 8'h51)));
    assign c2_sync = b_end & c2_rst & c2_adr;
    assign c2_end  = stop | b.idle_end | b.tgt_scl_tout | ~core_en;
    logic ap_nxt, seen_nxt, ok_nxt, v_nxt;
    assign ap_nxt   = ~(c2_end | b.busclr | b_end) & (start | r_c2_ap);
    assign seen_nxt = ~(c2_end | (start & ~b.bus_busy)) & (b.busclr | (b_end & r_c2_ap & c2_adr) | r_c2_seen);
    assign ok_nxt   = ~(c2_end | b.busclr | (start & (r_cb[3:1] != 3'd0))) & (c2_sync | r_c2_ok);
    assign v_nxt    = (b_end & r_c2_ok) | c2_sync;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)     r_c2 <= '0;
      else if (b_end) r_c2 <= crc8_byte(r_c2 & {8{~c2_rst}}, r_rx);
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)
        {r_c2_ap, r_c2_seen, r_c2_ok, r_c2_v} <= '0;
      else if ({ap_nxt, seen_nxt, ok_nxt, v_nxt} != {r_c2_ap, r_c2_seen, r_c2_ok, r_c2_v})
        {r_c2_ap, r_c2_seen, r_c2_ok, r_c2_v} <= {ap_nxt, seen_nxt, ok_nxt, v_nxt};
    assign f_pec2 = r_c2_v & ((r_c2 ^ (inj_dat[3] ? im : 8'h00)) != b.pec_byte);
  end else begin : g_npec
    assign f_pec2 = 1'b0;
    assign r_c2_v = 1'b0;
  end
  assign inj_dat_used = {bus_en & r_c2_v, bus_en & at9, bus_en & ld_r, bus_en & (ld_c | ld_t)};
  assign f_dat    = bus_en & (tx_c | tx_t | f_rx | f_cnt | f_pec2);
  assign f_dat_ix = {3'd0, tx_t | (f_rx & r_rw_role), f_pec2, f_cnt, f_rx, tx_c | tx_t};

  // ---- right to drive the bus ----
  logic r_ctl_own, r_tgt_win, right, drv_scl, drv_sda, f_ph;
  logic [1:0] r_rt;
  assign right = r_ctl_own | b.busclr_req | b.smbrst_req | (r_tgt_win & ~b.ufm) | (b.ovrd_en & ~b.cfg_en);
  logic own_nxt, win_nxt;
  assign own_nxt = (b.cmd_pop & b.cmd_rdata[CM_START]) | (r_ctl_own & ~(b.st_idle & ~b.cmd_pop));
  assign win_nxt = core_en & ~(start | stop | b.idle_end) & (b8 | r_tgt_win);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)
      {r_ctl_own, r_tgt_win, r_rt} <= '0;
    else if ({own_nxt, win_nxt, r_rt[0], right} != {r_ctl_own, r_tgt_win, r_rt})
      {r_ctl_own, r_tgt_win, r_rt} <= {own_nxt, win_nxt, r_rt[0], right};
  assign drv_scl = b.r_scl_oe & (inj_drv[0] | ~(right | (|r_rt)));
  assign drv_sda = b.r_sda_oe & (inj_drv[0] | ~(right | (|r_rt)));

  // ---- length of the SCL phases ----
  logic [15:0] lo, hi, sta, r_ph_cnt, ph_now;
  logic r_ph_ok, r_ph_skip, r_oe_d, r_own_d, r_hs_d, own, rel, pull, ph_ld, ph_good;
  assign lo      = b.hs_active ? tim_hs.scl_low  : tim_fs.scl_low;
  assign hi      = b.hs_active ? tim_hs.scl_high : tim_fs.scl_high;
  assign sta     = b.hs_active ? tim_hs.thd_sta  : tim_fs.thd_sta;
  assign own     = b.owner & ~b.busclr;
  assign rel     = r_oe_d & ~b.ctrl_scl_oe;
  assign pull    = ~r_oe_d & b.ctrl_scl_oe;
  assign ph_ld   = fall | rise | start;
  assign ph_now  = fall ? min1(lo) : rise ? min1(hi) : start ? min1(sta) : r_ph_cnt;
  assign ph_good = (ph_now == 16'd1) | (r_ph_ok & ~ph_ld);
  logic skip_nxt;
  assign skip_nxt = (b.hs_active ^ r_hs_d) | (r_ph_skip & ~ph_ld);
  always_ff @(posedge clk or negedge rst_n)                // stops when the phase is long enough
    if (!rst_n)        r_ph_cnt <= '0;
    else if (~ph_good) r_ph_cnt <= ph_now - 16'd1;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)
      {r_ph_ok, r_ph_skip, r_oe_d, r_own_d, r_hs_d} <= 5'b10000;
    else if ({ph_good, skip_nxt, b.ctrl_scl_oe, own, b.hs_active} != {r_ph_ok, r_ph_skip, r_oe_d, r_own_d, r_hs_d})
      {r_ph_ok, r_ph_skip, r_oe_d, r_own_d, r_hs_d} <= {ph_good, skip_nxt, b.ctrl_scl_oe, own, b.hs_active};
  assign f_ph = core_en & own & r_own_d & ~r_ph_skip & (~ph_good | inj_drv[1])
              & ((rel & ~b.scl_f & ~fall & (lo[15:2] != 14'd0)) | (pull & b.scl_f & ~rise));
  assign f_drv    = bus_en & (drv_scl | drv_sda | f_ph);
  assign f_drv_ix = {5'd0, f_ph, drv_sda, drv_scl};

  // ---- watchdog ----
  logic [23:0] r_wdg_cnt;
  logic r_wdg_to, wdg_run, wdg_ld, wdg_end;
  assign wdg_run = wdg_en & core_en & ((r_ctl_own & ~b.busclr) | b.tgt_active);
  assign wdg_ld  = ~wdg_run | ((rise | fall | start | stop) & ~inj_wdg);
  assign wdg_end = ~wdg_ld & (r_wdg_cnt == 24'd1);
  assign f_wdg   = wdg_end & ~r_wdg_to;
  logic [23:0] wdg_nxt, wdg_lim;
  logic        wdg_step, wdg_en_lo, wdg_en_hi;
  assign wdg_lim   = {min1(wdg_val), 8'h00};
  assign wdg_step  = ~wdg_ld & (r_wdg_cnt != 24'd1);
  assign wdg_nxt   = wdg_ld ? wdg_lim : r_wdg_cnt - 24'd1;
  assign wdg_en_lo = wdg_step | (wdg_ld & (r_wdg_cnt[7:0] != 8'd0));
  assign wdg_en_hi = (wdg_step & (r_wdg_cnt[7:0] == 8'd0)) | (wdg_ld & (r_wdg_cnt[23:8] != wdg_lim[23:8]));
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                  r_wdg_cnt[7:0] <= 8'd1;
    else if (wdg_en_lo)          r_wdg_cnt[7:0] <= wdg_nxt[7:0];
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                  r_wdg_cnt[23:8] <= '0;
    else if (wdg_en_hi)          r_wdg_cnt[23:8] <= wdg_nxt[23:8];
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                  r_wdg_to <= 1'b0;
    else if (wdg_end ^ r_wdg_to) r_wdg_to <= wdg_end;

  // ---- pads: the line must follow the output ----
  logic [1:0] p_oe, p_line, p_run, p_hit, p_cnt_en, r_p_run, r_p_done, p_done_nxt;
  logic [1:0][7:0] r_p_cnt, p_now;
  logic [7:0] lim;
  assign lim        = b.hs_active ? pad_lim[15:8] : pad_lim[7:0];
  assign p_oe       = {b.r_sda_oe, b.r_scl_oe};
  assign p_line     = {b.sda_f, b.scl_f} | inj_pad;
  assign p_run      = p_oe & p_line & {2{pad_en}};
  assign p_cnt_en   = p_run & ~p_hit & ~r_p_done;
  assign p_done_nxt = p_run & (r_p_done | p_hit);
  for (genvar n = 0; n < 2; n++) begin : g_pad
    assign p_now[n] = r_p_run[n] ? r_p_cnt[n] : ((lim == 8'd0) ? 8'd1 : lim);
    assign p_hit[n] = p_run[n] & ~r_p_done[n] & (p_now[n] == 8'd1);
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)           r_p_cnt[n] <= '0;
      else if (p_cnt_en[n]) r_p_cnt[n] <= p_now[n] - 8'd1;
  end
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                                     {r_p_run, r_p_done} <= '0;
    else if ({p_run, p_done_nxt} != {r_p_run, r_p_done}) {r_p_run, r_p_done} <= {p_run, p_done_nxt};
  assign {f_sda, f_scl} = p_hit;
endmodule
