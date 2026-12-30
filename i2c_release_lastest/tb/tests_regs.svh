//------------------------------------------------------------------------------
// Tests 1-4: reset, register access, FIFO access, interrupt logic
//------------------------------------------------------------------------------

// 6.1.1, 5.1, 3.5, 2.4
task automatic t_reset(); /*verilator no_inline_task*/
  logic [31:0] exp_param;
  hw_reset();
  // leave the reset state first, so that the reset really has to restore something
  wr(A_INTR_EN, 32'hFFFF_FFFF);
  wr(A_TIM_SCL, 32'h1234_5678);
  wr(A_TADDR,   32'h0000_00BA);
  wr(A_CMD,     32'h0000_0001);
  wr(A_BUSMON,  32'h0000_0500);                   // the IP pulls SCL low
  #500;
  check(scl_oe_o === 1'b1 && irq_o === 1'b1, "outputs active before the reset");
  PRESETn = 0; I2C_RSTn = 0;
  #50;
  check({scl_oe_o, sda_oe_o, scl_cs_en_o, hs_mode_o, ufm_pp_en_o, smbalert_oe_o} === 6'b0, "I2C outputs = 0 during reset");
  check({irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o} === 4'b0, "irq_* = 0 during reset");
  check({dma_req, dma_rtype, dma_end_ack} === 8'b0, "DMA outputs = 0 during reset");
  check(wakeup_o === 1'b0, "wakeup_o = 0 during reset");
  check(PREADY === 1'b1 && PSLVERR === 1'b0, "PREADY = 1, PSLVERR = 0 during reset");
  check_eq("status_intr_stat_o during reset", status_intr_stat_o, 0);
  check({status_bus_busy_o, status_ctrl_active_o, status_ctrl_wait_o, status_ctrl_hold_o,
         status_tgt_active_o, status_tgt_hold_o, status_dma_sel_o, status_dma1_sel_o} === 10'b0, "status_* = 0 during reset");
  if (SAFETY_LVL > 0)
    check({sf_fault_p_o, sf_fault_i_o, sf_safe_o, sf_ce_o, sf_irq_o, irq_chk_o, dma_chk_o, dma1_chk_o}
          === {2'b01, 2'b01, 3'b000, 5'b11111, 2'b11}, "3.11: safety outputs during reset");
  hw_reset();
  if (SAFETY_LVL == 0)
    check({sf_fault_p_o, sf_fault_i_o, sf_safe_o, sf_ce_o, sf_irq_o, irq_chk_o, dma_chk_o, dma1_chk_o,
           PRDATACHK, PREADYCHK, PSLVERRCHK} === 20'b0, "safety outputs = 0 with SAFETY_LVL = 0");

  rd_eq(A_CTRL,       32'h0,         "reset value CTRL");
  rd_eq(A_STATUS,     32'h0000_AA00, "reset value STATUS");
  rd_eq(A_INTR_STAT,  32'h0000_0201, "reset value INTR_STAT");
  check_eq("status_intr_stat_o after reset", status_intr_stat_o, 32'h0000_0201);
  rd_eq(A_INTR_EN,    32'h0,         "reset value INTR_EN");
  rd_eq(A_FIFO_CTRL,  32'h0,         "reset value FIFO_CTRL");
  rd_eq(A_FIFO_STAT,  32'h0,         "reset value FIFO_STAT");
  rd_eq(A_TADDR,      32'h0,         "reset value TADDR");
  rd_eq(A_TCFG,       32'h0,         "reset value TCFG");
  rd_eq(A_HSCFG,      32'h1,         "reset value HSCFG");
  rd_eq(A_CSTAT,      32'h0,         "reset value CSTAT");
  rd_eq(A_TSTAT,      32'h0,         "reset value TSTAT");
  rd_eq(A_TIM_SCL,    32'h01EA_01F4, "reset value TIM_SCL");
  rd_eq(A_TIM_STA,    32'h01D6_0190, "reset value TIM_STA");
  rd_eq(A_TIM_STO,    32'h01D6_0190, "reset value TIM_STO");
  rd_eq(A_TIM_DAT,    32'h007D_001E, "reset value TIM_DAT");
  rd_eq(A_HS_TIM_SCL, 32'h0005_0011, "reset value HS_TIM_SCL");
  rd_eq(A_HS_TIM_STA, 32'h0010_0010, "reset value HS_TIM_STA");
  rd_eq(A_HS_TIM_STO, 32'h0000_0010, "reset value HS_TIM_STO");
  rd_eq(A_HS_TIM_DAT, 32'h0009_0001, "reset value HS_TIM_DAT");
  rd_eq(A_FILTER,     32'h0000_0105, "reset value FILTER");
  rd_eq(A_TIMEOUT,    32'h0035_67E0, "reset value TIMEOUT");
  rd_eq(A_BUSIDLE,    32'h0000_157C, "reset value BUSIDLE");
  rd_eq(A_DEVID,      {8'h0, DEVID_RST}, "reset value DEVID");
  rd_eq(A_BUSMON,     32'h0000_0603, "reset value BUSMON");
  rd_eq(A_DMA_CTRL,   32'h0,         "reset value DMA_CTRL");
  rd_eq(A_DMA_BLK,    32'h0,         "reset value DMA_BLK");
  rd_eq(A_DMA_STAT,   32'h0,         "reset value DMA_STAT");
  rd_eq(A_TADDR2,     32'h0,         "reset value TADDR2");
  rd_eq(A_TMASK,      32'h0,         "reset value TMASK");
  rd_eq(A_TADDR10,    32'h0,         "reset value TADDR10");
  rd_eq(A_TACK,       32'h0,         "reset value TACK");
  rd_eq(A_SMB_CTRL,   SMBUS_EN ? 32'h00FF_0000 : 32'h0, "reset value SMB_CTRL");
  rd_eq(A_SMB_ALERT,  32'h0,         "reset value SMB_ALERT");
  rd_eq(A_SMB_TLOW,   SMBUS_EN ? 32'h0DBB_249F : 32'h0, "reset value SMB_TLOW");
  rd_eq(A_RECOV,      32'h36EF_0000, "reset value RECOV");
  rd_eq(A_PEC_STAT,   32'h0,         "reset value PEC_STAT");
  rd_eq(A_ARP_CTRL,   32'h0,         "reset value ARP_CTRL");
  rd_eq(A_ARP_STAT,   32'h0,         "reset value ARP_STAT");
  rd_eq(A_CXFER,      32'h0,         "reset value CXFER");
  for (int i = 0; i < 4; i++)
    rd_eq(A_UDID0 + 12'(4*i), ARP_EN ? UDID_RST[32*i +: 32] : 32'h0, $sformatf("reset value UDID%0d", i));
  rd_eq(A_DMA1_CTRL,  32'h0,         "reset value DMA1_CTRL");
  rd_eq(A_DMA1_BLK,   32'h0,         "reset value DMA1_BLK");
  rd_eq(A_DMA1_STAT,  32'h0,         "reset value DMA1_STAT");
  rd_eq(A_WAKE_CTRL,  32'h0,         "reset value WAKE_CTRL");
  rd_eq(A_WAKE_STAT,  32'h0,         "reset value WAKE_STAT");
  rd_eq(A_CLKGATE,    32'h0,         "reset value CLKGATE");
  rd_eq(A_CLKMON,     ASYNC_CLK ? 32'h0001_0100 : 32'h0, "reset value CLKMON");
  rd_eq(A_TXFER,      32'h0,         "reset value TXFER");
  rd_eq(A_UFMCFG,     32'h0,         "reset value UFMCFG");
  rd_eq(A_SMB_APIN,   32'h0,         "reset value SMB_APIN");
  // PARAM, field by field (5.2.25); 0x1011_FF10 for the default parameters
  exp_param = 32'h0000_1300 | (SAFETY_LVL << 17) | FIFO_DEPTH | (TFIFO_DEPTH << 24);
  if (DMA_CH >= 1)      exp_param |= 32'h0000_0C00;
  if (SMBUS_EN)         exp_param |= 32'h0000_2000;
  if (ARP_EN)           exp_param |= 32'h0000_4000;
  if (ASYNC_CLK)        exp_param |= 32'h0000_8000;
  if (DMA_CH == 2)      exp_param |= 32'h0001_0000;
  if (SYNC_STAGES == 3) exp_param |= 32'h0008_0000;
  exp_param |= CG_MODE << 20;
  rd_eq(A_PARAM,      exp_param,     "PARAM");
  rd_eq(A_VERSION,    IP_VERSION,    "VERSION");
endtask

// Writable bits of a register that is written and read back with two patterns
task automatic rw_reg(input logic [11:0] a, input logic [31:0] mask, input string name); /*verilator no_inline_task*/
  logic [31:0] old;
  rd(a, old);
  wr(a, 32'hA5A5_5A5A); rd_eq(a, 32'hA5A5_5A5A & mask, {name, " pattern 1"});
  wr(a, 32'h5A5A_A5A5); rd_eq(a, 32'h5A5A_A5A5 & mask, {name, " pattern 2"});
  wr(a, old);           rd_eq(a, old,                  {name, " restored"});
endtask

// 3.6, 3.7, 5.1, 5.2
task automatic t_regs(); /*verilator no_inline_task*/
  logic [31:0] d, smb, arp, d0, d1;
  logic [11:0] lock [0:21];
  lock = '{A_TIM_SCL, A_TIM_STA, A_TIM_STO, A_TIM_DAT, A_HS_TIM_SCL, A_HS_TIM_STA, A_HS_TIM_STO,
           A_HS_TIM_DAT, A_FILTER, A_BUSIDLE, A_TADDR2, A_TMASK, A_TADDR10, A_SMB_CTRL, A_SMB_TLOW,
           A_RECOV, A_ARP_CTRL, A_UDID0, A_UDID1, A_UDID2, A_UDID3, A_UFMCFG};
  smb = SMBUS_EN ? '1 : '0;
  arp = ARP_EN ? '1 : '0;
  d0  = DMA_CH >= 1 ? '1 : '0;
  d1  = DMA_CH >= 2 ? '1 : '0;
  hw_reset();
  rw_reg(A_INTR_EN,    32'hFFFF_FFFF, "INTR_EN");
  rw_reg(A_FIFO_CTRL,  32'h3F3F_3F3F, "FIFO_CTRL");
  rw_reg(A_TADDR,      32'h0000_FFFF, "TADDR");
  rw_reg(A_TCFG,       32'h0000_FFFF, "TCFG");
  rw_reg(A_HSCFG,      32'h0000_0007, "HSCFG");
  rw_reg(A_TIM_SCL,    32'hFFFF_FFFF, "TIM_SCL");
  rw_reg(A_TIM_STA,    32'hFFFF_FFFF, "TIM_STA");
  rw_reg(A_TIM_STO,    32'hFFFF_FFFF, "TIM_STO");
  rw_reg(A_TIM_DAT,    32'hFFFF_FFFF, "TIM_DAT");
  rw_reg(A_HS_TIM_SCL, 32'hFFFF_FFFF, "HS_TIM_SCL");
  rw_reg(A_HS_TIM_STA, 32'hFFFF_FFFF, "HS_TIM_STA");
  rw_reg(A_HS_TIM_STO, 32'h0000_FFFF, "HS_TIM_STO");
  rw_reg(A_HS_TIM_DAT, 32'hFFFF_FFFF, "HS_TIM_DAT");
  rw_reg(A_FILTER,     32'h0000_FFFF, "FILTER");
  rw_reg(A_TIMEOUT,    32'h80FF_FFFF, "TIMEOUT");
  rw_reg(A_BUSIDLE,    32'h0000_FFFF, "BUSIDLE");
  rw_reg(A_DEVID,      32'h00FF_FFFF, "DEVID");
  rw_reg(A_DMA_BLK,    32'h0000_003F & d0, "DMA_BLK");
  rw_reg(A_TADDR2,     32'h0000_FFFF, "TADDR2");
  rw_reg(A_TMASK,      32'h7F7F_7F7F, "TMASK");
  rw_reg(A_TADDR10,    32'h0000_83FF, "TADDR10");
  rw_reg(A_SMB_CTRL,   32'h00FF_00F7 & smb, "SMB_CTRL");
  rw_reg(A_SMB_ALERT,  32'h0000_0001 & smb, "SMB_ALERT");
  rw_reg(A_SMB_TLOW,   32'hFFFF_FFFF & smb, "SMB_TLOW");
  rw_reg(A_RECOV,      32'hFFFF_007F, "RECOV");
  rw_reg(A_ARP_CTRL,   32'h0000_7F0F & arp, "ARP_CTRL");
  rw_reg(A_UDID0,      arp,           "UDID0");
  rw_reg(A_UDID1,      arp,           "UDID1");
  rw_reg(A_UDID2,      arp,           "UDID2");
  rw_reg(A_UDID3,      arp,           "UDID3");
  rw_reg(A_DMA1_BLK,   32'h0000_003F & d1, "DMA1_BLK");
  if (SMBUS_EN) rw_reg(A_WAKE_CTRL, 32'h0000_001F, "WAKE_CTRL");
  rw_reg(A_UFMCFG,     32'h0000_0001, "UFMCFG");
  rw_reg(A_SMB_APIN,   32'h0000_0100 & smb, "SMB_APIN");
  rw_reg(A_CLKGATE,    32'h0000_0001, "CLKGATE");
  rw_reg(A_CLKMON,     ASYNC_CLK ? 32'h0001_FFFF : 32'h0, "CLKMON");
  // DMA_CTRL without EN; CLR (bit 3) reads 0
  wr(A_DMA_CTRL,  32'hFFFF_FFFE); rd_eq(A_DMA_CTRL,  32'h36 & d0, "DMA_CTRL SEL/PFC/END_EN");
  check(status_dma_sel_o === d0[1:0], "status_dma_sel_o follows DMA_CTRL.SEL");
  wr(A_DMA_CTRL,  0);             rd_eq(A_DMA_CTRL,  0, "DMA_CTRL cleared");
  wr(A_DMA1_CTRL, 32'hFFFF_FFFE); rd_eq(A_DMA1_CTRL, 32'h36 & d1, "DMA1_CTRL SEL/PFC/END_EN");
  wr(A_DMA1_CTRL, 0);
  // CTRL: configuration bits, reserved bits; EN stays 0
  wr(A_CTRL, 32'h7FF8_F0FE); rd_eq(A_CTRL, 32'h0000_001E, "CTRL configuration and reserved bits");
  // byte lanes of CTRL (3.6): bits 4:0 need PSTRB[0]
  wr_x(A_CTRL, 32'h0, 4'b1110, 0); rd_eq(A_CTRL, 32'h0000_001E, "CTRL unchanged without PSTRB[0]");
  wr(A_CTRL, 32'h0);

  // PSTRB on an RW register
  wr(A_TIM_SCL, 32'h1122_3344);
  wr_x(A_TIM_SCL, 32'hAABB_CCDD, 4'b0000, 0); rd_eq(A_TIM_SCL, 32'h1122_3344, "PSTRB = 0000");
  wr_x(A_TIM_SCL, 32'hAABB_CCDD, 4'b0010, 0); rd_eq(A_TIM_SCL, 32'h1122_CC44, "PSTRB = 0010");
  wr_x(A_TIM_SCL, 32'hAABB_CCDD, 4'b1001, 0); rd_eq(A_TIM_SCL, 32'hAA22_CCDD, "PSTRB = 1001");
  wr(A_TIM_SCL, 32'h01EA_01F4);

  // PADDR[1:0] is ignored
  rd_eq(A_VERSION + 12'd3, IP_VERSION, "PADDR[1:0] ignored");
  // RO: write ignored without error. WO: reads 0 without error
  wr(A_VERSION, '1);   rd_eq(A_VERSION,   IP_VERSION, "VERSION is read-only");
  wr(A_FIFO_STAT, '1); rd_eq(A_FIFO_STAT, 32'h0,         "FIFO_STAT is read-only");
  wr(A_STATUS, '1);    rd_eq(A_STATUS,    32'h0000_AA00, "STATUS is read-only");
  wr(A_TSTAT, '1);     rd_eq(A_TSTAT,     32'h0,         "TSTAT is read-only");
  wr(A_CXFER, '1);     rd_eq(A_CXFER,     32'h0,         "CXFER is read-only");
  wr(A_TXFER, '1);     rd_eq(A_TXFER,     32'h0,         "TXFER is read-only");
  rd_eq(A_INTR_TEST, 0, "INTR_TEST reads 0");
  rd_eq(A_CMD,       0, "CMD reads 0");
  rd_eq(A_TTXDATA,   0, "TTXDATA reads 0");
  // offsets that are not in the register map
  begin
    logic [11:0] bad [0:5];
    bad = '{12'h0E8, 12'h0EC, 12'h0F4, 12'h140, 12'h400, 12'hFFC};
    foreach (bad[i]) begin
      wr_x(bad[i], 32'hFFFF_FFFF, 4'hF, 1'b1);
      rd_x(bad[i], d, 1'b1);
      check_eq($sformatf("read data of undefined offset 0x%03h", bad[i]), d, 0);
    end
  end
  // SF_* with SAFETY_LVL = 0: read 0, writes ignored, no PSLVERR (2.4)
  if (SAFETY_LVL == 0) for (int a = 'h100; a <= 'h13C; a += 4) begin
    wr(12'(a), 32'hFFFF_FFFF);
    rd_eq(12'(a), 0, $sformatf("SF register 0x%03h reads 0", a));
  end

  // registers locked by CTRL.EN
  wr(A_CTRL, CTRL_EN);
  cfg_sync();
  foreach (lock[i]) begin
    rd(lock[i], d);
    wr(lock[i], ~d);
    rd_eq(lock[i], d, $sformatf("register 0x%03h locked while EN = 1", lock[i]));
  end
  wr(A_TADDR, 32'h0000_BBAA);   rd_eq(A_TADDR,   32'h0000_BBAA, "TADDR writable while EN = 1");
  wr(A_TCFG,  32'h0000_0085);   rd_eq(A_TCFG,    32'h0000_0085, "TCFG writable while EN = 1");
  wr(A_TIMEOUT, 32'h0012_3456); rd_eq(A_TIMEOUT, 32'h0012_3456, "TIMEOUT writable while EN = 1");
  wr(A_CTRL, 0);
  wr(A_BUSIDLE, 32'd300);       rd_eq(A_BUSIDLE, 32'd300,       "BUSIDLE writable again with EN = 0");
endtask

// 3.7, 4.7, 5.2.2, 5.2.4, 5.2.5
task automatic t_fifo(); /*verilator no_inline_task*/
  logic [31:0] d;
  hw_reset();
  // ---- CMD FIFO ---- (EN = 0: nothing is executed)
  for (int i = 0; i < FIFO_DEPTH; i++) wr(A_CMD, 32'h010 + i);
  repeat (10) @(posedge PCLK);
  rd_eq(A_FIFO_STAT, FIFO_DEPTH, "CMD_LVL = depth");
  rd_bits(A_STATUS, ST_CMD_FULL | ST_CMD_EMPTY, ST_CMD_FULL, "CMD_FULL");
  rd_bits(A_INTR_STAT, I_CMD_THR | I_FIFO_ERR, 0, "CMD_THR = 0 when full, no FIFO_ERR yet");
  wr_x(A_CMD, 32'h0AA, 4'hF, 1'b1);                          // full: PSLVERR
  rd_bits(A_INTR_STAT, I_FIFO_ERR, I_FIFO_ERR, "FIFO_ERR after a write to a full CMD FIFO");
  rd_eq(A_FIFO_STAT, FIFO_DEPTH, "CMD_LVL unchanged by the refused write");
  wr(A_INTR_STAT, I_FIFO_ERR);
  rd_bits(A_INTR_STAT, I_FIFO_ERR, 0, "FIFO_ERR cleared by W1C");
  // a threshold above DEPTH - 1 acts as DEPTH - 1 but reads back as written
  wr(A_FIFO_CTRL, 32'h0000_003F);
  rd_eq(A_FIFO_CTRL, 32'h0000_003F, "CMD_THR reads back");
  rd_bits(A_INTR_STAT, I_CMD_THR, 0, "CMD_THR = 0 at level = depth, threshold 63");
  wr(A_CTRL, CTRL_CMD_FL);
  poll(A_STATUS, ST_CFG_BUSY, 0, 5, "CMD flush finished");
  repeat (10) @(posedge PCLK);
  rd_eq(A_FIFO_STAT, 0, "CMD_LVL = 0 after CMD_FLUSH");
  rd_bits(A_STATUS, ST_CMD_FULL | ST_CMD_EMPTY, ST_CMD_EMPTY, "CMD_EMPTY after CMD_FLUSH");
  rd_bits(A_CTRL, CTRL_CMD_FL, 0, "CMD_FLUSH reads 0");
  // threshold compare: level <= 2
  wr(A_FIFO_CTRL, 32'h0000_0002);
  wr(A_CMD, 1); wr(A_CMD, 2);
  repeat (4) @(posedge PCLK);
  rd_bits(A_INTR_STAT, I_CMD_THR, I_CMD_THR, "CMD_THR = 1 at level = threshold");
  wr_x(A_CMD, 3, 4'b0000, 1'b0);                             // PSTRB = 0: no push
  repeat (4) @(posedge PCLK);
  rd_eq(A_FIFO_STAT, 2, "no push with PSTRB = 0");
  wr_x(A_CMD, 3, 4'b0001, 1'b0);                             // 8-bit access pushes
  repeat (4) @(posedge PCLK);
  rd_eq(A_FIFO_STAT, 3, "push with PSTRB = 0001");
  rd_bits(A_INTR_STAT, I_CMD_THR, 0, "CMD_THR = 0 at level = threshold + 1");
  wr(A_CTRL, CTRL_CMD_FL);

  // ---- TTX FIFO ----
  for (int i = 0; i < TFIFO_DEPTH; i++) wr(A_TTXDATA, i);
  repeat (10) @(posedge PCLK);
  rd_eq(A_FIFO_STAT, TFIFO_DEPTH << 16, "TTX_LVL = depth");
  rd_bits(A_STATUS, ST_TTX_FULL | ST_TTX_EMPTY, ST_TTX_FULL, "TTX_FULL");
  rd_bits(A_INTR_STAT, I_TTX_THR, 0, "TTX_THR = 0 when full");
  wr_x(A_TTXDATA, 32'h55, 4'hF, 1'b1);
  rd_bits(A_INTR_STAT, I_FIFO_ERR, I_FIFO_ERR, "FIFO_ERR after a write to a full TTX FIFO");
  clr_ev();
  wr(A_CTRL, CTRL_TTX_FL);
  poll(A_STATUS, ST_CFG_BUSY, 0, 5, "TTX flush finished");
  repeat (10) @(posedge PCLK);
  rd_eq(A_FIFO_STAT, 0, "TTX_LVL = 0 after TTX_FLUSH");
  rd_bits(A_INTR_STAT, I_TTX_THR, I_TTX_THR, "TTX_THR = 1 when empty");

  // ---- reading empty FIFOs ----
  rd_x(A_CRXDATA, d, 1'b1);
  check_eq("CRXDATA of an empty FIFO", d, 0);
  rd_bits(A_INTR_STAT, I_FIFO_ERR, I_FIFO_ERR, "FIFO_ERR after a read of an empty CRX FIFO");
  clr_ev();
  rd_x(A_TRXDATA, d, 1'b1);
  check_eq("TRXDATA of an empty FIFO", d, 0);
  rd_bits(A_INTR_STAT, I_FIFO_ERR, I_FIFO_ERR, "FIFO_ERR after a read of an empty TRX FIFO");
  clr_ev();
endtask

// 4.8, 4.8.1, 5.2.3
task automatic t_intr(); /*verilator no_inline_task*/
  logic [31:0] present, m;
  hw_reset();
  present = EVENT_MASK;
  if (!SMBUS_EN)   present &= 32'hC2FF_FCFC;                 // 2.4
  if (!ARP_EN)     present &= ~I_ARP;
  if (!ASYNC_CLK)  present &= ~I_CLK_LOST;
  if (DMA_CH == 0) present &= ~I_DMA_DONE;
  for (int i = 0; i < 32; i++) begin
    m = 32'h1 << i;
    if (!EVENT_MASK[i]) continue;
    wr(A_INTR_EN, 0);
    wr(A_INTR_TEST, m);
    rd_bits(A_INTR_STAT, EVENT_MASK, m & present, $sformatf("INTR_TEST sets only bit %0d", i));
    repeat (3) @(posedge PCLK); #1;
    check({irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o} === 4'b0, $sformatf("bit %0d masked: no irq", i));
    wr(A_INTR_EN, m);
    repeat (3) @(posedge PCLK); #1;
    // DMA_DONE without a channel in DONE drives only irq_o
    check({irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o} ===
          (present[i] ? {1'b1, GRP_CTRL[i], GRP_TGT[i], GRP_ERR[i]} : 4'b0),
          $sformatf("irq lines for bit %0d: {o,ctrl,tgt,err} = %b", i,
                    {irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o}));
    wr(A_INTR_STAT, ~m);                                     // W1C of the other bits
    rd_bits(A_INTR_STAT, m, m & present, $sformatf("bit %0d kept when 0 is written to it", i));
    if (i >= 8) begin
      wr_x(A_INTR_STAT, m, ~(4'b1 << (i/8)), 1'b0);          // strobe of the lane = 0
      rd_bits(A_INTR_STAT, m, m & present, $sformatf("bit %0d kept without its byte strobe", i));
    end
    wr(A_INTR_STAT, m);
    rd_bits(A_INTR_STAT, m, 0, $sformatf("bit %0d cleared by W1C", i));
    repeat (3) @(posedge PCLK); #1;
    check(irq_o === 1'b0, $sformatf("irq_o = 0 after W1C of bit %0d", i));
  end
  // level bits: INTR_TEST and W1C have no effect
  wr(A_INTR_EN, 0);
  wr(A_INTR_TEST, 32'h0000_0303);
  rd_eq(A_INTR_STAT, 32'h0000_0201, "INTR_TEST does not set level bits");
  wr(A_INTR_STAT, 32'h0000_0303);
  rd_eq(A_INTR_STAT, 32'h0000_0201, "W1C does not clear level bits");
  wr(A_INTR_EN, I_CMD_THR);
  repeat (3) @(posedge PCLK); #1;
  check({irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o} === 4'b1100, "level bit CMD_THR drives irq_o and irq_ctrl_o");
  wr(A_CMD, 32'h1);                                          // level 1 > threshold 0
  repeat (5) @(posedge PCLK); #1;
  check(irq_o === 1'b0, "irq_o = 0 when the level condition ends");
endtask
