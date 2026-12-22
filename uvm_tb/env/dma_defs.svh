// -----------------------------------------------------------------------------
// dma_defs - build parameters of the DUT, register addresses, interrupt bits, transfer descriptor
// -----------------------------------------------------------------------------

// ---------------------------------------------------------------- build of the opencores dma_axi64 (USER_DEF registers)
localparam int DMA_CH_NUM     = 1;          // channels in core 0
localparam int DMA_FIFO_BYTES = 32;         // 2**5 bytes data buffer per channel
localparam int DMA_BUS_BYTES  = 8;          // 64-bit AXI
localparam int DMA_MAX_BURST  = 128;        // 16 strobes of 64 bit
localparam int DMA_BUFF_BITS  = 10;         // BUFFER_SIZE width -> max 1023 bytes
localparam int DMA_INT_NUM    = 13;         // interrupt sources per channel
localparam int DMA_TIMEOUT    = 1024;       // AXI timeout (cycles)
localparam int DMA_WDT        = 2048;       // watchdog (cycles)

// ---------------------------------------------------------------- APB addresses
localparam bit [12:0] DMA_CH0_BASE    = 13'h0000;
localparam bit [12:0] DMA_CORE1_BASE  = 13'h0800;
localparam bit [12:0] DMA_SHARED_BASE = 13'h1000;

// channel register offsets
localparam bit [7:0] CH_CMD0      = 8'h00, CH_CMD1 = 8'h04, CH_CMD2 = 8'h08, CH_CMD3 = 8'h0C;
localparam bit [7:0] CH_STATIC0   = 8'h10, CH_STATIC1 = 8'h14, CH_STATIC2 = 8'h18, CH_STATIC3 = 8'h1C, CH_STATIC4 = 8'h20;
localparam bit [7:0] CH_RESTRICT  = 8'h2C, CH_RD_OFFSETS = 8'h30, CH_WR_OFFSETS = 8'h34, CH_FIFO_FULLNESS = 8'h38, CH_CMD_OUTS = 8'h3C;
localparam bit [7:0] CH_ENABLE    = 8'h40, CH_START = 8'h44, CH_ACTIVE = 8'h48, CH_COUNT = 8'h50;
localparam bit [7:0] CH_INT_RAWSTAT = 8'hA0, CH_INT_CLEAR = 8'hA4, CH_INT_ENABLE = 8'hA8, CH_INT_STATUS = 8'hAC;

// shared register offsets (from DMA_SHARED_BASE)
localparam bit [7:0] SH_INT0_STATUS = 8'h00, SH_CORE0_JOINT = 8'h30, SH_CORE1_JOINT = 8'h34, SH_CORE0_PRIO = 8'h38,
                     SH_CORE1_PRIO = 8'h3C, SH_CORE0_CLKDIV = 8'h40, SH_CORE1_CLKDIV = 8'h44, SH_CORE0_START = 8'h48,
                     SH_CORE1_START = 8'h4C, SH_PERIPH_RX_CTRL = 8'h50, SH_PERIPH_TX_CTRL = 8'h54, SH_IDLE = 8'hD0,
                     SH_USER_DEF_STAT = 8'hE0, SH_USER_DEF0_STAT0 = 8'hF0, SH_USER_DEF0_STAT1 = 8'hF4,
                     SH_USER_DEF1_STAT0 = 8'hF8, SH_USER_DEF1_STAT1 = 8'hFC;

// expected read-only build information (RTL dma_axi64_reg / dma_axi64_reg_core0)
localparam bit [31:0] DMA_USER_DEF_STAT  = 32'h0000_0001;   // 1 interrupt, single core, no interconnect, no clock gating
localparam bit [31:0] DMA_USER_DEF0_STAT0 = 32'h0A20_2251;  // buff bits 10, 64 bit, addr 32, rcmd 4, wcmd 4, fifo 32 B, 1 channel
localparam bit [31:0] DMA_USER_DEF0_STAT1 = 32'h0000_0F87;  // end swap, lists, periph, indep, joint, tokens, timeout, wdt

// ---------------------------------------------------------------- interrupt sources (INT_RAWSTAT bit numbers)
typedef enum int { INT_CH_END = 0, INT_RD_DECERR = 1, INT_RD_SLVERR = 2, INT_WR_DECERR = 3, INT_WR_SLVERR = 4,
                   INT_OVERFLOW = 5, INT_UNDERFLOW = 6, INT_TIMEOUT_R = 7, INT_TIMEOUT_AR = 8, INT_TIMEOUT_B = 9,
                   INT_TIMEOUT_W = 10, INT_TIMEOUT_AW = 11, INT_WDT = 12 } dma_int_e;

// ---------------------------------------------------------------- memory map used by the tests (VIP subordinate = memory)
localparam bit [31:0] MEM_SRC_BASE  = 32'h1000_0000;
localparam bit [31:0] MEM_DST_BASE  = 32'h2000_0000;
localparam bit [31:0] MEM_LIST_BASE = 32'h3000_0000;
localparam bit [31:0] MEM_LIST_SIZE = 32'h0001_0000;

// ---------------------------------------------------------------- static channel configuration (STATIC_REG0..4, STATIC2)
class dma_static_cfg extends uvm_object;
  `uvm_object_utils(dma_static_cfg)
  rand bit [7:0] rd_burst_max;          // RD_BURST_MAX_SIZE (bytes)
  rand bit [7:0] wr_burst_max;
  rand bit [5:0] rd_tokens;
  rand bit [5:0] wr_tokens;
  rand bit [3:0] rd_outs_max;
  rand bit [3:0] wr_outs_max;
  rand bit       rd_incr;
  rand bit       wr_incr;
  rand bit       joint;                 // STATIC2.JOINT (has effect only with CORE0_JOINT_MODE)
  rand bit [1:0] end_swap;
  rand bit [4:0] rd_periph_num;
  rand bit [2:0] rd_periph_delay;
  rand bit [4:0] wr_periph_num;
  rand bit [2:0] wr_periph_delay;
  rand bit       core_joint;            // CORE0_JOINT_MODE

  // legal burst sizes: 1, 2, 4, 8*N (N = 1..16) (spec STATIC_REG0)
  constraint c_burst { rd_burst_max inside {1, 2, 4, 8, 16, 24, 32, 40, 48, 56, 64, 72, 80, 88, 96, 104, 112, 120, 128};
                       wr_burst_max inside {1, 2, 4, 8, 16, 24, 32, 40, 48, 56, 64, 72, 80, 88, 96, 104, 112, 120, 128};
                       rd_burst_max dist { [1:4] :/ 15, [8:32] :/ 55, [40:128] :/ 30 };
                       wr_burst_max dist { [1:4] :/ 15, [8:32] :/ 55, [40:128] :/ 30 }; }
  constraint c_tokens { rd_tokens inside {[1:63]}; wr_tokens inside {[1:63]};
                        rd_tokens dist { 1 := 50, [2:3] := 25, [4:63] := 25 }; wr_tokens dist { 1 := 50, [2:3] := 25, [4:63] := 25 }; }
  constraint c_outs   { rd_outs_max dist { 0 := 25, 1 := 25, [2:3] := 25, [4:15] := 25 };
                        wr_outs_max dist { 0 := 25, 1 := 25, [2:3] := 25, [4:15] := 25 }; }
  constraint c_mem    { soft rd_periph_num == 0; soft wr_periph_num == 0; soft rd_periph_delay == 0; soft wr_periph_delay == 0;
                        soft rd_incr == 1; soft wr_incr == 1; soft end_swap == 0; soft core_joint == 0; soft joint == 1; }

  function new(string name = "dma_static_cfg");
    super.new(name);
    rd_burst_max = 32; wr_burst_max = 32; rd_tokens = 1; wr_tokens = 1; rd_outs_max = 4; wr_outs_max = 4;
    rd_incr = 1; wr_incr = 1; joint = 1; end_swap = 0; core_joint = 0;
  endfunction

  function bit [31:0] static0();
    return {rd_incr, 1'b0, 2'b00, rd_outs_max, 2'b00, rd_tokens, 8'h00, rd_burst_max};
  endfunction
  function bit [31:0] static1();
    return {wr_incr, 1'b0, 2'b00, wr_outs_max, 2'b00, wr_tokens, 8'h00, wr_burst_max};
  endfunction
  function bit [31:0] static2();
    return {2'b00, end_swap, 11'h000, joint, 16'h0000};
  endfunction
  function bit [31:0] static4();
    return {5'h00, wr_periph_delay, 3'b000, wr_periph_num, 5'h00, rd_periph_delay, 3'b000, rd_periph_num};
  endfunction

  function bit uses_periph();
    return rd_periph_num != 0 || wr_periph_num != 0;
  endfunction

  virtual function void do_copy(uvm_object rhs);
    dma_static_cfg r;
    super.do_copy(rhs);
    $cast(r, rhs);
    rd_burst_max = r.rd_burst_max; wr_burst_max = r.wr_burst_max; rd_tokens = r.rd_tokens; wr_tokens = r.wr_tokens;
    rd_outs_max = r.rd_outs_max; wr_outs_max = r.wr_outs_max; rd_incr = r.rd_incr; wr_incr = r.wr_incr; joint = r.joint;
    end_swap = r.end_swap; rd_periph_num = r.rd_periph_num; rd_periph_delay = r.rd_periph_delay;
    wr_periph_num = r.wr_periph_num; wr_periph_delay = r.wr_periph_delay; core_joint = r.core_joint;
  endfunction

  virtual function string convert2string();
    return $sformatf("rd_max=%0d wr_max=%0d rd_tok=%0d wr_tok=%0d rd_outs=%0d wr_outs=%0d rd_incr=%0d wr_incr=%0d joint=%0d/%0d swap=%0d rd_per=%0d/%0d wr_per=%0d/%0d",
                     rd_burst_max, wr_burst_max, rd_tokens, wr_tokens, rd_outs_max, wr_outs_max, rd_incr, wr_incr, core_joint, joint,
                     end_swap, rd_periph_num, rd_periph_delay, wr_periph_num, wr_periph_delay);
  endfunction
endclass : dma_static_cfg

// ---------------------------------------------------------------- one DMA command (CMD_REG0..3) as executed by the channel
class dma_desc extends uvm_object;
  `uvm_object_utils(dma_desc)
  rand bit [31:0] rd_addr;
  rand bit [31:0] wr_addr;
  rand bit [9:0]  size;
  rand bit        set_int;
  rand bit        last;
  bit [31:0]      next_addr;            // CMD_NEXT_ADDR (byte address, 16-byte aligned)
  bit [31:0]      my_addr;              // address of this command in memory (command lists), 0 = written over APB
  bit             from_list;
  dma_static_cfg  scfg;                 // static configuration in force when the command runs
  int unsigned    list_len;             // command lists: number of commands with data in the list
  bit             head_empty;           // command lists: started from an empty APB command (BUFFER_SIZE = 0)
  bit [1:0]       list_int_kind;        // command lists: 0 no command sets CMD_SET_INT, 1 some, 2 all

  // ---- scoreboard state
  int unsigned    rd_off, wr_off;       // bytes read / written so far
  int unsigned    rd_burst_off;         // stream offset of the first byte of the current read burst (fixed address)
  int unsigned    wr_burst_off;
  byte unsigned   rstream[$];           // bytes read, in stream order
  bit             had_error;            // an AXI error response hit this command
  int unsigned    n_rd_bursts, n_wr_bursts, max_rd_burst, max_wr_burst;
  bit             crossed_4k;

  constraint c_size { size inside {[1:1023]}; }

  function new(string name = "dma_desc");
    super.new(name);
  endfunction

  function bit [31:0] cmd3();
    return {next_addr[31:2], last, set_int};
  endfunction

  virtual function string convert2string();
    return $sformatf("rd=0x%08h wr=0x%08h size=%0d int=%0d last=%0d next=0x%08h%s", rd_addr, wr_addr, size, set_int, last, next_addr,
                     from_list ? $sformatf(" (list @0x%08h)", my_addr) : "");
  endfunction
endclass : dma_desc
