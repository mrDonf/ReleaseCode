//------------------------------------------------------------------------------
// Tests 39-42: soft reset, wake-up, clock monitor, bus override
//------------------------------------------------------------------------------

// 5.2.1, 6.1.2, R21
task automatic t_swrst(); /*verilator no_inline_task*/
  ip_init();
  tgt.en = 1;
  wr(A_TADDR, 32'h0000_00BA);
  wr(A_INTR_EN, I_NACK);
  ip_enable(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);
  cmd(32'h1A0); cmd(32'h000); cmd(32'h000); cmd(32'h200);
  wr(A_TTXDATA, 32'h12);
  wait_bus(2, 4, 40, "transfer to be interrupted");
  wr(A_CTRL, CTRL_SWRST | CTRL_HS_EN | CTRL_SBYTE);
  poll(A_CTRL, CTRL_SWRST, 0, 5, "SWRST returns to 0");
  check(scl_oe_o === 1'b0 && sda_oe_o === 1'b0, "SCL and SDA released by SWRST");
  rd_eq(A_CTRL, CTRL_HS_EN | CTRL_SBYTE, "CTRL after SWRST");
  poll(A_STATUS, '1, 32'h0000_AA00, 2, "STATUS after SWRST");
  rd_eq(A_FIFO_STAT, 0, "all FIFOs empty after SWRST");
  rd_eq(A_INTR_STAT, 32'h0000_0201, "INTR_STAT after SWRST");
  rd_eq(A_CSTAT, 0, "CSTAT after SWRST");
  rd_eq(A_TSTAT, 0, "TSTAT after SWRST");
  rd_eq(A_CXFER, 0, "CXFER after SWRST");
  rd_eq(A_INTR_EN, I_NACK, "INTR_EN retained");
  rd_eq(A_TADDR, 32'h0000_00BA, "TADDR retained");
  rd_eq(A_TIM_SCL, {16'(scl_high(fsp)), 16'(scl_low(fsp))}, "TIM_SCL retained");
  rd_eq(A_BUSIDLE, busidle(fsp), "BUSIDLE retained");
  // ---- works again after a new enable, nothing left of the old transfer ----
  #300 mon.reset_state();
  tgt.rx_cnt = 0;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  quiet();
  check(mon.n_fall == 0, "the old transfer does not continue");
  cmd(32'h1A0); cmd(32'h29C);
  wait_cmpl(60, 0, "transfer after SWRST");
  ex_s(); ex_a(8'hA0); ex_a(8'h9C); ex_p();
  check_bus("transfer after SWRST");
endtask

// 4.25, 6.26
task automatic t_wakeup(); /*verilator no_inline_task*/
  tgt_init(TC_GC_EN);
  wr(A_WAKE_CTRL, 32'h1);                         // ADDR
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  if (ASYNC_CLK) begin                            // with one clock, PCLK has to run
    @(negedge PCLK) pclk_run = 0;
    #100;
  end
  ext.start(); xw(8'h20, 1, "other device"); xw(8'h74, 1, "data of another device"); ext.stop();
  #300 check(wakeup_o === 1'b0, "no wake-up for another address");
  ext.start(); xw(8'h74, 0, "own address"); #300;
  check(wakeup_o === 1'b1, "wakeup_o = 1 after the own address");
  xw(8'h5A, 0, "data received without PCLK"); ext.stop();
  #200 check(wakeup_o === 1'b1, "wakeup_o is a level");
  pclk_run = 1;
  settle();
  rd_eq(A_WAKE_STAT, 32'h1, "WAKE_STAT.ADDR");
  rd_bits(A_INTR_STAT, I_TADDR | I_TSTOP, I_TADDR | I_TSTOP, "events arrive after PCLK runs again");
  trx_drain();
  et_add(TG_START | 32'h74); et_add(32'h5A); et_add(TG_END);
  check_trx("data received without PCLK");
  wr(A_WAKE_STAT, 32'h1); cfg_sync();
  rd_eq(A_WAKE_STAT, 0, "WAKE_STAT cleared by W1C");
  check(wakeup_o === 1'b0, "wakeup_o = 0 after the clear");
  // ---- general call ----
  wr(A_WAKE_CTRL, 32'h2); cfg_sync();
  ext.start(); xw(8'h74, 0, "own address"); ext.stop(); settle();
  rd_eq(A_WAKE_STAT, 0, "source ADDR disabled");
  ext.start(); xw(8'h00, 0, "general call"); ext.stop(); settle();
  rd_eq(A_WAKE_STAT, 32'h2, "WAKE_STAT.GC");
  wr(A_WAKE_STAT, 32'h1F); cfg_sync();
  // ---- START ----
  wr(A_WAKE_CTRL, 32'h4); cfg_sync();
  ext.start(); settle();
  rd_eq(A_WAKE_STAT, 32'h4, "WAKE_STAT.START");
  wr(A_WAKE_STAT, 32'h1F); cfg_sync();
  xw(8'h20, 1, "other device"); ext.restart(); settle();
  rd_eq(A_WAKE_STAT, 0, "a Repeated START does not count");
  xw(8'h20, 1, "other device"); ext.stop();
endtask

// 4.13.7, 5.2.42, 6.27, R19, R28
task automatic t_clkmon(); /*verilator no_inline_task*/
  logic [31:0] d;
  logic e;
  int   w;
  real  t0;
  if (!ASYNC_CLK) begin skipped = 1; return; end
  tgt_init(0);
  wr(A_CLKMON, 32'h0001_0010);                    // LIM = 16: 256 PCLK cycles
  wr(A_INTR_EN, I_CLK_LOST);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  repeat (600) @(posedge PCLK);
  rd_bits(A_INTR_STAT, I_CLK_LOST, 0, "no CLK_LOST while I2C_CLK runs");
  // ---- background check ----
  @(negedge I2C_CLK) i2c_clk_run = 0;
  t0 = $realtime;
  wait_ev(I_CLK_LOST, 10, "CLK_LOST by the background check");
  check($realtime - t0 <= (32 * 16 + 40) * TP, "R28: CLK_LOST within 32 x LIM PCLK cycles");
  rd_bits(A_CLKMON, 32'h0300_0000, 32'h0300_0000, "CLKMON.LOST and STALL");
  repeat (3) @(posedge PCLK); #1;
  check(irq_o === 1'b1 && irq_err_o === 1'b1, "CLK_LOST drives irq_err_o");
  rd(A_TCFG, d);
  wr_x(A_TCFG, ~d, 4'hF, 1'b1);                   // PSLVERR while STALL = 1
  rd_eq(A_TCFG, d, "a write refused with PSLVERR does not change the register");
  wr(A_FIFO_CTRL, 32'h0000_0003);
  rd_eq(A_FIFO_CTRL, 32'h0000_0003, "registers of the PCLK domain stay writable");
  // ---- the clock comes back ----
  i2c_clk_run = 1;
  poll(A_CLKMON, 32'h0200_0000, 0, 10, "STALL returns to 0");
  rd_bits(A_CLKMON, 32'h0100_0000, 32'h0100_0000, "LOST stays 1 until W1C");
  wr(A_CLKMON, 32'h0100_0010);                    // clear LOST, BG_EN = 0
  rd_eq(A_CLKMON, 32'h0000_0010, "CLKMON after W1C of LOST");
  wr(A_INTR_STAT, I_CLK_LOST);
  ext.start(); xw(8'h74, 0, "own address after the clock returned"); ext.stop();
  // ---- BG_EN = 0: only a handshake detects the lost clock, the APB does not hang ----
  @(negedge I2C_CLK) i2c_clk_run = 0;
  repeat (600)                                   // longer than 32 x LIM
    @(posedge PCLK);
  rd_bits(A_INTR_STAT, I_CLK_LOST, 0, "no background check with BG_EN = 0");
  wr(A_TCFG, 32'h1);                              // accepted, but never completes
  apb.access(1'b1, A_TCFG, 32'h4, 4'hF, d, e, w);
  check(e === 1'b1, "the second write returns PSLVERR");
  check(w > 0 && w <= 16 * 16 + 2, $sformatf("R19: %0d wait states, at most 16 x LIM + 2", w));
  rd_bits(A_INTR_STAT, I_CLK_LOST, I_CLK_LOST, "CLK_LOST by a handshake");
  i2c_clk_run = 1;
  poll(A_CLKMON, 32'h0200_0000, 0, 10, "STALL returns to 0");
  poll(A_STATUS, ST_CFG_BUSY, 0, 5, "the first write completes after the clock returned");
  rd_eq(A_TCFG, 32'h1, "only the first write took effect");
endtask

// 4.10, 5.2.21
task automatic override_step(input logic [31:0] w, input logic [31:0] exp); /*verilator no_inline_task*/
  wr(A_BUSMON, w);
  #300;
  rd_eq(A_BUSMON, exp, $sformatf("BUSMON after writing 0x%03h", w));
  check(scl === ~exp[2] && sda === ~exp[3], $sformatf("line levels with BUSMON = 0x%03h", w));
endtask

task automatic t_override(); /*verilator no_inline_task*/
  ip_init();
  override_step(32'h700, 32'h703);
  override_step(32'h500, 32'h506);                // SCL low
  override_step(32'h700, 32'h703);
  override_step(32'h300, 32'h309);                // SDA low
  override_step(32'h700, 32'h703);
  hold_scl = 1; #300;
  rd_eq(A_BUSMON, 32'h702, "SCL_F shows a line pulled low by another device");
  hold_scl = 0; #300;
  override_step(32'h600, 32'h603);
  override_step(32'h400, 32'h403);                // OVRD_EN = 0: no effect
  override_step(32'h600, 32'h603);
  // ---- ignored while EN = 1 ----
  ip_enable(CTRL_EN);
  override_step(32'h700, 32'h703);
  override_step(32'h500, 32'h503);
  override_step(32'h700, 32'h703);
  override_step(32'h600, 32'h603);
endtask
