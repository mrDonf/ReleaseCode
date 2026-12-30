//------------------------------------------------------------------------------
// Tests 5-17: controller role
//------------------------------------------------------------------------------

// 6.3
task automatic t_ctrl_write(); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  wr(A_INTR_EN, 32'h000C_003C);
  cmd(32'h1A0); cmd(32'h010); cmd(32'h0AA); cmd(32'h2BB);
  wait_bus(2, 2, 40, "controller write");
  rd_bits(A_STATUS, ST_BUS_BUSY | ST_CTRL_ACT | ST_TGT_ACT, ST_BUS_BUSY | ST_CTRL_ACT, "STATUS during the transfer");
  check(status_bus_busy_o === 1'b1 && status_ctrl_active_o === 1'b1, "status_bus_busy_o, status_ctrl_active_o = 1");
  wait_cmpl(80, 0, "controller write");
  check(irq_o === 1'b1 && irq_ctrl_o === 1'b1 && irq_tgt_o === 1'b0 && irq_err_o === 1'b0, "CMPL drives irq_o and irq_ctrl_o");
  rd_bits(A_INTR_STAT, 32'h000C_00FC, I_CMPL, "only CMPL is set");
  ex_s(); ex_a(8'hA0); ex_a(8'h10); ex_a(8'hAA); ex_a(8'hBB); ex_p();
  check_bus("controller write");
  check(tgt.rx_cnt == 3 && tgt.rx_mem[0] == 8'h10 && tgt.rx_mem[1] == 8'hAA && tgt.rx_mem[2] == 8'hBB,
        "data received by the external target");
  rd_bits(A_CXFER, 32'hFFFF, 3, "CXFER.BYTES");
  settle();
  rd_bits(A_STATUS, ST_BUS_BUSY | ST_CTRL_ACT | ST_CMD_EMPTY, ST_CMD_EMPTY, "STATUS after the transfer");
  wr(A_INTR_STAT, I_CMPL);
  repeat (3) @(posedge PCLK); #1;
  check(irq_o === 1'b0, "irq_o = 0 after W1C of CMPL");
  check(n_cs_en == 0, "scl_cs_en_o stays 0 in F/S-mode");
endtask

// 6.4
task automatic t_ctrl_read(); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1;
  tgt.tx_mem[0] = 8'h12; tgt.tx_mem[1] = 8'h80; tgt.tx_mem[2] = 8'hFF; tgt.tx_mem[3] = 8'h01;
  wr(A_FIFO_CTRL, 32'h0000_0300);                 // CRX_THR = 3
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A1); cmd(32'h400); cmd(32'h400); cmd(32'h400); cmd(32'hE00);
  wait_bus(4, 0, 60, "controller read");
  rd_bits(A_INTR_STAT, I_CRX_THR, 0, "CRX_THR = 0 below the threshold");
  wait_cmpl(80, 0, "controller read");
  ex_s(); ex_a(8'hA1); ex_a(8'h12); ex_a(8'h80); ex_a(8'hFF); ex_n_(8'h01); ex_p();
  check_bus("controller read");
  rd_eq(A_FIFO_STAT, 32'h0000_0400, "CRX_LVL = 4");
  rd_bits(A_INTR_STAT, I_CRX_THR, I_CRX_THR, "CRX_THR = 1 at level 4 > threshold 3");
  crx_collect(4, 5, "controller read");
  check_eq("CRX entry 0", crx[0], 32'h012);
  check_eq("CRX entry 1", crx[1], 32'h080);
  check_eq("CRX entry 2", crx[2], 32'h0FF);
  check_eq("CRX entry 3 with LAST", crx[3], 32'h101);
  rd_bits(A_INTR_STAT, I_CRX_THR | I_FIFO_ERR, 0, "CRX_THR = 0 after the drain, no FIFO_ERR");
  rd_bits(A_CXFER, 32'hFFFF, 4, "CXFER.BYTES");
endtask

// 6.5
task automatic t_ctrl_wr_rd(); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1; tgt.tx_mem[0] = 8'hC3; tgt.tx_mem[1] = 8'h3C;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A0); cmd(32'h010); cmd(32'h1A1); cmd(32'h400); cmd(32'hE00);
  wait_cmpl(100, 0, "write-then-read");
  ex_s(); ex_a(8'hA0); ex_a(8'h10); ex_sr(); ex_a(8'hA1); ex_a(8'hC3); ex_n_(8'h3C); ex_p();
  check_bus("write-then-read");
  crx_collect(2, 5, "write-then-read");
  check_eq("CRX entry 0", crx[0], 32'h0C3);
  check_eq("CRX entry 1", crx[1], 32'h13C);
  rd_bits(A_CXFER, 32'hFFFF, 2, "CXFER.BYTES counts from the last address");
endtask

// 4.4.4, 4.4.9
task automatic t_ctrl_nack(); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1;
  wr(A_RECOV, 32'h36EF_0000 | RV_CMD_LOCK);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  // ---- address NACK, FIFO lock ----
  cmd(32'h1A2); cmd(32'h011); cmd(32'h222);
  wait_ev(I_NACK, 40, "address NACK");
  wait_cmpl(40, C_NACK_ADDR, "address NACK");
  ex_s(); ex_n_(8'hA2); ex_p();
  check_bus("address NACK");
  rd_eq(A_FIFO_STAT, 0, "CMD FIFO flushed by the abort");
  rd_bits(A_CXFER, 32'hFFFF, 0, "CXFER.BYTES after an address NACK");
  rd_bits(A_STATUS, ST_CMD_LOCKED, ST_CMD_LOCKED, "CMD_LOCKED after the abort");
  wr(A_CMD, 32'h1A0); wr(A_CMD, 32'h233);         // accepted without error, then dropped
  wr(A_CSTAT, C_ALL);
  rd_bits(A_STATUS, ST_CMD_LOCKED, ST_CMD_LOCKED, "clearing CSTAT does not unlock");
  quiet();
  check(mon.n_fall == 0, "R22: no bus activity while the CMD FIFO is locked");
  ctrl_cmd(CTRL_CMD_FL);
  cfg_sync();
  rd_bits(A_STATUS, ST_CMD_LOCKED | ST_CMD_EMPTY, ST_CMD_EMPTY, "CMD_FLUSH unlocks");
  clr_ev(); mon.clear();
  // ---- NACK of the 2nd data byte ----
  tgt.nack_idx = 1;
  cmd(32'h1A0); cmd(32'h011); cmd(32'h022); cmd(32'h233);
  wait_ev(I_NACK, 60, "data NACK");
  wait_cmpl(40, C_NACK_DATA, "data NACK");
  ex_s(); ex_a(8'hA0); ex_a(8'h11); ex_n_(8'h22); ex_p();
  check_bus("data NACK");
  rd_bits(A_CXFER, 32'hFFFF, 1, "CXFER.BYTES = bytes ACKed before the NACK");
  tgt.nack_idx = -1;
  ctrl_cmd(CTRL_CMD_FL); cfg_sync(); wr(A_CSTAT, C_ALL); clr_ev();
  // ---- NAKOK: general call that nobody answers (6.8) ----
  cmd(32'h1100); cmd(32'h1206);
  wait_cmpl(60, 0, "NAKOK");
  rd_bits(A_INTR_STAT, I_NACK, 0, "no NACK event with NAKOK");
  ex_s(); ex_n_(8'h00); ex_n_(8'h06); ex_p();
  check_bus("NAKOK");
endtask

// 4.4.5, 4.15.5. smb = value of SMB_CTRL.SMBUS
task automatic err_owned(input bit smb, input logic [31:0] c, input string name); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1;
  if (SMBUS_EN) wr(A_SMB_CTRL, 32'h00FF_0000 | smb);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A0); cmd(c); cmd(32'h0EE);
  wait_ev(I_CMD_ERR, 40, {name, ": CMD_ERR"});
  wait_cmpl(40, C_CMD_ERR, name);
  ex_s(); ex_a(8'hA0); ex_p();
  check_bus(name);
  rd_eq(A_FIFO_STAT, 0, {name, ": CMD FIFO flushed"});
endtask

task automatic t_cmd_err(); /*verilator no_inline_task*/
  // E1: bus not owned: no bus activity, no CMPL
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h055);
  wait_ev(I_CMD_ERR, 5, "E1: CMD_ERR");
  quiet();
  rd_eq(A_CSTAT, C_CMD_ERR, "E1: CSTAT");
  rd_bits(A_INTR_STAT, I_CMPL, 0, "E1: no CMPL");
  check(mon.n_ev == 0 && mon.n_fall == 0, "E1: no bus activity");
  // write direction, bus owned
  err_owned(0, K_READ,                      "E2 READ in write direction");
  err_owned(0, K_START | K_READ | 32'hA1,   "E5 START with READ");
  err_owned(0, K_START | K_CNT | 32'hA0,    "E6 START with CNT");
  err_owned(0, K_QUICK | K_START | K_STOP | 32'hA0, "E7 QUICK with DATA[0] = 0");
  err_owned(0, K_QUICK | K_START | 32'hA1,  "E7 QUICK without STOP");
  err_owned(0, K_BLK | 32'h2,               "E9 BLK with SMBUS = 0");
  err_owned(0, K_PEC | K_STOP,              "E9 PEC with SMBUS = 0");
  if (SMBUS_EN) begin
    err_owned(1, K_START | K_PEC | 32'hA0,  "E6 START with PEC");
    err_owned(1, K_START | K_BLK | 32'hA0,  "E6 START with BLK");
    err_owned(1, K_CNT | K_BLK | 32'h2,     "E8 CNT with BLK");
  end
  // E2 in read direction. The position of the STOP in the first data byte is not checked,
  // only that the transfer ends with one STOP and nothing reaches CRX
  ip_init();
  tgt.en = 1; tgt.tx_mem[0] = 8'hFF;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A1); cmd(32'h055);
  wait_ev(I_CMD_ERR, 60, "E2 write data in read direction: CMD_ERR");
  wait_cmpl(40, C_CMD_ERR, "E2 write data in read direction");
  check(mon.n_start == 1 && mon.n_stop == 1, "E2 write data in read direction: one STOP");
  rd_eq(A_FIFO_STAT, 0, "E2 write data in read direction: FIFOs empty");
  // E3: START after a READ with ACK. The ACK has been sent: one dummy byte, NACK, STOP
  ip_init();
  tgt.en = 1; tgt.tx_mem[0] = 8'h91; tgt.tx_mem[1] = 8'h92;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A1); cmd(32'h400); cmd(32'h1A0);
  wait_ev(I_CMD_ERR, 60, "E3: CMD_ERR");
  wait_cmpl(40, C_CMD_ERR, "E3");
  ex_s(); ex_a(8'hA1); ex_a(8'h91); ex_n_(8'h92); ex_p();
  check_bus("E3 START after READ with ACK");
  rd_eq(A_FIFO_STAT, 32'h0000_0100, "E3: the dummy byte is not written to CRX");
  // E4: no START after a READ with NACK
  ip_init();
  tgt.en = 1; tgt.tx_mem[0] = 8'h91;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A1); cmd(32'hC00); cmd(32'h400);
  wait_ev(I_CMD_ERR, 60, "E4: CMD_ERR");
  wait_cmpl(40, C_CMD_ERR, "E4");
  ex_s(); ex_a(8'hA1); ex_n_(8'h91); ex_p();
  check_bus("E4 READ after READ with NACK");
endtask

// 4.4.1, 4.4.2, R2
task automatic t_ctrl_stall(); /*verilator no_inline_task*/
  int n;
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  // ---- CMD FIFO empty ----
  cmd(32'h1A0);
  wait_ev(I_CMD_STALL, 30, "CMD_STALL");
  #500;
  rd_bits(A_STATUS, ST_CTRL_HOLD | ST_CTRL_ACT, ST_CTRL_HOLD | ST_CTRL_ACT, "CTRL_HOLD while CMD is empty");
  check(status_ctrl_hold_o === 1'b1, "status_ctrl_hold_o = 1");
  check(scl === 1'b0 && scl_oe_o === 1'b1, "SCL held low by the controller");
  cmd(32'h233);
  wait_cmpl(40, 0, "stall, then the last byte");
  ex_s(); ex_a(8'hA0); ex_a(8'h33); ex_p();
  check_bus("CMD FIFO empty");
  settle();
  rd_bits(A_STATUS, ST_CTRL_HOLD, 0, "CTRL_HOLD = 0 after the transfer");
  clr_ev();
  // ---- CRX FIFO full ----
  n = FIFO_DEPTH + 3;
  tgt.tx_idx = 0;
  for (int i = 0; i < n; i++) tgt.tx_mem[i] = 8'h40 + 8'(i);
  cmd(32'h1A1); cmd(32'h4E00 | n);
  poll(A_STATUS, ST_CRX_FULL | ST_CTRL_HOLD, ST_CRX_FULL | ST_CTRL_HOLD, 12.0 * n, "stall with CRX full");
  quiet();
  check(scl === 1'b0 && scl_oe_o === 1'b1, "SCL held low while CRX is full");
  rd_eq(A_FIFO_STAT, FIFO_DEPTH << 8, "CRX_LVL = depth");
  crx_collect(n, 100, "CRX full");
  for (int i = 0; i < n; i++)
    check_eq($sformatf("CRX entry %0d", i), crx[i], (32'h40 + i) | (i == n-1 ? 32'h100 : 0));
  wait_cmpl(40, 0, "read with CRX full");
  clr_ev(); mon.clear();
  // ---- stretching by the external target ----
  tgt.stretch_ns = 1500; tgt.rx_cnt = 0;
  cmd(32'h1A0); cmd(32'h077); cmd(32'h288);
  for (int i = 0; i < 4000 && !tgt.stretching; i++) #10;
  #800;
  check(tgt.stretching && scl === 1'b0 && scl_oe_o === 1'b0,
        "R2: the controller has released SCL and waits for the target");
  wait_cmpl(80, 0, "transfer with clock stretching");
  ex_s(); ex_a(8'hA0); ex_a(8'h77); ex_a(8'h88); ex_p();
  check_bus("clock stretching");
  rd_bits(A_INTR_STAT, I_SCL_TOUT | I_BUS_ERR | I_ARB_LOST, 0, "no error caused by stretching");
endtask

// 4.4.9, 5.2.1
task automatic t_abort(); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  // ---- during a written byte: finish the byte, then STOP ----
  cmd(32'h1A0); cmd(32'h011); cmd(32'h022); cmd(32'h233);
  wait_bus(2, 4, 40, "abort in a write");
  ctrl_cmd(CTRL_ABORT);
  wait_cmpl(40, C_USER_ABORT, "abort in a write");
  ex_s(); ex_a(8'hA0); ex_a(8'h11); ex_p();
  check_bus("abort in a write");
  rd_bits(A_CTRL, CTRL_ABORT, 0, "ABORT reads 0 afterwards");
  rd_eq(A_FIFO_STAT, 0, "CMD FIFO flushed");
  wr(A_CSTAT, C_ALL); clr_ev();
  // ---- during a read byte: NACK that byte, then STOP ----
  tgt.tx_mem[0] = 8'h51; tgt.tx_mem[1] = 8'h52; tgt.tx_idx = 0;
  cmd(32'h1A1); cmd(32'h4E08);
  wait_bus(3, 4, 60, "abort in a read");
  ctrl_cmd(CTRL_ABORT);
  wait_cmpl(40, C_USER_ABORT, "abort in a read");
  ex_s(); ex_a(8'hA1); ex_a(8'h51); ex_n_(8'h52); ex_p();
  check_bus("abort in a read");
  crx_collect(1, 5, "abort in a read");
  check_eq("CRX keeps the byte received before the abort", crx[0], 32'h051);
  ctrl_cmd(CTRL_CRX_FL); cfg_sync();
  wr(A_CSTAT, C_ALL); clr_ev();
  // ---- bus not owned: only the flags ----
  ctrl_cmd(CTRL_ABORT);
  poll(A_CTRL, CTRL_ABORT, 0, 5, "ABORT clears itself when the bus is not owned");
  settle();
  rd_eq(A_CSTAT, C_USER_ABORT, "CSTAT of an abort without a transfer");
  rd_bits(A_INTR_STAT, I_CMPL, 0, "no CMPL without a transfer");
  check(mon.n_ev == 0, "no bus activity");
  wr(A_CSTAT, C_ALL);
  // ---- CTRL_EN = 0 during a transfer acts as ABORT ----
  cmd(32'h1A0); cmd(32'h011); cmd(32'h222);
  wait_bus(2, 4, 40, "CTRL_EN = 0 in a transfer");
  wr(A_CTRL, CTRL_EN);
  wait_cmpl(40, C_USER_ABORT, "CTRL_EN = 0 in a transfer");
  ex_s(); ex_a(8'hA0); ex_a(8'h11); ex_p();
  check_bus("CTRL_EN = 0 in a transfer");
endtask

// 4.11, 6.2. Two transfers back to back: S W Sr R P, tBUF, S W P
task automatic timing_run(input int s, input string nm, input real f_khz, input real low, input real high,
                          input real hdsta, input real susta, input real susto, input real tbuf,
                          input real sudat, input real vddat); /*verilator no_inline_task*/
  real l;
  ip_init(s);
  tgt.en = 1; tgt.tx_mem[0] = 8'h5A;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  mon.reset_timing();
  l = lat(5);
  // Sm: only the bytes that are needed to measure every parameter
  cmd(32'h1A0); if (s != SM) cmd(32'h055); cmd(32'h1A1); cmd(32'hE00);
  if (s != SM) begin cmd(32'h1A0); cmd(32'h2AA); end else cmd(32'h3A0);
  poll(A_STATUS, ST_CMD_EMPTY, ST_CMD_EMPTY, 1500, {nm, ": all commands fetched"});
  poll(A_STATUS, ST_CTRL_ACT | ST_CTRL_WAIT, 0, 500, {nm, ": transfer finished"});
  rd_eq(A_CSTAT, 0, {nm, ": CSTAT"});
  ex_s(); ex_a(8'hA0); if (s != SM) ex_a(8'h55); ex_sr(); ex_a(8'hA1); ex_n_(8'h5A); ex_p();
  ex_s(); ex_a(8'hA0); if (s != SM) ex_a(8'hAA); ex_p();
  check_bus(nm);
  // exact windows of 4.11.3 with t_r = t_f = t_i = t_o = 0
  check_rng({nm, " tLOW"},    mon.low_min,   mon.low_max,   (l + scl_low(s)  - 1) * TI, (l + scl_low(s))  * TI);
  check_rng({nm, " tHIGH"},   mon.high_min,  mon.high_max,  (l + scl_high(s) - 1) * TI, (l + scl_high(s)) * TI);
  check_rng({nm, " tHD;DAT"}, mon.hddat_min, mon.hddat_max, (l + thd_dat(s))      * TI, (l + thd_dat(s) + 1) * TI);
  check_min({nm, " tSU;DAT programmed"}, mon.sudat_min, (scl_low(s) - thd_dat(s) - 1) * TI);
  // limits of the standard and programmed minimum
  check_min({nm, " tLOW"},    mon.low_min,   low);
  check_min({nm, " tHIGH"},   mon.high_min,  high);
  check_min({nm, " tHD;STA"}, mon.hdsta_min, hdsta);
  check_min({nm, " tSU;STA"}, mon.susta_min, susta);
  check_min({nm, " tSU;STO"}, mon.susto_min, susto);
  check_min({nm, " tBUF"},    mon.buf_min,   tbuf);
  check_min({nm, " tSU;DAT"}, mon.sudat_min, sudat);
  check_min({nm, " 1/fSCL"},  mon.per_min,   1.0e6 / f_khz);
  check(mon.hddat_max <= vddat, $sformatf("%s tVD;DAT: %0.1f ns, maximum %0.1f ns", nm, mon.hddat_max, vddat));
  check(mon.n_meas_sr > 0 && mon.n_meas_buf > 0 && mon.n_meas_hd > 0, {nm, ": every parameter was measured"});
endtask

task automatic t_timing(); /*verilator no_inline_task*/
  //              fSCL   tLOW  tHIGH tHDSTA tSUSTA tSUSTO tBUF  tSUDAT tVDDAT
  timing_run(SM,  "Sm",  100,  4700, 4000, 4000, 4700, 4000, 4700, 250, 3450);
  timing_run(FM,  "Fm",  400,  1300,  600,  600,  600,  600, 1300, 100,  900);
  timing_run(FMP, "Fm+", 1000,  500,  260,  260,  260,  260,  500,  50,  450);
endtask

// 4.4.7, 6.6, 4.3.4
task automatic t_ctrl_hs(); /*verilator no_inline_task*/
  real l;
  int  base;
  ip_init();
  tgt.en = 1; tgt.tx_mem[0] = 8'hD1; tgt.tx_mem[1] = 8'h2E; tgt.t_hd = 30.0;
  // 6.2: SCL_HIGH, SCL_LOW as in the table (tHD;DAT is at its minimum in this mode)
  wr(A_HSCFG, 32'h3);
  ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_HS_EN);
  cmd(32'h1A0); cmd(32'h05A); cmd(32'h1A1); cmd(32'h400); cmd(32'hE00);
  wait_bus(2, 0, 40, "Hs controller code");
  check(hs_mode_o === 1'b0, "hs_mode_o = 0 during the controller code");
  wait_bus(3, 0, 10, "Sr after the controller code");
  mon.reset_timing();
  check(hs_mode_o === 1'b1, "hs_mode_o = 1 after the controller code");
  rd_bits(A_STATUS, ST_HS_ACT, ST_HS_ACT, "STATUS.HS_ACTIVE = 1");
  wait_cmpl(60, 0, "Hs transfer");
  ex_s(); ex_n_(8'h0B); ex_sr(); ex_a(8'hA0); ex_a(8'h5A); ex_sr(); ex_a(8'hA1); ex_a(8'hD1); ex_n_(8'h2E); ex_p();
  check_bus("Hs transfer");
  crx_collect(2, 5, "Hs transfer");
  check_eq("CRX entry 0", crx[0], 32'h0D1);
  check_eq("CRX entry 1", crx[1], 32'h12E);
  rd_bits(A_INTR_STAT, I_HS_DET, I_HS_DET, "HS_DET");
  rd_bits(A_CXFER, 32'hFFFF, 2, "CXFER.BYTES");
  settle();
  check(hs_mode_o === 1'b0, "hs_mode_o = 0 after the STOP");
  rd_bits(A_STATUS, ST_HS_ACT, 0, "STATUS.HS_ACTIVE = 0 after the STOP");
  check(n_cs_en > 0, "scl_cs_en_o was used in Hs-mode");
  l = lat(1);
  check_rng("Hs tLOW",    mon.low_min,   mon.low_max,   (l + 17 - 1) * TI, (l + 17) * TI);
  check_rng("Hs tHIGH",   mon.high_min,  mon.high_max,  (l + 5 - 1)  * TI, (l + 5)  * TI);
  check_rng("Hs tHD;DAT", mon.hddat_min, mon.hddat_max, (l + 1)      * TI, (l + 2)  * TI);
  check_min("Hs tLOW",    mon.low_min,   160);
  check_min("Hs tHIGH",   mon.high_min,  60);
  check_min("Hs tSU;STA", mon.susta_min, 160);
  check_min("Hs tHD;STA", mon.hdsta_min, 160);
  check_min("Hs tSU;STO", mon.susto_min, 160);
  check_min("Hs 1/fSCL",  mon.per_min,   1.0e6 / 3400.0);
  // back to F/S: the next transfer has no controller code
  clr_ev();
  cfg = CTRL_EN | CTRL_CTRL_EN;
  wr(A_CTRL, cfg);
  base = n_cs_en;
  tgt.t_hd = t_hdb();
  cmd(32'h1A0); cmd(32'h266);
  wait_cmpl(60, 0, "F/S transfer after Hs");
  ex_s(); ex_a(8'hA0); ex_a(8'h66); ex_p();
  check_bus("F/S transfer after Hs");
  check(n_cs_en == base, "scl_cs_en_o stays 0 in F/S-mode");
endtask

// 4.4.8, 6.7
task automatic t_start_byte(); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_SBYTE);
  cmd(32'h1A0); cmd(32'h277);
  wait_cmpl(80, 0, "START byte");
  ex_s(); ex_n_(8'h01); ex_sr(); ex_a(8'hA0); ex_a(8'h77); ex_p();
  check_bus("START byte");
  rd_bits(A_INTR_STAT, I_NACK, 0, "the 9th bit of the START byte is ignored");
  // HS_EN has priority over STARTBYTE_EN (4.4.7)
  clr_ev();
  tgt.t_hd = 30.0;
  cfg = CTRL_EN | CTRL_CTRL_EN | CTRL_SBYTE | CTRL_HS_EN;
  wr(A_CTRL, cfg);
  cmd(32'h1A0); cmd(32'h277);
  wait_cmpl(80, 0, "HS_EN with STARTBYTE_EN");
  ex_s(); ex_n_(8'h09); ex_sr(); ex_a(8'hA0); ex_a(8'h77); ex_p();
  check_bus("HS_EN has priority over STARTBYTE_EN");
endtask

// 4.4.6, 4.4.3, 4.6
task automatic t_arbitration(); /*verilator no_inline_task*/
  bit ok;
  ip_init();
  tgt.en = 1;
  wr(A_TADDR, 32'h0000_00BA);                     // own address 0x3A
  ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);
  // ---- lost in the address byte; the winner addresses the IP ----
  fork
    begin cmd(32'h1A0); cmd(32'h211); end
    begin
      ext.join_start(20_000, ok);
      check(ok, "START of the IP seen by the second controller");
      if (ok) begin
        xw(8'h74, 0, "winner addresses the IP");
        xw(8'h5C, 0, "winner writes to the IP");
        ext.stop();
      end
    end
  join
  settle();
  rd_bits(A_INTR_STAT, I_ARB_LOST | I_CMPL | I_TADDR | I_TSTOP, I_ARB_LOST | I_TADDR | I_TSTOP,
          "events after arbitration lost in the address");
  rd_eq(A_CSTAT, C_ARB_LOST, "CSTAT.ARB_LOST");
  rd_bits(A_STATUS, ST_CTRL_ACT, 0, "CTRL_ACTIVE = 0 after arbitration lost");
  rd_bits(A_FIFO_STAT, 32'h3F, 0, "CMD FIFO flushed");
  trx_drain();
  et_add(TG_START | 32'h74); et_add(TG_DATA | 32'h5C); et_add(TG_END);
  check_trx("role change after arbitration lost");
  ex_s(); ex_a(8'h74); ex_a(8'h5C); ex_p();
  check_bus("arbitration in the address byte");
  check(tgt.rx_cnt == 0, "nothing written to the target of the lost transfer");
  clr_ev(); wr(A_CSTAT, C_ALL);
  // ---- lost in a data byte ----
  fork
    begin cmd(32'h1A0); cmd(32'h2F0); end
    begin
      ext.join_start(20_000, ok);
      check(ok, "START of the IP seen by the second controller");
      if (ok) begin
        xw(8'hA0, 0, "same address");
        xw(8'h0F, 0, "winning data");
        ext.stop();
      end
    end
  join
  settle();
  rd_bits(A_INTR_STAT, I_ARB_LOST | I_CMPL, I_ARB_LOST, "ARB_LOST in a data byte, no CMPL");
  rd_eq(A_CSTAT, C_ARB_LOST, "CSTAT.ARB_LOST");
  ex_s(); ex_a(8'hA0); ex_a(8'h0F); ex_p();
  check_bus("arbitration in a data byte");
  clr_ev(); wr(A_CSTAT, C_ALL);
  // ---- the transfer can be repeated ----
  cmd(32'h1A0); cmd(32'h2F0);
  wait_cmpl(60, 0, "transfer after arbitration lost");
  ex_s(); ex_a(8'hA0); ex_a(8'hF0); ex_p();
  check_bus("transfer after arbitration lost");
  clr_ev();
  // ---- the target does not answer the controller of the same IP (4.5.1) ----
  cmd(32'h174); cmd(32'h222);
  wait_cmpl(60, C_NACK_ADDR, "own address");
  ex_s(); ex_n_(8'h74); ex_p();
  check_bus("own address is not ACKed");
  rd_bits(A_STATUS, ST_TRX_EMPTY | ST_TGT_ACT, ST_TRX_EMPTY, "no entry in TRX");
endtask

// 4.15.2, 4.15.6
task automatic t_cnt(); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  // ---- write of 5 bytes; raw data by 8-bit accesses ----
  cmd(32'h1A0); cmd(K_CNT | K_STOP | 32'd5);
  for (int i = 0; i < 5; i++) begin
    poll(A_STATUS, ST_CMD_FULL, 0, 100, "space in the CMD FIFO");
    wr_x(A_CMD, 32'hFFFF_FF00 | (32'hE1 + i), 4'b0001, 1'b0);
  end
  wait_cmpl(100, 0, "CNT write");
  ex_s(); ex_a(8'hA0);
  for (int i = 0; i < 5; i++) ex_a(8'hE1 + 8'(i));
  ex_p();
  check_bus("CNT write");
  rd_bits(A_CXFER, 32'hFFFF, 5, "CXFER.BYTES of a CNT write");
  clr_ev();
  // ---- read of 256 bytes (DATA = 0) ----
  for (int i = 0; i < 256; i++) tgt.tx_mem[i] = 8'(i * 7 + 3);
  tgt.tx_idx = 0;
  cmd(32'h1A1); cmd(K_CNT | K_RDLAST);
  crx_collect(256, 4000, "CNT read of 256 bytes");
  wait_cmpl(40, 0, "CNT read of 256 bytes");
  begin
    int bad;
    bad = 0;
    for (int i = 0; i < 256; i++)
      if (crx[i] !== (32'({24'h0, 8'(i * 7 + 3)}) | (i == 255 ? 32'h100 : 32'h0))) bad++;
    check(bad == 0, $sformatf("CNT read of 256 bytes: %0d wrong CRX entries", bad));
  end
  ex_s(); ex_a(8'hA1);
  for (int i = 0; i < 255; i++) ex_a(8'(i * 7 + 3));
  ex_n_(8'(255 * 7 + 3)); ex_p();
  check_bus("CNT read of 256 bytes");
  rd_bits(A_CXFER, 32'hFFFF, 256, "CXFER.BYTES of a CNT read");
endtask

// 4.15.4, 4.19.4
task automatic t_quick(); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1; tgt.tx_mem[0] = 8'hFF; tgt.tx_mem[1] = 8'h00;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1_03A1);
  wait_cmpl(40, 0, "Quick Command read");
  ex_s(); ex_a(8'hA1); ex_p();
  check_bus("Quick Command read");
  clr_ev();
  cmd(32'h3A0);
  wait_cmpl(40, 0, "Quick Command write");
  ex_s(); ex_a(8'hA0); ex_p();
  check_bus("Quick Command write");
  clr_ev();
  // the target pulls SDA in the first data bit: read the byte, NACK, STOP
  tgt.tx_idx = 1;
  cmd(32'h1_03A1);
  wait_cmpl(60, C_QUICK_ERR, "Quick Command read with SDA low");
  ex_s(); ex_a(8'hA1); ex_n_(8'h00); ex_p();
  check_bus("Quick Command read with SDA low");
  rd_bits(A_STATUS, ST_CRX_EMPTY, ST_CRX_EMPTY, "Quick Command: nothing written to CRX");
  // address-read with STOP but QUICK = 0: one dummy byte
  clr_ev(); wr(A_CSTAT, C_ALL);
  tgt.tx_idx = 0;
  cmd(32'h3A1);
  wait_cmpl(60, 0, "address-read with STOP, QUICK = 0");
  ex_s(); ex_a(8'hA1); ex_n_(8'hFF); ex_p();
  check_bus("address-read with STOP, QUICK = 0");
  rd_bits(A_STATUS, ST_CRX_EMPTY, ST_CRX_EMPTY, "dummy byte is not written to CRX");
  rd_bits(A_CXFER, 32'hFFFF, 0, "dummy byte is not counted in CXFER");

  // ---- target role ----
  ip_init();
  wr(A_TADDR, 32'h0000_00BA);
  wr(A_TCFG, TC_QUICK);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  ext.start(); xw(8'h75, 0, "Quick read to the IP"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_QUICK | I_TADDR | I_TSTOP | I_TX_REQ | I_TTX_UNF, I_QUICK | I_TADDR | I_TSTOP,
          "events of a Quick Command read");
  rd_bits(A_TSTAT, 32'hFF, 32'hBA, "TSTAT.RW = 1, MATCH_ADDR");
  clr_ev();
  ext.start(); xw(8'h74, 0, "Quick write to the IP"); ext.stop();
  settle();
  rd_bits(A_INTR_STAT, I_QUICK | I_TADDR | I_TSTOP, I_QUICK | I_TADDR | I_TSTOP,
          "events of a Quick Command write");
  rd_bits(A_TSTAT, 32'hFF, 32'h3A, "TSTAT.RW = 0, MATCH_ADDR");
  trx_drain();
  et_add(TG_START | 32'h75); et_add(TG_END); et_add(TG_START | 32'h74); et_add(TG_END);
  check_trx("Quick Commands");
endtask
