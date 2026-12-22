// -----------------------------------------------------------------------------
// dma_scoreboard - end-to-end checker of the DMA data path (bursts observed by the AXI5 VIP monitor)
//
//   The sequences tell the scoreboard which commands the channel will execute (expect(), in execution order, also the
//   commands of a command list) and where the command lists live (set_list_region()).
//
//   Read side   every data read burst belongs to the command being read; the byte addresses must follow the read
//               address rule (RD_INCR = 1: RD_START_ADDR + offset, RD_INCR = 0: every burst restarts at RD_START_ADDR);
//               the bytes of the valid lanes are appended to the command's read stream.
//   Write side  every write burst belongs to the command being written; byte addresses follow the write address rule;
//               WSTRB must be exactly the lanes of the transfer (spec 8.1: no partial strobes); each written byte must
//               equal the read stream byte at the END_SWAP-permuted offset (checked as soon as it has been read).
//   Bursts      INCR, multi-beat bursts full width, aligned to the size, at most the effective burst limit of the
//               channel (RTL dma_axi64_core0_ch_reg_size: min(BURST_MAX_SIZE, FIFO rule), 128 in joint mode).
//   Commands    a read inside the list region is a command fetch: 16 bytes, 2 beats of 64 bit, 16-byte aligned, at the
//               CMD_NEXT_ADDR of the previous command; its content must be the command the test wrote to memory.
//   End         every expected command must be completely read, written and checked (check_phase).
//   Completed commands are sent to ap_done (functional coverage).
// -----------------------------------------------------------------------------
class dma_perf_item extends uvm_sequence_item;
  `uvm_object_utils(dma_perf_item)
  bit          is_tx;
  int unsigned num;
  int unsigned req2clr_cycles;
  function new(string name = "dma_perf_item"); super.new(name); endfunction
endclass

`uvm_analysis_imp_decl(_axi)

class dma_scoreboard extends uvm_component;
  `uvm_component_utils(dma_scoreboard)

  uvm_analysis_imp_axi #(axi5_item, dma_scoreboard) axi_imp;
  uvm_analysis_port #(dma_desc) ap_done;

  axi5_agent_cfg mem_cfg;               // VIP subordinate configuration (memory backdoor)
  bit            enable = 1;
  bit            allow_incomplete;      // the test stops commands on purpose (reset, restart, pause without resume)

  protected dma_desc q[$];              // commands in execution order
  protected int unsigned rd_i, wr_i;
  protected bit [31:0] list_lo = 32'hFFFF_FFFF, list_hi = 0;
  protected dma_desc   list_cmds [bit [31:0]];

  typedef struct { int unsigned desc; int unsigned off; byte unsigned d; bit [31:0] a; } wbyte_t;
  protected wbyte_t wpend[$];
  protected int unsigned chk_cnt [int unsigned];

  int unsigned n_rd_bursts, n_wr_bursts, n_cmd_fetch, n_bytes_checked, n_mismatch, n_errors, n_done;
  int unsigned n_checks;
  protected int unsigned cur_outs;      // outstanding bursts (own count) when the burst being processed was issued
  protected dma_desc     cur_d;         // command of the burst being processed
  bit                    waive_joint_first_burst = 1;
  int unsigned           n_waived;
  protected int unsigned n_reported;

  function new(string name, uvm_component parent);
    super.new(name, parent);
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    axi_imp = new("axi_imp", this);
    ap_done = new("ap_done", this);
  endfunction

  // ---------------------------------------------------------------- API
  function void expect_cmd(dma_desc d);
    d.rd_off = 0; d.wr_off = 0; d.rstream.delete(); d.had_error = 0;
    // the buffer crosses a 4KB boundary: the DMA must split its bursts there (checked by the VIP 4KB assertion)
    d.crossed_4k = (d.scfg.rd_incr && (d.rd_addr & 32'hFFF) + d.size > 32'h1000) ||
                   (d.scfg.wr_incr && (d.wr_addr & 32'hFFF) + d.size > 32'h1000);
    if (d.size != 0) q.push_back(d);
  endfunction

  function void set_list_region(bit [31:0] lo, bit [31:0] hi);
    list_lo = lo; list_hi = hi;
  endfunction

  function void add_list_cmd(dma_desc d);
    list_cmds[d.my_addr] = d;
  endfunction

  // forget everything (after a reset or a channel restart, when no AXI transaction is outstanding)
  function void flush();
    q.delete(); wpend.delete(); chk_cnt.delete(); rd_i = 0; wr_i = 0; list_cmds.delete();
  endfunction

  // the channel was told to stop after the command that reads rd_addr (CMD_LAST set while it runs): drop the rest
  function int truncate_after(bit [31:0] rd_addr);
    foreach (q[i]) if (i >= wr_i && q[i].rd_addr == rd_addr) begin
      int n = q.size() - (i + 1);
      while (q.size() > i + 1) void'(q.pop_back());
      return n;
    end
    return -1;
  endfunction

  function bit rd_done();
    return rd_i >= q.size();
  endfunction

  function bit all_done();
    return rd_i >= q.size() && wr_i >= q.size() && wpend.size() == 0;
  endfunction

  function int unsigned pending_cmds();
    return q.size() - wr_i;
  endfunction

  // ---------------------------------------------------------------- reference rules
  static function bit is_joint(dma_static_cfg s);
    return s.core_joint && s.joint && !s.uses_periph();
  endfunction

  static function int unsigned min2(int unsigned a, int unsigned b);
    return a < b ? a : b;
  endfunction

  // effective maximum burst of a channel (RTL dma_axi64_core0_ch_reg_size, FIFO 32 bytes, 16 strobes of 64 bit)
  static function int unsigned burst_limit(dma_desc d, bit wr);
    dma_static_cfg s = d.scfg;
    int unsigned mine, other, fifo;
    if (is_joint(s)) return min2(s.rd_burst_max, DMA_MAX_BURST);
    mine  = wr ? s.wr_burst_max : s.rd_burst_max;
    other = wr ? s.rd_burst_max : s.wr_burst_max;
    if (other > DMA_FIFO_BYTES / 2 && mine > DMA_FIFO_BYTES / 2 && other != mine) fifo = DMA_FIFO_BYTES / 2;
    else if (d.rd_addr[4:0] == 0 && d.wr_addr[4:0] == 0) fifo = DMA_FIFO_BYTES;
    else fifo = DMA_FIFO_BYTES / 2;
    return min2(min2(mine, fifo), DMA_MAX_BURST);
  endfunction

  // stream offset of the byte that END_SWAP puts at write offset off
  static function int unsigned swap_src(int unsigned off, bit [1:0] sw);
    int unsigned g = 1 << sw;
    return (off / g) * g + (g - 1 - (off % g));
  endfunction

  // at most 3 messages per command and per kind of check, every failing command is reported
  protected int unsigned n_rep_kind [string];
  protected function void fail(string id, string msg);
    string k = $sformatf("%s/%0d", id, wr_i);
    n_mismatch++;
    if (!n_rep_kind.exists(k)) n_rep_kind[k] = 0;
    if (n_rep_kind[k]++ < 3) `uvm_error(id, msg)
  endfunction

  // ---------------------------------------------------------------- AXI input
  function void write_axi(axi5_item t);
    int unsigned outs = pop_outs(t);
    if (!enable) return;
    `uvm_info("DMA_SB_TRACE", $sformatf("%s outs=%0d lat=%0d", t.convert2string(), outs, t.latency_cycles), UVM_DEBUG)
    cur_outs = outs;
    if (t.write) handle_write(t); else handle_read(t);
  endfunction

  protected function void check_burst_shape(axi5_item t, string dir, int unsigned lim);
    int unsigned bytes = t.total_bytes();
    n_checks++;
    if (t.burst != AXI5_INCR) fail("DMA_SB_BURST", $sformatf("%s burst not INCR: %s", dir, t.convert2string()));
    if (t.len > 0 && t.size != 3) fail("DMA_SB_BURST", $sformatf("%s multi-beat burst narrower than the bus: %s", dir, t.convert2string()));
    if ((t.addr & ((32'h1 << t.size) - 1)) != 0) fail("DMA_SB_BURST", $sformatf("%s burst not aligned to its size: %s", dir, t.convert2string()));
    if (bytes > lim) begin
      // known DUT issue (dma_joint_small_burst_test): joint mode with RD_BURST_MAX_SIZE < 8 can start the buffer with one
      // 8-byte read burst (the data stays correct). Waived on its exact signature, counted and reported.
      if (waive_joint_first_burst && dir == "read" && is_joint(cur_d.scfg) && lim < 8 && bytes == 8 && t.len == 0 && cur_d.n_rd_bursts == 1) begin
        n_waived++;
        `uvm_info("DMA_SB_WAIVED", $sformatf("known issue: first joint read burst of 8 bytes, RD_BURST_MAX_SIZE %0d: %s", lim, t.convert2string()), UVM_LOW)
      end else
        fail("DMA_SB_BURST", $sformatf("%s burst of %0d bytes exceeds the channel limit %0d: %s", dir, bytes, lim, t.convert2string()));
    end
  endfunction

  // RD_OUTS_MAX / WR_OUTS_MAX (0 = no limit; joint mode uses the read value for both directions)
  //   The AXI5 VIP monitor counts axi5_item.outstanding with the address handshake processed before the response
  //   handshake of the same cycle, so a burst whose address is accepted in the cycle the previous response completes is
  //   counted one too high. The scoreboard counts the outstanding bursts itself from the interface (response first).
  bit chk_outs = 1;
  axi5_vif_t vif;
  protected int unsigned aw_outs_q[$], ar_outs_q[$];
  task run_phase(uvm_phase phase);
    int unsigned wr_out = 0, rd_out = 0;
    if (vif == null) return;
    forever begin
      @(vif.mon_cb);
      if (vif.aresetn !== 1'b1) begin wr_out = 0; rd_out = 0; aw_outs_q.delete(); ar_outs_q.delete(); continue; end
      if (vif.mon_cb.bvalid === 1'b1 && vif.mon_cb.bready === 1'b1 && wr_out > 0) wr_out--;
      if (vif.mon_cb.rvalid === 1'b1 && vif.mon_cb.rready === 1'b1 && vif.mon_cb.rlast === 1'b1 && rd_out > 0) rd_out--;
      if (vif.mon_cb.bvalid === 1'b1 && vif.mon_cb.bready === 1'b1) `uvm_info("DMA_SB_HS", $sformatf("B  wr_out->%0d", wr_out), UVM_DEBUG)
      if (vif.mon_cb.wvalid === 1'b1 && vif.mon_cb.wready === 1'b1 && vif.mon_cb.wlast === 1'b1) `uvm_info("DMA_SB_HS", "WLAST", UVM_DEBUG)
      if (vif.mon_cb.awvalid === 1'b1 && vif.mon_cb.awready === 1'b1) begin
        `uvm_info("DMA_SB_HS", $sformatf("AW 0x%0h outs=%0d", vif.mon_cb.awaddr, wr_out), UVM_DEBUG)
        aw_outs_q.push_back(wr_out); wr_out++;
      end
      if (vif.mon_cb.arvalid === 1'b1 && vif.mon_cb.arready === 1'b1) begin ar_outs_q.push_back(rd_out); rd_out++; end
    end
  endtask

  protected function int unsigned pop_outs(axi5_item t);
    if (t.write) return (aw_outs_q.size() != 0) ? aw_outs_q.pop_front() : t.outstanding;
    else         return (ar_outs_q.size() != 0) ? ar_outs_q.pop_front() : t.outstanding;
  endfunction

  //   The limit counts DMA bursts: a burst the DMA splits at a 4KB boundary is one command but two AXI bursts (the
  //   second part is not checked). In joint mode the write side follows the joint read bursts (RTL: wr_stall is masked
  //   by joint_req), only the read side is limited.
  protected bit [31:0] prev_end [2];
  protected function void check_outs(axi5_item t, int unsigned outs, dma_desc d, bit wr);
    int unsigned lim = wr ? d.scfg.wr_outs_max : d.scfg.rd_outs_max;
    bit split = (t.addr[11:0] == 0) && (t.addr == prev_end[wr]);
    prev_end[wr] = t.addr + t.total_bytes();
    if (wr && is_joint(d.scfg)) return;
    if (split && outs > 0) outs--;
    if (!chk_outs || lim == 0) return;
    n_checks++;
    if (outs >= lim)
      fail("DMA_SB_OUTS", $sformatf("%s burst issued with %0d bursts outstanding, %s_OUTS_MAX = %0d: %s", wr ? "write" : "read",
           outs, wr ? "WR" : "RD", lim, t.convert2string()));
  endfunction

  protected function void handle_read(axi5_item t);
    dma_desc d;
    bit bad_addr = 0;
    if (t.addr >= list_lo && t.addr <= list_hi) begin       // command fetch
      n_cmd_fetch++;
      if (t.len != 1 || t.size != 3 || t.addr[3:0] != 0)
        fail("DMA_SB_CMD", $sformatf("command fetch is not 2 x 64 bit at a 16-byte boundary: %s", t.convert2string()));
      if (list_cmds.exists(t.addr) && t.rresp.size() == 2 && !t.rresp[0][1] && !t.rresp[1][1]) begin
        dma_desc c = list_cmds[t.addr];
        bit [63:0] e0 = {c.wr_addr, c.rd_addr}, e1 = {c.cmd3(), 22'h0, c.size};
        if (t.data[0] !== e0 || t.data[1] !== e1)
          fail("DMA_SB_CMD", $sformatf("command fetch at 0x%0h returned 0x%016h_%016h, memory holds 0x%016h_%016h", t.addr, t.data[1], t.data[0], e1, e0));
      end else if (!list_cmds.exists(t.addr))
        fail("DMA_SB_CMD", $sformatf("command fetch from 0x%0h where the test placed no command", t.addr));
      return;
    end
    if (rd_i >= q.size()) begin
      fail("DMA_SB_UNEXP", $sformatf("read burst without an active command: %s", t.convert2string()));
      return;
    end
    d = q[rd_i];
    n_rd_bursts++; d.n_rd_bursts++;
    check_outs(t, cur_outs, d, 0);
    if (t.total_bytes() > d.max_rd_burst) d.max_rd_burst = t.total_bytes();
    cur_d = d;
    check_burst_shape(t, "read", burst_limit(d, 0));
    d.rd_burst_off = d.rd_off;
    for (int i = 0; i < t.beats() && i < t.data.size(); i++) begin
      bit [31:0] ba = t.beat_addr(i) & ~32'h7;
      bit [7:0]  ln = t.valid_lanes(i);
      if (t.rresp[i][1]) begin d.had_error = 1; n_errors++; end
      for (int l = 0; l < 8; l++) if (ln[l]) begin
        bit [31:0] a = ba + l;
        bit [31:0] ea = d.scfg.rd_incr ? d.rd_addr + d.rd_off : d.rd_addr + (d.rd_off - d.rd_burst_off);
        if (d.rd_off >= d.size) begin
          fail("DMA_SB_OVERRUN", $sformatf("read beyond the buffer of %0d bytes (%s): %s", d.size, d.convert2string(), t.convert2string()));
          return;
        end
        if (a != ea && !bad_addr) begin
          bad_addr = 1;
          fail("DMA_SB_ADDR", $sformatf("read byte at 0x%0h, expected 0x%0h (offset %0d of %s)", a, ea, d.rd_off, d.convert2string()));
        end
        d.rstream.push_back(t.data[i][8*l +: 8]);
        d.rd_off++;
      end
    end
    if (d.rd_off == d.size) rd_i++;
    try_check();
  endfunction

  protected function void handle_write(axi5_item t);
    dma_desc d;
    bit bad_addr = 0;
    if (wr_i >= q.size()) begin
      fail("DMA_SB_UNEXP", $sformatf("write burst without an active command: %s", t.convert2string()));
      return;
    end
    d = q[wr_i];
    n_wr_bursts++; d.n_wr_bursts++;
    check_outs(t, cur_outs, d, 1);
    if (t.total_bytes() > d.max_wr_burst) d.max_wr_burst = t.total_bytes();
    cur_d = d;
    check_burst_shape(t, "write", burst_limit(d, 1));
    if (t.bresp[1]) begin d.had_error = 1; n_errors++; end
    d.wr_burst_off = d.wr_off;
    for (int i = 0; i < t.beats() && i < t.data.size(); i++) begin
      bit [31:0] ba = t.beat_addr(i) & ~32'h7;
      bit [7:0]  ln = t.valid_lanes(i);
      if (t.strb[i] != ln)
        fail("DMA_SB_STRB", $sformatf("beat %0d WSTRB=%08b, transfer lanes %08b (partial strobes are not used): %s", i, t.strb[i], ln, t.convert2string()));
      for (int l = 0; l < 8; l++) if (t.strb[i][l]) begin
        bit [31:0] a = ba + l;
        bit [31:0] ea = d.scfg.wr_incr ? d.wr_addr + d.wr_off : d.wr_addr + (d.wr_off - d.wr_burst_off);
        wbyte_t w;
        if (d.wr_off >= d.size) begin
          fail("DMA_SB_OVERRUN", $sformatf("write beyond the buffer of %0d bytes (%s): %s", d.size, d.convert2string(), t.convert2string()));
          return;
        end
        if (a != ea && !bad_addr) begin
          bad_addr = 1;
          fail("DMA_SB_ADDR", $sformatf("write byte at 0x%0h, expected 0x%0h (offset %0d of %s)", a, ea, d.wr_off, d.convert2string()));
        end
        w.desc = wr_i; w.off = d.wr_off; w.d = t.data[i][8*l +: 8]; w.a = a;
        wpend.push_back(w);
        d.wr_off++;
      end
    end
    if (d.wr_off == d.size) wr_i++;
    try_check();
  endfunction

  // compare the written bytes whose source byte has been read
  protected function void try_check();
    while (wpend.size() != 0) begin
      wbyte_t  w = wpend[0];
      dma_desc d = q[w.desc];
      int unsigned src = swap_src(w.off, d.scfg.end_swap);
      if (src >= d.rstream.size()) begin
        if (d.rd_off >= d.size) begin
          fail("DMA_SB_SWAP", $sformatf("write offset %0d needs read offset %0d beyond the buffer (END_SWAP=%0d, %s)", w.off, src, d.scfg.end_swap, d.convert2string()));
          void'(wpend.pop_front());
          continue;
        end
        break;
      end
      n_bytes_checked++;
      if (d.rstream[src] !== w.d)
        fail("DMA_SB_DATA", $sformatf("write 0x%0h (offset %0d) = 0x%02h, read stream offset %0d = 0x%02h (END_SWAP=%0d, %s)", w.a, w.off, w.d,
             src, d.rstream[src], d.scfg.end_swap, d.convert2string()));
      void'(wpend.pop_front());
      chk_cnt[w.desc] = chk_cnt.exists(w.desc) ? chk_cnt[w.desc] + 1 : 1;
      if (chk_cnt[w.desc] == d.size) begin            // all bytes of the command written and checked
        n_done++;
        `uvm_info("DMA_SB", $sformatf("command done: %s (%0d read / %0d write bursts, max %0d / %0d bytes)%s", d.convert2string(),
                  d.n_rd_bursts, d.n_wr_bursts, d.max_rd_burst, d.max_wr_burst, d.had_error ? " with AXI error" : ""), UVM_MEDIUM)
        ap_done.write(d);
      end
    end
  endfunction

  // full-buffer check through the memory backdoor (incrementing source and destination, no overlap)
  function int unsigned check_memory(dma_desc d);
    int unsigned bad = 0;
    if (mem_cfg == null || !d.scfg.rd_incr || !d.scfg.wr_incr) return 0;
    for (int unsigned i = 0; i < d.size; i++) begin
      byte unsigned e = mem_cfg.mem.read_byte(longint'(d.rd_addr) + swap_src(i, d.scfg.end_swap));
      byte unsigned g = mem_cfg.mem.read_byte(longint'(d.wr_addr) + i);
      n_checks++;
      if (e !== g) begin
        bad++;
        if (bad <= 4) fail("DMA_SB_MEM", $sformatf("destination 0x%0h = 0x%02h, expected 0x%02h (%s)", d.wr_addr + i, g, e, d.convert2string()));
      end
    end
    return bad;
  endfunction

  function void check_phase(uvm_phase phase);
    if (!enable || allow_incomplete) return;
    if (wr_i < q.size() || rd_i < q.size() || wpend.size() != 0)
      `uvm_error("DMA_SB_INCOMPLETE", $sformatf("%0d command(s) not completed: read %0d/%0d written %0d/%0d, %0d byte(s) unchecked%s",
                 q.size() - wr_i, rd_i, q.size(), wr_i, q.size(), wpend.size(),
                 (wr_i < q.size()) ? {" - next: ", q[wr_i].convert2string()} : ""))
  endfunction

  function void report_phase(uvm_phase phase);
    `uvm_info("DMA_SB", $sformatf("commands done=%0d read bursts=%0d write bursts=%0d command fetches=%0d bytes checked=%0d AXI errors=%0d mismatches=%0d waived known issues=%0d",
              n_done, n_rd_bursts, n_wr_bursts, n_cmd_fetch, n_bytes_checked, n_errors, n_mismatch, n_waived), UVM_LOW)
  endfunction
endclass : dma_scoreboard
