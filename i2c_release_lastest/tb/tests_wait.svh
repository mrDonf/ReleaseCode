//------------------------------------------------------------------------------
// Tests 46-48: START command that waits for the bus, lines stuck at a level, bus recovery
// (4.4.3, 4.4.9, 4.4.10, 4.20.2, 4.21, R16, R22, R29, R30, R40, R41, R42)
//------------------------------------------------------------------------------

// Controller enabled on a bus that is blocked: 0 = SDA low, 1 = SCL low, 2 = traffic
task automatic wait_init(input logic [31:0] recov, input logic [31:0] tmo, input int how); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1;
  wr(A_TIMEOUT, tmo);
  wr(A_RECOV, recov);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  case (how)
    0: hold_sda = 1;
    1: hold_scl = 1;
    default: begin ext.start(); xw(8'h20, 1, "transfer of another controller"); end
  endcase
  #300;
  rd_bits(A_STATUS, ST_BUS_BUSY, ST_BUS_BUSY, "R40: BUS_BUSY = 1 with a line held low");
  mon.clear();
endtask

task automatic wait_release(input int how); /*verilator no_inline_task*/
  hold_sda = 0; hold_scl = 0;
  if (how == 2) ext.stop();
  quiet();                                        // longer than IDLE_VAL and tBUF
endtask

task automatic is_waiting(input string msg); /*verilator no_inline_task*/
  poll(A_STATUS, ST_CTRL_ACT, 0, 1, {msg, ": CTRL_ACTIVE returns to 0 after the events (R27)"});
  rd_bits(A_STATUS, ST_CTRL_WAIT | ST_CTRL_ACT, ST_CTRL_WAIT, {msg, ": CTRL_WAIT = 1, CTRL_ACTIVE = 0"});
  check(status_ctrl_wait_o === 1'b1, {msg, ": status_ctrl_wait_o = 1"});
endtask

task automatic t_cmd_wait(); /*verilator no_inline_task*/
  string nm;
  real   t0, lim;
  for (int how = 0; how < 3; how++) begin
    nm = how == 0 ? "SDA low" : how == 1 ? "SCL low" : "bus in use";
    // ---- CMD_FLUSH drops the command without a trace ----
    wait_init(32'h36EF_0000, 32'h0035_67E0, how);
    cmd(32'h1A0); cmd(32'h255);
    settle();
    is_waiting(nm);
    ctrl_cmd(CTRL_CMD_FL); cfg_sync();
    rd_bits(A_STATUS, ST_CTRL_WAIT | ST_CTRL_ACT | ST_CMD_EMPTY, ST_CMD_EMPTY, {nm, ": dropped by CMD_FLUSH"});
    settle();
    rd_eq(A_CSTAT, 0, {nm, ": CMD_FLUSH leaves CSTAT = 0"});
    rd_bits(A_INTR_STAT, 32'hFC, 0, {nm, ": CMD_FLUSH causes no event"});
    wait_release(how);
    check(mon.n_start == 0 && tgt.rx_cnt == 0, {nm, ": R41: no START after CMD_FLUSH"});
    // ---- ABORT: USER_ABORT, no event ----
    wait_init(32'h36EF_0000 | RV_CMD_LOCK, 32'h0035_67E0, how);
    cmd(32'h1A0); cmd(32'h255);
    settle();
    ctrl_cmd(CTRL_ABORT);
    poll(A_CTRL, CTRL_ABORT, 0, 5, {nm, ": ABORT returns to 0"});
    settle();
    rd_eq(A_CSTAT, C_USER_ABORT, {nm, ": CSTAT after ABORT of a waiting command"});
    rd_bits(A_INTR_STAT, 32'hFC, 0, {nm, ": ABORT of a waiting command causes no event"});
    rd_bits(A_STATUS, ST_CTRL_WAIT | ST_CTRL_ACT | ST_CMD_LOCKED, ST_CMD_LOCKED, {nm, ": CMD FIFO locked by the abort"});
    wr(A_CMD, 32'h1A0); wr(A_CMD, 32'h277);       // a late writer: accepted and dropped
    rd_bits(A_INTR_STAT, I_FIFO_ERR, 0, {nm, ": a write to the locked FIFO is no error"});
    wait_release(how);
    check(mon.n_start == 0, {nm, ": R22: no START while the CMD FIFO is locked"});
    ctrl_cmd(CTRL_CMD_FL); cfg_sync();
    rd_bits(A_STATUS, ST_CMD_LOCKED, 0, {nm, ": unlocked by CMD_FLUSH"});
    wr(A_CSTAT, C_ALL); clr_ev(); mon.clear();
    cmd(32'h1A0); cmd(32'h277);
    wait_cmpl(60, 0, {nm, ": transfer after the unlock"});
    ex_s(); ex_a(8'hA0); ex_a(8'h77); ex_p(); check_bus({nm, ": transfer after the unlock"});
    // ---- CTRL_EN = 0 acts like ABORT ----
    wait_init(32'h36EF_0000, 32'h0035_67E0, how);
    cmd(32'h1A0); cmd(32'h255);
    settle();
    wr(A_CTRL, CTRL_EN); cfg_sync(); settle();
    rd_eq(A_CSTAT, C_USER_ABORT, {nm, ": CSTAT after CTRL_EN = 0"});
    rd_bits(A_INTR_STAT, 32'hFC, 0, {nm, ": CTRL_EN = 0 causes no event"});
    rd_eq(A_FIFO_STAT, 0, {nm, ": CMD FIFO flushed by CTRL_EN = 0"});
    wait_release(how);
    check(mon.n_start == 0, {nm, ": no START after CTRL_EN = 0"});
    // ---- the line becomes free: the command is sent ----
    wait_init(32'h36EF_0000, 32'h0035_67E0, how);
    cmd(32'h1A0); cmd(32'h255);
    settle();
    is_waiting(nm);
    hold_sda = 0; hold_scl = 0;
    if (how == 2) ext.stop();
    wait_cmpl(60, 0, {nm, ": waiting transfer"});
    check(tgt.rx_cnt == 1 && tgt.rx_mem[0] == 8'h55, {nm, ": waiting transfer sent after the bus is free"});
    rd_bits(A_STATUS, ST_CTRL_WAIT, 0, {nm, ": CTRL_WAIT = 0 at the end"});
    // ---- BFT = 1, 2, 3: 1, 4, 16 x TOUT_VAL, TOUT_EN = 0 ----
    for (int bft = 1; bft < 4; bft++) begin
      wait_init(32'h36EF_0000 | (bft * RV_BFT1) | RV_CMD_LOCK, 32'd150, how);
      lim = 150.0 * TI * (bft == 1 ? 1 : bft == 2 ? 4 : 16);
      cmd(32'h1A0); cmd(32'h255);
      t0 = $realtime;
      wait_ev(I_CMPL, lim / 1000.0 + 5.0, $sformatf("%s, BFT = %0d: CMPL", nm, bft));
      check($realtime - t0 >= lim - 400.0 && $realtime - t0 <= lim + 1500.0,
            $sformatf("R29: %s, BFT = %0d: %0.0f ns, limit %0.0f ns", nm, bft, $realtime - t0, lim));
      rd_eq(A_CSTAT, C_BUS_TOUT, "CSTAT.BUS_TOUT");
      poll(A_STATUS, ST_CTRL_WAIT, 0, 1, "CTRL_WAIT returns to 0 after the event (4.13.5)");
      rd_bits(A_STATUS, ST_CTRL_WAIT | ST_CTRL_ACT | ST_CMD_LOCKED, ST_CMD_LOCKED, "STATUS after BUS_TOUT");
      rd_eq(A_CXFER, 0, "CXFER unchanged by BUS_TOUT");
      clr_ev();
      wait_release(how);
      rd_bits(A_INTR_STAT, I_CMPL, 0, "R16: CMPL is set only once");
      check(mon.n_start == 0, "nothing sent after BUS_TOUT");
    end
  end
endtask

// 4.4.3: SDA or SCL stuck while the IP generates a START, Sr or STOP
task automatic arb_end(input string msg); /*verilator no_inline_task*/
  wait_ev(I_ARB_LOST, 10, {msg, ": ARB_LOST"});
  poll(A_STATUS, ST_CTRL_ACT | ST_CTRL_WAIT, 0, 2, {msg, ": controller idle (R42)"});
  rd_eq(A_CSTAT, C_ARB_LOST, {msg, ": CSTAT"});
  rd_bits(A_INTR_STAT, I_CMPL, 0, {msg, ": no CMPL"});
  rd_bits(A_FIFO_STAT, 32'h3F, 0, {msg, ": CMD FIFO flushed"});
  check(scl_oe_o === 1'b0 && sda_oe_o === 1'b0, {msg, ": lines released"});
endtask

task automatic t_line_stuck(); /*verilator no_inline_task*/
  logic [31:0] lvl;
  // ---- SDA open: the START does not appear on the bus ----
  ip_init(); tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cut_sda = 1;
  cmd(32'h1A0); cmd(32'h2FF);
  arb_end("START with SDA stuck high");
  check(mon.n_fall == 0, "no SCL pulse without a START");
  // ---- SDA opens before an Sr and before a STOP ----
  for (int k = 0; k < 2; k++) begin
    ip_init(); tgt.en = 1;
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    cmd(32'h1A0); cmd(k == 0 ? 32'h0FF : 32'h2FF);
    if (k == 0) begin cmd(32'h1A0); cmd(32'h2FF); end
    wait_falls(12, 40, "data byte 0xFF");
    cut_sda = 1;
    arb_end(k == 0 ? "Sr with SDA stuck high" : "STOP with SDA stuck high");
  end
  // ---- SDA held low by another device at the STOP: SDA watchdog ----
  ip_init(); tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A0); cmd(32'h2FF);
  wait_falls(19, 40, "low phase before the STOP");
  hold_sda = 1;
  arb_end("STOP with SDA stuck low");
  hold_sda = 0;
  // ---- second SCL_TOUT with TOUT_STOP = 1: leave without a STOP and without CMPL (4.20.2) ----
  ip_init(); tgt.en = 1; tgt.stretch_ns = 12_000;
  wr(A_TIMEOUT, 32'h8000_0000 | 32'd400);
  wr(A_RECOV, 32'h36EF_0000 | RV_TOUT_STOP);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A0); cmd(32'h011); cmd(32'h222);
  wait_ev(I_SCL_TOUT, 30, "first SCL_TOUT");
  rd_bits(A_STATUS, ST_CTRL_ACT, ST_CTRL_ACT, "the controller waits for SCL");
  wr(A_INTR_STAT, I_SCL_TOUT);
  #3000 rd_bits(A_INTR_STAT, I_SCL_TOUT, 0, "no second SCL_TOUT before another TOUT_VAL");
  wait_ev(I_SCL_TOUT, 8, "second SCL_TOUT");
  poll(A_STATUS, ST_CTRL_ACT, 0, 2, "controller has left the bus");
  rd_bits(A_INTR_STAT, I_CMPL, 0, "no CMPL after the second SCL_TOUT");
  rd_eq(A_CSTAT, C_SCL_TOUT, "CSTAT after two SCL_TOUT");
  // ---- CTRL.EN = 0 in a transfer: released at once, CMD FIFO and CXFER unchanged ----
  ip_init(); tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A0); cmd(32'h211); wait_cmpl(40, 0, "transfer that sets CXFER"); clr_ev(); mon.clear();
  cmd(32'h1A0); cmd(32'h011); cmd(32'h022); cmd(32'h233);
  wait_falls(21, 40, "second data byte");
  rd(A_FIFO_STAT, lvl);
  wr(A_CTRL, 0); cfg_sync(); settle();
  check(scl_oe_o === 1'b0 && sda_oe_o === 1'b0, "EN = 0: lines released");
  rd_bits(A_STATUS, ST_CTRL_ACT, 0, "EN = 0: controller idle");
  rd_bits(A_INTR_STAT, I_CMPL, 0, "EN = 0: no CMPL");
  rd_eq(A_CSTAT, 0, "EN = 0: CSTAT unchanged");
  check((lvl & 32'h3F) !== 0, "commands left before EN = 0");
  rd_bits(A_FIFO_STAT, 32'h3F, lvl & 32'h3F, "EN = 0: the rest of the CMD FIFO is kept");
  rd_bits(A_CXFER, 32'hFFFF, 1, "EN = 0: CXFER unchanged");
  wr(A_CTRL, CTRL_CMD_FL); cfg_sync();
  rd_bits(A_FIFO_STAT, 32'h3F, 0, "CMD_FLUSH with EN = 0");
endtask

// 4.4.10, 4.21
task automatic t_recovery(); /*verilator no_inline_task*/
  logic [7:0] b [0:5];
  real lim;
  b = '{8'h0A, 8'h12, 8'h00, 8'h7F, 8'h55, 8'hFE};
  // ---- transmitting target stuck in bit 0-7, BC_EARLY = 1, BC_RST = 0 ----
  foreach (b[i]) for (int pos = 0; pos < 8; pos++) if (!b[i][7 - pos]) begin
    ip_init();
    wr(A_RECOV, 32'h0002_0000 | RV_BC_EARLY);
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    dev_start(b[i], pos);
    #300 mon.clear();
    ctrl_cmd(CTRL_BUSCLR);
    wait_ev(I_BUSCLR, 80, "BUSCLR_DONE with BC_EARLY = 1");
    rd_eq(A_CSTAT, 0, $sformatf("byte 0x%02h stuck in bit %0d is freed in two rounds", b[i], 7 - pos));
    poll(A_STATUS, ST_BUS_BUSY, 0, 5, "bus free after the bus clear");
    check(sda === 1'b1 && mon.n_stop >= 1 && mon.n_fall <= 21,
          $sformatf("byte 0x%02h, bit %0d: %0d falling edges, at most two rounds", b[i], 7 - pos, mon.n_fall));
  end
  // ---- receiving target stuck in the ACK slot ----
  bc_init(32'h0002_0000 | RV_BC_EARLY);
  stuck_cnt = 0; stuck_rel = 1; stuck_on = 1;
  ctrl_cmd(CTRL_BUSCLR);
  wait_ev(I_BUSCLR, 40, "BUSCLR_DONE, target stuck in the ACK slot");
  rd_eq(A_CSTAT, 0, "target stuck in the ACK slot");
  check(mon.n_fall inside {1, 2}, "one pulse frees the ACK slot");
  // ---- SDA never released: two rounds, then BC_FAIL ----
  bc_init(32'h0002_0000 | RV_BC_EARLY);
  ctrl_cmd(CTRL_BUSCLR);
  wait_ev(I_BUSCLR, 80, "BUSCLR_DONE with SDA stuck, BC_EARLY = 1");
  rd_eq(A_CSTAT, C_BC_FAIL, "BC_FAIL after two rounds");
  check(mon.n_fall inside {[18:20]}, $sformatf("two rounds of nine pulses, %0d falling edges seen", mon.n_fall));
  // ---- slowly rising SDA, SCL_HIGH at its minimum: no BC_FAIL, no SMBus reset ----
  ip_init(FMP);                                   // 19 is the minimum in Fm+ (4.11.2)
  wr(A_TIM_SCL, {16'd19, 16'(scl_low(FMP))});
  wr(A_RECOV, 32'h0002_0000 | RV_BC_RST);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  t_rise = 120.0; hold_sda = 1; #400 mon.clear();
  stuck_cnt = 0; stuck_rel = 8; stuck_on = 1;
  mon.reset_timing();
  ctrl_cmd(CTRL_BUSCLR);
  wait_ev(I_BUSCLR, 60, "BUSCLR_DONE with a slow SDA");
  rd_eq(A_CSTAT, 0, "slow SDA: no BC_FAIL");
  check(mon.low_max < 256 * TI, "slow SDA: no superfluous SMBus reset");
  // ---- SCL held low: only SCL_TOUT ends the bus clear, no SMBus reset follows ----
  ip_init();
  wr(A_TIMEOUT, 32'h8000_0000 | 32'd300);
  wr(A_RECOV, 32'h0002_0000 | RV_BC_RST);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  hold_scl = 1; #300;
  ctrl_cmd(CTRL_BUSCLR);
  wait_ev(I_BUSCLR, 30, "BUSCLR_DONE with SCL stuck");
  rd_bits(A_CSTAT, C_BC_FAIL, C_BC_FAIL, "BC_FAIL with SCL stuck");
  rd_bits(A_INTR_STAT, I_SCL_TOUT | I_CMPL, I_SCL_TOUT, "SCL_TOUT ends the bus clear");
  rd_bits(A_STATUS, ST_SMBRST_ACT | ST_BUSCLR_ACT, 0, "no SMBus reset after SCL_TOUT");
  poll(A_CTRL, CTRL_BUSCLR, 0, 2, "R30: BUSCLR returns to 0");
  hold_scl = 0;
  // ---- ABORT and CTRL_EN = 0 during a bus clear ----
  for (int k = 0; k < 2; k++) begin
    bc_init(32'h0002_0000);
    ctrl_cmd(CTRL_BUSCLR);
    wait_falls(3, 20, "bus clear running");
    if (k == 0) ctrl_cmd(CTRL_ABORT); else wr(A_CTRL, CTRL_EN);
    wait_ev(I_BUSCLR, 5, "BUSCLR_DONE after the abort");
    rd_eq(A_CSTAT, C_BC_FAIL | C_USER_ABORT, "CSTAT after an aborted bus clear");
    poll(A_CTRL, CTRL_BUSCLR | CTRL_ABORT, 0, 2, "R30: BUSCLR and ABORT return to 0");
    check(scl_oe_o === 1'b0 && sda_oe_o === 1'b0 && mon.n_stop == 0, "lines released, no STOP");
  end
  // ---- waiting START: BC_FAIL, then the BFT limit counts again from the end of the clear ----
  ip_init(); tgt.en = 1;
  // the limit is longer than the bus clear and shorter than twice the bus clear plus the margin below
  lim = 10.0 * bit_ns() * 2.0 + 1000.0;
  wr(A_TIMEOUT, 32'($rtoi(lim / TI)));
  wr(A_RECOV, 32'h0002_0000 | RV_BFT1);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  hold_sda = 1; #300;
  cmd(32'h1A0); cmd(32'h255);
  settle(); is_waiting("before the bus clear");
  ctrl_cmd(CTRL_BUSCLR);
  wait_ev(I_BUSCLR, 60, "BUSCLR_DONE with a waiting START");
  rd_eq(A_CSTAT, C_BC_FAIL, "the bus clear fails, the START keeps waiting");
  is_waiting("after the bus clear");
  #(lim - 1000.0) rd_bits(A_INTR_STAT, I_CMPL, 0, "BFT restarts at the end of the bus clear");
  wait_ev(I_CMPL, 8, "BFT limit after the bus clear");
  rd_eq(A_CSTAT, C_BC_FAIL | C_BUS_TOUT, "BC_FAIL and BUS_TOUT");
  // ---- CMD_FLUSH during a bus clear: the command is dropped, the clear goes on ----
  bc_init(32'h0002_0000); tgt.en = 1;
  cmd(32'h1A0); cmd(32'h255);
  settle();
  stuck_cnt = 0; stuck_rel = 7; stuck_on = 1;
  ctrl_cmd(CTRL_BUSCLR);
  wait_falls(3, 20, "bus clear running");
  ctrl_cmd(CTRL_CMD_FL);
  wait_ev(I_BUSCLR, 40, "BUSCLR_DONE after CMD_FLUSH");
  quiet(); rd_eq(A_CSTAT, 0, "bus clear successful");
  rd_bits(A_INTR_STAT, I_CMPL, 0, "no event for the dropped transfer");
  check(tgt.rx_cnt == 0 && mon.n_stop == 1, "R41: the dropped transfer is not sent");
  // ---- SMBus reset while the target of the IP is addressed and holds SDA low (4.21.2) ----
  tgt_init(0);
  wr(A_RECOV, 32'h0002_0000);
  ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);
  wr(A_TTXDATA, 0);
  ext.start(); xw(8'h75, 0, "address R");
  begin logic r; for (int i = 0; i < 3; i++) ext.bit_io(1'b1, r); end
  ext.leave();
  #200 check(sda_oe_o === 1'b1, "the target of the IP holds SDA low");
  ctrl_cmd(CTRL_SMBRST);
  wait_ev(I_BUSCLR, 40, "BUSCLR_DONE after SMBRST");
  rd_eq(A_CSTAT, 0, "SMBRST frees a bus blocked by the own target");
  check(sda === 1'b1, "SDA released");
  rd_bits(A_INTR_STAT, I_TSTOP | I_SCL_TOUT, 0, "SMBRST: no TSTOP and no SCL_TOUT");
  trx_drain();
  et_add(TG_START | 32'h75); et_add(TG_END | 32'h01);
  check_trx("end entry 0x01 of an SMBus reset");
endtask
