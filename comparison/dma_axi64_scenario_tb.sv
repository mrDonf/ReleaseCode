// -----------------------------------------------------------------------------
// dma_axi64_scenario_tb - một kịch bản hoạt động điển hình của dma_axi64
//
// Tb độc lập: không cần UVM hay VIP. Chỉ dùng port của dma_axi64, nên chạy được với RTL của bất kỳ bản nào.
//
//   CPU (task APB) --> [ dma_axi64 u_dut ] <--> bộ nhớ AXI (mô hình trong file này)
//
// Kịch bản (mỗi bước in ra số chu kỳ):
//   0. Reset
//   1. Nghỉ             : DMA không làm gì, clock vẫn chạy
//   2. Copy độc lập     : 256 byte, burst 32 byte, đọc và ghi tách rời
//   3. Nghỉ
//   4. Copy joint mode  : 512 byte, burst 128 byte, đọc và ghi đi cùng nhau
//   5. Nghỉ
//   6. Command list     : 3 lệnh; lệnh 1 ghi qua APB, lệnh 2 và 3 DMA tự đọc từ bộ nhớ, địa chỉ không căn chỉnh
//   7. Nghỉ
//
// Tb tự kiểm tra: dữ liệu đích, byte ở hai đầu vùng đích không bị ghi đè, ngắt CH_END, idle, PSLVERR,
// độ dài burst ghi (WLAST) và bộ đếm lệnh.
//
// Chạy với Questa, ví dụ cho bản gốc:
//   vlib work
//   vlog -sv -mfcu -suppress 2388 -timescale 1ps/1ps +incdir+<rtl> <rtl>/*.v dma_axi64_scenario_tb.sv
//   (-suppress 2388: dma_axi64.v gán M0_AWID, M0_WID, M0_ARID trước khi khai báo, Questa coi là lỗi)
//   vsim -c dma_axi64_scenario_tb -voptargs=+acc -do "run -all; quit -f"
//
// Plusarg:
//   (Để lấy SAIF cho DC, xem DC_POWER_REPORT_GUIDE.md. VCD không chứa mảng thanh ghi FIFO.)
//   +DUMP            ghi VCD của DUT, tên file dma_axi64_scenario.vcd
//   +VCD=<tên file>  ghi VCD vào file khác
//   +IDLE=<n>        số chu kỳ của mỗi đoạn nghỉ (mặc định 200, tối thiểu 10)
// Mặc định 800 MHz, trễ I/O 0.2 ns. Đổi bằng -gCLK_PERIOD=<ns> và -gIO_DELAY=<ns> của vsim.
// Tham số ID_W phải bằng `ID_BITS của RTL (mặc định 1). RTL build với ID_BITS=4 thì thêm -gID_W=4 vào vsim.
// -----------------------------------------------------------------------------
`timescale 1ns/1ps

module dma_axi64_scenario_tb;

  parameter int ID_W       = 1;     // = `ID_BITS của RTL
  parameter real CLK_PERIOD = 1.25; // ns, 800 MHz; phải bằng chu kỳ trong create_clock của DC
  parameter real IO_DELAY   = 0.2;  // ns, trễ ngoài chip của mọi ngõ vào và ngõ ra (set_input_delay, set_output_delay)
  parameter int RD_LATENCY = 4;     // chu kỳ từ lúc nhận AR tới beat dữ liệu đầu tiên
  parameter int B_LATENCY  = 2;     // chu kỳ từ lúc nhận đủ burst ghi tới BVALID
  parameter int MAX_WAIT   = 20000; // quá số chu kỳ này mà chưa xong thì báo treo

  // ---------------------------------------------------------------- địa chỉ thanh ghi
  // kênh 0: 0x0000, thanh ghi chung: 0x1000
  localparam bit [12:0] CMD0 = 13'h0000, CMD1 = 13'h0004, CMD2 = 13'h0008, CMD3 = 13'h000C;
  localparam bit [12:0] STATIC0 = 13'h0010, STATIC1 = 13'h0014, STATIC2 = 13'h0018, STATIC4 = 13'h0020;
  localparam bit [12:0] CH_ENABLE = 13'h0040, CH_START = 13'h0044, CH_COUNT = 13'h0050;
  localparam bit [12:0] INT_RAWSTAT = 13'h00A0, INT_CLEAR = 13'h00A4, INT_ENABLE = 13'h00A8, INT_STATUS = 13'h00AC;
  localparam bit [12:0] CORE0_JOINT = 13'h1030;

  // vùng nhớ
  localparam bit [31:0] SRC = 32'h1000_0000, DST = 32'h2000_0000, LIST = 32'h3000_0000;

  // ---------------------------------------------------------------- tín hiệu
  bit                clk;
  logic              reset;
  wire               idle;
  wire               intr;
  wire  [31:1]       periph_tx_clr, periph_rx_clr;

  logic              psel, penable, pwrite;
  logic [12:0]       paddr;
  logic [31:0]       pwdata;
  wire  [31:0]       prdata;
  wire               pslverr, pready;

  wire  [ID_W-1:0]   awid, wid, arid;
  wire  [31:0]       awaddr, araddr;
  wire  [3:0]        awlen, arlen;
  wire  [1:0]        awsize, arsize;
  wire               awvalid, wvalid, wlast, bready, arvalid, rready;
  wire  [63:0]       wdata;
  wire  [7:0]        wstrb;
  logic              awready, wready, arready;
  logic [ID_W-1:0]   bid, rid;
  logic [1:0]        bresp, rresp;
  logic              bvalid, rvalid, rlast;
  logic [63:0]       rdata;

  int unsigned       cycle;
  int unsigned       errors;

  always #(CLK_PERIOD/2) clk = ~clk;
  always @(posedge clk) cycle <= cycle + 1;

  // ---------------------------------------------------------------- DUT
  // Trễ I/O: tín hiệu d_* nằm tại chân DUT. Ngõ vào tới DUT sau cạnh clock IO_DELAY; ngõ ra tới tb trễ thêm IO_DELAY,
  // nên ngõ ra của DUT phải ổn định trước cạnh clock kế tiếp ít nhất IO_DELAY.
  wire            d_reset;
  wire            d_psel;
  wire            d_penable;
  wire [12:0]     d_paddr;
  wire            d_pwrite;
  wire [31:0]     d_pwdata;
  wire            d_awready;
  wire            d_wready;
  wire [ID_W-1:0] d_bid;
  wire [1:0]      d_bresp;
  wire            d_bvalid;
  wire            d_arready;
  wire [ID_W-1:0] d_rid;
  wire [63:0]     d_rdata;
  wire [1:0]      d_rresp;
  wire            d_rlast;
  wire            d_rvalid;
  wire            d_idle;
  wire            d_intr;
  wire [31:1]     d_periph_tx_clr;
  wire [31:1]     d_periph_rx_clr;
  wire [31:0]     d_prdata;
  wire            d_pslverr;
  wire            d_pready;
  wire [ID_W-1:0] d_awid;
  wire [31:0]     d_awaddr;
  wire [3:0]      d_awlen;
  wire [1:0]      d_awsize;
  wire            d_awvalid;
  wire [ID_W-1:0] d_wid;
  wire [63:0]     d_wdata;
  wire [7:0]      d_wstrb;
  wire            d_wlast;
  wire            d_wvalid;
  wire            d_bready;
  wire [ID_W-1:0] d_arid;
  wire [31:0]     d_araddr;
  wire [3:0]      d_arlen;
  wire [1:0]      d_arsize;
  wire            d_arvalid;
  wire            d_rready;
  assign #(IO_DELAY) d_reset     = reset;
  assign #(IO_DELAY) d_psel      = psel;
  assign #(IO_DELAY) d_penable   = penable;
  assign #(IO_DELAY) d_paddr     = paddr;
  assign #(IO_DELAY) d_pwrite    = pwrite;
  assign #(IO_DELAY) d_pwdata    = pwdata;
  assign #(IO_DELAY) d_awready   = awready;
  assign #(IO_DELAY) d_wready    = wready;
  assign #(IO_DELAY) d_bid       = bid;
  assign #(IO_DELAY) d_bresp     = bresp;
  assign #(IO_DELAY) d_bvalid    = bvalid;
  assign #(IO_DELAY) d_arready   = arready;
  assign #(IO_DELAY) d_rid       = rid;
  assign #(IO_DELAY) d_rdata     = rdata;
  assign #(IO_DELAY) d_rresp     = rresp;
  assign #(IO_DELAY) d_rlast     = rlast;
  assign #(IO_DELAY) d_rvalid    = rvalid;
  assign #(IO_DELAY) idle          = d_idle;
  assign #(IO_DELAY) intr          = d_intr;
  assign #(IO_DELAY) periph_tx_clr = d_periph_tx_clr;
  assign #(IO_DELAY) periph_rx_clr = d_periph_rx_clr;
  assign #(IO_DELAY) prdata        = d_prdata;
  assign #(IO_DELAY) pslverr       = d_pslverr;
  assign #(IO_DELAY) pready        = d_pready;
  assign #(IO_DELAY) awid          = d_awid;
  assign #(IO_DELAY) awaddr        = d_awaddr;
  assign #(IO_DELAY) awlen         = d_awlen;
  assign #(IO_DELAY) awsize        = d_awsize;
  assign #(IO_DELAY) awvalid       = d_awvalid;
  assign #(IO_DELAY) wid           = d_wid;
  assign #(IO_DELAY) wdata         = d_wdata;
  assign #(IO_DELAY) wstrb         = d_wstrb;
  assign #(IO_DELAY) wlast         = d_wlast;
  assign #(IO_DELAY) wvalid        = d_wvalid;
  assign #(IO_DELAY) bready        = d_bready;
  assign #(IO_DELAY) arid          = d_arid;
  assign #(IO_DELAY) araddr        = d_araddr;
  assign #(IO_DELAY) arlen         = d_arlen;
  assign #(IO_DELAY) arsize        = d_arsize;
  assign #(IO_DELAY) arvalid       = d_arvalid;
  assign #(IO_DELAY) rready        = d_rready;

  dma_axi64 u_dut (
    .clk(clk), .reset(d_reset), .scan_en(1'b0), .idle(d_idle), .INT(d_intr),
    .periph_tx_req(31'd0), .periph_tx_clr(d_periph_tx_clr), .periph_rx_req(31'd0), .periph_rx_clr(d_periph_rx_clr),
    .pclken(1'b1), .psel(d_psel), .penable(d_penable), .paddr(d_paddr), .pwrite(d_pwrite), .pwdata(d_pwdata),
    .prdata(d_prdata), .pslverr(d_pslverr), .pready(d_pready),
    .AWID0(d_awid), .AWADDR0(d_awaddr), .AWLEN0(d_awlen), .AWSIZE0(d_awsize), .AWVALID0(d_awvalid), .AWREADY0(d_awready),
    .WID0(d_wid), .WDATA0(d_wdata), .WSTRB0(d_wstrb), .WLAST0(d_wlast), .WVALID0(d_wvalid), .WREADY0(d_wready),
    .BID0(d_bid), .BRESP0(d_bresp), .BVALID0(d_bvalid), .BREADY0(d_bready),
    .ARID0(d_arid), .ARADDR0(d_araddr), .ARLEN0(d_arlen), .ARSIZE0(d_arsize), .ARVALID0(d_arvalid), .ARREADY0(d_arready),
    .RID0(d_rid), .RDATA0(d_rdata), .RRESP0(d_rresp), .RLAST0(d_rlast), .RVALID0(d_rvalid), .RREADY0(d_rready)
  );

  function void fail(string msg);
    errors++;
    $display("[%0t] ERROR: %s", $time, msg);
  endfunction

  // ================================================================ bộ nhớ AXI
  typedef struct {
    logic [ID_W-1:0] id;
    logic [31:0]     addr;
    int unsigned     len;     // số beat - 1
    int unsigned     size;    // log2(số byte mỗi beat)
    int unsigned     ready_at;
  } cmd_t;
  typedef struct { logic [63:0] data; logic [7:0] strb; logic last; } beat_t;
  typedef struct { logic [ID_W-1:0] id; int unsigned ready_at; } resp_t;

  byte unsigned mem [bit [31:0]];             // bộ nhớ theo byte, ô chưa ghi đọc ra 0
  cmd_t         ar_q[$], aw_q[$];
  beat_t        w_q[$];
  resp_t        b_q[$];
  int unsigned  r_beat, w_beat;
  int unsigned  n_rd_burst, n_wr_burst, n_wr_byte;

  function automatic byte unsigned mem_get(bit [31:0] a);
    return mem.exists(a) ? mem[a] : 8'h00;
  endfunction

  // địa chỉ của beat thứ n trong burst INCR; từ beat thứ 2 trở đi địa chỉ được căn chỉnh theo size
  function automatic bit [31:0] beat_addr(cmd_t c, int unsigned n);
    return (n == 0) ? c.addr : ((c.addr >> c.size) + n) << c.size;
  endfunction

  function automatic logic [63:0] mem_word(bit [31:0] a);
    for (int i = 0; i < 8; i++) mem_word[8*i +: 8] = mem_get({a[31:3], 3'b000} + i);
  endfunction

  // bộ nhớ luôn sẵn sàng nhận địa chỉ và dữ liệu ghi
  assign awready = ~reset;
  assign wready  = ~reset;
  assign arready = ~reset;

  // kênh đọc
  always @(posedge clk or posedge reset)
    if (reset) begin
      ar_q.delete();
      r_beat <= 0; rvalid <= 1'b0; rlast <= 1'b0; rdata <= '0; rid <= '0; rresp <= 2'b00;
    end
    else begin
      if (arvalid && arready) begin
        ar_q.push_back('{arid, araddr, arlen, arsize, cycle + RD_LATENCY});
        n_rd_burst++;
      end
      if (!rvalid || rready) begin
        if (ar_q.size() > 0 && cycle >= ar_q[0].ready_at) begin
          rvalid <= 1'b1;
          rid    <= ar_q[0].id;
          rdata  <= mem_word(beat_addr(ar_q[0], r_beat));
          rlast  <= (r_beat == ar_q[0].len);
          if (r_beat == ar_q[0].len) begin
            void'(ar_q.pop_front());
            r_beat <= 0;
          end
          else r_beat <= r_beat + 1;
        end
        else begin
          rvalid <= 1'b0;
          rlast  <= 1'b0;
        end
      end
    end

  // kênh ghi: địa chỉ và dữ liệu có thể tới lệch nhau, nên giữ riêng hai hàng đợi rồi ghép lại
  always @(posedge clk or posedge reset)
    if (reset) begin
      aw_q.delete(); w_q.delete(); b_q.delete();
      w_beat = 0;
      bvalid <= 1'b0; bid <= '0; bresp <= 2'b00;
    end
    else begin
      if (awvalid && awready) begin
        aw_q.push_back('{awid, awaddr, awlen, awsize, 0});
        n_wr_burst++;
      end
      if (wvalid && wready) w_q.push_back('{wdata, wstrb, wlast});

      while (aw_q.size() > 0 && w_q.size() > 0) begin
        automatic beat_t     b    = w_q.pop_front();
        automatic bit [31:0] base = beat_addr(aw_q[0], w_beat) & ~32'h7;
        for (int i = 0; i < 8; i++)
          if (b.strb[i] !== 1'b0) begin
            if (b.strb[i] === 1'bx || ^b.data[8*i +: 8] === 1'bx)
              fail($sformatf("X on write data at 0x%08h", base + i));
            mem[base + i] = b.data[8*i +: 8];
            n_wr_byte++;
          end
        if (b.last !== (w_beat == aw_q[0].len))
          fail($sformatf("WLAST at the wrong beat: AWADDR 0x%08h beat %0d", aw_q[0].addr, w_beat));
        if (w_beat == aw_q[0].len) begin
          b_q.push_back('{aw_q[0].id, cycle + B_LATENCY});
          void'(aw_q.pop_front());
          w_beat = 0;
        end
        else w_beat++;
      end

      if (!bvalid || bready) begin
        if (b_q.size() > 0 && cycle >= b_q[0].ready_at) begin
          bvalid <= 1'b1;
          bid    <= b_q[0].id;
          void'(b_q.pop_front());
        end
        else bvalid <= 1'b0;
      end
    end

  // ================================================================ CPU: truy cập APB
  task apb_access(input bit wr, input bit [12:0] a, input bit [31:0] d, output logic [31:0] q);
    @(posedge clk);
    psel <= 1'b1; penable <= 1'b0; pwrite <= wr; paddr <= a; pwdata <= d;
    @(posedge clk);
    penable <= 1'b1;
    do @(posedge clk); while (pready !== 1'b1);
    q = prdata;
    if (pslverr !== 1'b0) fail($sformatf("PSLVERR on %s 0x%04h", wr ? "write" : "read", a));
    psel <= 1'b0; penable <= 1'b0; pwrite <= 1'b0;
  endtask

  task apb_write(input bit [12:0] a, input bit [31:0] d);
    logic [31:0] unused;
    apb_access(1'b1, a, d, unused);
  endtask

  task apb_check(input bit [12:0] a, input bit [31:0] exp, input string name);
    logic [31:0] q;
    apb_access(1'b0, a, 32'd0, q);
    if (q !== exp) fail($sformatf("%s = 0x%08h, expected 0x%08h", name, q, exp));
  endtask

  // ================================================================ các bước của kịch bản
  // CMD_REG3: [0] báo ngắt khi xong, [1] lệnh cuối, [31:4] địa chỉ lệnh tiếp theo (căn 16 byte)
  function automatic bit [31:0] cmd3(bit [31:0] next, bit last, bit set_int);
    return {next[31:4], 2'b00, last, set_int};
  endfunction

  // STATIC_REG0/1: [7:0] burst tối đa (byte), [21:16] tokens, [27:24] số lệnh outstanding, [31] tăng địa chỉ
  function automatic bit [31:0] static_rw(bit [7:0] burst);
    return {1'b1, 3'b000, 4'd4, 2'b00, 6'd1, 8'h00, burst};
  endfunction

  task config_channel(input bit [7:0] burst, input bit joint);
    apb_write(CORE0_JOINT, {31'd0, joint});
    apb_write(STATIC0, static_rw(burst));                // phía đọc
    apb_write(STATIC1, static_rw(burst));                // phía ghi
    apb_write(STATIC2, {15'd0, joint, 16'd0});           // JOINT, không đảo byte
    apb_write(STATIC4, 32'd0);                           // memory -> memory, không dùng ngoại vi
    apb_write(INT_ENABLE, 32'h0000_1FFF);
    apb_write(CH_ENABLE, 32'd1);
  endtask

  task write_cmd(input bit [31:0] src, dst, input int unsigned size, input bit [31:0] c3);
    apb_write(CMD0, src);
    apb_write(CMD1, dst);
    apb_write(CMD2, size);
    apb_write(CMD3, c3);
  endtask

  // đặt một lệnh 16 byte vào bộ nhớ cho command list
  function automatic void put_cmd(bit [31:0] at, bit [31:0] src, dst, int unsigned size, bit [31:0] c3);
    bit [31:0] w[4];
    w = '{src, dst, size, c3};
    foreach (w[i]) for (int b = 0; b < 4; b++) mem[at + 4*i + b] = w[i][8*b +: 8];
  endfunction

  // dữ liệu nguồn giả ngẫu nhiên, giống nhau ở mọi lần chạy; 8 byte ở mỗi đầu vùng đích được đánh dấu 0xEE
  int unsigned seed = 32'h1234_5678;
  function automatic void prepare(bit [31:0] src, dst, int unsigned size);
    for (int i = 0; i < size; i++) begin
      seed = seed * 32'd1103515245 + 32'd12345;
      mem[src + i] = seed[23:16];
    end
    for (int i = -8; i < int'(size) + 8; i++) mem[dst + i] = 8'hEE;
  endfunction

  function automatic void check_copy(bit [31:0] src, dst, int unsigned size);
    int unsigned bad = 0;
    for (int i = 0; i < size; i++) if (mem_get(dst + i) !== mem_get(src + i)) bad++;
    for (int i = 1; i <= 8; i++) begin
      if (mem_get(dst - i) !== 8'hEE)            bad++;
      if (mem_get(dst + size + i - 1) !== 8'hEE) bad++;
    end
    if (bad != 0) fail($sformatf("copy 0x%08h -> 0x%08h, %0d bytes: %0d wrong bytes", src, dst, size, bad));
  endfunction

  // start kênh, chờ ngắt, đọc và xoá ngắt, chờ DMA idle
  task run_channel(input string name, input int unsigned bytes, input int unsigned n_cmd);
    int unsigned t0, r0, w0, b0, n;
    t0 = cycle; r0 = n_rd_burst; w0 = n_wr_burst; b0 = n_wr_byte;
    apb_write(CH_START, 32'd1);
    n = 0;
    while (intr !== 1'b1 && n < MAX_WAIT) begin @(posedge clk); n++; end
    if (intr !== 1'b1) begin
      fail({name, ": no interrupt, DMA hangs"});
      finish_test();
    end
    apb_check(INT_STATUS, 32'd1, "INT_STATUS");          // chỉ CH_END, không có lỗi AXI/FIFO/timeout
    apb_check(CH_COUNT, {12'd0, 4'd1, 4'd0, 12'(n_cmd)}, "CH_CMD_COUNTER");
    apb_write(INT_CLEAR, 32'd1);
    apb_check(INT_RAWSTAT, 32'd0, "INT_RAWSTAT after clear");
    n = 0;
    while (idle !== 1'b1 && n < MAX_WAIT) begin @(posedge clk); n++; end
    if (idle !== 1'b1) fail({name, ": DMA does not return to idle"});
    if (intr !== 1'b0) fail({name, ": INT still set after clear"});
    if (n_wr_byte - b0 != bytes) fail($sformatf("%s: %0d bytes written, expected %0d", name, n_wr_byte - b0, bytes));
    $display("%-16s: %4d cycles, %4d bytes, %2d read bursts, %2d write bursts",
             name, cycle - t0, n_wr_byte - b0, n_rd_burst - r0, n_wr_burst - w0);
  endtask

  int unsigned idle_cycles = 200;
  task rest();
    repeat (idle_cycles) @(posedge clk);
    if (idle !== 1'b1) fail("idle must be 1 while resting");
  endtask

  task finish_test();
    if (errors == 0) $display("RESULT: PASS, %0d cycles", cycle);
    else             $display("RESULT: FAIL, %0d errors", errors);
    $finish;
  endtask

  // ================================================================ kịch bản chính
  initial begin
    string vcd;
    void'($value$plusargs("IDLE=%d", idle_cycles));
    if (idle_cycles < 10) idle_cycles = 10;            // DMA cần vài chu kỳ sau reset mới báo idle
    if (!$value$plusargs("VCD=%s", vcd)) vcd = $test$plusargs("DUMP") ? "dma_axi64_scenario.vcd" : "";
    if (vcd != "") begin
      $dumpfile(vcd);
      $dumpvars(0, u_dut);
    end

    // 0. Reset
    psel = 0; penable = 0; pwrite = 0; paddr = 0; pwdata = 0;
    reset = 1'b1;
    repeat (10) @(posedge clk);
    reset <= 1'b0;

    // 1. Nghỉ
    rest();

    // 2. Copy độc lập: 256 byte
    prepare(SRC, DST, 256);
    config_channel(8'd32, 1'b0);
    write_cmd(SRC, DST, 256, cmd3(0, 1, 1));
    run_channel("Independent copy", 256, 1);
    check_copy(SRC, DST, 256);

    // 3. Nghỉ
    rest();

    // 4. Copy joint mode: 512 byte, vùng đọc nằm trong một trang 4 KB
    prepare(SRC + 32'h1000, DST + 32'h1000, 512);
    config_channel(8'd128, 1'b1);
    write_cmd(SRC + 32'h1000, DST + 32'h1000, 512, cmd3(0, 1, 1));
    run_channel("Joint copy", 512, 1);
    check_copy(SRC + 32'h1000, DST + 32'h1000, 512);

    // 5. Nghỉ
    rest();

    // 6. Command list: 3 lệnh, chỉ lệnh cuối báo ngắt
    prepare(SRC + 32'h2003, DST + 32'h2000, 100);
    prepare(SRC + 32'h2100, DST + 32'h2105, 77); 
    prepare(SRC + 32'h2206, DST + 32'h2202, 130);
    put_cmd(LIST,          SRC + 32'h2100, DST + 32'h2105, 77,  cmd3(LIST + 32'h10, 0, 0));
    put_cmd(LIST + 32'h10, SRC + 32'h2206, DST + 32'h2202, 130, cmd3(0, 1, 1));
    config_channel(8'd32, 1'b0);
    write_cmd(SRC + 32'h2003, DST + 32'h2000, 100, cmd3(LIST, 0, 0));
    run_channel("Command list", 100 + 77 + 130, 3);
    check_copy(SRC + 32'h2003, DST + 32'h2000, 100);
    check_copy(SRC + 32'h2100, DST + 32'h2105, 77);
    check_copy(SRC + 32'h2206, DST + 32'h2202, 130);

    // 7. Nghỉ
    rest();
    finish_test();
  end

endmodule : dma_axi64_scenario_tb
