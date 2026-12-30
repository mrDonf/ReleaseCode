//------------------------------------------------------------------------------
// i2c_smb : SMBus timers, ARA response, target side of ARP (13.1 - 13.5)
//------------------------------------------------------------------------------
module i2c_smb
  import apb_i2c_pkg::*;
#(parameter bit ARP_EN = 1'b1, parameter bit SF = 1'b0, parameter int CG_MODE = 1) (
  input  logic         clk, rst_n, soft_rst,    // clk: cg_smb
  input  logic         l1_smb, cg_dis,          // enable of the group (CG_MODE = 0), CLKGATE.CG_DIS
  input  logic         en,                      // core_en & SMBUS
  input  logic         ufm,
  input  logic         scl_f, scl_fall, start_det, stop_det, bus_busy, idle_end,
  input  logic [3:0]   bit_cnt,
  input  logic         ctrl_own, ctrl_scl_oe, ctrl_hold, tgt_scl_oe,
  input  logic         text_en, cext_en,
  input  logic [15:0]  lim_text, lim_cext,
  input  logic         ara_en, ara_pec,
  input  logic [1:0]   arp_mode,
  input  logic         pta, def_en,
  input  logic [6:0]   def_addr,
  input  logic [127:0] udid,
  input  logic [6:0]   taddr0,
  input  logic         taddr0_en, alert_req,
  input  logic [7:0]   rx_byte, pec_byte,
  input  logic         crc_nxt_zero,
  // target engine
  output logic         ara_on, ara_rdy, arp_on, arp_rd_rdy, sp_rx_ack,
  output logic [7:0]   sp_tx_byte,
  input  logic         sp_ara, sp_arpw, sp_arpr, sp_addr, sp_rx, sp_tx_load, sp_nack, sp_lost,
  input  logic         g_start, g_stop, g_idle, g_rel,
  // results
  output logic         text_tout, cext_tout, ev_ara_done, alert_req_clr,
  output logic [4:0]   ev_arp,                  // {REJ, ASSIGN, UDID, RST, PREP}
  output logic         ar, arp_addr_we, arp_addr_en,
  output logic [6:0]   arp_addr,
  input  logic         sp_inj,
  output logic         sp_err
);
  // ==== timers: [0] tLOW:TEXT, [1] tLOW:CEXT. Bits [23:8] are a unit of their own ====
  logic [1:0][23:0] r_cnt;
  logic [1:0][15:0] lim;
  logic [1:0]       r_hit, hit_nxt, t_run, t_clr, t_tout, t_step, lo_en, hi_en, ck_lo, ck_hi;
  assign lim       = {min1(lim_cext), min1(lim_text)};
  // counting only on a busy bus: the clock of the group is closed on a free one
  assign t_run[0]  = en & text_en & bus_busy & ((ctrl_own & ~ctrl_scl_oe & ~scl_f) | (tgt_scl_oe & ~ctrl_own));
  assign t_clr[0]  = ~en | stop_det | idle_end | (start_det & ~bus_busy);
  assign t_run[1]  = en & cext_en & bus_busy & ctrl_hold;
  assign t_clr[1]  = ~en | stop_det | idle_end | start_det | (scl_fall & (bit_cnt == 4'd9));
  assign text_tout = t_tout[0];
  assign cext_tout = t_tout[1];
  assign hit_nxt   = ~t_clr & (r_hit | t_tout);
  i2c_cg_tree #(.CG_MODE(CG_MODE), .N(4)) u_cg_tmr (.clk_i(clk), .cg_dis_i(cg_dis), .en_i({lo_en, hi_en}), .clk_o({ck_lo, ck_hi}));
  for (genvar t = 0; t < 2; t++) begin : g_tmr
    assign t_tout[t] = t_run[t] & ~r_hit[t] & (r_cnt[t][23:8] == lim[t]);
    assign t_step[t] = t_run[t] & ~r_hit[t] & ~t_clr[t];
    assign lo_en[t]  = t_step[t] | (t_clr[t] & (r_cnt[t][7:0] != 8'd0));
    assign hi_en[t]  = (t_step[t] & (&r_cnt[t][7:0])) | (t_clr[t] & (r_cnt[t][23:8] != 16'd0));
    always_ff @(posedge ck_lo[t] or negedge rst_n)
      if (!rst_n)       r_cnt[t][7:0] <= '0;
      else if (l1_smb)
        if (lo_en[t])   r_cnt[t][7:0] <= t_clr[t] ? 8'd0 : r_cnt[t][7:0] + 8'd1;
    always_ff @(posedge ck_hi[t] or negedge rst_n)
      if (!rst_n)       r_cnt[t][23:8] <= '0;
      else if (l1_smb)
        if (hi_en[t])   r_cnt[t][23:8] <= t_clr[t] ? 16'd0 : r_cnt[t][23:8] + 16'd1;
  end

  // ==== ARA ====
  logic       r_ara, ara_nxt;
  logic [4:0] r_idx;
  assign ara_on  = en & ara_en & ~ufm;
  assign ara_rdy = ara_on & alert_req & taddr0_en;
  assign ara_nxt = ~(sp_lost | sp_nack | g_start | g_stop | g_idle | g_rel) & (r_ara | sp_ara);
  // the request has been served only if the address byte was sent
  assign ev_ara_done   = r_ara & sp_nack;
  assign alert_req_clr = ev_ara_done;

  // ==== ARP ====
  arp_state_t r_arp_st, arp_st_nxt;
  logic [1:0] r_arp_cmd, arp_cmd_nxt;
  logic [6:0] r_new_addr;
  logic       r_ar, ar_nxt, rx_cnt, rx_cmp, adr_en;
  if (ARP_EN) begin : g_arp
    logic is_me, hi_cmd, m2, m3, rx_cmd, rx_adr, rx_pec, rx_exec, k_prep, k_rst, k_asg, k_sel, k_any, ok_cnt, ok_cmp, ok_adr;
    logic txn_end, st_part, exec, x_rst, t_idle, t_pec, reject;
    logic [6:0] ra;
    logic [7:0] rb, ub;
    logic [3:0] ub_i;
    assign m2         = arp_mode[1];
    assign m3         = (arp_mode == 2'd3);
    assign arp_on     = en & (arp_mode != 2'd0) & ~ufm;
    assign arp_rd_rdy = (r_arp_st == A_SEL);

    // ---- byte received ----
    assign rb      = rx_byte & {8{sp_rx}};                 // the comparators are quiet while no ARP byte arrives
    assign ra      = rb[7:1];
    assign rx_cmd  = sp_rx & (r_arp_st == A_CMD);
    assign rx_cnt  = sp_rx & (r_arp_st == A_CNT);
    assign rx_cmp  = sp_rx & (r_arp_st == A_CMP);
    assign rx_adr  = sp_rx & (r_arp_st == A_ADR);
    assign rx_pec  = sp_rx & (r_arp_st == A_PEC);
    assign rx_exec = sp_rx & (r_arp_st == A_EXEC);
    assign is_me   = taddr0_en & (ra == taddr0);
    assign hi_cmd  = (rb[7:4] != 4'd0) & is_me;            // directed command
    assign k_prep  = m2 & (rb == 8'h01);
    assign k_rst   = m2 & ((rb == 8'h02) | (hi_cmd & ~rb[0]));
    assign k_asg   = m2 & (rb == 8'h04);
    assign k_sel   = (m2 & (rb == 8'h03) & ~r_ar) | (hi_cmd & rb[0]);
    assign k_any   = k_prep | k_rst | k_asg | k_sel;
    assign ok_cnt  = (rb == 8'h11);
    assign ok_cmp  = (rb == ub);
    assign ok_adr  = ~((ra[6:3] == 4'h0) | (ra[6:3] == 4'hF) | (ra == 7'h0C) | (ra == 7'h61));
    assign adr_en  = rx_adr & ok_adr;
    assign sp_rx_ack = (rx_cmd & k_any) | (rx_cnt & ok_cnt) | (rx_cmp & ok_cmp) | adr_en | (rx_pec & crc_nxt_zero);

    // ---- execution at the STOP ----
    assign txn_end = g_stop | g_start;
    assign st_part = (r_arp_st == A_CNT) | (r_arp_st == A_CMP) | (r_arp_st == A_ADR) | (r_arp_st == A_PEC);
    assign exec    = g_stop & (r_arp_st == A_EXEC);
    assign x_rst   = (r_arp_cmd == 2'd1);
    assign ev_arp[0]   = exec & (r_arp_cmd == 2'd0);
    assign ev_arp[1]   = exec & x_rst;
    assign ev_arp[2]   = sp_nack & (r_arp_st == A_TX) & (r_idx == 5'd19);
    assign ev_arp[3]   = exec & r_arp_cmd[1];
    assign ev_arp[4]   = (rx_cnt & ~ok_cnt) | (rx_adr & ~ok_adr) | (rx_pec & ~crc_nxt_zero) | rx_exec | (txn_end & st_part);
    assign arp_addr_we = exec & m3 & (r_arp_cmd[1] | (x_rst & ~pta));
    assign arp_addr_en = ~x_rst | def_en;
    assign arp_addr    = ~x_rst ? r_new_addr : def_en ? def_addr : taddr0;

    // ---- next state ----
    assign reject = (rx_cmd & ~k_any) | (rx_cnt & ~ok_cnt) | (rx_cmp & ~ok_cmp) | (rx_adr & ~ok_adr) | (rx_pec & ~crc_nxt_zero) | rx_exec
                  | ((r_arp_st == A_SEL) & (sp_rx | (sp_addr & ~sp_arpr))) | ((r_arp_st == A_TX) & sp_nack) | (r_arp_st > A_TX);
    assign t_idle = g_rel | g_idle | sp_lost | g_stop | (g_start & (r_arp_st != A_SEL)) | reject;
    assign t_pec  = (rx_cmd & (k_prep | k_rst)) | adr_en;
    // one AND-OR level over exclusive terms; without a term the state is kept
    logic [7:0] go;
    logic       c_prep, c_rst, c_asg;
    assign go = {sp_arpr & (r_arp_st == A_SEL), rx_pec & crc_nxt_zero, t_pec, rx_cmp & ok_cmp & (r_idx == 5'd15),
                 rx_cnt & ok_cnt, rx_cmd & k_sel, rx_cmd & k_asg, sp_arpw & (r_arp_st == A_IDLE)};
    assign arp_st_nxt  = arp_state_t'({4{~t_idle}} & (({4{go[0]}} & A_CMD) | ({4{go[1]}} & A_CNT) | ({4{go[2]}} & A_SEL)
                       | ({4{go[3]}} & A_CMP) | ({4{go[4]}} & A_ADR) | ({4{go[5]}} & A_PEC) | ({4{go[6]}} & A_EXEC) | ({4{go[7]}} & A_TX)
                       | ({4{~|go}} & r_arp_st)));
    assign c_prep      = rx_cmd & k_prep;
    assign c_rst       = rx_cmd & k_rst;
    assign c_asg       = rx_cmd & k_asg;
    assign arp_cmd_nxt = {c_asg, c_rst} | (r_arp_cmd & {2{~(c_prep | c_rst | c_asg)}});
`ifdef CG_CHECK
    a_go: assert property (@(posedge clk) disable iff (!rst_n) $onehot0(go) && $onehot0({c_prep, c_rst, c_asg}));
`endif
    assign ar_nxt = ~soft_rst & (exec ? r_arp_cmd[1] : r_ar);

    // ---- one multiplexer over the UDID for both directions, stable outside A_CMP and A_TX ----
    assign ub_i = (r_idx[3:0] - {3'd0, r_arp_st == A_TX}) & {4{(r_arp_st == A_CMP) | (r_arp_st == A_TX)}};
    assign ub   = udid[8'd127 - {1'b0, ub_i, 3'b000} -: 8];
    logic i0, i1, i17, i18, i19;                           // byte number: ARP 0 = count, 1..16 UDID, 17 address, 18 PEC
    assign i0  = (r_idx == 5'd0);
    assign i1  = (r_idx == 5'd1);
    assign i17 = (r_idx == 5'd17) & ~r_ara;
    assign i18 = (r_idx == 5'd18) & ~r_ara;
    assign i19 = (r_idx == 5'd19) & ~r_ara;
    assign sp_tx_byte = ({8{i0 &  r_ara}} & {taddr0, 1'b0}) | ({8{i0 & ~r_ara}} & 8'h11)
                      | ({8{i17}} & ({taddr0, 1'b1} | {8{~taddr0_en}})) | ({8{i18 | (r_ara & i1 & ara_pec)}} & pec_byte)
                      | {8{i19 | (r_ara & ~i0 & ~(i1 & ara_pec))}} | ({8{~(r_ara | i0 | i17 | i18 | i19)}} & ub);
  end else begin : g_narp
    assign {arp_on, arp_rd_rdy, sp_rx_ack, ev_arp, arp_addr_we, arp_addr, arp_addr_en, rx_cnt, rx_cmp, adr_en} = '0;
    assign arp_st_nxt  = A_IDLE;
    assign arp_cmd_nxt = 2'd0;
    assign ar_nxt      = 1'b0;
    assign sp_tx_byte  = (r_idx == 5'd0) ? {taddr0, 1'b0} : ((r_idx == 5'd1) & ara_pec) ? pec_byte : 8'hFF;
  end
  assign ar = r_ar;

  // ==== units ====
  logic idx_clr, idx_step, idx_en, arp_en, flag_en, ck_idx, ck_arp, ck_flag, ck_adr;
  assign idx_clr  = sp_ara | sp_arpr | rx_cnt;
  assign idx_step = rx_cmp | (sp_tx_load & (r_idx != 5'd19));
  assign idx_en   = idx_step | (idx_clr & (r_idx != 5'd0));
  assign arp_en   = ({arp_st_nxt, arp_cmd_nxt} != {r_arp_st, r_arp_cmd});
  assign flag_en  = ({hit_nxt, ara_nxt, ar_nxt} != {r_hit, r_ara, r_ar});
  i2c_cg_tree #(.CG_MODE(CG_MODE), .N(4)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i({idx_en, arp_en, flag_en, adr_en}),
    .clk_o({ck_idx, ck_arp, ck_flag, ck_adr}));

  always_ff @(posedge ck_idx or negedge rst_n)
    if (!rst_n)       r_idx <= '0;
    else if (l1_smb)
      if (idx_en)     r_idx <= idx_step ? r_idx + 5'd1 : 5'd0;

  always_ff @(posedge ck_arp or negedge rst_n)
    if (!rst_n)       {r_arp_st, r_arp_cmd} <= {A_IDLE, 2'd0};
    else if (l1_smb)
      if (arp_en)     {r_arp_st, r_arp_cmd} <= {arp_st_nxt, arp_cmd_nxt};

  always_ff @(posedge ck_flag or negedge rst_n)
    if (!rst_n)       {r_hit, r_ara, r_ar} <= '0;
    else if (l1_smb)
      if (flag_en)    {r_hit, r_ara, r_ar} <= {hit_nxt, ara_nxt, ar_nxt};

  if (ARP_EN) begin : g_adr
    always_ff @(posedge ck_adr or negedge rst_n)
      if (!rst_n)     r_new_addr <= '0;
      else if (l1_smb)
        if (adr_en)   r_new_addr <= rx_byte[7:1];
  end else begin : g_nadr
    assign r_new_addr = '0;
  end

`ifdef CG_CHECK
  a_cg_p: assert property (@(posedge clk) disable iff (!rst_n) (|{lo_en, hi_en, idx_en, arp_en, flag_en, adr_en}) |-> l1_smb);
`endif

  if (SF) begin : g_sp
    logic r_sp, sp_en, ck_sp;
    assign sp_en = idx_en | arp_en | flag_en | adr_en;
    i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_sp (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(sp_en), .clk_o(ck_sp));
    always_ff @(posedge ck_sp or negedge rst_n)
      if (!rst_n)     r_sp <= 1'b0;
      else if (l1_smb)
        if (sp_en)    r_sp <= ^{arp_st_nxt, arp_cmd_nxt, idx_en ? (idx_step ? r_idx + 5'd1 : 5'd0) : r_idx,
                                adr_en ? rx_byte[7:1] : r_new_addr, ar_nxt, ara_nxt};
    assign sp_err = ^{r_arp_st, r_arp_cmd, r_idx, r_new_addr, r_ar, r_ara} ^ r_sp ^ sp_inj;
  end else begin : g_nsp
    assign sp_err = 1'b0;
  end
endmodule
