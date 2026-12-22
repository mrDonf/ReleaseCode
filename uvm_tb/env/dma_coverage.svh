// -----------------------------------------------------------------------------
// dma_coverage - functional coverage model of the dma_axi64 build under test (target: 100 %)
//
//   cg_xfer   per completed command (from dma_scoreboard): size, alignments, burst limits, mode, END_SWAP, INCR,
//             peripherals, tokens, outstanding limit, command lists, 4KB crossing, AXI errors + crosses
//   cg_list   per completed command list: length, empty head command, interrupt pattern
//   cg_axi    per AXI burst seen by the AXI5 VIP monitor, restricted to what an AXI3 DMA with 4-bit AxLEN / 2-bit AxSIZE
//             can issue: direction x length (1..16 beats), size, response, outstanding depth, write backpressure,
//             command fetches
//   cg_reg    per APB transfer seen by the APB VIP monitor: every register x direction, response class
//   cg_int    per interrupt event (white-box probes of channel 0): source x how it was raised, masked, cleared,
//             INT_COUNT depth, INT pin
//   cg_ctrl   control scenarios: start through CH_START / CORE0_CH_START, restart, pause, resume, reset while active,
//             software peripheral requests, idle, joint bursts, full FIFO
//
//   Bins that this build cannot reach are excluded with a reason (ignore_bins + comment):
//     * FIFO overflow / underflow interrupts raised by hardware: RD_OUTSTANDING / WR_OUTSTANDING removed by the build
//   The generic coverage of the AXI5 / APB VIPs (AXI5 atomics, poison, WRAP / FIXED, AxLOCK, AxCACHE, APB wait states,
//   PPROT ...) is not part of this model: those bins are structurally unreachable with this DUT (see doc/dma_tb.md).
// -----------------------------------------------------------------------------
`uvm_analysis_imp_decl(_cdesc)
`uvm_analysis_imp_decl(_caxi)
`uvm_analysis_imp_decl(_capb)
`uvm_analysis_imp_decl(_capbs)

typedef enum { EV_START_CH, EV_START_CORE, EV_RESTART, EV_PAUSE, EV_RESUME, EV_RESET_ACTIVE, EV_SW_RX_REQ, EV_SW_TX_REQ,
               EV_IDLE, EV_JOINT_BURST, EV_FIFO_FULL, EV_STOP_LAST } dma_ev_e;

typedef enum { RK_OK, RK_RO_WRITE, RK_WO_READ, RK_DECODE, RK_EMPTY_CH, RK_CORE1 } dma_reg_kind_e;

class dma_coverage extends uvm_component;
  `uvm_component_utils(dma_coverage)

  uvm_analysis_imp_cdesc #(dma_desc, dma_coverage)  desc_imp;
  uvm_analysis_imp_caxi  #(axi5_item, dma_coverage) axi_imp;
  uvm_analysis_imp_capb  #(apb_item, dma_coverage)  apb_imp;
  uvm_analysis_imp_capbs #(apb_item, dma_coverage)  apb_setup_imp;   // APB setup phase (the DUT decodes writes there)

  virtual dma_sys_if vif;
  bit                enable = 1;

  // sampled variables
  dma_desc       d;
  bit            joint;
  axi5_item      ax;
  axi5_resp_e    ax_resp;
  bit            ax_cmd_fetch;
  bit [12:0]     reg_addr;
  bit            reg_write;
  bit            reg_err;
  dma_reg_kind_e reg_kind;
  int            int_bit;
  bit            int_sw;              // raised by a write to INT_RAWSTAT
  bit            int_en;
  bit [3:0]      int_count;
  dma_ev_e       ev;

  // ---------------------------------------------------------------- per command
  covergroup cg_xfer;
    option.per_instance = 1;
    cp_size   : coverpoint d.size { bins b1 = {1}; bins b2_7 = {[2:7]}; bins b8_15 = {[8:15]}; bins b16_31 = {[16:31]}; bins b32 = {32};
                                    bins b33_127 = {[33:127]}; bins b128_511 = {[128:511]}; bins b512_1023 = {[512:1023]}; }
    cp_rd_al  : coverpoint d.rd_addr[2:0];                         // byte offset inside the 64-bit word
    cp_wr_al  : coverpoint d.wr_addr[2:0];
    cp_fifo_al: coverpoint {d.rd_addr[4:0] == 0, d.wr_addr[4:0] == 0} { bins none = {0}; bins wr_only = {1}; bins rd_only = {2}; bins both = {3}; }
    cp_rd_max : coverpoint d.scfg.rd_burst_max { bins b1 = {1}; bins b2 = {2}; bins b4 = {4}; bins b8 = {8}; bins b16 = {16};
                                                 bins b24 = {24}; bins b32 = {32}; bins b40_128 = {[40:128]}; }
    cp_wr_max : coverpoint d.scfg.wr_burst_max { bins b1 = {1}; bins b2 = {2}; bins b4 = {4}; bins b8 = {8}; bins b16 = {16};
                                                 bins b24 = {24}; bins b32 = {32}; bins b40_128 = {[40:128]}; }
    cp_mode   : coverpoint joint { bins independent = {0}; bins joint = {1}; }
    cp_swap   : coverpoint d.scfg.end_swap { bins none = {0}; bins s16 = {1}; bins s32 = {2}; bins s64 = {3}; }
    cp_rd_incr: coverpoint d.scfg.rd_incr { bins fixed = {0}; bins incr = {1}; }
    cp_wr_incr: coverpoint d.scfg.wr_incr { bins fixed = {0}; bins incr = {1}; }
    cp_rd_per : coverpoint (d.scfg.rd_periph_num != 0) { bins memory = {0}; bins periph = {1}; }
    cp_wr_per : coverpoint (d.scfg.wr_periph_num != 0) { bins memory = {0}; bins periph = {1}; }
    cp_rd_pnum: coverpoint d.scfg.rd_periph_num iff (d.scfg.rd_periph_num != 0) { bins low = {[1:15]}; bins high = {[16:31]}; }
    cp_wr_pnum: coverpoint d.scfg.wr_periph_num iff (d.scfg.wr_periph_num != 0) { bins low = {[1:15]}; bins high = {[16:31]}; }
    cp_rd_pdly: coverpoint d.scfg.rd_periph_delay iff (d.scfg.rd_periph_num != 0) { bins zero = {0}; bins nonzero = {[1:7]}; }
    cp_wr_pdly: coverpoint d.scfg.wr_periph_delay iff (d.scfg.wr_periph_num != 0) { bins zero = {0}; bins nonzero = {[1:7]}; }
    cp_rd_tok : coverpoint d.scfg.rd_tokens { bins t1 = {1}; bins t2_3 = {[2:3]}; bins t4_63 = {[4:63]}; }
    cp_wr_tok : coverpoint d.scfg.wr_tokens { bins t1 = {1}; bins t2_3 = {[2:3]}; bins t4_63 = {[4:63]}; }
    cp_rd_outs: coverpoint d.scfg.rd_outs_max { bins unlimited = {0}; bins o1 = {1}; bins o2_3 = {[2:3]}; bins o4_15 = {[4:15]}; }
    cp_wr_outs: coverpoint d.scfg.wr_outs_max { bins unlimited = {0}; bins o1 = {1}; bins o2_3 = {[2:3]}; bins o4_15 = {[4:15]}; }
    cp_list   : coverpoint d.from_list { bins apb_cmd = {0}; bins list_cmd = {1}; }
    cp_int    : coverpoint d.set_int;
    cp_err    : coverpoint d.had_error { bins okay = {0}; bins axi_error = {1}; }
    cp_4k     : coverpoint d.crossed_4k { bins no = {0}; bins crossed = {1}; }
    x_mode_size : cross cp_mode, cp_size;
    x_mode_rdal : cross cp_mode, cp_rd_al;
    x_mode_wral : cross cp_mode, cp_wr_al;
    x_mode_fifo : cross cp_mode, cp_fifo_al;
    x_mode_swap : cross cp_mode, cp_swap;
    x_mode_rdmax: cross cp_mode, cp_rd_max;
    x_mode_4k   : cross cp_mode, cp_4k;
    x_mode_list : cross cp_mode, cp_list;
    x_rdmax_wrmax: cross cp_rd_max, cp_wr_max iff (!joint);      // independent mode: both limits matter (FIFO rule)
    x_per       : cross cp_rd_per, cp_wr_per;
    x_incr      : cross cp_rd_incr, cp_wr_incr;
    // waiver: END_SWAP needs BUFFER_SIZE aligned to the swap width (spec 4.20): no 1-byte buffer with swapping, no buffer
    // below 8 bytes with 64-bit swapping
    x_swap_size : cross cp_swap, cp_size { ignore_bins one_byte = binsof(cp_swap) intersect {1, 2, 3} && binsof(cp_size.b1);
                                           ignore_bins s64_small = binsof(cp_swap.s64) && binsof(cp_size.b2_7); }
  endgroup

  // ---------------------------------------------------------------- per command list
  covergroup cg_list;
    option.per_instance = 1;
    cp_len  : coverpoint d.list_len { bins one = {1}; bins two = {2}; bins three_four = {[3:4]}; bins many = {[5:64]}; }
    cp_head : coverpoint d.head_empty { bins head_with_data = {0}; bins empty_head = {1}; }
    cp_ints : coverpoint d.list_int_kind { bins none = {0}; bins some = {1}; bins all = {2}; }
    cp_mode : coverpoint joint { bins independent = {0}; bins joint = {1}; }
    // a list started from an APB command with data has at least 2 commands (the APB one + one in memory)
    x_len_head : cross cp_len, cp_head { ignore_bins one_with_head = binsof(cp_len.one) && binsof(cp_head.head_with_data); }
    x_len_mode : cross cp_len, cp_mode;
  endgroup

  // ---------------------------------------------------------------- per AXI burst
  covergroup cg_axi;
    option.per_instance = 1;
    cp_dir   : coverpoint ax.write { bins read = {0}; bins write = {1}; }
    cp_len   : coverpoint ax.len   { bins l[] = {[0:15]}; }
    cp_size  : coverpoint ax.size  { bins s8 = {0}; bins s16 = {1}; bins s32 = {2}; bins s64 = {3}; }
    cp_resp  : coverpoint ax_resp  { bins okay = {AXI5_OKAY}; bins slverr = {AXI5_SLVERR}; bins decerr = {AXI5_DECERR}; }
    // same-direction bursts outstanding when this one was issued (the build has 4-deep read / write command queues)
    cp_outst : coverpoint ax.outstanding { bins none = {0}; bins one = {1}; bins two = {2}; bins three_up = {[3:$]}; }
    // address handshake -> last response: reads from 1 cycle, writes from 6 cycles (DUT sends WDATA after AW)
    cp_rlat  : coverpoint ax.latency_cycles iff (!ax.write) { bins fast = {[0:5]};  bins mid = {[6:30]};  bins slow = {[31:$]}; }
    cp_wlat  : coverpoint ax.latency_cycles iff (ax.write)  { bins fast = {[0:10]}; bins mid = {[11:40]}; bins slow = {[41:$]}; }
    cp_wstall: coverpoint (ax.w_stalls != 0) iff (ax.write) { bins no_stall = {0}; bins stalled = {1}; }
    cp_fetch : coverpoint ax_cmd_fetch iff (!ax.write) { bins data = {0}; bins command = {1}; }
    x_dir_len  : cross cp_dir, cp_len;
    x_dir_size : cross cp_dir, cp_size;
    x_dir_resp : cross cp_dir, cp_resp;
    x_dir_outst: cross cp_dir, cp_outst;
  endgroup

  // ---------------------------------------------------------------- per APB transfer
  covergroup cg_reg;
    option.per_instance = 1;
    cp_reg : coverpoint reg_addr {
      bins cmd0 = {13'h000}; bins cmd1 = {13'h004}; bins cmd2 = {13'h008}; bins cmd3 = {13'h00C};
      bins static0 = {13'h010}; bins static1 = {13'h014}; bins static2 = {13'h018}; bins static3 = {13'h01C}; bins static4 = {13'h020};
      bins restrict_r = {13'h02C}; bins rd_offsets = {13'h030}; bins wr_offsets = {13'h034}; bins fifo_fullness = {13'h038};
      bins cmd_outs = {13'h03C}; bins ch_enable = {13'h040}; bins ch_start = {13'h044}; bins ch_active = {13'h048};
      bins count = {13'h050}; bins int_rawstat = {13'h0A0}; bins int_clear = {13'h0A4}; bins int_enable = {13'h0A8};
      bins int_status = {13'h0AC};
      bins ch_hole = {13'h024, 13'h028, 13'h04C, [13'h054:13'h09C], [13'h0B0:13'h0FC]};
      bins empty_channels = {[13'h100:13'h7FF]};
      bins core1 = {[13'h800:13'hFFF]};
      bins int0_status = {13'h1000}; bins core0_joint = {13'h1030}; bins core0_prio = {13'h1038}; bins core0_clkdiv = {13'h1040};
      bins core0_start = {13'h1048}; bins periph_rx_ctrl = {13'h1050}; bins periph_tx_ctrl = {13'h1054}; bins idle = {13'h10D0};
      bins user_def = {13'h10E0}; bins user_def0_0 = {13'h10F0}; bins user_def0_1 = {13'h10F4};
      bins shared_hole = {[13'h1004:13'h102C], 13'h1034, 13'h103C, 13'h1044, 13'h104C, [13'h1058:13'h10CC], [13'h10D4:13'h10DC],
                          [13'h10E4:13'h10EC], 13'h10F8, 13'h10FC};
      bins shared_alias = {[13'h1100:13'h1FFF]};       // paddr[10:8] ignored by the shared register block
    }
    cp_dir  : coverpoint reg_write { bins read = {0}; bins write = {1}; }
    cp_kind : coverpoint reg_kind;
    cp_resp : coverpoint reg_err { bins okay = {0}; bins pslverr = {1}; }
    x_reg_dir  : cross cp_reg, cp_dir;
    x_dir_kind : cross cp_dir, cp_kind { ignore_bins rd_ro = binsof(cp_dir.read) && binsof(cp_kind) intersect {RK_RO_WRITE};
                                         ignore_bins wr_wo = binsof(cp_dir.write) && binsof(cp_kind) intersect {RK_WO_READ}; }
  endgroup

  // ---------------------------------------------------------------- interrupts
  covergroup cg_int;
    option.per_instance = 1;
    cp_src : coverpoint int_bit { bins ch_end = {0}; bins rd_decerr = {1}; bins rd_slverr = {2}; bins wr_decerr = {3}; bins wr_slverr = {4};
                                  bins overflow = {5}; bins underflow = {6}; bins timeout_r = {7}; bins timeout_ar = {8};
                                  bins timeout_b = {9}; bins timeout_w = {10}; bins timeout_aw = {11}; bins wdt = {12}; }
    cp_how : coverpoint int_sw { bins hardware = {0}; bins software = {1}; }
    cp_en  : coverpoint int_en { bins masked = {0}; bins enabled = {1}; }
    x_src_how : cross cp_src, cp_how {
      // waiver: FIFO overflow / underflow need RD_OUTSTANDING / WR_OUTSTANDING, removed from this build (RTL ties them to 0)
      ignore_bins no_outstanding = binsof(cp_src) intersect {5, 6} && binsof(cp_how.hardware);
    }
    x_src_en  : cross cp_src, cp_en;
  endgroup

  covergroup cg_int_clr;
    option.per_instance = 1;
    cp_clr : coverpoint int_bit { bins b[] = {[0:12]}; }
  endgroup

  covergroup cg_int_cnt;
    option.per_instance = 1;
    cp_cnt : coverpoint int_count { bins zero = {0}; bins one = {1}; bins two_three = {[2:3]}; bins four_up = {[4:15]}; }
    cp_pin : coverpoint vif.int_o[0] { bins low = {0}; bins high = {1}; }
  endgroup

  // ---------------------------------------------------------------- control scenarios
  covergroup cg_ctrl;
    option.per_instance = 1;
    cp_ev : coverpoint ev;
  endgroup

  function new(string name, uvm_component parent);
    super.new(name, parent);
    cg_xfer = new(); cg_list = new(); cg_axi = new(); cg_reg = new(); cg_int = new(); cg_int_clr = new(); cg_int_cnt = new(); cg_ctrl = new();
  endfunction

  function void build_phase(uvm_phase phase);
    super.build_phase(phase);
    desc_imp = new("desc_imp", this);
    axi_imp  = new("axi_imp", this);
    apb_imp  = new("apb_imp", this);
    apb_setup_imp = new("apb_setup_imp", this);
    if (!uvm_config_db #(virtual dma_sys_if)::get(this, "", "sys_vif", vif)) `uvm_fatal("DMA_COV", "no sys_vif")
  endfunction

  // ---------------------------------------------------------------- inputs
  function void write_cdesc(dma_desc t);
    if (!enable) return;
    d = t;
    joint = dma_scoreboard::is_joint(t.scfg);
    cg_xfer.sample();
    if (t.from_list && t.last) cg_list.sample();
  endfunction

  function void write_caxi(axi5_item t);
    if (!enable) return;
    ax = t;
    ax_resp = t.write ? t.bresp : AXI5_OKAY;
    if (!t.write) foreach (t.rresp[i]) if (t.rresp[i] > ax_resp) ax_resp = t.rresp[i];
    ax_cmd_fetch = !t.write && t.addr >= MEM_LIST_BASE && t.addr < MEM_LIST_BASE + MEM_LIST_SIZE;
    cg_axi.sample();
  endfunction

  // expected response class of an APB access (RTL register decode)
  static function dma_reg_kind_e reg_class(bit [12:0] a, bit wr);
    if (a[12:11] == 2'b01) return RK_CORE1;
    if (a[12] == 1'b0) begin
      if (a[10:8] != 0) return RK_EMPTY_CH;
      case (a[7:0])
        CH_CMD0, CH_CMD1, CH_CMD2, CH_CMD3, CH_STATIC0, CH_STATIC1, CH_STATIC2, CH_STATIC3, CH_STATIC4, CH_ENABLE,
        CH_INT_RAWSTAT, CH_INT_ENABLE:                                    return RK_OK;
        CH_RESTRICT, CH_RD_OFFSETS, CH_WR_OFFSETS, CH_FIFO_FULLNESS, CH_CMD_OUTS, CH_ACTIVE, CH_COUNT, CH_INT_STATUS:
                                                                          return wr ? RK_RO_WRITE : RK_OK;
        CH_START, CH_INT_CLEAR:                                           return wr ? RK_OK : RK_WO_READ;
        default:                                                          return RK_DECODE;
      endcase
    end
    // shared registers: dma_axi64_reg decodes paddr[7:0] only -> 0x1100..0x1FFF are aliases of 0x1000..0x10FF
    case (a[7:0])
      SH_CORE0_JOINT, SH_CORE0_PRIO, SH_CORE0_CLKDIV, SH_PERIPH_RX_CTRL, SH_PERIPH_TX_CTRL: return RK_OK;
      SH_INT0_STATUS, SH_IDLE, SH_USER_DEF_STAT, SH_USER_DEF0_STAT0, SH_USER_DEF0_STAT1:   return wr ? RK_RO_WRITE : RK_OK;
      SH_CORE0_START:                                                                       return wr ? RK_OK : RK_WO_READ;
      default:                                                                              return RK_DECODE;
    endcase
  endfunction

  protected int        sw_age [13];    // INT_RAWSTAT bit written by software in the last cycles (rawstat is registered)
  protected bit [12:0] sw_int_clr;

  function void write_capb(apb_item t);
    if (!enable) return;
    reg_addr = t.addr[12:0]; reg_write = t.write; reg_err = t.slverr;
    reg_kind = reg_class(reg_addr, reg_write);
    cg_reg.sample();
    if (t.slverr) return;
    if (t.write) begin
      if (reg_addr == CH_START && t.data[0]) begin
        ev = (vif.p_ch_in_prog === 1'b1) ? EV_RESTART : EV_START_CH; cg_ctrl.sample();
      end
      if (reg_addr == {5'h10, SH_CORE0_START} && t.data[0]) begin
        ev = (vif.p_ch_in_prog === 1'b1) ? EV_RESTART : EV_START_CORE; cg_ctrl.sample();
      end
      if (reg_addr == {5'h10, SH_PERIPH_RX_CTRL} && t.data[31:1] != 0) begin ev = EV_SW_RX_REQ; cg_ctrl.sample(); end
      if (reg_addr == {5'h10, SH_PERIPH_TX_CTRL} && t.data[31:1] != 0) begin ev = EV_SW_TX_REQ; cg_ctrl.sample(); end
      if (reg_addr == CH_CMD3 && t.data[1] && vif.p_ch_in_prog === 1'b1) begin ev = EV_STOP_LAST; cg_ctrl.sample(); end
    end
  endfunction

  // INT_RAWSTAT is written in the APB setup phase (prgen_rawstat), one cycle before the VIP monitor completes the transfer
  function void write_capbs(apb_item t);
    if (!enable || !t.write || t.addr[12:0] != CH_INT_RAWSTAT) return;
    for (int b = 0; b < 13; b++) if (t.data[b]) sw_age[b] = 4;
  endfunction

  // ---------------------------------------------------------------- white-box event sampling
  task run_phase(uvm_phase phase);
    bit [12:0] raw_q = '0;
    bit        en_q = 1, act_q = 0, idle_q = 1, jb_q = 0, full_q = 0, rst_q = 1;
    bit [3:0]  cnt_q = 0;
    bit        int_q = 0;
    forever begin
      @(vif.mon_cb);
      if (!enable) continue;
      // reset while the channel works
      if (vif.rst_n !== 1'b1) begin
        if (rst_q && act_q) begin ev = EV_RESET_ACTIVE; cg_ctrl.sample(); end
        rst_q = 0; raw_q = '0; en_q = 1; act_q = 0; cnt_q = 0; foreach (sw_age[b]) sw_age[b] = 0;
        continue;
      end
      rst_q = 1;
      begin
        bit [12:0] raw = vif.mon_cb.p_int_rawstat;
        bit [12:0] en  = vif.mon_cb.p_int_enable;
        bit        act = vif.mon_cb.p_ch_rd_active | vif.mon_cb.p_ch_wr_active;
        for (int b = 0; b < 13; b++) begin
          if (raw[b] && !raw_q[b]) begin
            int_bit = b; int_sw = (sw_age[b] > 0); int_en = en[b];
            sw_age[b] = 0;
            cg_int.sample();
          end
          if (!raw[b] && raw_q[b]) begin int_bit = b; cg_int_clr.sample(); end
        end
        foreach (sw_age[b]) if (sw_age[b] > 0) sw_age[b]--;
        if (vif.mon_cb.p_int_count != cnt_q || vif.mon_cb.int_o[0] != int_q) begin int_count = vif.mon_cb.p_int_count; cg_int_cnt.sample(); end
        if (!vif.mon_cb.p_ch_enable && en_q && act_q)              begin ev = EV_PAUSE; cg_ctrl.sample(); end
        if (vif.mon_cb.p_ch_enable && !en_q && vif.mon_cb.p_ch_in_prog) begin ev = EV_RESUME; cg_ctrl.sample(); end
        if (vif.mon_cb.idle && !idle_q)                             begin ev = EV_IDLE; cg_ctrl.sample(); end
        if (vif.mon_cb.p_joint_burst && !jb_q)                      begin ev = EV_JOINT_BURST; cg_ctrl.sample(); end
        if (vif.mon_cb.p_fifo_full && !full_q && act)               begin ev = EV_FIFO_FULL; cg_ctrl.sample(); end
        raw_q = raw; en_q = vif.mon_cb.p_ch_enable; act_q = act; idle_q = vif.mon_cb.idle; jb_q = vif.mon_cb.p_joint_burst;
        full_q = vif.mon_cb.p_fifo_full; cnt_q = vif.mon_cb.p_int_count; int_q = vif.mon_cb.int_o[0];
      end
    end
  endtask

  function void report_phase(uvm_phase phase);
    `uvm_info("DMA_COV", $sformatf("coverage: xfer=%0.1f%% list=%0.1f%% axi=%0.1f%% reg=%0.1f%% int=%0.1f%% int_clr=%0.1f%% int_cnt=%0.1f%% ctrl=%0.1f%%",
              cg_xfer.get_inst_coverage(), cg_list.get_inst_coverage(), cg_axi.get_inst_coverage(), cg_reg.get_inst_coverage(),
              cg_int.get_inst_coverage(), cg_int_clr.get_inst_coverage(), cg_int_cnt.get_inst_coverage(), cg_ctrl.get_inst_coverage()), UVM_LOW)
  endfunction
endclass : dma_coverage
