//------------------------------------------------------------------------------
// Tests 36-38: DMA channels (4.9, 4.24, 6.15) and the DMAC model
//------------------------------------------------------------------------------
localparam logic [31:0] DC_EN = 32'h01, DC_PFC = 32'h02, DC_END_EN = 32'h04, DC_CLR = 32'h08,
                        DC_CMD = 32'h00, DC_CRX = 32'h10, DC_TTX = 32'h20, DC_TRX = 32'h30;
localparam logic [31:0] DS_REQ = 32'h1, DS_BUSY = 32'h2, DS_DONE = 32'h100,
                        DS_DENY = 32'h1_0000, DS_END = 32'h100_0000;

logic [31:0] dmem  [0:1][0:255];                  // memory of each DMAC channel
int          dcnt  [0:1];                         // items transferred
logic [3:0]  dlog  [0:1][0:63];                   // {ack_type, req_type} of each handshake
int          dlogn [0:1];
logic [3:0]  dx    [0:63];                        // expected handshakes
int          dxn = 0;
function automatic void dx_add(input logic [1:0] rq, input logic [1:0] ak); /*verilator no_inline_task*/
  dx[dxn] = {ak, rq}; dxn++;
endfunction

function automatic logic [11:0] dma_reg(input int ch, input logic [11:0] a); /*verilator no_inline_task*/
  return ch == 0 ? a : a + 12'h04C;               // DMA_x at 0x074.., DMA1_x at 0x0C0..
endfunction

// DMAC model. pfc = 0: 'total' items; refuses SINGLE while at least one block remains; marks
// the end with LAST_OKAY if use_last = 1. pfc = 1: runs until LAST_SINGLE / LAST_BLOCK.
task automatic dmac_run(input int ch, input logic [31:0] sel, input int total, input int blk,
                        input bit pfc, input bit use_last, input real us, input string msg); /*verilator no_inline_task*/
  logic [11:0] a;
  logic [1:0]  ty, ak;
  bit          fin;
  int          n;
  real         t0, lim;
  case (sel)
    DC_CMD:  a = A_CMD;
    DC_CRX:  a = A_CRXDATA;
    DC_TTX:  a = A_TTXDATA;
    default: a = A_TRXDATA;
  endcase
  dcnt[ch] = 0; dlogn[ch] = 0; fin = 0;
  t0 = $realtime; lim = lim_ns(us);
  // no !fin in the condition: Verilator 5.020 then loses the value of fin after the loop
  while (($realtime - t0) < lim) begin
    @(posedge PCLK);
    if (dma_req[ch] !== 1'b1) continue;
    ty = dma_rtype[2*ch +: 2];
    n  = ty[1] ? blk : 1;
    ak = AK_OKAY;
    if (pfc) fin = ty[0];
    else if (ty == RQ_SINGLE && blk != 0 && total - dcnt[ch] >= blk) begin
      n = 0; ak = AK_DENY;
    end else begin
      if (n > total - dcnt[ch]) n = total - dcnt[ch];
      fin = (dcnt[ch] + n == total);
      if (fin && use_last) ak = AK_LAST;
    end
    for (int i = 0; i < n && dcnt[ch] < 256; i++) begin
      if (sel[4]) rd(a, dmem[ch][dcnt[ch]]);
      else        wr(a, dmem[ch][dcnt[ch]]);
      dcnt[ch]++;
    end
    if (dlogn[ch] < 64) begin dlog[ch][dlogn[ch]] = {ak, ty}; dlogn[ch]++; end
    @(posedge PCLK);
    #0.1 dma_ack[ch] = 1'b1; dma_atype[2*ch +: 2] = ak;
    for (int i = 0; i < 20; i++) begin
      @(posedge PCLK);
      if (dma_req[ch] === 1'b0) break;
    end
    check(dma_req[ch] === 1'b0, {msg, ": dma_req returns to 0 after ack"});
    #0.1 dma_ack[ch] = 1'b0; dma_atype[2*ch +: 2] = AK_OKAY;
    if (fin) break;
  end
  check(fin, $sformatf("%s: DMA operation complete, %0d items, %0d handshakes", msg, dcnt[ch], dlogn[ch]));
endtask

task automatic check_dlog(input int ch, input string msg); /*verilator no_inline_task*/
  bit ok;
  string g, x;
  ok = (dlogn[ch] == dxn);
  g = ""; x = "";
  for (int i = 0; i < dxn && i < dlogn[ch]; i++) if (dlog[ch][i] !== dx[i]) ok = 0;
  for (int i = 0; i < dlogn[ch]; i++) g = {g, $sformatf(" %0d/%0d", dlog[ch][i][1:0], dlog[ch][i][3:2])};
  for (int i = 0; i < dxn; i++)       x = {x, $sformatf(" %0d/%0d", dx[i][1:0], dx[i][3:2])};
  check(ok, $sformatf("%s: handshakes req_type/ack_type\n      got     :%s\n      expected:%s", msg, g, x));
  dxn = 0;
endtask

task automatic dma_start(input int ch, input logic [31:0] ctrl, input int blk); /*verilator no_inline_task*/
  wr(dma_reg(ch, A_DMA_STAT), DS_DONE | DS_DENY | DS_END);
  wr(dma_reg(ch, A_DMA_BLK), blk);
  wr(dma_reg(ch, A_DMA_CTRL), ctrl | DC_EN);
endtask

// DONE, EN = 0, event and interrupt group of a completed channel
task automatic dma_finished(input int ch, input logic [31:0] ctrl, input string msg); /*verilator no_inline_task*/
  bit is_tgt;
  is_tgt = ctrl[5];
  poll(dma_reg(ch, A_DMA_STAT), DS_BUSY | DS_DONE, DS_DONE, 2, {msg, ": DONE = 1, BUSY = 0"});
  rd_eq(dma_reg(ch, A_DMA_CTRL), ctrl & ~DC_EN, {msg, ": EN cleared by hardware"});
  rd_bits(A_INTR_STAT, I_DMA_DONE, I_DMA_DONE, {msg, ": DMA_DONE"});
  wr(A_INTR_EN, I_DMA_DONE);
  repeat (3) @(posedge PCLK); #1;
  check({irq_o, irq_ctrl_o, irq_tgt_o, irq_err_o} === {1'b1, ~is_tgt, is_tgt, 1'b0},
        {msg, ": DMA_DONE belongs to the group of the served FIFO"});
  wr(A_INTR_EN, 0);
  wr(A_INTR_STAT, I_DMA_DONE);
  wr(dma_reg(ch, A_DMA_STAT), DS_DONE);
endtask

function automatic bit no_dma_ch(input int n); /*verilator no_inline_task*/
  if (DMA_CH < n) skipped = 1;
  return DMA_CH < n;
endfunction

// 6.15.1, 6.15.2, table of 4.9.4
task automatic t_dma_ctrl(); /*verilator no_inline_task*/
  if (no_dma_ch(1)) return;
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  // ---- write: 6 commands, BLK = 4 ----
  dmem[0][0] = 32'h1A0; dmem[0][1] = 32'h010; dmem[0][2] = 32'h0D1;
  dmem[0][3] = 32'h0D2; dmem[0][4] = 32'h0D3; dmem[0][5] = 32'h2D4;
  dma_start(0, DC_CMD, 4);
  check(status_dma_sel_o === 2'd0, "status_dma_sel_o = CMD");
  dmac_run(0, DC_CMD, 6, 4, 0, 1, 50, "SEL = CMD");
  dx_add(RQ_BLOCK, AK_OKAY);
  // FIFO_DEPTH = 4: CMD is full after the first block and gets one free entry at a time, so avail < BLK
  // and the last two commands are requested one by one (4.9.2)
  if (FIFO_DEPTH >= 8) dx_add(RQ_BLOCK, AK_LAST);
  else begin dx_add(RQ_SINGLE, AK_OKAY); dx_add(RQ_SINGLE, AK_LAST); end
  check_dlog(0, "SEL = CMD, 6 commands");
  dma_finished(0, DC_CMD, "SEL = CMD");
  wait_cmpl(100, 0, "write by DMA");
  ex_s(); ex_a(8'hA0); ex_a(8'h10); ex_a(8'hD1); ex_a(8'hD2); ex_a(8'hD3); ex_a(8'hD4); ex_p();
  check_bus("write by DMA");
  // ---- reads ----
  dma_read(DC_CRX | DC_PFC, 12, 4);
  dx_add(RQ_BLOCK, AK_OKAY); dx_add(RQ_BLOCK, AK_OKAY); dx_add(RQ_LBLOCK, AK_OKAY);
  check_dlog(0, "SEL = CRX, PFC = 1, 12 bytes");
  dma_read(DC_CRX | DC_PFC, 6, 4);
  dx_add(RQ_BLOCK, AK_OKAY); dx_add(RQ_SINGLE, AK_OKAY); dx_add(RQ_LSINGLE, AK_OKAY);
  check_dlog(0, "SEL = CRX, PFC = 1, 6 bytes");
  dma_read(DC_CRX | DC_PFC, 3, 0);
  dx_add(RQ_SINGLE, AK_OKAY); dx_add(RQ_SINGLE, AK_OKAY); dx_add(RQ_LSINGLE, AK_OKAY);
  check_dlog(0, "SEL = CRX, PFC = 1, BLK = 0");
  dma_read(DC_CRX, 6, 4);
  for (int i = 0; i < 3; i++) dx_add(RQ_SINGLE, AK_DENY);
  dx_add(RQ_BLOCK, AK_OKAY); dx_add(RQ_SINGLE, AK_OKAY); dx_add(RQ_SINGLE, AK_LAST);
  check_dlog(0, "SEL = CRX, PFC = 0, 6 bytes");
  rd_bits(A_DMA_STAT, DS_DENY, DS_DENY, "DMA_STAT.DENY");
  wr(A_DMA_STAT, DS_DENY);
  rd_eq(A_DMA_STAT, 0, "DMA_STAT.DENY cleared by W1C");
  // ---- an abort clears EN of the channel with SEL = CMD; the request is kept until CLR ----
  clr_ev();
  dmem[0][0] = 32'h1A2; dmem[0][1] = 32'h011;
  dma_start(0, DC_CMD, 0);
  dmac_run(0, DC_CMD, 2, 0, 0, 0, 20, "SEL = CMD, abort");
  wait_cmpl(40, C_NACK_ADDR, "NACK of a transfer fed by DMA");
  rd_eq(A_DMA_CTRL, DC_CMD, "DMA_CTRL.EN cleared by the abort");
  rd_bits(A_DMA_STAT, DS_REQ | DS_BUSY | DS_DONE, DS_REQ | DS_BUSY, "the pending request is kept");
  rd_bits(A_INTR_STAT, I_DMA_DONE, 0, "an abort does not set DMA_DONE");
  wr(A_DMA_CTRL, DC_CLR);
  poll(A_DMA_STAT, DS_REQ | DS_BUSY, 0, 1, "request withdrawn by CLR");
  rd_bits(A_DMA_STAT, DS_DONE | DS_DENY, 0, "CLR sets neither DONE nor DENY");
  wr(A_CSTAT, C_ALL);
endtask

task automatic dma_read(input logic [31:0] ctrl, input int n, input int blk); /*verilator no_inline_task*/
  string msg;
  msg = $sformatf("DMA read of %0d bytes, PFC = %0d, BLK = %0d", n, ctrl[1], blk);
  clr_ev();
  tgt.tx_idx = 0;
  for (int i = 0; i < n; i++) tgt.tx_mem[i] = 8'(8'h31 + i * 13);
  dma_start(0, ctrl, blk);
  cmd(32'h1A1); cmd(K_CNT | K_RDLAST | n);
  dmac_run(0, DC_CRX, n, blk, ctrl[1], 1, 20.0 + 10.0 * n, msg);
  check(dcnt[0] == n, {msg, ": number of items"});
  for (int i = 0; i < n; i++)
    check_eq($sformatf("%s: item %0d", msg, i), dmem[0][i], 32'(8'(8'h31 + i * 13)) | (i == n-1 ? 32'h100 : 0));
  dma_finished(0, ctrl, msg);
  wait_cmpl(20, 0, msg);
  mon.clear();
endtask

// 6.15.3-6.15.5, 4.9.1, 4.9.6, 4.9.7
task automatic t_dma_tgt(); /*verilator no_inline_task*/
  if (no_dma_ch(1)) return;
  tgt_init(TC_TTX_ACLR);
  ip_enable(CTRL_EN | CTRL_TGT_EN);
  // ---- receive: address + 5 bytes + STOP ----
  dma_start(0, DC_TRX | DC_PFC, 4);
  fork
    begin
      ext.start(); xw(8'h74, 0, "address");
      for (int i = 0; i < 5; i++) xw(8'h61 + 8'(i), 0, "data");
      ext.stop();
    end
    dmac_run(0, DC_TRX, 0, 4, 1, 0, 150, "SEL = TRX");
  join
  dx_add(RQ_BLOCK, AK_OKAY); dx_add(RQ_SINGLE, AK_OKAY); dx_add(RQ_SINGLE, AK_OKAY); dx_add(RQ_LSINGLE, AK_OKAY);
  check_dlog(0, "SEL = TRX, address + 5 bytes + STOP");
  trx_n = dcnt[0];
  for (int i = 0; i < trx_n; i++) trx[i] = dmem[0][i];
  et_add(TG_START | 32'h74);
  for (int i = 0; i < 5; i++) et_add(32'h61 + i);
  et_add(TG_END);
  check_trx("frame received by DMA");
  dma_finished(0, DC_TRX | DC_PFC, "SEL = TRX");
  // ---- write-then-read: the remainder is taken while the target holds SCL ----
  clr_ev();
  dma_start(0, DC_TRX | DC_PFC, 4);
  fork
    begin
      ext.start();   xw(8'h74, 0, "address W"); xw(8'h05, 0, "index");
      ext.restart(); xw(8'h75, 0, "address R"); xr(1, 8'hB7, "data"); ext.stop();
    end
    dmac_run(0, DC_TRX, 0, 4, 1, 0, 150, "SEL = TRX, write-then-read");
    begin
      wait_ev(I_TX_REQ, 80, "TX_REQ");
      poll(A_STATUS, ST_TRX_EMPTY, ST_TRX_EMPTY, 10, "the index reaches memory while SCL is held");
      poll(A_DMA_STAT, DS_BUSY, 0, 5, "DMA channel idle while SCL is held");
      check(dcnt[0] == 3, "three entries transferred before the answer");
      wr(A_INTR_STAT, I_TX_REQ);
      wr(A_TTXDATA, 32'h1B7);
    end
  join
  for (int i = 0; i < 3; i++) dx_add(RQ_SINGLE, AK_OKAY);
  dx_add(RQ_LSINGLE, AK_OKAY);
  check_dlog(0, "SEL = TRX, write-then-read");
  check(dmem[0][0] === 32'h174 && dmem[0][1] === 32'h005 && dmem[0][2] === 32'h375 &&
        (dmem[0][3] & 32'h3FF) === 32'h200, "entries of the write-then-read frame");
  dma_finished(0, DC_TRX | DC_PFC, "SEL = TRX, write-then-read");
  // ---- transmit 5 bytes by DMA, started on TX_REQ ----
  clr_ev();
  for (int i = 0; i < 5; i++) dmem[0][i] = 32'hC1 + i;
  fork
    begin
      ext.start(); xw(8'h75, 0, "address R");
      for (int i = 0; i < 5; i++) xr(i == 4, 8'hC1 + 8'(i), "data sent by DMA");
      ext.stop();
    end
    begin
      wait_ev(I_TX_REQ, 40, "TX_REQ");
      dma_start(0, DC_TTX, 4);
      dmac_run(0, DC_TTX, 5, 4, 0, 1, 60, "SEL = TTX");
    end
  join
  dx_add(RQ_BLOCK, AK_OKAY); dx_add(RQ_BLOCK, AK_LAST);
  check_dlog(0, "SEL = TTX, 5 bytes");
  dma_finished(0, DC_TTX, "SEL = TTX");
  settle();
  rd_bits(A_TXFER, 32'hFFFF, 5, "TXFER.BYTES of a DMA transmission");

  // ---- DMAC without LAST_OKAY: the end event completes the channel (6.15.5) ----
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  dmem[0][0] = 32'h1A0; dmem[0][1] = 32'h0F1; dmem[0][2] = 32'h2F2;
  dma_start(0, DC_CMD | DC_END_EN, 0);
  dmac_run(0, DC_CMD, 3, 0, 0, 0, 20, "END_EN = 1");
  rd_bits(A_DMA_STAT, DS_DONE | DS_END, 0, "not complete before the end event");
  @(posedge PCLK) #0.1 dma_end_req[0] = 1'b1;
  @(posedge PCLK) #0.1 dma_end_req[0] = 1'b0;
  poll(A_DMA_STAT, DS_DONE | DS_END, DS_DONE | DS_END, 1, "END and DONE after the end event");
  rd_eq(A_DMA_CTRL, DC_CMD | DC_END_EN, "EN cleared by the end event");
  rd_bits(A_INTR_STAT, I_DMA_DONE, I_DMA_DONE, "DMA_DONE after the end event");
  rd_bits(A_DMA_STAT, DS_REQ, DS_REQ, "the next request was already pending");
  wr(A_DMA_CTRL, DC_CLR);
  poll(A_DMA_STAT, DS_REQ | DS_BUSY, 0, 1, "request withdrawn by CLR");
  rd_eq(A_DMA_CTRL, DC_CMD | DC_END_EN, "END_EN not changed by a CLR write during the handshake");
  wait_cmpl(60, 0, "transfer with END_EN = 1");
  ex_s(); ex_a(8'hA0); ex_a(8'hF1); ex_a(8'hF2); ex_p();
  check_bus("transfer with END_EN = 1");
  wr(A_DMA_STAT, DS_DONE | DS_DENY | DS_END);
  rd_eq(A_DMA_STAT, 0, "DMA_STAT cleared by W1C");
  // ---- END_EN = 0: only recorded. SEL, PFC, END_EN and BLK are locked while EN = 1 ----
  wr(A_DMA_BLK, 4);
  wr(A_DMA_CTRL, DC_CRX | DC_EN);                 // CRX is empty: no request
  @(posedge PCLK) #0.1 dma_end_req[0] = 1'b1;
  repeat (4) @(posedge PCLK);
  #0.1 dma_end_req[0] = 1'b0;
  poll(A_DMA_STAT, DS_END | DS_DONE, DS_END, 1, "END_EN = 0: the end event is only recorded");
  wr(A_DMA_CTRL, DC_TRX | DC_PFC | DC_END_EN | DC_EN);
  rd_eq(A_DMA_CTRL, DC_CRX | DC_EN, "SEL, PFC, END_EN locked while EN = 1");
  wr(A_DMA_BLK, 7);
  rd_eq(A_DMA_BLK, 4, "DMA_BLK locked while EN = 1");
  wr(A_DMA_CTRL, 0);
  rd_eq(A_DMA_CTRL, DC_CRX, "write of EN = 0: the locked fields are not changed");
  wr(A_DMA_CTRL, 0);
  rd_eq(A_DMA_CTRL, 0, "SEL writable with EN = 0 and BUSY = 0");
  // ---- EN = 0 does not withdraw a request; DENY ends it ----
  wr(A_DMA_STAT, DS_END);
  wr(A_DMA_CTRL, DC_CMD | DC_EN);
  poll(A_DMA_STAT, DS_REQ, DS_REQ, 1, "request for an empty CMD FIFO");
  wr(A_DMA_CTRL, 0);
  repeat (20) @(posedge PCLK);
  check(dma_req[0] === 1'b1, "R8: the request is kept with EN = 0");
  @(posedge PCLK) #0.1 begin dma_ack[0] = 1'b1; dma_atype[1:0] = AK_DENY; end
  repeat (3) @(posedge PCLK);
  #0.1 dma_ack[0] = 1'b0; dma_atype[1:0] = AK_OKAY;
  poll(A_DMA_STAT, DS_REQ | DS_BUSY | DS_DENY | DS_DONE, DS_DENY, 1, "DENY ends the request without DONE");
endtask

// 4.24: channel 0 writes CMD, channel 1 reads CRX
task automatic t_dma_dual(); /*verilator no_inline_task*/
  int n;
  if (no_dma_ch(2)) return;
  ip_init();
  tgt.en = 1;
  ip_enable(CTRL_EN | CTRL_CTRL_EN);
  // ---- the same FIFO cannot be served by both channels ----
  wr(A_DMA_CTRL, DC_CRX | DC_EN);
  wr(A_DMA1_CTRL, DC_CRX | DC_EN);
  rd_bits(A_DMA1_CTRL, DC_EN, 0, "EN = 1 ignored: channel 0 serves the same FIFO");
  wr(A_DMA_CTRL, 0); wr(A_DMA_CTRL, 0); wr(A_DMA1_CTRL, 0);
  // ---- write 2 bytes, Sr, read 10 bytes one command each: 14 commands ----
  n = 10;
  dmem[0][0] = 32'h1A0; dmem[0][1] = 32'h010; dmem[0][2] = 32'h011; dmem[0][3] = 32'h1A1;
  for (int i = 0; i < n; i++) begin
    dmem[0][4 + i] = (i == n - 1) ? K_RDLAST : K_READ;
    tgt.tx_mem[i] = 8'(8'h90 + i);
  end
  dma_start(1, DC_CRX | DC_PFC, 4);
  dma_start(0, DC_CMD, 4);
  check(status_dma_sel_o === 2'd0 && status_dma1_sel_o === 2'd1, "status_dma_sel_o, status_dma1_sel_o");
  fork
    dmac_run(0, DC_CMD, 4 + n, 4, 0, 1, 300, "channel 0, SEL = CMD");
    dmac_run(1, DC_CRX, 0, 4, 1, 0, 300, "channel 1, SEL = CRX");
  join
  dx_add(RQ_BLOCK, AK_OKAY); dx_add(RQ_BLOCK, AK_OKAY); dx_add(RQ_SINGLE, AK_OKAY); dx_add(RQ_LSINGLE, AK_OKAY);
  check_dlog(1, "channel 1, 10 bytes");
  poll(A_DMA_STAT,  DS_DONE, DS_DONE, 1, "DMA_STAT.DONE of channel 0");
  poll(A_DMA1_STAT, DS_DONE, DS_DONE, 1, "DMA1_STAT.DONE of channel 1");
  wr(A_DMA_STAT, DS_DONE);
  rd_bits(A_DMA1_STAT, DS_DONE, DS_DONE, "DONE bits are cleared separately");
  dma_finished(1, DC_CRX | DC_PFC, "channel 1");
  wait_cmpl(20, 0, "transfer by two channels");
  ex_s(); ex_a(8'hA0); ex_a(8'h10); ex_a(8'h11); ex_sr(); ex_a(8'hA1);
  for (int i = 0; i < n; i++)
    if (i == n - 1) ex_n_(8'h90 + 8'(i)); else ex_a(8'h90 + 8'(i));
  ex_p();
  check_bus("transfer by two channels");
  for (int i = 0; i < n; i++)
    check_eq($sformatf("channel 1, item %0d", i), dmem[1][i], (32'h90 + i) | (i == n-1 ? 32'h100 : 0));
endtask
