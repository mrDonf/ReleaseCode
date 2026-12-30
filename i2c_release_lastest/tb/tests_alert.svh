//------------------------------------------------------------------------------
// Tests 45, 72: SMBALERT# pin (4.26, 5.2.58, 6.22, R39)
//------------------------------------------------------------------------------
task automatic alert_pin(input logic exp, input string msg); /*verilator no_inline_task*/
  cfg_sync();
  check(smbalert_oe_o === exp, $sformatf("smbalert_oe_o = %b: %s", exp, msg));
endtask

task automatic t_alert(); /*verilator no_inline_task*/
  if (no_smbus()) return;
  // ==== target role ====
  tgt_init(0);
  wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS | SC_ARA_EN | SC_ALERT_OE);
  wr(A_SMB_ALERT, 1);
  alert_pin(0, "EN = 0");
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  alert_pin(1, "REQ = 1 and the target is enabled");
  rd_bits(A_SMB_APIN, AP_LINE | AP_ALERT, 0, "LINE = 0 while the IP itself pulls the pin");
  ext.start(); xw(8'h19, 0, "ARA"); xr(1, 8'h74, "address of the IP"); ext.stop(); settle();
  rd_bits(A_INTR_STAT, I_ARA_DONE, I_ARA_DONE, "ARA_DONE");
  rd_eq(A_SMB_ALERT, 0, "REQ cleared by the ARA");
  alert_pin(0, "after ARA_DONE");
  clr_ev();
  // ---- arbitration lost in the answer: the pin stays low ----
  wr(A_SMB_ALERT, 1); alert_pin(1, "second request"); mon.clear();
  fork
    begin ext.start(); xw(8'h19, 0, "ARA"); xr(1, 8'h3F, "bit 6 pulled low by another target"); ext.stop(); end
    begin
      wait_falls(11, 40, "bit 6 of the ARA answer");
      #(t_sda()) hold_sda = 1;
      wait_falls(12, 10, "end of bit 6");
      #50 hold_sda = 0;
    end
  join
  settle();
  alert_pin(1, "arbitration lost in the ARA");
  // ---- each condition of R39 releases the pin ----
  wr(A_SMB_ALERT, 0);                  alert_pin(0, "request withdrawn");
  wr(A_SMB_ALERT, 1);                  alert_pin(1, "request set again");
  wr(A_CTRL, CTRL_EN);                 alert_pin(0, "TGT_EN = 0");
  wr(A_CTRL, CTRL_EN | CTRL_TGT_EN);   alert_pin(1, "TGT_EN = 1");
  wr(A_CTRL, CTRL_TGT_EN);             alert_pin(0, "EN = 0");
  wr(A_CTRL, CTRL_EN | CTRL_TGT_EN);   alert_pin(1, "EN = 1");
  wr(A_CTRL, CTRL_SWRST); poll(A_CTRL, CTRL_SWRST, 0, 5, "SWRST finished"); alert_pin(0, "SWRST");
  rd_eq(A_SMB_ALERT, 0, "REQ cleared by SWRST");
  // ---- the IP pulls the pin also when it cannot answer the ARA ----
  wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS | SC_ALERT_OE);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  wr(A_SMB_ALERT, 1);                  alert_pin(1, "ARA_EN = 0");
  ext.start(); xw(8'h19, 1, "ARA with ARA_EN = 0"); ext.stop();
  wr(A_CTRL, 0); cfg_sync();
  wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS | SC_ARA_EN);
  ip_enable(CTRL_EN | CTRL_TGT_EN);    alert_pin(0, "ALERT_OE = 0");
  ext.start(); xw(8'h19, 0, "ARA answered with ALERT_OE = 0"); xr(1, 8'h74, "address"); ext.stop(); settle();
  // ---- ADDR0_EN = 0: the ARA is NACKed, REQ and the pin stay ----
  wr(A_CTRL, 0); cfg_sync();
  wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS | SC_ARA_EN | SC_ALERT_OE); wr(A_TADDR, 32'h0000_AB3A);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  wr(A_SMB_ALERT, 1);                  alert_pin(1, "ADDR0_EN = 0");
  ext.start(); xw(8'h19, 1, "ARA with ADDR0_EN = 0"); ext.stop();
  rd_bits(A_SMB_ALERT, 1, 1, "REQ stays 1 with ADDR0_EN = 0");

  // ==== controller role ====
  ip_init(FMP);                                   // SPKLEN_FS = 5 for the filter of the pin
  wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS);
  wr(A_SMB_APIN, AP_IE | AP_ALERT);
  wr(A_WAKE_CTRL, 32'h10);
  hold_alert = 1; #300;
  rd_eq(A_SMB_APIN, AP_IE, "LINE = ALERT = 0 with EN = 0");
  ip_enable(CTRL_EN | CTRL_CTRL_EN);              // the line was low before the enable
  rd_eq(A_SMB_APIN, AP_IE | AP_LINE | AP_ALERT, "LINE and ALERT after the enable");
  check({irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o} === 4'b1100, "ALERT drives irq_o and irq_ctrl_o");
  check(wakeup_o === 1'b1, "wake-up by SMBALERT#");
  rd_eq(A_WAKE_STAT, 32'h10, "WAKE_STAT.ALERT");
  wr(A_SMB_APIN, AP_IE | AP_ALERT);
  repeat (4) @(posedge PCLK); #1;
  rd_eq(A_SMB_APIN, AP_IE | AP_LINE, "ALERT cleared, LINE still 1: ALERT reports the edge");
  check(irq_o === 1'b0, "irq_o = 0 after the clear");
  // ---- the driver loop of 6.22: read the ARA until the line is high ----
  tgt.en = 1; tgt.addr = 7'h0C; tgt.tx_mem[0] = 8'h60; tgt.tx_mem[1] = 8'h62;
  for (int i = 0; i < 2; i++) begin
    cmd(32'h119); cmd(32'hE00);
    wait_cmpl(60, 0, "ARA read by the controller");
    crx_collect(1, 5, "ARA");
    check_eq("address of the alerting device", crx[0], i == 0 ? 32'h160 : 32'h162);
    clr_ev();
    if (i == 1) begin hold_alert = 0; tgt.en = 0; end
    #300;
    rd_bits(A_SMB_APIN, AP_LINE, i == 0 ? AP_LINE : 0, "LINE follows the last alerting device");
  end
  cmd(32'h119); cmd(32'hE00);
  wait_cmpl(60, C_NACK_ADDR, "ARA with no request left");
  wr(A_CSTAT, C_ALL); clr_ev();
  // ---- filter, IE = 0, SWRST ----
  hold_alert = 1; #40 hold_alert = 0; #300;
  rd_bits(A_SMB_APIN, AP_ALERT, 0, "a 40 ns pulse on SMBALERT# is removed");
  wr(A_SMB_APIN, 0);
  hold_alert = 1; #300;
  rd_eq(A_SMB_APIN, AP_LINE | AP_ALERT, "ALERT with IE = 0");
  check(irq_o === 1'b0, "IE = 0: no interrupt");
  wr(A_SMB_APIN, AP_IE);                          // writing 0 to ALERT keeps the flag
  repeat (4) @(posedge PCLK); #1;
  check(irq_o === 1'b1, "IE = 1: the pending flag interrupts");
  wr(A_CTRL, CTRL_SWRST); poll(A_CTRL, CTRL_SWRST, 0, 5, "SWRST finished");
  rd_eq(A_SMB_APIN, AP_IE, "SWRST clears ALERT and LINE, IE retained");
  // ---- SMBUS = 0: the pin is not observed ----
  ip_init();
  hold_alert = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  rd_eq(A_SMB_APIN, 0, "SMBUS = 0: the pin is ignored");
  // ---- wake-up with PCLK stopped ----
  if (!ASYNC_CLK) return;
  ip_init();
  hold_alert = 0;
  wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS); wr(A_WAKE_CTRL, 32'h10);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  @(negedge PCLK) pclk_run = 0;
  #200 check(wakeup_o === 1'b0, "asleep");
  hold_alert = 1; #300;
  check(wakeup_o === 1'b1, "SMBALERT# wakes up while PCLK is stopped");
  pclk_run = 1; settle();
  rd_eq(A_WAKE_STAT, 32'h10, "WAKE_STAT.ALERT after the wake-up");
  rd_bits(A_SMB_APIN, AP_ALERT | AP_LINE, AP_ALERT | AP_LINE, "ALERT after PCLK runs again");
endtask

// 4.22, 4.26: REQ written while the answer to the previous request is being reported. After that, REQ and the pin agree:
// a request written after the hardware has cleared REQ is a new one and stays
task automatic t_alert_race(); /*verilator no_inline_task*/
  real tps [0:3];
  real t0, t_rel, t_wr;
  logic [31:0] r;
  if (no_smbus()) return;
  tps = '{3.0, 7.3, 43.0, 211.0};
  foreach (tps[t]) begin
    if (!ASYNC_CLK && t != 1) continue;
    ip_init(FST);
    if (ASYNC_CLK) tp = tps[t];
    wr(A_TADDR, 32'h0000_00BA);
    wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS | SC_ARA_EN | SC_ALERT_OE);
    ip_enable(CTRL_EN | CTRL_TGT_EN);
    t_rel = 0;
    for (int k = -1; k < 24; k++) begin           // -1: measures the time at which the pin is released
      wr(A_SMB_ALERT, 1); cfg_sync(); settle();
      check(smbalert_oe_o === 1'b1, "request before the ARA");
      mon.clear();
      t_wr = 0;
      fork
        begin ext.start(); xw(8'h19, 0, "ARA"); xr(1, 8'h74, "address of the IP"); ext.stop(); end
        begin
          wait_falls(17, 60, "bit 0 of the answer");
          t0 = $realtime;
          if (k < 0) begin
            wait (smbalert_oe_o === 1'b0);
            t_rel = $realtime - t0;
          end else begin
            #(t_rel - 4 * tp > 0 ? t_rel - 4 * tp : 0);
            #(k * tp / 2.0);
            t_wr = $realtime;
            wr(A_SMB_ALERT, 1);
          end
        end
      join
      cfg_sync(); settle();
      rd(A_SMB_ALERT, r);
      check(r[0] === smbalert_oe_o, $sformatf("tPCLK %0.1f, step %0d: REQ = %b, smbalert_oe_o = %b", tp, k, r[0], smbalert_oe_o));
      if (k >= 0 && t_wr > t0 + t_rel + TI) check(r[0] === 1'b1, $sformatf("tPCLK %0.1f, step %0d: the new request is kept", tp, k));
      rd_bits(A_INTR_STAT, I_ARA_DONE, I_ARA_DONE, "ARA_DONE");
      clr_ev();
      wr(A_SMB_ALERT, 0); cfg_sync(); settle();
      check(smbalert_oe_o === 1'b0, "request withdrawn");
      rd_eq(A_SMB_ALERT, 0, "REQ withdrawn");
    end
  end
endtask
