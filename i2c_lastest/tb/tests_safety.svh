//------------------------------------------------------------------------------
// Tests 61-65: functional safety, SAFETY_LVL >= 1 (chapter 12, 5.2.44-5.2.56, R33-R37)
// The parity of the outputs and the two-wire codes are checked by apb_i2c_checker in every test.
//------------------------------------------------------------------------------
localparam logic [31:0] SF_GO = 32'h8000_0000;
localparam logic [31:0] SFC_ALL = SFC_APB | SFC_DMA | SFC_BUS | SFC_PAD | SFC_WDG | SFC_CLK;

function automatic bit no_safety(); /*verilator no_inline_task*/
  if (SAFETY_LVL == 0) skipped = 1;
  return SAFETY_LVL == 0;
endfunction

task automatic sf_eq(input logic [31:0] exp, input string msg); /*verilator no_inline_task*/
  settle();
  rd_eq(A_SF_FSTAT, exp, {msg, ": SF_FSTAT"});
endtask

// 5.2.44-5.2.56, 12.9, R37
task automatic t_sf_regs(); /*verilator no_inline_task*/
  logic [11:0] ka [0:9], ca [0:9];
  logic [31:0] d;
  if (no_safety()) return;
  hw_reset();
  rd_eq(A_SF_CAP,    SAFETY_LVL == 2 ? 32'h212 : 32'h1, "SF_CAP");
  rd_eq(A_SF_KEY,    0,             "reset value SF_KEY");
  rd_eq(A_SF_CTRL,   0,             "reset value SF_CTRL");
  rd_eq(A_SF_FSTAT,  0,             "reset value SF_FSTAT");
  rd_eq(A_SF_FFI,    0,             "reset value SF_FFI");
  rd_eq(A_SF_FEN,    32'h0003_FFFF, "reset value SF_FEN");
  rd_eq(A_SF_SEN,    32'h0003_D0BE, "reset value SF_SEN");
  rd_eq(A_SF_IEN,    0,             "reset value SF_IEN");
  rd_eq(A_SF_CECNT,  32'h0000_0800, "reset value SF_CECNT");
  rd_eq(A_SF_WDG,    32'h0000_3568, "reset value SF_WDG");
  rd_eq(A_SF_PAD,    32'h0000_0C40, "reset value SF_PAD");
  rd_eq(A_SF_CLK,    32'h0000_0400, "reset value SF_CLK");
  rd_eq(A_SF_CLKLIM, 32'h0440_03C0, "reset value SF_CLKLIM");
  rd_eq(A_SF_INJ,    0,             "reset value SF_INJ");
  rd_eq(A_SF_TEST,   0,             "reset value SF_TEST");
  rd_eq(A_SF_STAT,   32'h8,         "SF_STAT.RSTF after reset");
  check(sf_fault_p_o === 2'b01 && sf_fault_i_o === 2'b01 && sf_safe_o === 1'b0, "no fault after reset");
  wr(A_SF_STAT, 32'h8); cfg_sync();
  rd_eq(A_SF_STAT, 0, "RSTF cleared by W1C");
  // ---- closed lock: every register of 12.9 refuses the write ----
  ka = '{A_SF_CTRL, A_SF_FEN, A_SF_SEN, A_SF_CECNT, A_SF_WDG, A_SF_PAD, A_SF_CLK, A_SF_CLKLIM, A_SF_INJ, A_SF_TEST};
  foreach (ka[i]) begin
    rd(ka[i], d);
    wr_x(ka[i], ~d, 4'hF, 1'b1);
    rd_eq(ka[i], d, "locked register unchanged");
    rd_bits(A_SF_FSTAT, 32'h1 << F_LOCK_ERR, 32'h1 << F_LOCK_ERR, "LOCK_ERR");
    wr(A_SF_FSTAT, '1);
  end
  // ---- key: only the exact value with all bytes opens ----
  wr(A_SF_KEY, 32'h5AFE_12C1);               rd_eq(A_SF_KEY, 0, "wrong key");
  wr_x(A_SF_KEY, SF_KEY_OPEN, 4'h7, 1'b0);   rd_eq(A_SF_KEY, 0, "key with a missing byte");
  wr(A_SF_KEY, SF_KEY_OPEN);                 rd_eq(A_SF_KEY, 1, "lock open");
  wr(A_SF_WDG, 32'h1234); cfg_sync();        rd_eq(A_SF_WDG, 32'h1234, "SF_WDG writable with the lock open");
  // ---- CFG_LOCK: configuration refused, run-time registers accepted ----
  wr(A_SF_CTRL, SFC_CFG_LOCK); cfg_sync();
  wr(A_SF_KEY, 0);
  ca = '{A_TADDR, A_TCFG, A_HSCFG, A_FILTER, A_TIMEOUT, A_DEVID, A_TIM_SCL, A_BUSIDLE, A_RECOV, A_CLKGATE};
  foreach (ca[i]) begin
    rd(ca[i], d);
    wr_x(ca[i], ~d, 4'hF, 1'b1);
    rd_eq(ca[i], d, $sformatf("CFG_LOCK: register 0x%03h unchanged", ca[i]));
  end
  wr(A_SF_FSTAT, '1);
  wr(A_FIFO_CTRL, 0); wr(A_INTR_EN, 0); wr(A_WAKE_CTRL, 0); wr(A_CSTAT, 0); wr(A_CTRL, 0);
  if (ASYNC_CLK) begin
    wr_x(A_CLKMON, 32'h0100_0000, 4'b1000, 1'b0);  // LOST is never locked
    wr_x(A_CLKMON, 32'h0101_0100, 4'b1111, 1'b1);
    wr(A_SF_FSTAT, '1);
  end
  sf_eq(0, "run-time registers are not locked");
  // ---- R37: no injection with the lock closed; closing the lock cancels a pending one ----
  wr_x(A_SF_INJ, SF_GO | 32'(F_FSM_PE), 4'hF, 1'b1);
  sf_eq(32'h1 << F_LOCK_ERR, "injection with the lock closed");
  wr(A_SF_FSTAT, '1);
  wr(A_SF_KEY, SF_KEY_OPEN);
  wr(A_SF_INJ, SF_GO | 32'(F_BUS_DAT));           // needs a transfer, so it stays pending
  rd_bits(A_SF_INJ, SF_GO, SF_GO, "injection pending");
  wr(A_SF_KEY, 0);
  poll(A_SF_INJ, SF_GO, 0, 2, "R37: closing the lock cancels the injection");
  sf_eq(0, "cancelled injection");
  // ---- rows that do not exist ----
  wr(A_SF_KEY, SF_KEY_OPEN);
  for (int id = 0; id < 32; id++)
    if ((id > 17 && id != F_FIFO_CE) || (SAFETY_LVL < 2 && id inside {F_LS_P, F_LS_I, F_LS_CMP})) begin
    wr(A_SF_INJ, SF_GO | id);
    poll(A_SF_INJ, SF_GO, 0, 1, $sformatf("ID %0d does not exist: GO = 0", id));
  end
  wr(A_SF_INJ, SF_GO | (32'd21 << 8) | 32'(F_FSM_PE));
  poll(A_SF_INJ, SF_GO, 0, 1, "ARG 21 of FSM_PE does not exist: GO = 0");
  sf_eq(0, "rows that do not exist set no bit");
endtask

// Loopback (12.8, 6.29): the controller and the target of the IP talk to each other
task automatic sf_loop_init(input logic [31:0] sen); /*verilator no_inline_task*/
  ip_init();
  wr(A_TADDR, 32'h0000_00BA);
  if (SMBUS_EN) wr(A_SMB_CTRL, SC_BLK_MAX | SC_SMBUS);
  wr(A_CLKMON, 32'h0001_0020);
  sf_enable();
  sf_on = 0;                                      // faults are created on purpose
  wr(A_SF_SEN, sen);
  wr(A_SF_WDG, 32'h4);
  wr(A_SF_TEST, 32'h2);
  wr(A_SF_IEN, 32'h0307_FFFF);
  ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);
  wr(A_SF_FSTAT, '1);
endtask

task automatic loop_xfer(input bit good, input string msg); /*verilator no_inline_task*/
  logic [31:0] d, s;
  logic e;
  int   w;
  real  t0;
  wr(A_TTXDATA, 32'h05C);
  wr(A_CMD, 32'h174); wr(A_CMD, 32'h0A5); wr(A_CMD, 32'h175); wr(A_CMD, 32'hE00);
  t0 = $realtime;
  rd(A_STATUS, s);
  while (((s & (ST_CMD_EMPTY | ST_CTRL_ACT | ST_CTRL_WAIT)) !== ST_CMD_EMPTY) && $realtime - t0 < 80_000) rd(A_STATUS, s);
  settle();
  if (good) begin
    rd_eq(A_CSTAT, 0, {msg, ": CSTAT of a loopback transfer"});
    trx_drain();
    et_add(TG_START | 32'h74); et_add(32'hA5); et_add(TG_RSTART | 32'h75); et_add(TG_END);
    check_trx({msg, ": loopback, controller to target"});
    crx_collect(1, 5, msg);
    check_eq({msg, ": loopback, target to controller"}, crx[0], 32'h15C);
    clr_ev();
  end else begin
    for (int i = 0; i < 6; i++) begin
      apb.access(1'b0, A_CRXDATA, 0, 0, d, e, w);
      apb.access(1'b0, A_TRXDATA, 0, 0, d, e, w);
    end
  end
endtask

task automatic sf_clear(input string msg); /*verilator no_inline_task*/        // 6.30, steps 2-4
  wr(A_CTRL, 0); cfg_sync();
  wr(A_CTRL, CTRL_SWRST); poll(A_CTRL, CTRL_SWRST, 0, 5, {msg, ": SWRST"});
  if (ASYNC_CLK) wr_x(A_CLKMON, 32'h0100_0000, 4'b1000, 1'b0);
  clr_ev(); wr(A_CSTAT, C_ALL);
  wr(A_SF_FSTAT, '1); cfg_sync();
  wr(A_SF_STAT, 32'h5); cfg_sync(); settle();
  rd_bits(A_SF_STAT, 32'h7, 0, {msg, ": SAFE, FLT_P, FLT_I cleared"});
  rd_eq(A_SF_FSTAT, 0, {msg, ": SF_FSTAT cleared"});
  rd_eq(A_SF_FFI, 0, {msg, ": SF_FFI cleared"});
  check(sf_fault_p_o === 2'b01 && sf_fault_i_o === 2'b01, {msg, ": outputs report no fault"});
  mon.reset_state();
  ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);
endtask

// One row of the table in 12.8. act: 0 none, 1 loopback transfer, 2 APB read, 3 WAKE_STAT write,
// 4 wait for the clock monitors, 5 end handshake with DMA channel arg
task automatic inj(input int id, input int arg, input int act, input logic [7:0] im, input logic [7:0] info); /*verilator no_inline_task*/
  string nm;
  logic [31:0] d;
  logic e;
  int   w;
  nm = $sformatf("injection ID %0d ARG 0x%02h", id, arg);
  wr(A_SF_INJ, SF_GO | (32'(arg) << 8) | 32'(id));
  case (act)
    1: loop_xfer(0, nm);
    2: begin
         apb.access(1'b0, A_VERSION, 0, 0, d, e, w);
         check(e === 1'b1 && d === 0, {nm, ": PSLVERR = 1, data 0"});
       end
    3: wr(A_WAKE_STAT, 0);
    4: repeat (3000) @(posedge PCLK);
    5: begin
         @(posedge PCLK) #0.1 begin dma_end_req[arg] = 1'b1; dma_pe_exp[arg] = 1'b1; end
         @(posedge PCLK) #0.1 begin dma_end_req[arg] = 1'b0; dma_pe_exp[arg] = 1'b0; end
       end
    default: ;
  endcase
  poll(A_SF_FSTAT, 32'h1 << id, 32'h1 << id, 30, {nm, ": SF_FSTAT"});
  rd_bits(A_SF_FFI, 32'h9F, 32'h80 | 32'(id), {nm, ": SF_FFI.ID, VALID"});
  rd_bits(A_SF_FFI, 32'(im) << 8, 32'(info) << 8, {nm, ": SF_FFI.INFO"});
  repeat (4) @(posedge PCLK); #1;
  check(sf_irq_o === 1'b1, {nm, ": sf_irq_o"});
  if (id <= 18) check(sf_fault_p_o === 2'b10, {nm, ": sf_fault_p_o = 10"});
  rd_bits(A_SF_INJ, SF_GO, 0, {nm, ": GO = 0 after the injection"});
  sf_clear(nm);
endtask

// 12.6, 12.7, 12.8, 6.29
task automatic t_sf_inject(); /*verilator no_inline_task*/
  if (no_safety()) return;
  sf_loop_init(0);
  loop_xfer(1, "before the injections");
  check(mon.n_ev == 0, "loopback: nothing on the pads");
  sf_eq(0, "loopback transfer without a fault");
  inj(F_APB_PE, 0, 2, 0, 0);
  inj(F_CFG_PE, 'h10, 0, 8'hFF, 8'h10);
  inj(F_CFG_PE, 'h03, 0, 8'hFF, 8'h03);
  for (int i = 0; i < 16; i++) if (i != 8 || SMBUS_EN) inj(F_CFGI_PE, i, 0, 8'hFF, 8'(i));
  for (int i = 0; i < 4; i++) begin
    inj(F_FIFO_UE, i, 1, 8'h07, 8'(i));
    inj(F_FIFO_UE, 'h80 | i, 0, 8'h07, 8'(4 | i));
    inj(F_FIFO_UE, 'h84 | i, 0, 8'h07, 8'(4 | i));
    inj(F_FIFO_CE, i | 4, 1, 8'h07, 8'(i));
  end
  if (ASYNC_CLK) begin
    inj(F_CDC_ERR, 0, 3, 8'hFF, 0);
    inj(F_CDC_ERR, 1, 1, 8'hFF, 1);
    for (int i = 2; i < 6; i++) inj(F_CDC_ERR, i, 0, 8'hFF, 8'(i));
    inj(F_CLK_LOST, 0, 4, 0, 0);
    inj(F_CLK_RATIO, 0, 4, 8'hFF, 1);
    inj(F_CLK_RATIO, 1, 4, 8'hFF, 0);
  end
  for (int i = 0; i < 21; i++)
    if ((i != 11 || SMBUS_EN) && (i != 19 || SMBUS_EN) && !(i inside {12, 13} && DMA_CH < 1) && !(i inside {14, 15} && DMA_CH < 2))
      inj(F_FSM_PE, i, 0, 8'hFF, 8'(i));
  inj(F_FSM_PE, 31, 0, 8'hFF, 31);
  for (int k = 0; k < (SMBUS_EN ? 4 : 3); k++) inj(F_BUS_DAT, (k << 3) | 2, 1, 8'(1 << k), 8'(1 << k));
  inj(F_BUS_DRV, 0, 1, 8'h04, 0);
  inj(F_BUS_DRV, 1, 1, 8'h04, 8'h04);
  inj(F_PAD_SCL, 0, 1, 0, 0);
  inj(F_PAD_SDA, 0, 1, 0, 0);
  inj(F_WDG_TO, 0, 1, 0, 0);
  for (int c = 0; c < DMA_CH; c++) inj(F_DMA_PE, c, 5, 0, 0);
  // ---- threshold of corrected errors ----
  wr(A_SF_CECNT, 32'h0001_0200);
  for (int i = 0; i < 2; i++) begin
    wr(A_SF_INJ, SF_GO | (32'd4 << 8) | 32'(F_FIFO_CE));
    loop_xfer(1, "corrected error in the CMD FIFO");
  end
  rd_bits(A_SF_CECNT, 32'hFF, 2, "SF_CECNT.CNT");
  rd_bits(A_SF_FSTAT, 32'h1 << F_CE_THR, 32'h1 << F_CE_THR, "CE_THR");
  check(sf_ce_o === 1'b1, "sf_ce_o");
  sf_clear("CE_THR");
  if (SAFETY_LVL == 2) begin
    wr(A_SF_TEST, 32'h3);
    poll(A_SF_TEST, 32'h600, 32'h600, 20, "self-test of the comparators: DONE and OK");
    wr(A_SF_TEST, 32'h202);
    sf_eq(0, "self-test of the comparators");
    // the copies are not disturbed, only the comparator input
    for (int g = 0; g < 8; g++) inj(F_LS_P, g << 5, 0, 8'hFF, 8'(g));
    if (ASYNC_CLK) for (int g = 0; g < 8; g++) inj(F_LS_I, g << 5, 0, 8'hFF, 8'(g));
    inj(F_LS_CMP, 0, 0, 8'hFF, 0);
    if (ASYNC_CLK) inj(F_LS_CMP, 1, 0, 8'hFF, 0);
  end
  loop_xfer(1, "after the injections");
  if (ASYNC_CLK) for (int i = 0; i < 2; i++) begin   // only a hardware reset ends RST_ERR
    sf_loop_init(0);
    wr(A_SF_INJ, SF_GO | (i << 8) | 32'(F_RST_ERR));
    poll(A_SF_FSTAT, 32'h1 << F_RST_ERR, 32'h1 << F_RST_ERR, 5, "RST_ERR by injection");
    rd_bits(A_SF_FFI, 32'hFF9F, (i << 8) | 32'h80 | 32'(F_RST_ERR), "SF_FFI of RST_ERR");
  end
endtask

// 12.7, 6.30, R33, R34
task automatic t_sf_safe(); /*verilator no_inline_task*/
  int src [0:5];
  real t0;
  if (no_safety()) return;
  src = '{F_FSM_PE, F_CFGI_PE, F_CFG_PE, F_BUS_DRV, F_FIFO_UE, F_CDC_ERR};
  foreach (src[i]) for (int ph = 0; ph < 3; ph++) begin
    int arg;
    if (src[i] == F_CDC_ERR && !ASYNC_CLK) continue;
    arg = src[i] == F_FIFO_UE ? 'h80 : src[i] == F_CDC_ERR ? 2 : src[i] == F_BUS_DRV ? 1 : 0;
    ip_init();
    tgt.en = 1;
    sf_enable(); sf_on = 0;
    ip_enable(CTRL_EN | CTRL_CTRL_EN);
    cmd(32'h1A0); cmd(32'h000); cmd(32'h000); cmd(32'h200);
    wait_falls(ph == 0 ? 2 : ph == 1 ? 9 : 15, 40, "phase of the transfer");
    wr(A_SF_INJ, SF_GO | (arg << 8) | src[i]);
    t0 = $realtime;
    while (!(sf_fault_p_o === 2'b10 || sf_fault_i_o === 2'b10) && $realtime - t0 < 20_000) #1;
    check(sf_fault_p_o === 2'b10 || sf_fault_i_o === 2'b10, $sformatf("fault %0d reported on a fault output", src[i]));
    #(2 * tp + (SYNC_STAGES + 1) * TI + 3 * TI);
    check({scl_oe_o, sda_oe_o, scl_cs_en_o, ufm_pp_en_o, smbalert_oe_o} === 5'b0,
          $sformatf("R33: fault %0d in phase %0d: every pad output is 0", src[i], ph));
    settle();
    check(sf_safe_o === 1'b1, "sf_safe_o = 1");
    rd_bits(A_SF_STAT, 32'h3, 32'h3, "SF_STAT.SAFE, FLT_P");
    rd_bits(A_INTR_STAT, I_CMPL, 0, "no CMPL in the safe state");
    #20_000 check({scl_oe_o, sda_oe_o} === 2'b0 && scl === 1'b1, "the bus stays released");
    wr(A_SF_STAT, 32'h5); cfg_sync();
    rd_bits(A_SF_STAT, 32'h1, 32'h1, "SAFE cannot be cleared while the fault bit is set");
    tgt.reset();
    sf_clear("recovery 6.30");
    cmd(32'h1A0); cmd(32'h25A);
    wait_cmpl(60, 0, "transfer after the recovery");
    ex_s(); ex_a(8'hA0); ex_a(8'h5A); ex_p(); check_bus("transfer after the recovery");
  end
  // ---- a fault that is not selected in SF_SEN does not stop the bus ----
  ip_init(); tgt.en = 1;
  sf_enable(); sf_on = 0;
  wr(A_SF_SEN, 0);
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A0); cmd(32'h25A);
  wait_falls(4, 40, "transfer running");
  wr(A_SF_INJ, SF_GO | 32'(F_FSM_PE));
  wait_cmpl(60, 0, "fault with SF_SEN = 0");
  check(sf_safe_o === 1'b0, "SF_SEN = 0: no safe state");
  // ---- real reset of one domain only (12.6.10) ----
  if (ASYNC_CLK) begin
    ip_init(); sf_enable(); sf_on = 0;
    I2C_RSTn = 0; #50; @(posedge I2C_CLK) #0.1 I2C_RSTn = 1;
    settle();
    rd_bits(A_SF_FSTAT, 32'h1 << F_RST_ERR, 32'h1 << F_RST_ERR, "RST_ERR after a reset of I2C_RSTn alone");
    check(sf_safe_o === 1'b1, "RST_ERR: safe state");
  end
endtask

// 12.6.1, 12.6.11: wrong parity on the inputs; 12.6.6, 12.6.7, 12.6.8: faults on the bus
task automatic t_sf_inputs(); /*verilator no_inline_task*/
  logic [31:0] d;
  logic e;
  int   w;
  logic [7:0] info;
  if (no_safety()) return;
  ip_init();
  sf_enable(); sf_on = 0;
  for (int b = 0; b < 10; b++) for (int we = 0; we < 2; we++) begin
    if (b >= 5 && we == 0) continue;                  // PWDATA and PSTRB are checked on a write only
    info = b == 0 ? 1 : b == 1 ? 2 : b == 2 ? 4 : b < 5 ? 8 : b < 9 ? 16 : 32;
    wr(A_FIFO_CTRL, 32'h0102_0304);
    apb.chk_err = 10'(1 << b);
    apb.access(1'(we), A_FIFO_CTRL, 32'h0A0B_0C0D, 4'hF, d, e, w);
    check(e === 1'b1, $sformatf("parity error %0d, write %0d: PSLVERR", b, we));
    if (we == 0) check(d === 0, "parity error: the read returns 0");
    rd_eq(A_FIFO_CTRL, 32'h0102_0304, "parity error: the write has no effect");
    rd_bits(A_SF_FSTAT, 32'h1, 32'h1, "APB_PE");
    rd_bits(A_SF_FFI, 32'(info) << 8, 32'(info) << 8, "SF_FFI.INFO of APB_PE");
    wr(A_SF_FSTAT, '1);
  end
  @(posedge PCLK) #0.1 apb.bad_idle = 1;
  @(posedge PCLK) #0.1 apb.bad_idle = 0;
  repeat (4) @(posedge PCLK);
  rd_bits(A_SF_FSTAT, 32'h1, 32'h1, "wrong PSELCHK with PSEL = 0 sets APB_PE");
  wr(A_SF_FSTAT, '1);
  wr(A_SF_CTRL, SFC_ALL & ~SFC_APB); cfg_sync();
  apb.chk_err = 10'h3FF;
  rd_eq(A_VERSION, IP_VERSION, "APBCHK_EN = 0: the check inputs are ignored");
  sf_eq(0, "APBCHK_EN = 0");
  // ---- DMA: wrong parity is treated as no end_req ----
  if (DMA_CH > 0) begin
    dma_chk_bad[0] = 1;
    @(posedge PCLK) #0.1 begin dma_end_req[0] = 1'b1; dma_pe_exp[0] = 1'b1; end
    @(posedge PCLK) #0.1 begin dma_end_req[0] = 1'b0; dma_pe_exp[0] = 1'b0; end
    repeat (4) @(posedge PCLK);
    dma_chk_bad[0] = 0;
    rd_bits(A_SF_FSTAT, 32'h1 << F_DMA_PE, 32'h1 << F_DMA_PE, "DMA_PE");
    rd_bits(A_DMA_STAT, DS_END, 0, "end_req with wrong parity is ignored");
  end
  // ---- pad monitor: the SDA output is disconnected ----
  ip_init(); tgt.en = 1;
  sf_enable(); sf_on = 0;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cut_sda = 1;
  cmd(32'h1A0); cmd(32'h255);
  poll(A_SF_FSTAT, 32'h1 << F_PAD_SDA, 32'h1 << F_PAD_SDA, 20, "PAD_SDA with an open SDA output");
  // ---- watchdog: the software supplies no further command ----
  ip_init(); tgt.en = 1;
  sf_enable(); sf_on = 0;
  wr(A_SF_WDG, 32'h8); cfg_sync();                // 20.5 us
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  cmd(32'h1A0); cmd(32'h055);
  wait_ev(I_CMD_STALL, 60, "the controller waits for a command");
  #15_000 rd_bits(A_SF_FSTAT, 32'h1 << F_WDG_TO, 0, "no WDG_TO before the limit");
  poll(A_SF_FSTAT, 32'h1 << F_WDG_TO, 32'h1 << F_WDG_TO, 10, "WDG_TO");
  // ---- clock ratio outside the limits ----
  if (ASYNC_CLK) begin
    ip_init();
    sf_enable(); sf_on = 0;
    ip_enable(CTRL_EN);
    repeat (5000) @(posedge PCLK);
    sf_eq(0, "correct clock ratio");
    tp = TP * 1.1;
    repeat (5000) @(posedge PCLK);
    rd_bits(A_SF_FSTAT, 32'h1 << F_CLK_RATIO, 32'h1 << F_CLK_RATIO, "CLK_RATIO after a 10 % change of PCLK");
    tp = TP;
  end
endtask

// 12.14, R35, R36: functional tests again with every mechanism on
task automatic t_sf_noalarm(); /*verilator no_inline_task*/
  if (no_safety()) return;
  sf_all = 1;
  t_ctrl_write(); t_ctrl_read(); t_ctrl_wr_rd(); t_cnt(); t_ctrl_hs(); t_start_byte(); t_arbitration();
  t_tgt_rx(); t_tgt_tx(); t_tgt_stretch(); t_addr10(); t_tgt_hs(); t_tgt_arb();
  t_rand_ctrl(); t_rand_tgt();
  if (SMBUS_EN) begin t_pec_ctrl(); t_pec_tgt(); t_tack(); t_ara(); t_smb_proto(); end
  if (ARP_EN) t_arp();
  if (DMA_CH > 0) t_dma_ctrl();
  hw_reset();
  sf_all = 0;
endtask
