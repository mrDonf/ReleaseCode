// -----------------------------------------------------------------------------
// dma_vseq_lib - virtual sequences of the dma_axi64 testbench
//   dma_base_vseq gives the register / memory / channel helpers; every scenario is one derived virtual sequence.
//   Register accesses go through the RAL (front door = APB VIP); raw APB accesses (any address, PSTRB / PPROT) use the
//   APB VIP sequences apb_write_seq / apb_read_seq.
// -----------------------------------------------------------------------------
class dma_base_vseq extends uvm_sequence;
  `uvm_object_utils(dma_base_vseq)

  dma_env                env;
  dma_reg_model          rm;
  virtual dma_sys_if     sys;
  virtual vip_clk_rst_if crif;
  uvm_status_e           st;
  int unsigned           n_cmds = 8;               // generic size knob (+DMA_N=<n>)
  bit                    allow_swap_narrow;        // allow the configuration of the known END_SWAP / joint issue
  bit                    last_ok;                  // the last wait_done() completed
  bit                    allow_joint_rd_4k;        // allow the configuration of the known joint / 4KB read issue
  bit                    allow_fixed_unaligned;    // allow the configuration of the known fixed-address issue
  protected bit [31:0]   dst_ptr;                  // next free destination offset (destinations never overlap)
  protected bit [31:0]   list_ptr;

  function new(string name = "dma_base_vseq");
    super.new(name);
    void'($value$plusargs("DMA_N=%d", n_cmds));
  endfunction

  function void init(dma_env e, virtual dma_sys_if s, virtual vip_clk_rst_if c);
    env = e; rm = e.regmodel; sys = s; crif = c;
  endfunction

  task clk(int unsigned n = 1);
    repeat (n) @(posedge crif.clk);
  endtask

  // ---------------------------------------------------------------- register access
  task reg_wr(uvm_reg r, uvm_reg_data_t v, bit exp_err = 0);
    r.write(st, v, .parent(this));
    if ((st != UVM_IS_OK) != exp_err)
      `uvm_error("DMA_REG", $sformatf("write %s = 0x%0h: status %s, expected %s", r.get_name(), v, st.name(), exp_err ? "PSLVERR" : "OKAY"))
  endtask

  task reg_rd(uvm_reg r, output uvm_reg_data_t v, input bit exp_err = 0);
    r.read(st, v, .parent(this));
    if ((st != UVM_IS_OK) != exp_err)
      `uvm_error("DMA_REG", $sformatf("read %s: status %s, expected %s", r.get_name(), st.name(), exp_err ? "PSLVERR" : "OKAY"))
  endtask

  task reg_chk(uvm_reg r, uvm_reg_data_t exp, uvm_reg_data_t mask = 32'hFFFF_FFFF, string what = "");
    uvm_reg_data_t v;
    reg_rd(r, v);
    if ((v & mask) !== (exp & mask))
      `uvm_error("DMA_REG_CHK", $sformatf("%s %s = 0x%08h, expected 0x%08h (mask 0x%08h)", what, r.get_name(), v, exp, mask))
  endtask

  task apb_wr(bit [12:0] a, bit [31:0] d, output bit err, input bit [3:0] strb = 4'hF, input bit [2:0] prot = 3'b000);
    apb_write_seq s = apb_write_seq::type_id::create("apb_wr");
    s.addr = a; s.data = d; s.strb = strb; s.prot = prot;
    s.start(env.apb.mst.sqr, this);
    err = s.err;
  endtask

  task apb_rd(bit [12:0] a, output bit [31:0] d, output bit err, input bit [2:0] prot = 3'b000);
    apb_read_seq s = apb_read_seq::type_id::create("apb_rd");
    s.addr = a; s.prot = prot;
    s.start(env.apb.mst.sqr, this);
    d = s.data; err = s.err;
  endtask

  // ---------------------------------------------------------------- configuration objects
  function dma_static_cfg new_static();
    dma_static_cfg s = dma_static_cfg::type_id::create("scfg");
    return s;
  endfunction

  function dma_static_cfg rand_static(bit jm = 0);
    dma_static_cfg s = new_static();
    if (!s.randomize() with { core_joint == jm; }) `uvm_fatal("DMA_VSEQ", "randomize static cfg")
    return s;
  endfunction

  // size drawn so that every size bin of the coverage model is visited
  function int unsigned rand_size(int unsigned lo = 1, int unsigned hi = 1023);
    int unsigned v;
    case ($urandom_range(7))
      0: v = 1;
      1: v = $urandom_range(7, 2);
      2: v = $urandom_range(15, 8);
      3: v = $urandom_range(31, 16);
      4: v = 32;
      5: v = $urandom_range(127, 33);
      6: v = $urandom_range(511, 128);
      default: v = $urandom_range(1023, 512);
    endcase
    if (v < lo) v = lo;
    if (v > hi) v = hi;
    return v;
  endfunction

  // a command of `size` bytes; rd_al / wr_al: byte offset inside the 64-bit word (-1 = random); near_4k: start the
  // buffers just below a 4KB boundary so that the DMA must split its bursts there
  function dma_desc new_desc(dma_static_cfg s, int unsigned size, int rd_al = -1, int wr_al = -1, bit near_4k = 0,
                             bit set_int = 0);
    dma_desc d = dma_desc::type_id::create("desc");
    int unsigned g = 1 << s.end_swap;
    bit [31:0] ro, wo;
    if (g > 1) size = (size < g) ? g : (size / g) * g;      // END_SWAP restriction (spec 4.20)
    // DUT issue (not in the TRM): joint mode with END_SWAP and RD_BURST_MAX_SIZE below the swap width writes wrong data
    // (dma_endian_narrow_test reproduces it); the other tests keep the burst limit at least as wide as the swap
    if (g > 1 && s.core_joint && s.joint && !s.uses_periph() && s.rd_burst_max < g && !allow_swap_narrow) s.rd_burst_max = 8;
    if (size > 1023) size = (1023 / g) * g;
    // DUT issue (dma_fixed_addr_test): memory reads with RD_INCR = 0 return wrong data when several read bursts are
    // outstanding and the bursts are narrower than the bus (unaligned address, burst limit < 8 or a short last burst);
    // the other tests use full-width fixed-address reads
    if (!s.rd_incr && s.rd_periph_num == 0 && !allow_fixed_unaligned) begin
      size = (size < 8) ? 8 : size & ~32'h7;
      if (s.rd_burst_max < 8) s.rd_burst_max = 8;
    end
    ro = $urandom_range('hE000, 0);
    if (near_4k) ro = (ro | 32'hFFF) - $urandom_range(size > 8 ? size - 1 : 8, 1) + 1;
    ro = (rd_al >= 0) ? ((ro & ~32'h7) | rd_al) : ro;
    ro = ro & ~(g - 1);
    wo = dst_ptr + $urandom_range(64, 0);
    if (near_4k) wo = ((wo + 32'hFFF) & ~32'hFFF) + 32'hFFF - $urandom_range(size > 8 ? size - 1 : 8, 1) + 1;
    wo = (wr_al >= 0) ? ((wo & ~32'h7) | wr_al) : wo;
    wo = wo & ~(g - 1);
    dst_ptr = (wo + size + 64 + 32'h7) & ~32'h7;
    if (dst_ptr > 32'h00F0_0000) dst_ptr = 0;
    // DUT issue (dma_joint_4k_test): joint mode hangs for some read buffers that cross a 4KB boundary; the other tests
    // keep joint read buffers inside one 4KB page (joint writes across 4KB and independent mode are not restricted)
    if (s.core_joint && s.joint && !s.uses_periph() && !allow_joint_rd_4k && (ro & 32'hFFF) + size > 32'h1000)
      ro = (ro & ~32'hFFF) | (ro & (32'h7 & ~(g - 1)));
    if (!s.rd_incr && s.rd_periph_num == 0 && !allow_fixed_unaligned) ro = ro & ~32'h7;
    d.rd_addr = MEM_SRC_BASE + ro;
    d.wr_addr = MEM_DST_BASE + wo;
    d.size    = size;
    d.set_int = set_int;
    d.last    = 1;
    d.next_addr = 0;
    $cast(d.scfg, s.clone());
    return d;
  endfunction

  // source data (memory backdoor, also into the VIP scoreboard reference memory)
  function void fill_source(dma_desc d);
    env.mem_fill_random(d.rd_addr, d.scfg.rd_incr ? d.size + 8 : DMA_MAX_BURST + 8);
  endfunction

  // ---------------------------------------------------------------- channel control
  task program_static(dma_static_cfg s);
    reg_wr(rm.sh.core0_joint, s.core_joint);
    reg_wr(rm.ch0.static0, s.static0());
    reg_wr(rm.ch0.static1, s.static1());
    reg_wr(rm.ch0.static2, s.static2());
    reg_wr(rm.ch0.static4, s.static4());
  endtask

  task program_cmd(dma_desc d);
    reg_wr(rm.ch0.cmd0, d.rd_addr);
    reg_wr(rm.ch0.cmd1, d.wr_addr);
    reg_wr(rm.ch0.cmd2, d.size);
    reg_wr(rm.ch0.cmd3, d.cmd3());
  endtask

  task start_channel(bit via_core = 0);
    if (via_core) reg_wr(rm.sh.core0_start, 8'h01);       // CORE0_CH_START: start channel 0 (bits 1..7: no channel)
    else          reg_wr(rm.ch0.ch_start, 1);
  endtask

  // wait until every expected command was checked by the scoreboard and the DMA is idle again
  task wait_done(int unsigned max_cycles = 300000, string what = "transfer");
    int unsigned n = 0, stable = 0;
    clk(4);
    while (n < max_cycles) begin
      if (sys.idle === 1'b1 && (!env.sb.enable || env.sb.all_done())) stable++; else stable = 0;
      if (stable >= 8) break;
      clk(1); n++;
    end
    last_ok = (n < max_cycles);
    if (!last_ok) begin
      `uvm_error("DMA_TIMEOUT", $sformatf("%s did not complete within %0d cycles (idle=%b, scoreboard pending %0d command(s))", what,
                 max_cycles, sys.idle, env.sb.pending_cmds()))
      recover();
    end
  endtask

  // the channel hangs (DUT error): reset the DUT, forget the pending commands, so that the next commands are checked
  // on their own
  task recover();
    `uvm_info("DMA_VSEQ", "recovery: DUT reset, scoreboard flushed", UVM_LOW)
    crif.pulse(5);
    env.sb.flush();
    rm.reset();
    clk(10);
  endtask

  // wait for the channel to become active (it leaves idle)
  task wait_busy(int unsigned max_cycles = 200);
    int unsigned n = 0;
    while (sys.idle === 1'b1 && n < max_cycles) begin clk(1); n++; end
  endtask

  task wait_int_bit(dma_int_e b, int unsigned max_cycles = 6000);
    int unsigned n = 0;
    while (sys.p_int_rawstat[b] !== 1'b1 && n < max_cycles) begin clk(1); n++; end
    if (n >= max_cycles) `uvm_error("DMA_INT", $sformatf("interrupt %s not raised within %0d cycles", b.name(), max_cycles))
    else `uvm_info("DMA_INT", $sformatf("interrupt %s raised after %0d cycles", b.name(), n), UVM_MEDIUM)
  endtask

  // the channel interrupt as software sees it: raw status, masked status, INT0_STATUS, INT pin; then clear it
  task check_and_clear_int(dma_int_e b, bit exp_pin = 1);
    uvm_reg_data_t v;
    reg_rd(rm.ch0.int_rawstat, v);
    if (!v[b]) `uvm_error("DMA_INT", $sformatf("INT_RAWSTAT = 0x%04h, bit %s not set", v, b.name()))
    reg_rd(rm.ch0.int_status, v);
    if (v[b] !== exp_pin) `uvm_error("DMA_INT", $sformatf("INT_STATUS = 0x%04h, bit %s expected %0b", v, b.name(), exp_pin))
    reg_rd(rm.sh.int0_status, v);
    if (exp_pin && v[0] !== 1'b1) `uvm_error("DMA_INT", $sformatf("INT0_STATUS = 0x%0h, channel 0 bit not set", v))
    clk(2);
    if (exp_pin && sys.int_o[0] !== 1'b1) `uvm_error("DMA_INT", $sformatf("INT pin low with %s pending and enabled", b.name()))
    reg_wr(rm.ch0.int_clear, 1 << b);
    clk(3);
    reg_rd(rm.ch0.int_rawstat, v);
    if (v[b] && b != INT_CH_END) `uvm_error("DMA_INT", $sformatf("INT_RAWSTAT bit %s still set after INT_CLEAR", b.name()))
  endtask

  // clear everything that is pending (also INT_COUNT end interrupts)
  task clear_all_ints();
    uvm_reg_data_t v;
    for (int k = 0; k < 20; k++) begin
      reg_wr(rm.ch0.int_clear, 13'h1FFF);
      clk(3);
      reg_rd(rm.ch0.count, v);
      if (v[19:16] == 0) break;
    end
    reg_rd(rm.ch0.int_rawstat, v);
    if (v != 0) `uvm_error("DMA_INT", $sformatf("INT_RAWSTAT = 0x%04h after clearing everything", v))
    clk(2);
    if (sys.int_o[0] !== 1'b0) `uvm_error("DMA_INT", "INT pin still high after clearing every interrupt")
  endtask

  // one command over APB: program, start, wait, check memory and the end-of-command interrupt
  task run_cmd(dma_desc d, bit via_core = 0, bit program_st = 1, bit chk_mem = 1);
    uvm_reg_data_t v;
    `uvm_info("DMA_VSEQ", $sformatf("command %s | %s", d.convert2string(), d.scfg.convert2string()), UVM_MEDIUM)
    fill_source(d);
    env.sb.expect_cmd(d);
    if (program_st) program_static(d.scfg);
    program_cmd(d);
    start_channel(via_core);
    wait_done();
    if (!last_ok) return;
    if (chk_mem) void'(env.sb.check_memory(d));
    reg_chk(rm.ch0.ch_active, 0, 32'h3, "after the command:");
    reg_chk(rm.ch0.count, 1, 32'hFFF, "BUFF_COUNT after one command:");
    reg_chk(rm.sh.idle, 1, 32'h1, "after the command:");
    reg_rd(rm.ch0.int_rawstat, v);
    if (v[INT_CH_END] !== d.set_int) `uvm_error("DMA_INT", $sformatf("CH_END raw status %0b, CMD_SET_INT %0b", v[INT_CH_END], d.set_int))
    if (d.set_int) begin
      reg_chk(rm.ch0.count, 1 << 16, 32'hF_0000, "INT_COUNT:");
      check_and_clear_int(INT_CH_END);
    end
  endtask

  // ---------------------------------------------------------------- command lists
  // Builds a list of n commands in memory (MEM_LIST_BASE) and starts it from APB: the APB command is either empty
  // (BUFFER_SIZE 0, recommended flow of spec 4.2) or a real first command. Returns the commands in execution order.
  task run_list(dma_static_cfg s, int unsigned n, bit head_empty, bit [1:0] int_kind, output dma_desc cmds[$],
                input bit wait_end = 1, input int unsigned size_lo = 1, input int unsigned size_hi = 1023);
    dma_desc head;
    bit [31:0] base = MEM_LIST_BASE + list_ptr;
    int unsigned n_int = 0, n_data;
    list_ptr = (list_ptr + (n + 2) * 16 + 32'h100) & 32'h0000_FF00;
    cmds.delete();
    env.sb.set_list_region(MEM_LIST_BASE, MEM_LIST_BASE + MEM_LIST_SIZE - 1);
    n_data = head_empty ? n : n + 1;
    // the APB command
    head = new_desc(s, rand_size(size_lo, size_hi));
    head.from_list = 0;
    if (head_empty) begin head.size = 0; head.set_int = 0; end
    head.last = 0;
    head.next_addr = base;
    // the list in memory
    for (int i = 0; i < n; i++) begin
      dma_desc c = new_desc(s, rand_size(size_lo, size_hi));
      c.from_list = 1;
      c.my_addr   = base + i * 16;
      c.last      = (i == n - 1);
      c.next_addr = c.last ? 32'h0 : base + (i + 1) * 16;
      cmds.push_back(c);
    end
    if (!head_empty) cmds.push_front(head);
    foreach (cmds[i]) begin
      cmds[i].set_int = (int_kind == 2) ? 1 : (int_kind == 1) ? (i % 2 == 0) : 0;
      if (cmds[i].set_int) n_int++;
      cmds[i].list_len = n_data; cmds[i].head_empty = head_empty; cmds[i].list_int_kind = int_kind;
      if (cmds[i].from_list) begin env.mem_write_cmd(cmds[i]); env.sb.add_list_cmd(cmds[i]); end
      fill_source(cmds[i]);
      env.sb.expect_cmd(cmds[i]);
    end
    `uvm_info("DMA_VSEQ", $sformatf("command list @0x%08h: %0d command(s) with data, empty head %0b, %0d end interrupt(s)", base, n_data,
              head_empty, n_int), UVM_MEDIUM)
    program_static(s);
    program_cmd(head);
    start_channel($urandom_range(1));
    if (!wait_end) return;
    wait_done(600000, "command list");
    foreach (cmds[i]) void'(env.sb.check_memory(cmds[i]));
    reg_chk(rm.ch0.count, n_int << 16, 32'hF_0000, "INT_COUNT after the list:");
    clear_all_ints();
  endtask
endclass : dma_base_vseq

// =====================================================================================================================
// Ported from the original testbench (dma_axi/verif)
// =====================================================================================================================

// apb_reset_test: reset values of every register, reset applied again in the middle of the simulation
class dma_reset_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_reset_vseq)
  function new(string name = "dma_reset_vseq"); super.new(name); endfunction

  // reset values that the TRM rev 1.6 documents differently from the RTL build (reported, not failed)
  task spec_deviations();
    uvm_reg_data_t v;
    reg_rd(rm.ch0.static0, v);
    if (v[27:24] != 4) `uvm_warning("SPEC_DEV", $sformatf("RD_OUTS_MAX resets to %0d, TRM: 4", v[27:24]))
    reg_rd(rm.ch0.static1, v);
    if (v[27:24] != 4) `uvm_warning("SPEC_DEV", $sformatf("WR_OUTS_MAX resets to %0d, TRM: 4", v[27:24]))
    if (v[30] != 1)    `uvm_warning("SPEC_DEV", "WR_OUTSTANDING resets to 0, TRM: 1 (outstanding mode not in this build)")
    reg_wr(rm.ch0.static0, 32'h0000_3000); reg_rd(rm.ch0.static0, v);
    if (v[13:12] != 2'b11) `uvm_warning("SPEC_DEV", $sformatf("RD_ALLOW_FULL_BURST / RD_ALLOW_FULL_FIFO [13:12] not writable (read %0b), TRM: RW", v[13:12]))
    reg_wr(rm.ch0.static0, 32'h0000_0000);
    reg_rd(rm.ch0.static2, v);
    if (v[16] != 0)    `uvm_warning("SPEC_DEV", "STATIC_REG2.JOINT resets to 1, TRM: 0")
    reg_rd(rm.ch0.cmd_outs, v);
    if (v[5:0] != 63 || v[13:8] != 63) `uvm_warning("SPEC_DEV", $sformatf("CMD_OUTS_REG resets to 0x%0h, TRM: RD/WR_CMD_OUTS = 63", v))
    reg_rd(rm.sh.core0_clkdiv, v);
    if (v[3:0] != 1)   `uvm_warning("SPEC_DEV", $sformatf("CORE0_CLKDIV resets to %0d, TRM: 1 (no clock divider in this build)", v[3:0]))
  endtask

  task check_reset_state(string when);
    uvm_reg_hw_reset_seq rs = uvm_reg_hw_reset_seq::type_id::create("rs");
    `uvm_info("DMA_VSEQ", {"register reset values ", when}, UVM_LOW)
    rs.model = rm;
    rs.start(null, this);
    // volatile registers have defined reset values too
    reg_chk(rm.ch0.fifo_fullness, DMA_FIFO_BYTES, 32'h003F_003F, when);
    reg_chk(rm.ch0.cmd_outs, 0, 32'h0F0F, when);
    reg_chk(rm.ch0.ch_active, 0, 32'h3, when);
    reg_chk(rm.ch0.count, 0, 32'h000F_0FFF, when);
    reg_chk(rm.ch0.int_rawstat, 0, 32'h1FFF, when);
    reg_chk(rm.ch0.int_status, 0, 32'h1FFF, when);
    reg_chk(rm.ch0.restrict_r, 32'h7, 32'h1FF, when);       // start addresses 0: aligned to the FIFO, nothing else
    reg_chk(rm.ch0.rd_offsets, 0, 32'h3FF, when);
    reg_chk(rm.ch0.wr_offsets, 0, 32'h3FF, when);
    reg_chk(rm.sh.int0_status, 0, 32'hFF, when);
    reg_chk(rm.sh.periph_rx_ctrl, 0, 32'hFFFF_FFFE, when);
    reg_chk(rm.sh.periph_tx_ctrl, 0, 32'hFFFF_FFFE, when);
    reg_chk(rm.sh.idle, 1, 32'h1, when);
    if (sys.int_o[0] !== 1'b0) `uvm_error("DMA_RESET", {"INT pin not low ", when})
    if (sys.idle !== 1'b1)     `uvm_error("DMA_RESET", {"idle pin not high ", when})
    if (sys.periph_rx_clr !== '0 || sys.periph_tx_clr !== '0) `uvm_error("DMA_RESET", {"periph_clr not low ", when})
  endtask

  task body();
    check_reset_state("after power-on reset");
    spec_deviations();
    // non-default values everywhere, then reset in the middle of the simulation
    reg_wr(rm.ch0.cmd0, 32'hA5A5_5A5A); reg_wr(rm.ch0.cmd1, 32'h5A5A_A5A5); reg_wr(rm.ch0.cmd2, 10'h155);
    reg_wr(rm.ch0.cmd3, 32'hFFFF_FFF0);
    reg_wr(rm.ch0.static0, 32'h0F3F_0080); reg_wr(rm.ch0.static1, 32'h0F3F_0080); reg_wr(rm.ch0.static2, 32'h3000_0000);
    reg_wr(rm.ch0.static4, 32'h0707_0707); reg_wr(rm.ch0.ch_enable, 0); reg_wr(rm.ch0.int_enable, 0);
    reg_wr(rm.sh.core0_joint, 1);
    clk(5);
    `uvm_info("DMA_VSEQ", "reset pulse", UVM_LOW)
    crif.pulse(10);
    rm.reset();
    clk(5);
    check_reset_state("after a reset in the middle of the simulation");
  endtask
endclass : dma_reset_vseq

// apb_directed_reg_write_read_test: the register values of the original test (peripheral 1 -> peripheral 1, 15 bytes,
// RD/WR_BURST_MAX_SIZE 8, tokens 3, outstanding limit 4, peripheral requests tied high).
// The original wrote CORE0_CH_START before the configuration: with the reset command (BUFFER_SIZE 0, CMD_LAST 0) that
// starts a command-list fetch from address 0 racing with the configuration. Here the start is issued after the
// configuration through CORE0_CH_START (CH_START is used by every other test).
class dma_directed_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_directed_vseq)
  function new(string name = "dma_directed_vseq"); super.new(name); endfunction
  task body();
    dma_static_cfg s = new_static();
    dma_desc d;
    uvm_reg_data_t v;
    env.periph.all_on();
    s.rd_burst_max = 8; s.rd_tokens = 3; s.rd_outs_max = 4; s.rd_incr = 1;        // 0x84032008
    s.wr_burst_max = 8; s.wr_tokens = 3; s.wr_outs_max = 4; s.wr_incr = 1;        // 0xC4032008 (bit 30 is RO here)
    s.rd_periph_num = 1; s.wr_periph_num = 1;                                     // 0x00010001
    d = dma_desc::type_id::create("d");
    d.rd_addr = 32'h0; d.wr_addr = 32'h0; d.size = 15; d.set_int = 0; d.last = 1;  // CMD2 = 0xF, CMD3 = 0x2
    $cast(d.scfg, s.clone());
    fill_source(d);
    env.sb.expect_cmd(d);
    reg_wr(rm.ch0.static0, 32'h8403_2008);
    reg_wr(rm.ch0.static1, 32'hC403_2008);
    reg_wr(rm.ch0.static4, 32'h0001_0001);
    reg_wr(rm.ch0.cmd2, 32'hF);
    reg_wr(rm.ch0.cmd3, 32'h2);
    reg_wr(rm.ch0.ch_enable, 1);
    // read back what was written (the original test name: write / read)
    // bit 13 (RD/WR_ALLOW_FULL_FIFO in the TRM) and bit 30 (WR_OUTSTANDING) are not registers in this RTL build
    reg_chk(rm.ch0.static0, 32'h8403_0008, 32'hFFFF_FFFF, "directed:");
    reg_chk(rm.ch0.static1, 32'h8403_0008, 32'hFFFF_FFFF, "directed:");
    reg_chk(rm.ch0.static4, 32'h0001_0001, 32'hFFFF_FFFF, "directed:");
    reg_chk(rm.ch0.cmd2, 32'hF, 32'hFFFF_FFFF, "directed:");
    reg_chk(rm.ch0.cmd3, 32'h2, 32'hFFFF_FFFF, "directed:");
    reg_chk(rm.ch0.ch_enable, 1, 32'h1, "directed:");
    reg_wr(rm.sh.core0_start, 1);       // CORE0_CH_START (0x1048) = 1 (channel 0)
    wait_done(20000, "directed peripheral transfer");
    reg_chk(rm.ch0.ch_active, 0, 32'h3, "directed:");
    if (env.periph.clr_count(0, 1) == 0 || env.periph.clr_count(1, 1) == 0)
      `uvm_error("DMA_PERIPH", "no periph_rx_clr[1] / periph_tx_clr[1] pulse for the peripheral transfer")
  endtask
endclass : dma_directed_vseq

// =====================================================================================================================
// Register tests
// =====================================================================================================================
class dma_reg_access_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_reg_access_vseq)
  function new(string name = "dma_reg_access_vseq"); super.new(name); endfunction

  task body();
    uvm_reg_bit_bash_seq bb = uvm_reg_bit_bash_seq::type_id::create("bb");
    int unsigned n_err_bad = 0;
    // 1. UVM bit bash of every RW / RO field (CH_START, INT_CLEAR, CORE0_CH_START, INT_RAWSTAT, CH_ENABLE,
    //    PERIPH_xX_CTRL excluded: side effects)
    // read-only registers answer PSLVERR to a write (spec 9.1): the bit bash cannot write them, their values are checked by
    // dma_reset_test and the PSLVERR response by the address sweep below
    begin
      uvm_reg regs[$];
      rm.get_registers(regs);
      foreach (regs[i]) begin
        uvm_reg_field f[$];
        bit all_ro = 1;
        regs[i].get_fields(f);
        foreach (f[j]) if (f[j].get_access() != "RO") all_ro = 0;
        if (all_ro) uvm_resource_db #(bit)::set({"REG::", regs[i].get_full_name()}, "NO_REG_BIT_BASH_TEST", 1, this);
      end
    end
    bb.model = rm;
    bb.start(null, this);
    // 2. response of every word address of the 13-bit APB space, read and write (PSLVERR classes of spec 9.1)
    for (int a = 0; a < 'h2000; a += 4) begin
      bit [31:0] d, wd;
      bit e;
      dma_reg_kind_e k;
      wd = $urandom;
      if (a == CH_START || a == CH_INT_RAWSTAT || a == CH_CMD3) wd = 0;     // no side effect
      if (a[12] && (a[7:0] == SH_CORE0_START || a[7:0] == SH_PERIPH_RX_CTRL || a[7:0] == SH_PERIPH_TX_CTRL)) wd = 0;
      if (a[12] && a[7:0] == SH_CORE0_JOINT) wd = 0;
      if (a == CH_ENABLE) wd = 1;
      if (a == CH_INT_ENABLE) wd = 32'h1FFF;
      apb_wr(a, wd, e);
      k = dma_coverage::reg_class(a, 1);
      if (e != (k != RK_OK)) begin
        n_err_bad++;
        if (n_err_bad < 10) `uvm_error("DMA_PSLVERR", $sformatf("write 0x%04h: PSLVERR=%0b, expected %0b (%s)", a, e, k != RK_OK, k.name()))
      end
      apb_rd(a, d, e);
      k = dma_coverage::reg_class(a, 0);
      if (e != (k != RK_OK)) begin
        n_err_bad++;
        if (n_err_bad < 10) `uvm_error("DMA_PSLVERR", $sformatf("read 0x%04h: PSLVERR=%0b, expected %0b (%s)", a, e, k != RK_OK, k.name()))
      end
      if (e && d != 0) `uvm_error("DMA_PSLVERR", $sformatf("read 0x%04h with PSLVERR returned 0x%08h (expected 0)", a, d))
    end
    // 3. unaligned addresses are not decoded
    for (int i = 0; i < 8; i++) begin
      bit [31:0] d; bit e;
      bit [12:0] a = ($urandom_range(13'h1FFF) & ~13'h3) | $urandom_range(3, 1);
      apb_rd(a, d, e);
      if (!e) `uvm_error("DMA_PSLVERR", $sformatf("unaligned read 0x%04h did not answer PSLVERR", a))
    end
    // 4. APB3 slave: PSTRB / PPROT of the APB4 VIP are ignored (full-word writes)
    for (int i = 0; i < 8; i++) begin
      bit [31:0] d, w = $urandom; bit e;
      apb_wr(CH_CMD0, w, e, 4'($urandom_range(15, 1)), 3'($urandom_range(7)));
      apb_rd(CH_CMD0, d, e, 3'($urandom_range(7)));
      if (d !== w) `uvm_error("DMA_APB", $sformatf("CMD_REG0 written 0x%08h with partial PSTRB / PPROT, read 0x%08h", w, d))
    end
    // 5. back-to-back transfers (PSEL kept high) on the command / static registers, then read back
    begin
      apb_burst_seq b = apb_burst_seq::type_id::create("b");
      apb_burst_seq r = apb_burst_seq::type_id::create("r");
      if (!b.randomize() with { n == 4; base == 0; write_burst == 1; }) `uvm_fatal("DMA_VSEQ", "randomize")
      b.start(env.apb.mst.sqr, this);
      if (!r.randomize() with { n == 9; base == 0; write_burst == 0; }) `uvm_fatal("DMA_VSEQ", "randomize")
      r.start(env.apb.mst.sqr, this);
    end
    // restore the reset state
    crif.pulse(4);
    rm.reset();
    clk(4);
  endtask
endclass : dma_reg_access_vseq

// =====================================================================================================================
// Data transfer tests
// =====================================================================================================================

// memory to memory, independent or joint mode, random sizes / alignments / burst limits / tokens / outstanding limits
class dma_mem2mem_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_mem2mem_vseq)
  int joint_mode = 0;          // 0 independent, 1 joint, 2 random
  bit rand_swap  = 0;
  bit rand_incr  = 0;
  bit sweep_al   = 1;          // walk all 8 x 8 address offsets
  function new(string name = "dma_mem2mem_vseq"); super.new(name); endfunction
  task body();
    for (int i = 0; i < n_cmds; i++) begin
      bit j = (joint_mode == 2) ? $urandom_range(1) : joint_mode;
      dma_static_cfg s = rand_static(j);
      dma_desc d;
      if (rand_swap) s.end_swap = $urandom_range(3);
      if (rand_incr) begin s.rd_incr = ($urandom_range(3) != 0); s.wr_incr = ($urandom_range(3) != 0); end
      d = new_desc(s, rand_size(), sweep_al ? i % 8 : -1, sweep_al ? (i / 8) % 8 : -1, ($urandom_range(5) == 0), $urandom_range(1));
      run_cmd(d, $urandom_range(1), 1, 1);
    end
  endtask
endclass : dma_mem2mem_vseq

// every burst limit combination, aligned and unaligned, independent mode; every joint burst length
class dma_burst_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_burst_vseq)
  function new(string name = "dma_burst_vseq"); super.new(name); endfunction
  task body();
    bit [7:0] lim[8] = '{1, 2, 4, 8, 16, 24, 32, 128};
    foreach (lim[r]) foreach (lim[w]) begin
      dma_static_cfg s = rand_static(0);
      dma_desc d;
      s.rd_burst_max = lim[r]; s.wr_burst_max = lim[w];
      d = new_desc(s, $urandom_range(300, 40), ((r + w) % 2) ? -1 : 0, ((r + w) % 2) ? -1 : 0);
      if ((r + w) % 2 == 0) begin d.rd_addr[4:0] = 0; d.wr_addr[4:0] = 0; end   // both FIFO aligned
      run_cmd(d);
    end
    // joint mode: RD_BURST_MAX_SIZE = 8 .. 128 (every AXI length 1..16), aligned buffers
    for (int n = 1; n <= 16; n++) begin
      dma_static_cfg s = rand_static(1);
      dma_desc d;
      s.rd_burst_max = 8 * n;
      d = new_desc(s, $urandom_range(1023, 8 * n * 3), 0, 0);
      d.rd_addr[6:0] = 0; d.wr_addr[6:0] = 0;
      run_cmd(d);
    end
  endtask
endclass : dma_burst_vseq

// command lists (scatter / gather)
class dma_list_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_list_vseq)
  int joint_mode = 2;
  function new(string name = "dma_list_vseq"); super.new(name); endfunction
  task body();
    int unsigned lens[4] = '{1, 2, 4, 6};
    for (int i = 0; i < n_cmds; i++) begin
      dma_static_cfg s = rand_static((joint_mode == 2) ? (i % 2) : joint_mode);
      dma_desc cmds[$];
      run_list(s, lens[i % 4], (i / 4) % 2, i % 3, cmds, 1, 1, 300);
    end
  endtask
endclass : dma_list_vseq

// stop a running list by setting CMD_LAST (power-down flow, spec 5.7), then pause with CH_ENABLE until idle
class dma_power_down_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_power_down_vseq)
  function new(string name = "dma_power_down_vseq"); super.new(name); endfunction
  task body();
    dma_static_cfg s = rand_static(0);
    dma_desc cmds[$];
    uvm_reg_data_t cur, c3;
    int n;
    s.rd_burst_max = 8; s.wr_burst_max = 8;
    env.cfg.axi_cfg.r_delay_min = 1; env.cfg.axi_cfg.r_delay_max = 4;
    run_list(s, 5, 1, 0, cmds, 0, 900, 1000);
    // wait until the second command of the list is being read, then make it the last one
    while (env.sb.n_cmd_fetch < 2) clk(1);
    clk(50);
    reg_rd(rm.ch0.cmd0, cur);
    reg_rd(rm.ch0.cmd3, c3);
    reg_wr(rm.ch0.cmd3, c3 | 32'h2);
    n = env.sb.truncate_after(cur);
    if (n < 0) `uvm_error("DMA_VSEQ", $sformatf("the running command (rd 0x%08h) is not an expected one", cur))
    else `uvm_info("DMA_VSEQ", $sformatf("CMD_LAST set while reading 0x%08h: %0d command(s) dropped", cur, n), UVM_LOW)
    wait_done(600000, "list stopped by CMD_LAST");
    reg_chk(rm.sh.idle, 1, 1, "after CMD_LAST:");
    env.cfg.axi_cfg.r_delay_min = 0; env.cfg.axi_cfg.r_delay_max = 0;
    clear_all_ints();
  endtask
endclass : dma_power_down_vseq

// END_SWAP 16 / 32 / 64 bit, independent and joint, all size classes
class dma_endian_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_endian_vseq)
  function new(string name = "dma_endian_vseq"); super.new(name); endfunction
  task body();
    int unsigned sizes[7] = '{6, 12, 24, 32, 96, 400, 1000};
    for (int sw = 0; sw < 4; sw++) foreach (sizes[k]) begin
      dma_static_cfg s = rand_static(k % 2);
      dma_desc d;
      s.end_swap = sw;
      d = new_desc(s, sizes[k]);
      run_cmd(d);
    end
  endtask
endclass : dma_endian_vseq

// peripheral flow control: RX (read peripheral), TX (write peripheral), both; handshake latency, periph delay, tokens,
// fixed addresses (RD_INCR / WR_INCR = 0)
class dma_periph_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_periph_vseq)
  function new(string name = "dma_periph_vseq"); super.new(name); endfunction
  task body();
    for (int i = 0; i < n_cmds; i++) begin
      dma_static_cfg s = rand_static(i % 2);      // joint requested but impossible with peripherals: channel works independent
      dma_desc d;
      int unsigned kind = i % 3;                  // 0 RX, 1 TX, 2 RX + TX
      s.rd_periph_num = (kind != 1) ? ((i % 2) ? $urandom_range(31, 16) : $urandom_range(15, 1)) : 0;
      s.wr_periph_num = (kind != 0) ? ((i % 2) ? $urandom_range(15, 1) : $urandom_range(31, 16)) : 0;
      if (s.wr_periph_num == s.rd_periph_num) s.wr_periph_num = (s.rd_periph_num % 31) + 1;
      s.rd_periph_delay = (i % 4 < 2) ? 0 : $urandom_range(7, 1);
      s.wr_periph_delay = (i % 4 >= 2) ? 0 : $urandom_range(7, 1);
      s.rd_incr = (s.rd_periph_num == 0) || (i % 4 == 1);
      s.wr_incr = (s.wr_periph_num == 0) || (i % 4 == 3);
      if (s.rd_periph_num) env.periph.set_line(0, s.rd_periph_num, (i % 3 == 0) ? PER_ALWAYS : PER_HANDSHAKE, 0, $urandom_range(20), 0, $urandom_range(10));
      if (s.wr_periph_num) env.periph.set_line(1, s.wr_periph_num, (i % 3 == 2) ? PER_ALWAYS : PER_HANDSHAKE, 0, $urandom_range(20), 0, $urandom_range(10));
      d = new_desc(s, rand_size(1, 400));
      run_cmd(d, $urandom_range(1));
      if (s.rd_periph_num && env.periph.clr_count(0, s.rd_periph_num) == 0) `uvm_error("DMA_PERIPH", $sformatf("no periph_rx_clr[%0d]", s.rd_periph_num))
      if (s.wr_periph_num && env.periph.clr_count(1, s.wr_periph_num) == 0) `uvm_error("DMA_PERIPH", $sformatf("no periph_tx_clr[%0d]", s.wr_periph_num))
      env.periph.all_off();
    end
  endtask
endclass : dma_periph_vseq

// software control of the peripheral requests (PERIPH_RX_CTRL / PERIPH_TX_CTRL, spec 4.12)
class dma_swctrl_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_swctrl_vseq)
  function new(string name = "dma_swctrl_vseq"); super.new(name); endfunction
  task body();
    for (int tx = 0; tx < 2; tx++) begin
      dma_static_cfg s = rand_static(0);
      dma_desc d;
      int unsigned num = tx ? 17 : 5;
      uvm_reg r = tx ? rm.sh.periph_tx_ctrl : rm.sh.periph_rx_ctrl;
      int unsigned n_req = 0;
      s.rd_burst_max = 16; s.wr_burst_max = 16;
      if (tx) s.wr_periph_num = num; else s.rd_periph_num = num;
      env.periph.set_line(tx, num, PER_SW);
      d = new_desc(s, 96);
      fill_source(d);
      env.sb.expect_cmd(d);
      program_static(s);
      program_cmd(d);
      start_channel();
      // RX: one request per read burst, TX: one request per write burst
      while (!(tx ? env.sb.all_done() : env.sb.rd_done()) && n_req < 200) begin
        uvm_reg_data_t v;
        reg_wr(r, 1 << num);
        n_req++;
        // the request bit is cleared by the hardware periph_clr of the burst
        for (int k = 0; k < 400; k++) begin
          reg_rd(r, v);
          if (v[num] == 0) break;
          clk(5);
        end
        if (v[num] != 0) begin `uvm_error("DMA_PERIPH", $sformatf("%s_CTRL bit %0d not cleared by the hardware", tx ? "PERIPH_TX" : "PERIPH_RX", num)); break; end
      end
      wait_done(50000, "software-requested peripheral transfer");
      `uvm_info("DMA_VSEQ", $sformatf("%s software requests: %0d", tx ? "TX" : "RX", n_req), UVM_LOW)
      env.periph.all_off();
    end
  endtask
endclass : dma_swctrl_vseq

// =====================================================================================================================
// Interrupts, errors, timeouts, watchdog
// =====================================================================================================================
class dma_int_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_int_vseq)
  function new(string name = "dma_int_vseq"); super.new(name); endfunction
  task body();
    uvm_reg_data_t v;
    dma_desc cmds[$];
    // every source raised by software (INT_RAWSTAT is writable, spec 9.2), enabled and masked
    for (int b = 0; b < DMA_INT_NUM; b++) begin
      reg_wr(rm.ch0.int_enable, 13'h1FFF);
      reg_wr(rm.ch0.int_rawstat, 1 << b);
      clk(3);
      check_and_clear_int(dma_int_e'(b), 1);
      if (b == INT_CH_END) clear_all_ints();
      reg_wr(rm.ch0.int_enable, 13'h1FFF & ~(1 << b));
      reg_wr(rm.ch0.int_rawstat, 1 << b);
      clk(3);
      if (sys.int_o[0] !== 1'b0) `uvm_error("DMA_INT", $sformatf("INT pin high with only the masked source %0d pending", b))
      check_and_clear_int(dma_int_e'(b), 0);
      clear_all_ints();
    end
    reg_wr(rm.ch0.int_enable, 13'h1FFF);
    // several sources at once, cleared one by one
    reg_wr(rm.ch0.int_rawstat, 13'h1FFE);
    for (int b = 1; b < DMA_INT_NUM; b++) begin
      reg_wr(rm.ch0.int_clear, 1 << b);
      reg_chk(rm.ch0.int_rawstat, 13'h1FFE & ~((2 << b) - 1), 32'h1FFF, "clear one by one:");
    end
    // INT_COUNT: a list of 6 commands that all set CMD_SET_INT, serviced only at the end (interrupt depth, spec 4.11)
    begin
      dma_static_cfg s = rand_static(0);
      dma_desc c[$];
      run_list(s, 6, 1, 2, c, 0, 1, 64);
      wait_done(200000, "interrupt depth list");
      reg_chk(rm.ch0.count, 6 << 16, 32'hF_0000, "INT_COUNT:");
      for (int k = 6; k > 0; k--) begin
        reg_chk(rm.ch0.int_rawstat, 1, 1, $sformatf("CH_END with INT_COUNT=%0d:", k));
        if (sys.int_o[0] !== 1'b1) `uvm_error("DMA_INT", "INT pin low with end interrupts pending")
        reg_wr(rm.ch0.int_clear, 1);
        clk(3);
        reg_chk(rm.ch0.count, (k - 1) << 16, 32'hF_0000, "INT_COUNT after one clear:");
      end
      reg_chk(rm.ch0.int_rawstat, 0, 1, "CH_END after the last clear:");
      clk(2);
      if (sys.int_o[0] !== 1'b0) `uvm_error("DMA_INT", "INT pin high after every end interrupt was cleared")
    end
    // CH_START restarts the interrupt counter
    reg_wr(rm.ch0.int_rawstat, 1);
    clear_all_ints();
  endtask
endclass : dma_int_vseq

// AXI SLVERR / DECERR on reads and writes (VIP subordinate error window / unmapped window)
class dma_axi_err_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_axi_err_vseq)
  function new(string name = "dma_axi_err_vseq"); super.new(name); endfunction
  task body();
    axi5_agent_cfg c = env.cfg.axi_cfg;
    // interrupt bits of the TRM (INT_RAWSTAT: 1 RD_DECERR, 2 RD_SLVERR, 3 WR_DECERR, 4 WR_SLVERR). DUT issue: the RTL
    // (dma_axi64_core0_ch_reg int_bus) sets 1 RD_SLVERR, 2 WR_SLVERR, 3 RD_DECERR, 4 WR_DECERR. +DMA_RTL_INT_MAP checks the
    // RTL order so that the rest of the error handling is verified.
    dma_int_e exp[4] = '{INT_RD_SLVERR, INT_RD_DECERR, INT_WR_SLVERR, INT_WR_DECERR};
    if ($test$plusargs("DMA_RTL_INT_MAP")) exp = '{dma_int_e'(1), dma_int_e'(3), dma_int_e'(2), dma_int_e'(4)};
    for (int k = 0; k < 8; k++) begin
      dma_static_cfg s = rand_static(k / 4);
      dma_desc d;
      s.rd_outs_max = 0; s.wr_outs_max = 0;
      d = new_desc(s, $urandom_range(200, 16));
      case (k % 4)
        0: begin c.err_lo = d.rd_addr; c.err_hi = d.rd_addr + d.size - 1; end                  // read SLVERR
        1: begin c.unmapped_decerr = 1; c.base_addr = MEM_DST_BASE; c.size = 32'h1000_0000; end  // reads unmapped: DECERR
        2: begin c.err_lo = d.wr_addr; c.err_hi = d.wr_addr + d.size - 1; end                  // write SLVERR
        3: begin c.unmapped_decerr = 1; c.base_addr = MEM_SRC_BASE; c.size = 32'h1000_0000; end  // writes unmapped: DECERR
      endcase
      `uvm_info("DMA_VSEQ", $sformatf("AXI error case %s", exp[k % 4].name()), UVM_LOW)
      fill_source(d);
      env.sb.expect_cmd(d);
      program_static(s);
      program_cmd(d);
      start_channel();
      wait_done(100000, "transfer with AXI errors");
      check_and_clear_int(exp[k % 4]);
      clear_all_ints();
      c.err_lo = '1; c.err_hi = '0; c.unmapped_decerr = 0; c.base_addr = 0; c.size = 0;
    end
  endtask
endclass : dma_axi_err_vseq

// AXI timeouts on the five channels (1024 cycles, spec 4.14): the VIP subordinate stalls one channel, the channel
// interrupt must be raised, then the subordinate recovers and the transfer completes
class dma_timeout_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_timeout_vseq)
  function new(string name = "dma_timeout_vseq"); super.new(name); endfunction
  task body();
    axi5_agent_cfg c = env.cfg.axi_cfg;
    dma_int_e exp[5] = '{INT_TIMEOUT_AW, INT_TIMEOUT_W, INT_TIMEOUT_B, INT_TIMEOUT_AR, INT_TIMEOUT_R};
    foreach (exp[k]) begin
      dma_static_cfg s = rand_static(0);
      dma_desc d;
      s.rd_outs_max = 0; s.wr_outs_max = 0;
      d = new_desc(s, 64);
      case (exp[k])
        INT_TIMEOUT_AW: c.awready_pct = 0;
        INT_TIMEOUT_W:  c.wready_pct  = 0;
        INT_TIMEOUT_B:  begin c.b_delay_min = 1300; c.b_delay_max = 1300; end
        INT_TIMEOUT_AR: c.arready_pct = 0;
        INT_TIMEOUT_R:  begin c.r_delay_min = 1300; c.r_delay_max = 1300; end
        default: ;
      endcase
      `uvm_info("DMA_VSEQ", $sformatf("timeout case %s", exp[k].name()), UVM_LOW)
      fill_source(d);
      env.sb.expect_cmd(d);
      program_static(s);
      program_cmd(d);
      start_channel();
      wait_int_bit(exp[k], 4000);
      c.awready_pct = 100; c.wready_pct = 100; c.arready_pct = 100;
      c.b_delay_min = 0; c.b_delay_max = 0; c.r_delay_min = 0; c.r_delay_max = 0;
      wait_done(100000, "transfer after a timeout");
      check_and_clear_int(exp[k]);
      clear_all_ints();
    end
  endtask
endclass : dma_timeout_vseq

// watchdog: an active channel that cannot start a burst for 2048 cycles (its peripheral never requests)
class dma_wdt_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_wdt_vseq)
  function new(string name = "dma_wdt_vseq"); super.new(name); endfunction
  task body();
    for (int tx = 0; tx < 2; tx++) begin
      dma_static_cfg s = rand_static(0);
      dma_desc d;
      if (tx) s.wr_periph_num = 9; else s.rd_periph_num = 3;
      d = new_desc(s, 48);
      env.periph.set_line(tx, tx ? 9 : 3, PER_OFF);
      fill_source(d);
      env.sb.expect_cmd(d);
      program_static(s);
      program_cmd(d);
      start_channel();
      wait_int_bit(INT_WDT, 3000);
      env.periph.set_line(tx, tx ? 9 : 3, PER_ALWAYS);
      wait_done(50000, "transfer after the watchdog");
      check_and_clear_int(INT_WDT);
      clear_all_ints();
      env.periph.all_off();
    end
  endtask
endclass : dma_wdt_vseq

// =====================================================================================================================
// Channel control: pause / resume, restart, reset while active
// =====================================================================================================================
class dma_pause_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_pause_vseq)
  bit chk_idle = 0;
  function new(string name = "dma_pause_vseq"); super.new(name); endfunction
  task body();
    for (int k = 0; k < 4; k++) begin
      dma_static_cfg s = rand_static(k % 2);
      dma_desc d;
      int unsigned r0, w0;
      s.rd_burst_max = 8; s.wr_burst_max = 8;
      env.cfg.axi_cfg.r_delay_max = 3; env.cfg.axi_cfg.b_delay_max = 3;
      d = new_desc(s, 1000);
      fill_source(d);
      env.sb.expect_cmd(d);
      program_static(s);
      program_cmd(d);
      start_channel();
      while (env.sb.n_wr_bursts < 3 + k * 0) clk(1);
      clk($urandom_range(60, 5));
      reg_wr(rm.ch0.ch_enable, 0);                         // pause (spec 5.4)
      clk(200);                                            // outstanding bursts drain
      reg_chk(rm.ch0.ch_active, 0, 3, "paused:");
      r0 = env.sb.n_rd_bursts; w0 = env.sb.n_wr_bursts;
      clk(600);
      if (env.sb.n_rd_bursts != r0 || env.sb.n_wr_bursts != w0)
        `uvm_error("DMA_PAUSE", $sformatf("bursts issued while the channel is paused (rd %0d->%0d wr %0d->%0d)", r0, env.sb.n_rd_bursts, w0, env.sb.n_wr_bursts))
      // spec 5.7: clearing CH_ENABLE stops the channel after its pending transactions and the idle pin sets.
      // DUT issue: the paused channel keeps ch_active (in progress) and idle stays low -> checked by dma_power_down_enable_test
      if (chk_idle && sys.idle !== 1'b1) `uvm_error("DMA_PAUSE_IDLE", "idle pin low while the only channel is paused and nothing is outstanding (spec 5.7)")
      if (chk_idle) begin
        uvm_reg_data_t v;
        reg_rd(rm.sh.idle, v);
        if (v[0] !== 1'b1) `uvm_error("DMA_PAUSE_IDLE", "IDLE register 0 while the only channel is paused and nothing is outstanding (spec 5.7)")
      end
      reg_wr(rm.ch0.ch_enable, 1);                         // resume
      wait_done(200000, "resumed transfer");
      void'(env.sb.check_memory(d));
      env.cfg.axi_cfg.r_delay_max = 0; env.cfg.axi_cfg.b_delay_max = 0;
    end
  endtask
endclass : dma_pause_vseq

// restart flow of spec 5.5: clear CH_ENABLE, wait for CMD_OUTS = 0, set CH_START, set CH_ENABLE -> the command
// restarts from its beginning
class dma_restart_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_restart_vseq)
  function new(string name = "dma_restart_vseq"); super.new(name); endfunction
  task body();
    for (int k = 0; k < 4; k++) begin
      dma_static_cfg s = rand_static(k % 2);
      dma_desc d, d2;
      uvm_reg_data_t v;
      int unsigned n = 0;
      s.rd_burst_max = 16; s.wr_burst_max = 16;
      d = new_desc(s, 800, 0, 0);
      fill_source(d);
      env.sb.expect_cmd(d);
      program_static(s);
      program_cmd(d);
      start_channel();
      while (env.sb.n_wr_bursts < 4) clk(1);
      reg_wr(rm.ch0.ch_enable, 0);
      do begin reg_rd(rm.ch0.cmd_outs, v); n++; end while (v[11:0] != 0 && n < 1000);
      if (v[11:0] != 0) `uvm_error("DMA_RESTART", "CMD_OUTS never reached 0 after clearing CH_ENABLE")
      clk(20);
      env.sb.flush();
      d2 = dma_desc::type_id::create("d2");
      d2.rd_addr = d.rd_addr; d2.wr_addr = d.wr_addr; d2.size = d.size; d2.set_int = d.set_int; d2.last = 1; d2.scfg = d.scfg;
      env.sb.expect_cmd(d2);
      reg_wr(rm.ch0.ch_start, 1);
      reg_wr(rm.ch0.ch_enable, 1);
      wait_done(200000, "restarted command");
      void'(env.sb.check_memory(d2));
    end
  endtask
endclass : dma_restart_vseq

// reset in the middle of a transfer, then a complete transfer must work
class dma_reset_active_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_reset_active_vseq)
  function new(string name = "dma_reset_active_vseq"); super.new(name); endfunction
  task body();
    for (int k = 0; k < 3; k++) begin
      dma_static_cfg s = rand_static(k % 2);
      dma_desc d;
      d = new_desc(s, 900);
      fill_source(d);
      env.sb.expect_cmd(d);
      program_static(s);
      program_cmd(d);
      start_channel();
      while (env.sb.n_rd_bursts < 2 + k) clk(1);
      clk($urandom_range(20));
      `uvm_info("DMA_VSEQ", "reset while the channel transfers", UVM_LOW)
      crif.pulse(5);
      env.sb.flush();
      rm.reset();
      clk(10);
      reg_chk(rm.ch0.ch_active, 0, 3, "after reset:");
      reg_chk(rm.sh.idle, 1, 1, "after reset:");
      // a full transfer after the reset
      begin
        dma_static_cfg s2 = rand_static(k % 2);
        dma_desc d2 = new_desc(s2, rand_size());
        run_cmd(d2);
      end
    end
  endtask
endclass : dma_reset_active_vseq

// everything random: mode, sizes, swap, incr, peripherals, lists, AXI timing set by the test
class dma_random_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_random_vseq)
  function new(string name = "dma_random_vseq"); super.new(name); endfunction
  task body();
    for (int i = 0; i < n_cmds; i++) begin
      int unsigned kind = $urandom_range(9);
      dma_static_cfg s = rand_static($urandom_range(1));
      if ($urandom_range(3) == 0) s.end_swap = $urandom_range(3);
      if (kind < 6) begin
        dma_desc d = new_desc(s, rand_size(), -1, -1, $urandom_range(7) == 0, $urandom_range(1));
        run_cmd(d, $urandom_range(1));
      end else if (kind < 8) begin
        dma_desc c[$];
        run_list(s, $urandom_range(5, 1), $urandom_range(1), $urandom_range(2), c, 1, 1, 400);
      end else begin
        dma_desc d;
        s.rd_periph_num = $urandom_range(1) ? $urandom_range(31, 1) : 0;
        s.wr_periph_num = (s.rd_periph_num == 0 || $urandom_range(1)) ? (s.rd_periph_num % 31) + 1 : 0;
        if (s.rd_periph_num) env.periph.set_line(0, s.rd_periph_num, PER_HANDSHAKE, 0, 15);
        if (s.wr_periph_num) env.periph.set_line(1, s.wr_periph_num, PER_HANDSHAKE, 0, 15);
        d = new_desc(s, rand_size(1, 300));
        run_cmd(d);
        env.periph.all_off();
      end
    end
  endtask
endclass : dma_random_vseq

class dma_mem2mem_joint_vseq extends dma_mem2mem_vseq;
  `uvm_object_utils(dma_mem2mem_joint_vseq)
  function new(string name = "dma_mem2mem_joint_vseq"); super.new(name); joint_mode = 1; endfunction
endclass

class dma_mem2mem_rand_vseq extends dma_mem2mem_vseq;
  `uvm_object_utils(dma_mem2mem_rand_vseq)
  function new(string name = "dma_mem2mem_rand_vseq"); super.new(name); joint_mode = 2; rand_swap = 1; rand_incr = 1; sweep_al = 0; endfunction
endclass

// buffers that end beyond a 4KB boundary: the DMA must split its bursts (AXI rule, checked by the VIP interface checker)
class dma_4k_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_4k_vseq)
  function new(string name = "dma_4k_vseq"); super.new(name); endfunction
  task body();
    for (int i = 0; i < 16; i++) begin
      dma_static_cfg s = rand_static(i % 2);
      dma_desc d;
      s.rd_burst_max = (i < 8) ? 128 : 64; s.wr_burst_max = s.rd_burst_max;
      d = new_desc(s, $urandom_range(600, 100), -1, -1, 1, i % 2);
      run_cmd(d);
    end
  endtask
endclass

// known DUT issue: joint mode, END_SWAP = 32 / 64 bit, RD_BURST_MAX_SIZE smaller than the swap width
class dma_endian_narrow_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_endian_narrow_vseq)
  function new(string name = "dma_endian_narrow_vseq"); super.new(name); allow_swap_narrow = 1; endfunction
  task body();
    bit [7:0] bm[3] = '{1, 2, 4};
    for (int sw = 2; sw < 4; sw++) foreach (bm[k]) begin
      dma_static_cfg s = rand_static(1);
      dma_desc d;
      s.end_swap = sw; s.rd_burst_max = bm[k];
      if (bm[k] >= (1 << sw)) continue;
      d = new_desc(s, 64, 0, 0);
      run_cmd(d);
    end
  endtask
endclass

// known DUT issue: joint mode, buffers crossing a 4KB boundary. Sweeps burst limit x distance to the boundary and prints
// which combinations fail.
class dma_joint_4k_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_joint_4k_vseq)
  function new(string name = "dma_joint_4k_vseq"); super.new(name); allow_joint_rd_4k = 1; endfunction
  task body();
    bit [7:0] bm[8] = '{8, 16, 24, 32, 40, 64, 72, 128};
    int unsigned d4k[7] = '{4, 8, 16, 36, 64, 100, 200};
    string tbl = "";
    int unsigned n_fail = 0;
    for (int side = 0; side < 2; side++) foreach (bm[b]) begin
      string row = $sformatf("%s max=%3d :", side ? "WR" : "RD", bm[b]);
      foreach (d4k[k]) begin
        dma_static_cfg s = rand_static(1);
        dma_desc d;
        int unsigned m0 = env.sb.n_mismatch;
        s.rd_burst_max = bm[b]; s.end_swap = 0;
        d = new_desc(s, 300, -1, -1);
        if (side == 0) d.rd_addr = MEM_SRC_BASE + 32'h3000 - d4k[k]; else d.rd_addr = MEM_SRC_BASE + 32'h3100;
        if (side == 1) d.wr_addr = MEM_DST_BASE + 32'h7000 - d4k[k] + 32'h1_0000 * b; else d.wr_addr = MEM_DST_BASE + 32'h7100 + 32'h1_0000 * b;
        run_cmd(d);
        row = {row, (last_ok && env.sb.n_mismatch == m0) ? "  ok " : (last_ok ? " DATA" : " HANG")};
        if (!(last_ok && env.sb.n_mismatch == m0)) n_fail++;
      end
      tbl = {tbl, "\n", row};
    end
    `uvm_info("DMA_JOINT_4K", $sformatf("joint mode, 300-byte buffer, distance of the start address to a 4KB boundary = %p%s\n%0d failing combination(s)",
              d4k, tbl, n_fail), UVM_NONE)
  endtask
endclass

class dma_power_down_enable_vseq extends dma_pause_vseq;
  `uvm_object_utils(dma_power_down_enable_vseq)
  function new(string name = "dma_power_down_enable_vseq"); super.new(name); chk_idle = 1; endfunction
endclass

// known DUT issue: fixed read / write address (RD_INCR / WR_INCR = 0) at an address that is not 8-byte aligned.
// Sweeps the byte offset x burst limit and prints which combinations fail.
class dma_fixed_addr_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_fixed_addr_vseq)
  function new(string name = "dma_fixed_addr_vseq"); super.new(name); allow_fixed_unaligned = 1; endfunction
  task body();
    bit [7:0] bm[5] = '{1, 2, 4, 8, 32};
    string tbl = "";
    int unsigned n_fail = 0;
    for (int slow = 0; slow < 2; slow++)
    for (int side = 0; side < 2; side++) foreach (bm[b]) begin
      string row = $sformatf("%s fixed, %s memory, max=%3d, offset 0..7 :", side ? "WR" : "RD", slow ? "slow" : "fast", bm[b]);
      env.cfg.axi_cfg.r_delay_min = slow ? 4 : 0; env.cfg.axi_cfg.r_delay_max = slow ? 12 : 0;
      env.cfg.axi_cfg.b_delay_min = slow ? 4 : 0; env.cfg.axi_cfg.b_delay_max = slow ? 12 : 0;
      for (int al = 0; al < 8; al++) begin
        dma_static_cfg s = rand_static(0);
        dma_desc d;
        int unsigned m0 = env.sb.n_mismatch;
        s.rd_burst_max = bm[b]; s.wr_burst_max = bm[b]; s.end_swap = 0; s.rd_outs_max = 0; s.wr_outs_max = 0;
        s.rd_incr = side; s.wr_incr = !side;
        d = new_desc(s, 40, side ? 0 : al, side ? al : 0);
        run_cmd(d);
        row = {row, (last_ok && env.sb.n_mismatch == m0) ? "  ok " : (last_ok ? " DATA" : " HANG")};
        if (!(last_ok && env.sb.n_mismatch == m0)) n_fail++;
      end
      tbl = {tbl, "\n", row};
    end
    env.cfg.axi_cfg.r_delay_min = 0; env.cfg.axi_cfg.r_delay_max = 0; env.cfg.axi_cfg.b_delay_min = 0; env.cfg.axi_cfg.b_delay_max = 0;
    `uvm_info("DMA_FIXED", $sformatf("fixed address, 40-byte buffer, slow memory = R / B latency 4..12 cycles%s\n%0d failing combination(s)", tbl, n_fail), UVM_NONE)
  endtask
endclass

// known DUT issue: joint mode, RD_BURST_MAX_SIZE 1 / 2 / 4: the first read burst of the buffer can be 8 bytes
class dma_joint_small_burst_vseq extends dma_base_vseq;
  `uvm_object_utils(dma_joint_small_burst_vseq)
  function new(string name = "dma_joint_small_burst_vseq"); super.new(name); endfunction
  task body();
    bit [7:0] bm[3] = '{1, 2, 4};
    env.sb.waive_joint_first_burst = 0;
    foreach (bm[b]) for (int al = 0; al < 8; al++) begin
      dma_static_cfg s = rand_static(1);
      dma_desc d;
      s.rd_burst_max = bm[b]; s.end_swap = 0;
      d = new_desc(s, 100, 0, al);
      d.rd_addr[3:0] = 0;
      run_cmd(d);
    end
  endtask
endclass
