//------------------------------------------------------------------------------
// i2c_wake : wake-up events and SMBALERT# pin (13.6, 13.7). Not under any L1 clock gate: it works
//            while the bus is free and PCLK is stopped.
//------------------------------------------------------------------------------
module i2c_wake #(parameter bit SMBUS_EN = 1'b1, parameter bit SF = 1'b0, parameter int CG_MODE = 1) (
  input  logic       clk, rst_n, cg_dis, soft_rst, core_en,
  input  logic       ev_addr_own, ev_addr_gc, start_free, ev_smb,
  input  logic [4:0] wake_ctrl, w1c,
  input  logic       tgt_en, smbus_on, alert_oe_cfg, alert_req, alert_f,
  output logic [4:0] wake,
  output logic       wakeup, alert_oe, alert_low,
  input  logic       sp_inj,
  output logic       sp_err
);
  logic [4:0] r_wake, wake_nxt, wk_ev;
  logic       r_wakeup, r_alert_oe, r_alert_low, wakeup_nxt, alert_oe_nxt, alert_low_nxt, wk_en, ck_wk;
  assign alert_oe_nxt  = SMBUS_EN & core_en & tgt_en & smbus_on & alert_oe_cfg & alert_req;
  assign alert_low_nxt = SMBUS_EN & core_en & smbus_on & ~alert_f & ~r_alert_oe;
  assign wk_ev      = {alert_low_nxt & ~r_alert_low, ev_smb, start_free, ev_addr_gc, ev_addr_own};
  assign wake_nxt   = {5{~soft_rst}} & ((r_wake & ~w1c) | (wk_ev & wake_ctrl));       // set wins over W1C
  assign wakeup_nxt = |r_wake;
  assign wk_en      = |({wake_nxt, wakeup_nxt, alert_oe_nxt, alert_low_nxt} ^ {r_wake, r_wakeup, r_alert_oe, r_alert_low});

  i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(wk_en), .clk_o(ck_wk));
  always_ff @(posedge ck_wk or negedge rst_n)
    if (!rst_n)     {r_wake, r_wakeup, r_alert_oe, r_alert_low} <= '0;
    else if (wk_en) {r_wake, r_wakeup, r_alert_oe, r_alert_low} <= {wake_nxt, wakeup_nxt, alert_oe_nxt, alert_low_nxt};
  assign {wake, wakeup, alert_oe, alert_low} = {r_wake, r_wakeup, r_alert_oe, r_alert_low};

  if (SF) begin : g_sp
    logic r_sp;
    always_ff @(posedge ck_wk or negedge rst_n)
      if (!rst_n)     r_sp <= 1'b0;
      else if (wk_en) r_sp <= ^{wake_nxt, wakeup_nxt, alert_oe_nxt, alert_low_nxt};
    assign sp_err = ^{r_wake, r_wakeup, r_alert_oe, r_alert_low} ^ r_sp ^ sp_inj;
  end else begin : g_nsp
    assign sp_err = 1'b0;
  end
endmodule
