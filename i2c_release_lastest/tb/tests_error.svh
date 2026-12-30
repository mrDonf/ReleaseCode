//------------------------------------------------------------------------------
// Tests 31-35: timeouts, bus recovery, bus errors, bus arbitration for a free bus, filter
//------------------------------------------------------------------------------

// 4.3.5, 4.5.9, 4.20
task automatic t_timeouts(); /*verilator no_inline_task*/
  // ==== SCL_TOUT, controller, TOUT_STOP = 0: release the bus, no STOP, no CMPL ====
  ip_init();
  tgt.en = 1; tgt.stretch_ns = 6000;
  wr(A_TIMEOUT, 32'h8000_0000 | 32'd400);         // 4 us
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A0); cmd(32'h011); cmd(32'h222);
  for (int i = 0; i < 4000 && !tgt.stretching; i++) #10;
  check(tgt.stretching, "the external target stretches SCL");
  #3000;
  rd_bits(A_INTR_STAT, I_SCL_TOUT, 0, "no SCL_TOUT before the limit");
  wait_ev(I_SCL_TOUT, 4, "SCL_TOUT after TOUT_VAL");
  poll(A_STATUS, ST_CTRL_ACT, 0, 2, "controller has left the bus");
  check(scl_oe_o === 1'b0 && sda_oe_o === 1'b0, "SCL and SDA released at once");
  rd_eq(A_CSTAT, C_SCL_TOUT, "CSTAT.SCL_TOUT");
  #2500 quiet();                                  // the target releases SCL after 6 us
  rd_bits(A_INTR_STAT, I_CMPL, 0, "no CMPL for an abort without STOP");
  check(mon.n_stop == 0, "no STOP with TOUT_STOP = 0");
  rd_eq(A_FIFO_STAT, 0, "CMD FIFO flushed");
  // ==== SCL_TOUT, controller, TOUT_STOP = 1: finish the byte, STOP, CMPL ====
  ip_init();
  tgt.en = 1; tgt.stretch_ns = 6000;
  wr(A_TIMEOUT, 32'h8000_0000 | 32'd400);
  wr(A_RECOV, 32'h36EF_0000 | RV_TOUT_STOP);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A0); cmd(32'h011); cmd(32'h022); cmd(32'h233);
  wait_ev(I_SCL_TOUT, 40, "SCL_TOUT with TOUT_STOP = 1");
  tgt.stretch_ns = 0;                             // only this one stretch
  wait_cmpl(60, C_SCL_TOUT, "SCL_TOUT with TOUT_STOP = 1");
  ex_s(); ex_a(8'hA0); ex_a(8'h11); ex_p();
  check_bus("STOP after the current byte");
  // ==== SCL_TOUT, target: release SCL, end entry 0x01, no TSTOP ====
  tgt_init(TC_TTX_ACLR);
  wr(A_TIMEOUT, 32'h8000_0000 | 32'd400);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.start(); xw(8'h75, 0, "address R");
  xr(1, 8'hFF, "SDA and SCL released after the timeout");
  ext.stop(); settle();
  check(ext.last_stretch < 1000.0, "SCL free after the timeout");
  rd_bits(A_INTR_STAT, I_SCL_TOUT | I_TX_REQ | I_TSTOP | I_TTX_DONE, I_SCL_TOUT | I_TX_REQ, "events of SCL_TOUT in the target role");
  rd_bits(A_STATUS, ST_TGT_ACT | ST_TGT_HOLD, 0, "target idle after SCL_TOUT");
  trx_drain();
  et_add(TG_START | 32'h75); et_add(TG_END | 32'h01);
  check_trx("SCL_TOUT in the target role");
  // ==== TOUT_EN = 0: SCL low is not reported. SDA_TOUT needs SCL high ====
  ip_init();
  wr(A_TIMEOUT, 32'd400);
  wr(A_RECOV, 32'h36EF_0000 | RV_SDA_TOUT);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  hold_scl = 1; #6000 hold_scl = 0; #300;
  rd_bits(A_INTR_STAT, I_SCL_TOUT | I_SDA_TOUT, 0, "no timeout event with TOUT_EN = 0 and SDA high");
  hold_sda = 1; #3000;
  rd_bits(A_INTR_STAT, I_SDA_TOUT, 0, "no SDA_TOUT before the limit");
  wait_ev(I_SDA_TOUT, 4, "SDA_TOUT after TOUT_VAL");
  rd_bits(A_INTR_STAT, I_SCL_TOUT | I_CMPL, 0, "only SDA_TOUT is set");
  hold_sda = 0; #300;
  if (!SMBUS_EN) return;

  // ==== TEXT_TOUT, controller: 2 stretches of 3.5 us, limit 5.12 us in total ====
  for (int stop_en = 0; stop_en < 2; stop_en++) begin
    ip_init();
    tgt.en = 1; tgt.stretch_ns = 3500;
    wr(A_SMB_CTRL, 32'h00FF_0003);
    wr(A_SMB_TLOW, 32'h0DBB_0002);
    wr(A_RECOV, 32'h36EF_0000 | stop_en);
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    cmd(32'h1A0); cmd(32'h011); cmd(32'h022); cmd(32'h233);
    wait_bus(2, 2, 40, "first stretch");          // SCL runs again after the first stretch
    rd_bits(A_INTR_STAT, I_TEXT_TOUT, 0, "one stretch is below the limit");
    wait_cmpl(100, stop_en != 0 ? C_TEXT_TOUT : 0, "TEXT_TOUT");
    rd_bits(A_INTR_STAT, I_TEXT_TOUT | I_SCL_TOUT, I_TEXT_TOUT, "stretching accumulates to TEXT_TOUT");
    ex_s(); ex_a(8'hA0); ex_a(8'h11); ex_a(8'h22);
    if (stop_en == 0) ex_a(8'h33);
    ex_p();
    check_bus($sformatf("TEXT_TOUT with TOUT_STOP = %0d", stop_en));
  end
  // ==== CEXT_TOUT: the controller holds SCL with an empty CMD FIFO, limit 2.56 us ====
  for (int stop_en = 0; stop_en < 2; stop_en++) begin
    ip_init();
    tgt.en = 1;
    wr(A_SMB_CTRL, 32'h00FF_0005);
    wr(A_SMB_TLOW, 32'h0001_249F);
    wr(A_RECOV, 32'h36EF_0000 | stop_en);
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    cmd(32'h1A0);
    wait_ev(I_CEXT_TOUT, 30, "CEXT_TOUT");
    if (stop_en == 0) begin
      rd_eq(A_CSTAT, 0, "CEXT_TOUT with TOUT_STOP = 0 is only an event");
      cmd(32'h233);
    end
    wait_cmpl(40, stop_en != 0 ? C_CEXT_TOUT : 0, "CEXT_TOUT");
    ex_s(); ex_a(8'hA0);
    if (stop_en == 0) ex_a(8'h33);
    ex_p();
    check_bus($sformatf("CEXT_TOUT with TOUT_STOP = %0d", stop_en));
  end
  // ==== TEXT_TOUT, target: release, wait for the STOP, end entry 0x00 with TSTOP ====
  tgt_init(TC_TTX_ACLR);
  wr(A_SMB_CTRL, 32'h00FF_0003);
  wr(A_SMB_TLOW, 32'h0DBB_0002);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.start(); xw(8'h75, 0, "address R");
  xr(1, 8'hFF, "SDA and SCL released after TEXT_TOUT");
  trx_drain();
  check(trx_n == 1, "TEXT_TOUT: no end entry before the STOP");
  ext.stop(); settle();
  rd_bits(A_INTR_STAT, I_TEXT_TOUT | I_TSTOP, I_TEXT_TOUT | I_TSTOP, "events of TEXT_TOUT in the target role");
  trx_drain();
  check(trx_n == 2 && trx[0] === (TG_START | 32'h75) && (trx[1] & 32'h3FF) === TG_END,
        "TEXT_TOUT in the target role: end entry 0x00 at the STOP");
  trx_n = 0;
endtask

// 4.4.10, 4.21
task automatic bc_init(input logic [31:0] recov); /*verilator no_inline_task*/
  ip_init();
  wr(A_RECOV, recov);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  hold_sda = 1;                                   // a target holds SDA low
  #300;
  mon.clear(); mon.reset_timing();
endtask

task automatic t_bus_clear(); /*verilator no_inline_task*/
  // ---- refused with CTRL_EN = 0 ----
  ip_init();
  ip_enable(CTRL_EN);
  ctrl_cmd(CTRL_BUSCLR);
  poll(A_CTRL, CTRL_BUSCLR, 0, 5, "BUSCLR refused with CTRL_EN = 0");
  quiet();
  check(mon.n_fall == 0, "no SCL pulse for a refused BUSCLR");
  rd_bits(A_INTR_STAT, I_BUSCLR, 0, "no BUSCLR_DONE for a refused BUSCLR");
  // ---- SDA freed at the 5th pulse; BC_EARLY = 0: always nine pulses, then STOP ----
  bc_init(32'h0002_0000);
  stuck_cnt = 0; stuck_rel = 5; stuck_on = 1;
  ctrl_cmd(CTRL_BUSCLR);
  wait_bus(0, 3, 20, "bus clear");
  rd_bits(A_CTRL, CTRL_BUSCLR, CTRL_BUSCLR, "BUSCLR reads 1 while it runs");
  rd_bits(A_STATUS, ST_BUSCLR_ACT, ST_BUSCLR_ACT, "BUSCLR_ACTIVE");
  wait_ev(I_BUSCLR, 40, "BUSCLR_DONE");
  rd_eq(A_CSTAT, 0, "bus clear successful: BC_FAIL = 0");
  poll(A_CTRL, CTRL_BUSCLR, 0, 2, "BUSCLR clears itself");
  // nine pulses; the low phase that prepares the STOP is a 10th falling edge
  check(mon.n_fall inside {9, 10}, $sformatf("nine SCL pulses, %0d falling edges seen", mon.n_fall));
  check(mon.n_stop == 1, "one STOP at the end of the bus clear");
  poll(A_STATUS, ST_BUS_BUSY, 0, 5, "bus free after the bus clear");
  rd_bits(A_INTR_STAT, I_CMPL, 0, "a bus clear does not set CMPL");
  check_min("bus clear tLOW",  mon.low_min,  scl_low(fsp) * TI);
  check_min("bus clear tHIGH", mon.high_min, scl_high(fsp) * TI);
  // ---- SDA never released ----
  bc_init(32'h0002_0000);
  ctrl_cmd(CTRL_BUSCLR);
  wait_ev(I_BUSCLR, 60, "BUSCLR_DONE with SDA stuck");
  rd_eq(A_CSTAT, C_BC_FAIL, "CSTAT.BC_FAIL");
  check(mon.n_stop == 0, "no STOP on a stuck bus");
  // ---- BC_EARLY = 1: STOP as soon as SDA is high ----
  bc_init(32'h0002_0000 | RV_BC_EARLY);
  stuck_cnt = 0; stuck_rel = 3; stuck_on = 1;
  ctrl_cmd(CTRL_BUSCLR);
  wait_ev(I_BUSCLR, 40, "BUSCLR_DONE with BC_EARLY");
  rd_eq(A_CSTAT, 0, "bus clear with BC_EARLY successful");
  check(mon.n_fall inside {3, 4} && mon.n_stop == 1,
        $sformatf("BC_EARLY: STOP right after SDA is released, %0d falling edges seen", mon.n_fall));
  // ---- BC_RST = 1: SMBus reset after the failed clear, SCL low for 2 x 256 cycles ----
  bc_init(32'h0002_0000 | RV_BC_RST);
  ctrl_cmd(CTRL_BUSCLR);
  poll(A_STATUS, ST_SMBRST_ACT, ST_SMBRST_ACT, 60, "SMBus reset after a failed bus clear");
  rd_bits(A_CTRL, CTRL_BUSCLR | CTRL_SMBRST, CTRL_BUSCLR, "only BUSCLR reads 1 during the added reset");
  rd_bits(A_INTR_STAT, I_BUSCLR, 0, "no BUSCLR_DONE before the end of the reset");
  rd_bits(A_CSTAT, C_BC_FAIL, 0, "BC_FAIL not set before the end of the reset");
  #2000 hold_sda = 0;                             // the target resets its interface
  wait_ev(I_BUSCLR, 40, "BUSCLR_DONE after the SMBus reset");
  rd_eq(A_CSTAT, 0, "bus free after the SMBus reset");
  check_min("SCL low time of the SMBus reset", mon.low_max, 2 * 256 * TI);
  check(mon.n_stop == 1, "STOP after the SMBus reset");
  // ---- SMBRST command; SCL_TOUT is masked ----
  ip_init();
  wr(A_RECOV, 32'h0002_0000);
  wr(A_TIMEOUT, 32'h8000_0000 | 32'd200);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  mon.reset_timing();
  ctrl_cmd(CTRL_SMBRST);
  poll(A_STATUS, ST_SMBRST_ACT, ST_SMBRST_ACT, 5, "SMBRST_ACTIVE");
  wait_ev(I_BUSCLR, 40, "BUSCLR_DONE after SMBRST");
  poll(A_CTRL, CTRL_SMBRST, 0, 2, "SMBRST clears itself");
  rd_bits(A_INTR_STAT, I_SCL_TOUT, 0, "SCL_TOUT masked during the SMBus reset");
  rd_eq(A_CSTAT, 0, "CSTAT after SMBRST");
  check_min("SCL low time of SMBRST", mon.low_max, 2 * 256 * TI);
  check(mon.n_stop == 1, "STOP after SMBRST");
  // ---- ABORT of a running SMBus reset ----
  clr_ev(); mon.clear();
  ctrl_cmd(CTRL_SMBRST);
  poll(A_STATUS, ST_SMBRST_ACT, ST_SMBRST_ACT, 5, "SMBRST_ACTIVE");
  ctrl_cmd(CTRL_ABORT);
  wait_ev(I_BUSCLR, 5, "BUSCLR_DONE after ABORT");
  rd_eq(A_CSTAT, C_BC_FAIL | C_USER_ABORT, "CSTAT after an aborted SMBus reset");
  poll(A_CTRL, CTRL_SMBRST | CTRL_ABORT, 0, 2, "SMBRST and ABORT return to 0");
  check(scl_oe_o === 1'b0 && sda_oe_o === 1'b0 && mon.n_stop == 0, "lines released without a STOP");
  // ---- a waiting START command is kept and sent after the bus clear ----
  bc_init(32'h0002_0000);
  tgt.en = 1;
  cmd(32'h1A0); cmd(32'h255);
  quiet();
  check(mon.n_fall == 0, "the START command waits while the bus is stuck");
  stuck_cnt = 0; stuck_rel = 5; stuck_on = 1;
  ctrl_cmd(CTRL_BUSCLR);
  wait_ev(I_BUSCLR, 40, "BUSCLR_DONE with a waiting START");
  wait_cmpl(60, 0, "transfer after the bus clear");
  check(tgt.rx_cnt == 1 && tgt.rx_mem[0] == 8'h55, "waiting transfer sent after the bus clear");
endtask

// 4.3.2, 4.4.9, 4.5.9, 4.5.10
task automatic t_misplaced(); /*verilator no_inline_task*/
  logic r;
  tgt_init(0);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  // ---- START after 4 bits of a data byte ----
  ext.start(); xw(8'h74, 0, "address"); xw(8'h21, 0, "data");
  for (int i = 0; i < 4; i++) ext.bit_io(1'b1, r);
  ext.restart(); xw(8'h74, 0, "address after a misplaced START"); xw(8'h3C, 0, "data"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_BUS_ERR | I_TSTOP | I_TRX_OVF, I_BUS_ERR | I_TSTOP, "events of a misplaced START");
  trx_drain();
  et_add(TG_START | 32'h74); et_add(32'h21); et_add(TG_RSTART | 32'h74); et_add(32'h3C); et_add(TG_END);
  check_trx("misplaced START: the incomplete byte is dropped");
  clr_ev();
  // ---- STOP after 3 bits of a data byte ----
  ext.start(); xw(8'h74, 0, "address"); xw(8'h22, 0, "data");
  for (int i = 0; i < 3; i++) ext.bit_io(1'b0, r);
  ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_BUS_ERR | I_TSTOP | I_TRX_OVF, I_BUS_ERR | I_TSTOP, "events of a misplaced STOP");
  rd_bits(A_STATUS, ST_TGT_ACT | ST_BUS_BUSY, 0, "STATUS after a misplaced STOP");
  trx_drain();
  et_add(TG_START | 32'h74); et_add(32'h22); et_add(TG_END);
  check_trx("misplaced STOP");
  clr_ev();
  // ---- the controller disappears in the middle of a byte ----
  ext.start(); xw(8'h74, 0, "address"); xw(8'h5A, 0, "data");
  for (int i = 0; i < 3; i++) ext.bit_io(1'b1, r);
  ext.leave();
  wait_ev(I_TSTOP, 10, "bus free without a STOP");
  rd_bits(A_STATUS, ST_BUS_BUSY, 0, "BUS_BUSY = 0 after IDLE_VAL");
  trx_drain();
  et_add(TG_START | 32'h74); et_add(32'h5A); et_add(TG_END | 32'h02);
  check_trx("bus free without a STOP: end entry 0x02");
  ext.start(); xw(8'h74, 0, "address"); xw(8'h77, 0, "data"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_BUS_ERR, 0, "the next START is not a bus error");
  trx_drain();
  et_add(TG_START | 32'h74); et_add(32'h77); et_add(TG_END);
  check_trx("next transaction");
  // ---- controller role: START of another device in the middle of a read byte ----
  ip_init();
  tgt.en = 1; tgt.tx_mem[0] = 8'hFF;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A1); cmd(32'hE00);
  wait_bus(2, 4, 40, "read byte");                // low phase before the 4th data bit
  wait_scl(1'b1, 5, "4th data bit");
  #(t_mid_h()) hold_sda = 1;
  wait_ev(I_BUS_ERR, 5, "BUS_ERR in the controller role");
  poll(A_STATUS, ST_CTRL_ACT, 0, 2, "controller has left the bus");
  check(scl_oe_o === 1'b0 && sda_oe_o === 1'b0, "SCL and SDA released after BUS_ERR");
  rd_eq(A_CSTAT, C_BUS_ERR, "CSTAT.BUS_ERR");
  hold_sda = 0; quiet();
  rd_bits(A_INTR_STAT, I_CMPL, 0, "no CMPL after BUS_ERR");
  rd_bits(A_FIFO_STAT, 32'h3F, 0, "CMD FIFO flushed");
endtask

// 4.3.3, 4.4.3, R7, R16, R29, R32
task automatic t_bus_wait(); /*verilator no_inline_task*/
  real t0;
  // ---- after EN = 1 the bus counts as busy until it was idle for IDLE_VAL ----
  ip_init();
  tgt.en = 1;
  wr(A_CTRL, CTRL_EN | CTRL_CTRL_EN);
  t0 = $realtime;
  cfg = CTRL_EN | CTRL_CTRL_EN;
  wr(A_CMD, 32'h1A0); wr(A_CMD, 32'h266);
  cfg_sync();
  rd_bits(A_STATUS, ST_BUS_BUSY, ST_BUS_BUSY, "R7: BUS_BUSY = 1 after EN 0 -> 1");
  wait_bus(1, 0, 20, "first START");
  check($realtime - t0 >= busidle(fsp) * TI - 100.0, "the first START waits for IDLE_VAL");
  wait_cmpl(60, 0, "first transfer");
  ex_s(); ex_a(8'hA0); ex_a(8'h66); ex_p();
  check_bus("first transfer");
  clr_ev();
  // ---- another controller uses the bus: wait for its STOP and tBUF ----
  mon.reset_timing(); mon.t_stop = -1;            // the START of ext does not belong to the IP
  ext.start(); xw(8'h20, 1, "transfer of another controller");
  cmd(32'h1A0); cmd(32'h255);
  xw(8'h44, 1, "transfer of another controller");
  ext.stop();
  wait_cmpl(60, 0, "transfer after another controller");
  ex_s(); ex_n_(8'h20); ex_n_(8'h44); ex_p(); ex_s(); ex_a(8'hA0); ex_a(8'h55); ex_p();
  check_bus("START waits for a free bus");
  check_min("R32: tBUF before the START", mon.buf_min, t_buf(fsp) * TI);
  // ---- BFT = 1: give up after TOUT_VAL ----
  ip_init();
  tgt.en = 1;
  wr(A_TIMEOUT, 32'd600);
  wr(A_RECOV, 32'h36EF_0000 | RV_BFT1);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  ext.start(); xw(8'h20, 1, "transfer of another controller");
  cmd(32'h1A0); cmd(32'h255);
  #5000;
  rd_bits(A_INTR_STAT, I_CMPL, 0, "no CMPL before the BFT limit");
  wait_cmpl(6, C_BUS_TOUT, "BFT limit");
  rd_eq(A_FIFO_STAT, 0, "CMD FIFO flushed after BUS_TOUT");
  ext.stop();
  quiet();
  ex_s(); ex_n_(8'h20); ex_p();
  check_bus("nothing sent after BUS_TOUT");
endtask

// 4.2
task automatic t_glitch(); /*verilator no_inline_task*/
  ip_init(FMP);                                   // SPKLEN_FS = 5, as for a real bus
  ip_enable(CTRL_EN);
  // ---- idle bus ----
  for (int i = 0; i < 5; i++) begin
    glitch_sda = 1; #45 glitch_sda = 0; #213;
    glitch_scl = 1; #45 glitch_scl = 0; #307;
  end
  settle();
  rd_bits(A_STATUS, ST_BUS_BUSY, 0, "45 ns pulses are removed (SPKLEN_FS = 5 cycles of 10 ns)");
  glitch_sda = 1; #400;
  rd_bits(A_STATUS, ST_BUS_BUSY, ST_BUS_BUSY, "a long SDA low level is a START");
  glitch_sda = 0; #400;
  rd_bits(A_STATUS, ST_BUS_BUSY, 0, "SDA high again is a STOP");
  // ---- controller role with spikes in every SCL phase ----
  ip_init(FMP);
  tgt.en = 1; tgt.tx_mem[0] = 8'hA7; tgt.tx_mem[1] = 8'h18;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  n_glitch = 0; glitch_on = 1;
  cmd(32'h1A0); cmd(32'h05A); cmd(32'h1A1); cmd(32'h400); cmd(32'hE00);
  wait_cmpl(120, 0, "controller with spikes");
  glitch_on = 0; #400;
  check(n_glitch > 60, "spikes were injected");
  ex_s(); ex_a(8'hA0); ex_a(8'h5A); ex_sr(); ex_a(8'hA1); ex_a(8'hA7); ex_n_(8'h18); ex_p();
  check_bus("controller with spikes");
  crx_collect(2, 5, "controller with spikes");
  check(crx[0] === 32'h0A7 && crx[1] === 32'h118, "received data with spikes");
  rd_bits(A_INTR_STAT, I_BUS_ERR | I_ARB_LOST, 0, "no error caused by spikes");
  // ---- target role with spikes ----
  tgt_init(TC_TTX_ACLR, FMP);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  n_glitch = 0; glitch_on = 1;
  ttx[0] = 8'h96;
  fork
    begin
      ext.start();   xw(8'h74, 0, "address W"); xw(8'h00, 0, "data"); xw(8'hFF, 0, "data"); xw(8'h69, 0, "data");
      ext.restart(); xw(8'h75, 0, "address R"); xr(1, 8'h96, "read"); ext.stop();
    end
    serve_tx(1, "target with spikes");
  join
  glitch_on = 0;
  settle();
  rd_bits(A_INTR_STAT, I_BUS_ERR | I_TARB_LOST, 0, "no error caused by spikes");
  trx_drain();
  et_add(TG_START | 32'h74); et_add(32'h00); et_add(32'hFF); et_add(32'h69); et_add(TG_RSTART | 32'h75); et_add(TG_END);
  check_trx("target with spikes");
endtask
