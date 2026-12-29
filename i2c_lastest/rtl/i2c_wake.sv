//------------------------------------------------------------------------------
// i2c_wake : wake-up events and SMBALERT# pin (13.6, 13.7). Not under any ICG.
//------------------------------------------------------------------------------
module i2c_wake #(parameter bit SMBUS_EN = 1'b1, parameter bit SF = 1'b0) (
  input  logic       clk, rst_n, soft_rst, core_en,
  input  logic       ev_addr_own, ev_addr_gc, start_free, ev_smb,
  input  logic [4:0] wake_ctrl, w1c,
  input  logic       tgt_en, smbus_on, alert_oe_cfg, alert_req, alert_f,
  output logic [4:0] wake,
  output logic       wakeup, alert_oe, alert_low,
  input  logic       sp_inj,
  output logic       sp_err
);
  logic [4:0] r_wake, wake_n, wk_ev;
  logic       r_wakeup, r_alert_oe, r_alert_low, alert_oe_n, alert_low_n;
  assign alert_oe_n  = SMBUS_EN & core_en & tgt_en & smbus_on & alert_oe_cfg & alert_req;
  assign alert_low_n = SMBUS_EN & core_en & smbus_on & ~alert_f & ~r_alert_oe;
  assign wk_ev  = {alert_low_n & ~r_alert_low, ev_smb, start_free, ev_addr_gc, ev_addr_own};
  assign wake_n = soft_rst ? 5'd0 : ((r_wake & ~w1c) | (wk_ev & wake_ctrl));
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin r_wake <= '0; r_wakeup <= 1'b0; r_alert_oe <= 1'b0; r_alert_low <= 1'b0; end
    else        begin r_wake <= wake_n; r_wakeup <= |r_wake; r_alert_oe <= alert_oe_n; r_alert_low <= alert_low_n; end
  assign wake = r_wake;
  assign wakeup = r_wakeup;
  assign alert_oe = r_alert_oe;
  assign alert_low = r_alert_low;
  if (SF) begin : g_sp
    logic r_sp;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n) r_sp <= 1'b0; else r_sp <= ^{wake_n, |r_wake, alert_oe_n, alert_low_n};
    assign sp_err = ^{r_wake, r_wakeup, r_alert_oe, r_alert_low} ^ r_sp ^ sp_inj;
  end else begin : g_nsp
    assign sp_err = 1'b0;
  end
endmodule
