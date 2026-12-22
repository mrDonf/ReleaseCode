# Phân tích tĩnh RTL: `dma_axi64` gốc và bản low-power

| Mục | Giá trị |
|---|---|
| Bản gốc | `ip-cores/src/dma_axi64/` (54 file, `filelist.txt`) |
| Bản low-power | `rtl_power/rtl/` (54 file cùng tên, `rtl.f`) |
| Spec | `ip-cores/doc/PR200_trm_rev1.6.pdf` (PR200 TRM rev 1.6) |
| Tài liệu tool | *Design Compiler User Guide P-2019.03*, *Power Compiler User Guide Q-2019.12* |
| Phương pháp | So sánh từng file (bỏ qua khác biệt khoảng trắng và CRLF/LF), đọc lại từng luật cập nhật thanh ghi, rồi suy luận DC và Power Compiler (PC) sẽ suy ra những gì từ cách viết code. Không chạy synthesis. |

> Ghi chú về số liệu: một số con số (số bit, số ICG) lấy từ audit Yosys có sẵn (`rtl_power/audit/*.md`).
> Yosys không làm multistage clock gating, nên chỉ dùng các số này để **tham khảo quy mô**.
> Cấu trúc cây clock gating ở mục 4–5 là suy luận theo luật của DC/PC, không phải kết quả của Yosys.
> Các ước lượng công suất ở mục 7–8 dùng mô hình chi phí của skill `rtl-power-opt`, cùng duty đo trên VCD có sẵn
> (`rtl_power/verify/uvm/*_act/dma_tb.vcd`, `dma_random_test` seed 1). Đó là ước lượng cho một workload, không phải kết quả synthesis.

---

## 1. Tóm tắt

- **33 / 54 file** chỉ khác ở kiểu xuống dòng: bản gốc dùng CRLF, bản mới dùng LF. Nội dung RTL giống hệt.
- **21 file** khác về RTL: 1 file sửa lỗi biên dịch, 1 file bỏ flop chết, 19 file đổi cách viết thanh ghi để DC/PC suy ra được clock gating.
- **Không đổi** tên module, port, parameter, giá trị reset, cạnh clock, define, hay các chỗ đặt clock gate kiến trúc (`gclk = clk`, `pclk`, `clken = 1'b1`).
- Mọi thay đổi chức năng đều thuộc 4 kiểu viết lại:
  1. **Enable theo sự kiện, chính xác (exact event enable):** chỉ nạp khi có sự kiện, hoặc khi còn giá trị khác 0 cần xoá.
  2. **Nạp khi thay đổi (load-on-change):** `en = |(nxt ^ q)`. Đây là XOR self-gating viết tay ở mức RTL.
  3. **Gom nhóm (grouping):** nhiều thanh ghi 1–2 bit, hoặc các `prgen_delay`, được ghép thành một vector dùng chung một enable để đạt `-minimum_bitwidth 3`.
  4. **FSM hai process:** thanh ghi trạng thái `ps <= ns` được thêm enable.
- Ở mọi kiểu, phương trình trạng thái kế tiếp của từng flop **trùng khớp tổ hợp** với bản gốc (xem mục 3). Không cần bất biến trạng thái (reachability) nào.
- Bản mới thêm các khối SVA `a_cg_*`, bọc trong `` `ifndef SYNTHESIS ``. Các khối này không tạo phần cứng.

### Bảng tổng hợp khác biệt

| # | File | Kiểu | Thanh ghi bị ảnh hưởng | Bit |
|---|---|---|---|---:|
| D1 | `dma_axi64.v` | Sửa lỗi biên dịch | (assign `M0_*ID`) | 0 |
| D2 | `prgen_delay.v` | Bỏ flop chết | `shift_reg[DELAY]` | −1 mỗi instance |
| D3 | `dma_axi64_reg.v` | Exact event enable + gom | `prdata`, `pslverr` | 33 |
| D4 | `dma_axi64_core0_ch_reg.v` (APB) | Exact event enable + gom | `prdata`, `pslverr` | 33 |
| D5 | `dma_axi64_core0_ch_reg.v` (trạng thái kênh) | Gom + load-on-change | 10 cờ trạng thái kênh | 10 |
| D6 | `dma_axi64_core0_channels_apb_mux.v` | Exact event enable | `paddr_sel_d` | 3 |
| D7 | `prgen_rawstat.v` | Exact event enable | `rawstat` (INT_RAWSTAT) | SIZE |
| D8 | `dma_axi64_core0_wdt.v` | Exact event enable | `counter` | 11 |
| D9 | `dma_axi64_core0_ch_remain.v` | Exact event enable | `rd/wr_burst_size_valid`, `rd_gap_reg`, `wr_fullness_reg` | 8+8+7+7 |
| D10 | `prgen_min3.v` | Load-on-change | `min_ab`, `min_c` | 2×WIDTH |
| D11 | `dma_axi64_core0_ctrl.v` | FSM + gom | `{ps, joint_ctrl_reg}` | 4 |
| D12 | `dma_axi64_core0_ch_calc_joint.v` | FSM + gom + load-on-change | `{ps, joint_ready_out}` | 4 |
| D13 | `dma_axi64_core0_ch_calc_size.v` | Gom + load-on-change | `burst_ready`, `burst_size`, joint req, `fifo_not_ready` | 13 |
| D14 | `dma_axi64_core0_ch_fifo_ptr.v` | Gom + load-on-change | `fifo_wr_ready`, `fifo_overflow`, `fifo_underflow` | 3 |
| D15 | `dma_axi64_core0_ch.v` (cờ joint) | Gom + load-on-change | 5 cờ joint | 5 |
| D16 | `dma_axi64_core0_ch.v` (delay) | Gom các `prgen_delay` | 4 delay clear + `idle` | 5 |
| D17 | `dma_axi64_core0_ch_rd_slicer.v` | Gom các `prgen_delay` + load-on-change | 5 flop delay, `rd_align_valid/d` | 5+6 |
| D18 | `dma_axi64_core0_ch_calc.v` | Gom các `prgen_delay` | chuỗi `ch_update_d/d2/d3` | 3 |
| D19 | `dma_axi64_core0_axim_cmd.v` | Gom các `prgen_delay` | `high_addr`, `cross_start_d`, `cmd_line` | 3 |
| D20 | `dma_axi64_core0_axim_resp.v` | Gom các `prgen_delay` | `clr`, `clr_last`, `slverr`, `decerr` | 4 |
| D21 | `dma_axi64_core0_axim_wdata.v` | Gom các `prgen_delay` | `data_pending`, `wr_transfer`, `wr_clr_line_stall` | 3 |
| D22 | `dma_axi64_core0_axim_wr.v` | Gom delay với thanh ghi 2 bit | `{BVALID_d, BRESP_d}` | 3 |
| D23 | `prgen_joint_stall.v` | Gom các `prgen_delay` | `joint_fifo_rd` (2 tầng), `joint_not_ready` | 3 |
| D24 | `rtl.f` / `filelist.txt` | Danh sách file | thêm dòng chú thích và `+incdir+.` | 0 |
| D25 | 7 file ở trên | Chỉ dùng cho verification | khối SVA `a_cg_*` | 0 |

---

## 2. Chi tiết từng điểm khác biệt

### D1. `dma_axi64.v`: vị trí `assign M0_*ID`

Bản gốc gán `M0_AWID/M0_WID/M0_ARID` **trước** khi khai báo `wire [ID_BITS-1:0]`. Verilog sẽ tạo một implicit net 1 bit, rồi gặp khai báo lại. Questa báo lỗi vlog-2388; các tool khác có thể chỉ cảnh báo. Bản mới chuyển các `assign` xuống sau khai báo. Không đổi chức năng (vẫn là hằng 0, mở rộng theo `ID_BITS`).

```verilog
// Gốc                                   // Low-power
assign M0_AWID = 1'b0;                   wire [`ID_BITS-1:0] M0_AWID;
...                                      ...
wire [`ID_BITS-1:0] M0_AWID;             wire M0_RREADY;
...                                      assign M0_AWID = 1'b0;
```

### D2. `prgen_delay.v`: bỏ bit MSB không được đọc

Thanh ghi gốc là `[DELAY:0]`, nhưng `dout = shift_reg[DELAY-1]`, nên bit `shift_reg[DELAY]` không bao giờ được đọc. Bản mới thu hẹp thành `[DELAY-1:0]`. Nhánh `if (DELAY == 1)` là điều kiện hằng, chỉ để tránh cảnh báo cắt bit; DC sẽ fold nó khi elaborate.

```verilog
// Gốc
reg [DELAY:0] shift_reg;
...
else shift_reg <= #1 {shift_reg[DELAY-1:0], din};

// Low-power
reg [DELAY-1:0] shift_reg;
...
else if (DELAY == 1) shift_reg <= #1 din;
else                 shift_reg <= #1 {shift_reg, din};
```

Tác động lên synthesis: không có. DC vốn đã xoá flop không có tải (unloaded sequential cell). Module `prgen_delay` **vẫn không có enable**, nên 11 instance còn lại trong bản mới vẫn là flop chạy tự do (xem mục 4.4).

### D3. `dma_axi64_reg.v`: đáp ứng đọc APB (`prdata`, `pslverr`)

Bản gốc xoá `prdata`/`pslverr` về 0 ở **mọi** chu kỳ `pclken` không có truy cập. Thanh ghi xoá về 0 là để `apb_mux` có thể OR các nguồn dữ liệu. Enable mà DC suy ra là `pclken`. Nếu SoC nối `pclken = 1` (APB cùng tần số), enable này luôn bằng 1 và ICG không bao giờ đóng.

Bản mới chỉ nạp khi có truy cập, hoặc khi vẫn còn giá trị khác 0 cần xoá. Hai thanh ghi được ghép vào cùng một khối `always`.

```verilog
// Gốc
always @(posedge clk or posedge reset)
  if (reset)                    prdata <= #1 32'b0;
  else if (gpread & pclken)     prdata <= #1 prdata_pre;
  else if (pclken)              prdata <= #1 32'b0;
always @(posedge clk or posedge reset)
  if (reset)                    pslverr <= #1 1'b0;
  else if ((gpread|gpwrite) & pclken) pslverr <= #1 pslverr_pre;
  else if (pclken)              pslverr <= #1 1'b0;

// Low-power
assign rdresp_nxt = {((gpread|gpwrite) ? pslverr_pre : 1'b0), (gpread ? prdata_pre : 32'b0)};
assign rdresp_en  = pclken & (gpread | gpwrite | pslverr | (|prdata));
always @(posedge clk or posedge reset)
  if (reset)          {pslverr, prdata} <= #1 33'b0;
  else if (rdresp_en) {pslverr, prdata} <= #1 rdresp_nxt;
```

Khi `rdresp_en = 0`, có hai trường hợp. Hoặc `pclken = 0`, lúc đó bản gốc cũng giữ giá trị. Hoặc `pclken = 1`, không có truy cập và cả hai thanh ghi đang bằng 0, lúc đó bản gốc nạp 0, tức là giữ nguyên. Vậy hai bản tương đương.

### D4. `dma_axi64_core0_ch_reg.v`: `prdata`/`pslverr` của khối thanh ghi kênh

Biến đổi giống hệt D3, áp dụng cho khối thanh ghi cấu hình kênh (khối dùng clock `pclk`). Code mẫu như D3.

### D5. `dma_axi64_core0_ch_reg.v`: 10 cờ trạng thái kênh gom thành `chst`

Bản gốc có 8 khối `always` riêng cho `ch_enable`, `ch_in_prog`, `rd_ch_in_prog`, `wr_ch_in_prog`, `load_in_prog_reg`, `load_req_in_prog_reg`, `ch_update` và `simple_mem`, cộng thêm 2 `prgen_delay #(1)` là `delay_ch_update` và `delay_max_size_update`. Trong synthesis có 3 vấn đề:
- Mỗi cờ chỉ 1 bit và có enable riêng, nên trượt điều kiện độ rộng (width condition).
- `ch_update` viết `else if (clken) ch_update <= 0`. Vì `clken` được nối `1'b1` ở `dma_axi64_core0_top.v`, DC lan truyền hằng qua ranh giới module và enable rút gọn thành 1.
- Hai `prgen_delay` không có enable.

Bản mới giữ nguyên từng luật dưới dạng `*_nxt` và ghép cả 10 bit vào một thanh ghi load-on-change.

```verilog
// Gốc (trích)
always @(posedge clk or posedge reset)
  if (reset)               ch_update <= #1 1'b0;
  else if (ch_update_pre)  ch_update <= #1 1'b1;
  else if (clken)          ch_update <= #1 1'b0;      // clken == 1'b1 → enable = 1
prgen_delay #(1) delay_ch_update (.clk(clk), .reset(reset), .din(ch_update), .dout(ch_update_d));
always @(posedge clk or posedge reset)
  if (reset)               ch_enable <= #1 1'b1;
  else if (wr_ch_enable)   ch_enable <= #1 pwdata[0];  // 1 bit, enable riêng

// Low-power (trích)
assign ch_update_nxt = ch_update_pre ? 1'b1 : clken ? 1'b0 : ch_update;
assign ch_enable_nxt = wr_ch_enable ? pwdata[0] : ch_enable;
...
assign chst_q   = {ch_enable, ch_in_prog, ..., ch_update, ch_update_d_reg, simple_mem, burst_max_size_update_reg};
assign chst_nxt = {ch_enable_nxt, ch_in_prog_nxt, ..., ch_update_nxt, ch_update, simple_mem_nxt, burst_max_size_update_pre};
assign chst_en  = |(chst_nxt ^ chst_q);
always @(posedge clk or posedge reset)
  if (reset)        {ch_enable, ..., burst_max_size_update_reg} <= #1 10'b10_0000_0000; // ch_enable reset = 1
  else if (chst_en) {ch_enable, ..., burst_max_size_update_reg} <= #1 chst_nxt;
```

Giá trị reset của từng bit được giữ nguyên: `ch_enable = 1`, các bit còn lại bằng 0, đúng với reset của thanh ghi CH_ENABLE trong spec.

### D6. `dma_axi64_core0_channels_apb_mux.v`: `paddr_sel_d`

Bản gốc nhả `paddr_sel_d` về 0 ở mọi chu kỳ `~psel & pclken`. Bản mới chỉ nhả khi giá trị đang khác 0.

```verilog
// Gốc
else if (psel & (~penable)) paddr_sel_d <= #1 paddr_sel;
else if ((~psel) & pclken)  paddr_sel_d <= #1 3'b000;

// Low-power
assign paddr_sel_d_en = (psel & (~penable)) | ((~psel) & pclken & (|paddr_sel_d));
else if (paddr_sel_d_en)    paddr_sel_d <= #1 psel ? paddr_sel : 3'b000;
```

### D7. `prgen_rawstat.v`: `rawstat` (INT_RAWSTAT)

Bản gốc tính lại `(rawstat | int_bus | write_bus) & ~clear_bus` ở mọi chu kỳ, nên không có enable. Bản mới chỉ nạp khi có ngắt, có ghi hoặc có xoá.

```verilog
// Gốc
else rawstat <= #1 (rawstat | int_bus | write_bus) & (~clear_bus);

// Low-power
assign rawstat_en = (|int_bus) | (|write_bus) | (|clear_bus);
else if (rawstat_en) rawstat <= #1 (rawstat | int_bus | write_bus) & (~clear_bus);
```

Khi `rawstat_en = 0`, cả ba bus đều bằng 0 và biểu thức rút về `rawstat`, nên hai bản tương đương.

### D8. `dma_axi64_core0_wdt.v`: bộ đếm watchdog

Bộ đếm 11 bit (2048 chu kỳ theo spec §4.15). Bản gốc nạp lại toàn bit 1 ở mọi chu kỳ `advance | idle`, kể cả khi bộ đếm đã đầy bit 1 sẵn. Bản mới bỏ những lần nạp vô ích đó.

```verilog
// Gốc
else if (advance | idle) counter <= #1 {`WDT_BITS{1'b1}};
else                     counter <= #1 counter - 1'b1;

// Low-power
assign counter_en = (~(advance | idle)) | (counter != {`WDT_BITS{1'b1}});
else if (counter_en)     counter <= #1 (advance | idle) ? {`WDT_BITS{1'b1}} : counter - 1'b1;
```

### D9. `dma_axi64_core0_ch_remain.v`: thanh ghi xung và bộ tích luỹ

Có hai dạng:
- **Thanh ghi xung:** `rd_burst_size_valid` và `wr_burst_size_valid` có nhánh `else <= 0`, nên được nạp ở mọi chu kỳ.
- **Bộ tích luỹ:** `rd_gap_reg` và `wr_fullness_reg` có nhánh `else q <= q - a + b`. Phần "giữ giá trị" nằm ẩn trong phép toán (khi `a = b = 0`), nên DC không thấy enable.

```verilog
// Gốc
else if (rd_burst_qual) rd_burst_size_valid <= #1 rd_burst_size;
else                    rd_burst_size_valid <= #1 8'b0;
...
else if (ch_update)     rd_gap_reg <= #1 INIT;
else                    rd_gap_reg <= #1 rd_gap_reg - rd_burst_size_valid + wr_transfer_size_valid;

// Low-power
assign rd_burst_size_valid_en = rd_burst_qual | (|rd_burst_size_valid);
else if (rd_burst_size_valid_en) rd_burst_size_valid <= #1 rd_burst_qual ? rd_burst_size : 8'b0;
...
assign rd_gap_en = ch_update | (|rd_burst_size_valid) | (|wr_transfer_size_valid);
else if (ch_update)     rd_gap_reg <= #1 INIT;
else if (rd_gap_en)     rd_gap_reg <= #1 rd_gap_reg - rd_burst_size_valid + wr_transfer_size_valid;
```

`wr_burst_size_valid` và `wr_fullness_reg` được viết lại theo cùng cách.

### D10. `prgen_min3.v`: thanh ghi pipeline của bộ min

Bản gốc nạp `min_ab` và `min_c` ở mọi chu kỳ. Bản mới chỉ nạp khi một trong hai đầu vào khác giá trị đang lưu.

```verilog
// Gốc
else begin min_ab <= #1 min_ab_pre; min_c <= #1 c; end

// Low-power
assign min_en = (min_ab_pre != min_ab) | (c != min_c);
else if (min_en) begin min_ab <= #1 min_ab_pre; min_c <= #1 c; end
```

### D11. `dma_axi64_core0_ctrl.v`: FSM điều khiển và `joint_ctrl_reg`

Đây là FSM hai process: `ps <= ns` ở mọi chu kỳ. `joint_ctrl_reg` chỉ có 1 bit với enable riêng là `finish | ch_go`. Bản mới gom cả hai vào một thanh ghi 4 bit.

```verilog
// Gốc
always @(posedge clk or posedge reset)
  if (reset) ps <= #1 IDLE; else ps <= #1 ns;
always @(posedge clk or posedge reset)
  if (reset) joint_ctrl_reg <= #1 1'b0;
  else if (finish) joint_ctrl_reg <= #1 1'b0;
  else if (ch_go)  joint_ctrl_reg <= #1 joint_req;

// Low-power
assign joint_ctrl_nxt = finish ? 1'b0 : ch_go ? joint_req : joint_ctrl_reg;
assign ctrl_en        = (ns != ps) | finish | ch_go;
always @(posedge clk or posedge reset)
  if (reset)        {ps, joint_ctrl_reg} <= #1 {IDLE, 1'b0};
  else if (ctrl_en) {ps, joint_ctrl_reg} <= #1 {ns, joint_ctrl_nxt};
```

### D12. `dma_axi64_core0_ch_calc_joint.v`: FSM joint và `joint_ready_out`

Cùng dạng với D11. Enable ở đây là so sánh trên cả hai trường.

```verilog
// Gốc
else if (joint_update) ps <= #1 IDLE;
else                   ps <= #1 ns;
...
else if ((page_cross|ch_end_flush|joint_flush|joint_wait) & (~ch_end)) joint_ready_out <= #1 1'b0;
else if ((~ch_end) & (~wr_cmd_pending))                                joint_ready_out <= #1 joint_ready_out_pre;

// Low-power
assign ps_nxt  = joint_update ? IDLE : ns;
assign jfsm_en = (ps_nxt != ps) | (joint_ready_out_nxt != joint_ready_out);
else if (jfsm_en) {ps, joint_ready_out} <= #1 {ps_nxt, joint_ready_out_nxt};
```

### D13. `dma_axi64_core0_ch_calc_size.v`: nhóm burst 13 bit

Nhóm gồm:
- `burst_ready` và `burst_size`: được nạp ở mọi chu kỳ vì luôn có nhánh `else`.
- `joint_burst_req_reg` (2 bit) và `joint_line_req_reg` (1 bit): bị xoá ở mọi chu kỳ khi đang FLUSH.
- delay `fifo_not_ready`.

Tất cả gom thành vector `bsz` 13 bit.

```verilog
// Gốc (trích)
else if (load_req_in_prog) burst_size <= #1 CMD_SIZE;
else if (|joint_burst_req) burst_size <= #1 joint_burst_req_size;
else if (joint_line_req & (~joint_buffer_small)) burst_size <= #1 joint_line_req_size;
else                       burst_size <= #1 burst_size_pre2;
prgen_delay #(1) delay_fifo_not_ready (.din(fifo_not_ready_pre), .dout(fifo_not_ready), ...);

// Low-power (trích)
assign burst_size_nxt = load_req_in_prog ? CMD_SIZE : (|joint_burst_req) ? joint_burst_req_size :
                        (joint_line_req & ~joint_buffer_small) ? joint_line_req_size : burst_size_pre2;
assign bsz_q   = {burst_ready,     burst_size,     joint_burst_req_reg, joint_line_req_reg, fifo_not_ready_reg};
assign bsz_nxt = {burst_ready_nxt, burst_size_nxt, joint_burst_req_nxt, joint_line_req_nxt, fifo_not_ready_pre};
assign bsz_en  = |(bsz_nxt ^ bsz_q);
else if (bsz_en) {burst_ready, burst_size, joint_burst_req_reg, joint_line_req_reg, fifo_not_ready_reg} <= #1 bsz_nxt;
```

Biểu thức `joint_burst_req_reg & burst_start` (2 bit AND 1 bit, `burst_start` được mở rộng bằng 0) được giữ nguyên như bản gốc.

### D14. `dma_axi64_core0_ch_fifo_ptr.v`: cờ FIFO

Ba thanh ghi gom lại:
- `fifo_wr_ready`: 1 bit, enable `joint_in_prog | (|wr_next_size)`.
- `fifo_overflow` và `fifo_underflow`: 2 bit, dùng chung enable `ch_update | (~ovf & ~unf)`, gần như luôn bằng 1.

`delay_joint_in_prog` và `joint_delay_reg` được cố ý để nguyên. Chúng không có tải, nên DC xoá được. Nếu đưa vào nhóm, chúng sẽ trở thành đầu vào của enable và không xoá được nữa.

```verilog
// Gốc
else if (ch_update) begin fifo_overflow <= 0; fifo_underflow <= 0; end
else if ((!fifo_overflow) & (!fifo_underflow)) begin fifo_overflow <= fifo_overflow_pre; fifo_underflow <= fifo_underflow_pre; end

// Low-power
assign fflg_nxt = {fifo_wr_ready_nxt, fifo_overflow_nxt, fifo_underflow_nxt};
assign fflg_en  = |(fflg_nxt ^ {fifo_wr_ready, fifo_overflow, fifo_underflow});
else if (fflg_en) {fifo_wr_ready, fifo_overflow, fifo_underflow} <= #1 fflg_nxt;
```

### D15. `dma_axi64_core0_ch.v`: 5 cờ joint gom thành `jflg`

Bản gốc có 5 cờ:
- `rd_joint_not_in_prog` và `rd_joint_in_prog` dùng cùng một enable (2 bit).
- `wr_joint_not_in_prog` và `wr_joint_in_prog` dùng cùng một enable (2 bit).
- `joint_cross_reg` đứng riêng (1 bit).

Không nhóm nào đạt 3 bit, nên không cái nào được gate.

```verilog
// Gốc (trích)
else if (ch_update)                     rd_joint_in_prog <= #1 1'b0;
else if (rd_burst_start)                rd_joint_in_prog <= #1 joint_req;
else if (rd_outs_empty & rd_clr_outs_d) rd_joint_in_prog <= #1 1'b0;

// Low-power (trích)
assign rd_joint_in_prog_nxt = ch_update ? 1'b0 : rd_burst_start ? joint_req :
                              (rd_outs_empty & rd_clr_outs_d) ? 1'b0 : rd_joint_in_prog;
assign jflg_en = |(jflg_nxt ^ jflg_q);
else if (jflg_en) {rd_joint_not_in_prog, wr_joint_not_in_prog, rd_joint_in_prog, wr_joint_in_prog, joint_cross_reg} <= #1 jflg_nxt;
```

### D16. `dma_axi64_core0_ch.v`: 5 `prgen_delay` gom thành `ch_dly`

Các delay `delay_rd_clr_outs`, `delay_wr_clr_outs`, `delay_rd_clr`, `delay_wr_clr` và `delay_idle` được ghép thành một thanh ghi 5 bit. Lưu ý: đầu ra `idle` của DMA (pin `idle`, thanh ghi IDLE) giờ lấy từ một flop có clock bị gate. Giá trị trong từng chu kỳ không đổi.

```verilog
// Gốc
prgen_delay #(1) delay_rd_clr_outs (.clk(clk), .reset(reset), .din(rd_clr_outs_d_pre), .dout(rd_clr_outs_d));
...
prgen_delay #(1) delay_idle        (.clk(clk), .reset(reset), .din(idle_pre),          .dout(idle));

// Low-power
assign ch_dly_nxt = {idle_pre, wr_clr, rd_clr, wr_clr_outs_d_pre, rd_clr_outs_d_pre};
assign ch_dly_en  = |(ch_dly_nxt ^ ch_dly_q);
else if (ch_dly_en) ch_dly_q <= #1 ch_dly_nxt;
assign rd_clr_outs_d = ch_dly_q[0]; ... assign idle = ch_dly_q[4];
```

### D17. `dma_axi64_core0_ch_rd_slicer.v`: delay đọc FIFO và `rd_align`

Bốn `prgen_delay` (#1, #2, #1, #1, tổng 5 flop) được ghép thành `rdly_q[4:0]`. Ánh xạ bit như sau:
- `[2]` lấy từ `fifo_rd`, `[3]` lấy từ `[2]`, và `slice_rd_valid` là `[4]`.
- `[0]` lấy từ `slice_rd_pre`, và `slice_rd_d` là `[1]`.

Ngoài ra, `rd_align_valid` và `rd_align_d` (3+3 bit, nạp ở mọi chu kỳ) được thêm enable so sánh.

```verilog
// Gốc
prgen_delay #(1) delay_fifo_rd0      (.din(fifo_rd),      .dout(fifo_rd_d), ...);
prgen_delay #(2) delay_fifo_rd_valid (.din(fifo_rd_d),    .dout(slice_rd_valid), ...);
...
else begin rd_align_valid <= #1 rd_align_valid_pre; rd_align_d <= #1 rd_align_valid; end

// Low-power
assign rdly_nxt = {rdly_q[3], rdly_q[2], fifo_rd, rdly_q[0], slice_rd_pre};
assign rdly_en  = |(rdly_nxt ^ rdly_q);
assign rd_align_en = (rd_align_valid_pre != rd_align_valid) | (rd_align_valid != rd_align_d);
else if (rd_align_en) begin rd_align_valid <= #1 rd_align_valid_pre; rd_align_d <= #1 rd_align_valid; end
```

### D18–D21, D23: gom các `prgen_delay` trong `ch_calc`, `axim_cmd`, `axim_resp`, `axim_wdata`, `prgen_joint_stall`

Tất cả dùng một mẫu: N instance `prgen_delay #(1/2)` chạy tự do được thay bằng một vector N bit với `en = |(nxt ^ q)`.

| File | Vector | Thay cho các instance |
|---|---|---|
| `dma_axi64_core0_ch_calc.v` | `upd_dly_q[2:0]` | `delay_calc0/1/2` (chuỗi `ch_update`) |
| `dma_axi64_core0_axim_cmd.v` | `cmd_dly_q[2:0]` | `delay_high_addr`, `delay_cross_start`, `delay_cmd_line` |
| `dma_axi64_core0_axim_resp.v` | `resp_dly_q[3:0]` | `delay_clr`, `delay_clr_last`, `delay_slverr`, `delay_decerr` |
| `dma_axi64_core0_axim_wdata.v` | `wdat_dly_q[2:0]` | `delay_pending`, `delay_wr_transfer`, `delay_stall` |
| `prgen_joint_stall.v` | `jst_dly_q[2:0]` | `delay_joint_fifo_rd` (#2), `delay_joint_not_ready` |

Trong `axim_wdata`, hai delay `delay_cmd_pop` và `delay_clr_line` được cố ý giữ là `prgen_delay`, vì đầu ra của chúng không có tải. Trong `axim_cmd`, `delay_cmd_line` vốn không có tải nhưng vẫn được đưa vào nhóm cho đủ 3 bit. Hệ quả là DC không còn xoá được flop này (+1 flop mỗi instance của `axim_cmd`).

```verilog
// Gốc (axim_cmd)
prgen_delay #(1) delay_high_addr   (.clk(clk), .reset(reset), .din(high_addr_pre), .dout(high_addr));
prgen_delay #(1) delay_cross_start (.clk(clk), .reset(reset), .din(cross_start),   .dout(cross_start_d));
prgen_delay #(1) delay_cmd_line    (.clk(clk), .reset(reset), .din(cmd_line_pre),  .dout(cmd_line));

// Low-power (axim_cmd)
assign cmd_dly_nxt = {cmd_line_pre, cross_start, high_addr_pre};
assign cmd_dly_en  = |(cmd_dly_nxt ^ cmd_dly_q);
always @(posedge clk or posedge reset)
  if (reset)           cmd_dly_q <= #1 3'b0;
  else if (cmd_dly_en) cmd_dly_q <= #1 cmd_dly_nxt;
assign high_addr = cmd_dly_q[0]; assign cross_start_d = cmd_dly_q[1]; assign cmd_line = cmd_dly_q[2];
```

### D22. `dma_axi64_core0_axim_wr.v`: `{BVALID_d, BRESP_d}`

Bản gốc có `delay_bvalid` chạy tự do và `BRESP_d` 2 bit (enable `BVALID`, dưới ngưỡng độ rộng). Bản mới ghép chúng thành một nhóm 3 bit.

```verilog
// Gốc
prgen_delay #(1) delay_bvalid(.clk(clk), .reset(reset), .din(BVALID), .dout(BVALID_d));
else if (BVALID) BRESP_d <= #1 BRESP;

// Low-power
assign bresp_nxt = {BVALID, (BVALID ? BRESP : BRESP_d)};
assign bresp_en  = |(bresp_nxt ^ {BVALID_d_reg, BRESP_d});
else if (bresp_en) {BVALID_d_reg, BRESP_d} <= #1 bresp_nxt;
```

Lưu ý timing: enable của nhóm này đi thẳng từ port AXI (`BVALID`, `BRESP`) qua XOR và OR tới chân EN của ICG.

### D24. `rtl.f` và `filelist.txt`

Thứ tự file giống nhau. `rtl.f` thêm một dòng chú thích và `+incdir+.`.

### D25. Các khối SVA chỉ dùng cho verification

Bản mới có các assertion `a_cg_rdresp` (×2), `a_cg_paddr_sel_d`, `a_cg_rawstat`, `a_cg_wdt_counter`, `a_cg_ctrl`, `a_cg_rd/wr_burst_size_valid`, `a_cg_rd_gap` và `a_cg_wr_fullness`, tất cả bọc trong `` `ifndef SYNTHESIS ``. Mỗi assertion kiểm tra: khi enable bằng 0, luật gốc cũng sẽ giữ nguyên giá trị.

```verilog
`ifndef SYNTHESIS
   a_cg_rawstat: assert property (@(posedge clk) disable iff (reset !== 1'b0)
                    (!rawstat_en) |-> (((rawstat | int_bus | write_bus) & (~clear_bus)) == rawstat));
`endif
```

- HDL Compiler của DC tự định nghĩa macro `SYNTHESIS`, nên phần này không đi vào synthesis.
- Khi mô phỏng, các file `.v` này cần được biên dịch ở chế độ SystemVerilog (ví dụ `vlog -sv`) hoặc với `+define+SYNTHESIS`.

---

## 3. Tương đương chức năng (lập luận tĩnh)

| Kiểu biến đổi | Lập luận | Cần bất biến trạng thái? |
|---|---|---|
| Load-on-change `en = \|(nxt ^ q)` (D5, D10–D23) | `en ? nxt : q` luôn bằng `nxt`, vì khi `en = 0` thì `nxt == q`. `nxt` chính là luật gốc, giữ đủ thứ tự ưu tiên. | Không |
| Exact event enable (D3, D4, D6–D9) | Kiểm tra từng trường hợp `en = 0`: luật gốc hoặc rơi vào nhánh giữ, hoặc nạp đúng giá trị đang lưu (0 khi đang là 0, toàn 1 khi đang toàn 1, `q - 0 + 0`). | Không |
| Gom delay (D16–D23) | Mỗi bit của vector được nạp đúng `din` của tầng delay cũ, và thứ tự tầng được giữ nguyên (kiểm tra từng ánh xạ bit ở trên). | Không |
| Bỏ MSB (D2) | Bit bị bỏ không có tải. | Không |

Vì phương trình trạng thái kế tiếp của từng flop bằng nhau **về mặt tổ hợp**, có thể chứng minh tương đương RTL-vs-RTL bằng Formality theo kiểu so khớp thanh ghi. Với các thanh ghi bị đổi tên do gom nhóm (ví dụ `delay_high_addr/shift_reg_reg[0]` thành `cmd_dly_q_reg[0]`), cần khai báo thêm bảng ánh xạ tên thủ công (`set_user_match`). Không cần kiểm tra tuần tự (sequential equivalence).

Quan sát thêm:
- **Lưu ý:** phép so sánh trong assertion `a_cg_rd_gap`/`a_cg_wr_fullness` dùng mặt nạ `7'h7f`, đúng với độ rộng 7 bit (`[5+1:0]`) của thanh ghi.
- Spec §4.16 mô tả clock gating là "optional feature". Bit `USER_DEF_CLKGATE[8]` vẫn là 0 ở cả hai bản. Điều này nhất quán, vì bản mới không thêm clock gate kiến trúc nào, chỉ đổi enable để tool tự chèn ICG.

---

## 4. Cấu trúc clock gating của hai thiết kế khi synthesis bằng DC/Power Compiler

### 4.1 Lớp kiến trúc theo spec, và việc nó không tồn tại trong RTL

Spec §4.16 (PR200) mô tả ba loại clock gate chức năng:
1. Clock của mỗi core dừng khi tất cả kênh của core đã kết thúc.
2. Clock của khối thanh ghi chung dừng khi không truy cập.
3. Clock của khối thanh ghi mỗi kênh dừng khi không truy cập.

Bản build OpenCores (cả bản gốc lẫn bản low-power) chỉ giữ lại **chỗ đặt** các gate này. Bản thân gate thì không có:

```
clk (port) ─┬─ dma_axi64_apb_mux                      : clk
            ├─ dma_axi64_reg (thanh ghi chung)        : clk          ← vị trí gate (2), không có
            ├─ delay_pslverr1                         : clk
            └─ dma_axi64_core0_top   (clken = 1'b1)
                 └─ dma_axi64_core0
                      ├─ gclk = clk  ──┬─ wdt, arbiter_rd/wr, ctrl_rd/wr   ← vị trí gate (1), "assign gclk = clk"
                      │                └─ axim_rd, axim_wr
                      └─ clk ─ dma_axi64_core0_channels
                                 └─ dma_axi64_core0_ch (1 kênh)
                                      ├─ pclk (= clk) ─ ch_reg               ← vị trí gate (3), pclk nối với clk
                                      ├─ gclk = clk ── calc_rd/wr, offsets_rd/wr, outs_rd/wr, remain, periph_mux_rd/wr
                                      │                 (clk_en tồn tại, nhưng chỉ dùng để tạo idle)
                                      └─ clk ──────── fifo_ctrl (ch_fifo, rd/wr_slicer, fifo_ptr)
```

**Code gốc không có ICG nào được viết sẵn.** Không có cell ICG được instantiate, không có mạch latch + AND tự viết, không có `negedge`. Những gì còn lại chỉ là khung chờ của IP PR200 đầy đủ, và giống hệt nhau ở cả hai bản:

| Vị trí | Code | Ý nghĩa |
|---|---|---|
| `dma_axi64_core0.v` | `wire clk_en; wire gclk;`, `assign gclk = clk;` | Chỗ đặt gate theo core. `clk_en` chỉ được khai báo, **không có driver** (trong VCD là X/Z suốt mô phỏng). |
| `dma_axi64_core0_ch.v` | `assign clk_en = ch_active \| ch_update \| ~outs_empty \| ~rd_wait_ready \| ~wr_wait_ready;`, `assign gclk = clk;` | Chỗ đặt gate theo kênh. `clk_en` có được tính, nhưng chỉ dùng để tạo `idle_pre = !clk_en`. |
| `dma_axi64_core0_top.v`, `dma_axi64_core0_ch.v` | `.pclk(clk)`; `ch_reg` dùng `.clk(pclk)` | Chỗ đặt gate cho khối thanh ghi kênh |
| `dma_axi64_reg.v` | `assign user_def_clkgate = 0;` (USER_DEF_STATUS[8]) | Theo spec, bit này bằng 1 khi "design contains functional clock gates" |
| top → `ch` | port `scan_en` | Được đưa xuống tới `ch` nhưng không dùng. Port này thường để nối vào chân test enable của ICG |

Có thể đoán rằng trong PR200 đầy đủ (khi bật tuỳ chọn Clock gating ở spec §4.16), mỗi dòng `assign gclk = clk;` là chỗ đặt ICG, kiểu `gclk = ICG(clk, en = clk_en, te = scan_en)`. Đây chỉ là suy luận từ tên tín hiệu và spec, vì code đó không có trong repo.

Đối với DC, `gclk` và `pclk` chỉ là những net nối thẳng vào `clk`. Không có cell nào để `power_cg_auto_identify` nhận diện. **Vì vậy, cây clock gating sau synthesis của cả hai bản đều được dựng hoàn toàn từ các ICG mà Power Compiler suy ra từ enable của thanh ghi.** Hình dạng cây phụ thuộc vào cách viết enable trong RTL và vào các tuỳ chọn của `set_clock_gating_style`.

### 4.2 Luật DC/PC dùng để dựng cây (tóm tắt từ hai User Guide)

1. **Suy luận thanh ghi (HDL Compiler):** mỗi flop trở thành một SEQGEN với các chân `clocked_on`, `next_state`, `synch_enable`, `clear`, `preset`.
   - `if (reset) … else if (en) q <= d;` cho `synch_enable = en`.
   - Một chuỗi `else if` không có `else` cuối cho `synch_enable` = OR của các điều kiện, và `next_state` = mux ưu tiên.
   - Có `else` cuối (nạp mọi chu kỳ) thì `synch_enable = 1`.
2. **Điều kiện gate (PC, `compile_ultra -gate_clock` / `insert_clock_gating`):**
   - **Enable condition:** nếu enable là hằng 1, rút gọn được về 1, hoặc là hằng 0, thanh ghi không được gate.
   - **Setup condition:** chỉ áp dụng cho kiểu gating không có latch.
   - **Width condition:** một nhóm thanh ghi có enable *tương đương* phải có ít nhất `-minimum_bitwidth` bit (mặc định 3).

   PC gom nhóm theo **hàm Boolean của enable**, không theo tên net. Ngoài chân `synch_enable`, PC còn trích được enable từ vòng phản hồi mux tường minh (Q quay lại D qua mux), nhờ `power_cg_ext_feedback_loop`, mặc định là true.
3. **Vị trí ICG:** mặc định ICG được đặt **trong cùng design (module) với bank thanh ghi**, tên `clk_gate_<reg>`. Với `max_fanout` mặc định là vô hạn, mỗi nhóm enable có đúng một ICG.
4. **Nhiều tầng (multistage, `-num_stages N`, mặc định 1):** PC tách **thừa số AND chung** của enable các ICG lá thành một ICG tầng trên. Stage 1 là tầng sát thanh ghi. Enable dạng OR (`A | B`) không tách được: PC guide (Figure 20) nói rõ không thể loại một tín hiệu khỏi enable dạng OR.
5. **Xuyên phân cấp (`compile_clock_gating_through_hierarchy true`):** PC tìm enable chung giữa các module khác nhau và có thể thêm port mới. Việc này phụ thuộc vào boundary optimization.
6. **Enhanced register-based clock gating** (mặc định với `insert_clock_gating`): PC tách enable chung EN của nhiều bank nhỏ hơn ngưỡng, khi tổng số bit ≥ 2 × minimum_bitwidth (mặc định 6). Điều kiện là EN phải là thừa số AND chung.
7. **Lan truyền hằng:** `compile_ultra` bật boundary optimization, nên một hằng nối ở module cha (ví dụ `clken = 1'b1`) sẽ đi vào enable của module con và rút gọn enable đó.

### 4.3 Suy luận cây clock gating của **bản gốc**

**Tầng 1 (ICG lá): những gì được gate.** Đây là các thanh ghi được viết dạng `if/else if` không có `else` cuối:

| Khối | Enable mà DC suy ra | Ghi chú |
|---|---|---|
| Thanh ghi cấu hình kênh (`ch_reg`: CMD_LINE0..3, STATIC_LINE0..4, INT_ENABLE …) | `gpwrite & (gpaddr == X)`; riêng CMD_LINE dùng `wr_cmd_lineN \| load_wrN` | Một ICG cho mỗi thanh ghi rộng (12–32 bit) |
| Thanh ghi chung (`dma_axi64_reg`: PERIPH_RX/TX 31 bit; `dma_axi64_reg_core0`: `joint_mode` 1 bit) | PERIPH: `wr_periph_x \| (\|periph_x_clr)` (dạng OR); `joint_mode`: `wr_joint` | PERIPH được gate; `joint_mode` trượt width. Bản build này không có thanh ghi PRIO/CLKDIV thật |
| `prdata + pslverr` (cả `dma_axi64_reg` và `ch_reg`) | `pclken`, cho **cả 33 bit** vì hai enable tương đương Boolean | Gate được về cấu trúc, nhưng nếu `pclken ≡ 1` trong hệ thống thì ICG luôn mở |
| FIFO dữ liệu kênh (`ch_fifo`, 4 × 64 bit) | `WR & (WR_ADDR == i)` | Một ICG mỗi hàng |
| FIFO của AXI master (`data_fifo`, `cmd_fifo`, `cmd_data_fifo`, resp FIFO) | `fifo_push & (ptr_in == i)`; `dout` dùng `reg_push \| reg_pop \| fifo_pop` | Một ICG mỗi entry, cộng một ICG cho thanh ghi đầu ra |
| Con trỏ, địa chỉ, bộ đếm (`offsets`, `outs`, `timeout`, `axim_*cmd`, slicer, `fifo_ptr` …) | sự kiện burst, transfer, handshake | Phần lớn 4–77 bit |

**Những gì không được gate:**

| Nguyên nhân (mẫu code) | Ví dụ trong bản gốc | Kết quả của PC |
|---|---|---|
| Không có enable: `q <= d` ở mọi chu kỳ | 39 instance `prgen_delay` (49 khi elaborate) | enable = 1, không gate |
| FSM hai process: `ps <= ns` | `ctrl_rd/wr.ps`, `ch_calc_joint.ps` | enable = 1. Phần giữ nằm trong khối `always @*`, đi qua bộ giải mã trạng thái chứ không phải mux Q→D đơn giản, nên `power_cg_ext_feedback_loop` thực tế không trích được |
| Thanh ghi xung `else q <= 0` | `rd/wr_burst_size_valid` | enable = 1 |
| Bộ tích luỹ `q <= q - a + b` | `rd_gap_reg`, `wr_fullness_reg` | enable = 1, vì phần giữ ẩn trong phép toán |
| Pipeline nạp mọi chu kỳ | `prgen_min3.min_ab/min_c`, `rd_align_valid/d`, `burst_size`, `burst_ready`, `rawstat` | enable = 1 |
| Enable rút gọn về 1 do hằng | `ch_update` (`else if (clken)`, `clken = 1'b1` qua port) | enable = 1 sau khi lan truyền hằng |
| Nạp lại vô ích | `wdt.counter` (`advance \| idle` thì nạp toàn 1, ngược lại giảm) | enable = 1 |
| Trượt width (1–2 bit, enable riêng, dạng OR set/clear) | `ch_enable`, `ch_in_prog`, `rd/wr_ch_in_prog`, `load_*_in_prog`, `simple_mem`, các cờ joint, `fifo_overflow/underflow`, `fifo_wr_ready`, `BRESP_d`, `joint_ctrl_reg` … | không gate, ánh xạ thành flop có mux phản hồi hoặc flop có chân enable |

Audit Yosys để tham khảo quy mô: khoảng 216 bit "always enabled" và 64 bit trượt width trên tổng 2314 bit. Số liệu của DC sẽ khác một chút. Ví dụ Yosys tách `pslverr` khỏi `prdata` vì enable nằm trên hai net khác nhau, còn PC gom cả 33 bit vì hai enable tương đương Boolean.

**Tầng 2 trở lên (nếu đặt `-num_stages ≥ 2`).** Các thừa số AND chung mà PC có thể tách:

| Thừa số chung | ICG lá bên dưới | Phạm vi |
|---|---|---|
| `gpwrite` (= `psel & ~penable & pwrite`) | 5 ICG: `wr_static_line0/1/2/4`, `wr_int_enable` trong `ch_reg` | Cùng module, tách được. Về hiệu quả, đây chính là gate (3) "khối thanh ghi kênh" của spec, nhưng chỉ cho đường ghi |
| `gpwrite` trong `dma_axi64_reg` | (không có) | PERIPH_RX/TX có enable dạng OR với `clr`; `joint_mode` chỉ 1 bit. Không có ứng viên tầng 2 |
| `fifo_push` (mỗi `prgen_fifo`) hoặc `WR` (`ch_fifo`) | các entry của từng FIFO: `resp_fifo` ×2 (3 entry), `cmd_fifo` (3), `cmd_data_fifo` (3), `data_fifo` (6), `ch_fifo` (4 hàng) | Cùng module. Một ICG tầng 2 cho mỗi FIFO. Con trỏ `ptr_in` (enable đúng bằng `fifo_push`) có thể treo thẳng dưới ICG tầng 2 |
| CMD_LINE: `wr_cmd_lineN \| load_wrN` | (không có) | Enable dạng OR, không tách được |

Hình dạng dự đoán của cây trong bản gốc:

```
clk ──┬── [ICG gpwrite]──┬── [ICG addr==STATIC_LINE0] ── static_line0_reg[*]       (ch_reg)
      │   (stage 2)      ├── [ICG addr==STATIC_LINE1] ── ...
      │                  └── ...
      ├── [ICG wr_cmd_line0|load_wr0] ── cmd_line0_reg[*]                          (stage 1, trực tiếp trên clk)
      ├── [ICG pclken] ── {pslverr, prdata}[32:0]                                  (stage 1)
      ├── [ICG fifo_push]──┬── [ICG ptr_in==0] ── fifo[0][*]                       (mỗi prgen_fifo)
      │                    └── ...
      ├── [ICG WR]─────────┬── [ICG WR_ADDR==0] ── Mem[0][63:0]                     (ch_fifo)
      │                    └── ...
      ├── [ICG …] ── offsets / outs / timeout / axim cmd …                         (stage 1)
      └── (không ICG) ── ~200+ flop chạy tự do: các prgen_delay, FSM ps, burst_size,
                         rd_gap, wdt.counter, rawstat, min3, ch_update, các cờ 1–2 bit
```

Có hai đặc điểm quan trọng. Thứ nhất, **cây nông**: tầng 2 chỉ xuất hiện ở đường ghi APB và ở FIFO. Thứ hai, có **một lượng lớn flop gắn thẳng vào clock gốc**, mà nhóm này lại gồm phần lớn các flop của đường điều khiển burst, vốn hoạt động liên tục khi có transfer.

### 4.4 Suy luận cây clock gating của **bản low-power**

Các ICG ở mục 4.3 vẫn còn nguyên, vì những thanh ghi đó không bị sửa. Bản mới thêm các ICG lá sau (enable lấy từ RTL):

| ICG mới (tên DC dự kiến) | Module | Bit | Enable | Dạng enable |
|---|---|---:|---|---|
| `clk_gate_prdata_reg` | `dma_axi64_reg`, `ch_reg` | 33 | `pclken & (gpread\|gpwrite\|pslverr\|(\|prdata))` | AND(pclken, OR) |
| `clk_gate_ch_enable_reg` | `ch_reg` | 10 | `\|(chst_nxt ^ chst_q)` | OR của XOR |
| `clk_gate_rawstat_reg` | `prgen_rawstat` | SIZE | `\|int_bus \| \|write_bus \| \|clear_bus` | OR |
| `clk_gate_counter_reg` | `wdt` | 11 | `~(advance\|idle) \| (counter != '1)` | OR |
| `clk_gate_rd_burst_size_valid_reg`, `…wr…` | `ch_remain` | 8 + 8 | `qual \| (\|q)` | OR |
| `clk_gate_rd_gap_reg_reg`, `clk_gate_wr_fullness_reg_reg` | `ch_remain` | 7 + 7 | `ch_update \| (\|a) \| (\|b)` | OR |
| `clk_gate_min_ab_reg` | `prgen_min3` (×2) | 2 × WIDTH | `(min_ab_pre != min_ab) \| (c != min_c)` | OR của XOR |
| `clk_gate_ps_reg` | `ctrl_rd/wr` | 4 | `(ns != ps) \| finish \| ch_go` | OR |
| `clk_gate_ps_reg` | `ch_calc_joint` | 4 | so sánh | OR của XOR |
| `clk_gate_burst_ready_reg` | `ch_calc_size` (×2) | 13 | `\|(bsz_nxt ^ bsz_q)` | OR của XOR |
| `clk_gate_fifo_wr_ready_reg` | `ch_fifo_ptr` | 3 | `\|(fflg_nxt ^ fflg_q)` | OR của XOR |
| `clk_gate_rd_joint_not_in_prog_reg` | `ch` | 5 | `\|(jflg_nxt ^ jflg_q)` | OR của XOR |
| `clk_gate_ch_dly_q_reg` | `ch` | 5 | `\|(ch_dly_nxt ^ ch_dly_q)` | OR của XOR |
| `clk_gate_rdly_q_reg`, `clk_gate_rd_align_valid_reg` | `ch_rd_slicer` | 5, 6 | so sánh | OR của XOR |
| `clk_gate_upd_dly_q_reg` | `ch_calc` (×2) | 3 | so sánh | OR của XOR |
| `clk_gate_cmd_dly_q_reg` | `axim_cmd` (×2) | 3 | so sánh | OR của XOR |
| `clk_gate_resp_dly_q_reg` | `axim_resp` (×2) | 4 | so sánh | OR của XOR |
| `clk_gate_wdat_dly_q_reg` | `axim_wdata` | 3 | so sánh | OR của XOR |
| `clk_gate_BVALID_d_reg_reg` | `axim_wr` | 3 | so sánh, có port AXI trong enable | OR của XOR |
| `clk_gate_jst_dly_q_reg` | `prgen_joint_stall` | 3 | so sánh | OR của XOR |
| `clk_gate_paddr_sel_d_reg` | `channels_apb_mux` | 3 | `(psel&~penable) \| (~psel&pclken&\|q)` | OR (đã gate ở bản gốc, nay enable hẹp hơn) |

**Phân loại dạng Boolean của 25 enable mới.** Đây là toàn bộ các dòng `assign *_en` mà bản low-power thêm vào `rtl_power/rtl/`, đếm theo mã nguồn. Một số module có 2 instance (`axim_cmd`, `axim_resp`, `ch_calc`, `ch_calc_size`, `ch_calc_joint`, `prgen_min3`, `ctrl`).

| Dạng | Enable | Số dòng |
|---|---|---:|
| OR của XOR (`\|(nxt ^ q)`, hoặc `a != b \| c != d`) | `cmd_dly_en`, `resp_dly_en`, `wdat_dly_en`, `bresp_en`, `jflg_en`, `ch_dly_en`, `upd_dly_en`, `jfsm_en`, `bsz_en`, `fflg_en`, `rdly_en`, `rd_align_en`, `chst_en`, `jst_dly_en`, `min_en` | 15 |
| OR (set \| clear, sự kiện \| khác 0) | `rd_burst_size_valid_en`, `wr_burst_size_valid_en`, `rd_gap_en`, `wr_fullness_en`, `ctrl_en`, `counter_en`, `rawstat_en`, `paddr_sel_d_en` | 8 |
| AND | `rdresp_en = pclken & (gpread \| gpwrite \| pslverr \| (\|prdata))` (1 trong `ch_reg`, 1 trong `dma_axi64_reg`) | 2 |

Vậy bản low-power **không** viết enable lá theo dạng `common & local`. Các enable dạng `common & local` có trong thiết kế (`gpwrite & addr==X`, `fifo_push & ptr_in==i`, `WR & WR_ADDR==i`) đều là code gốc và không bị sửa.

Hệ quả cho cây clock khi synthesis bằng DC:

1. **Gần như tất cả ICG mới đều là stage 1 gắn thẳng vào `clk`.** Enable của chúng có dạng OR, hoặc OR của XOR, nên không có thừa số AND chung để PC tách lên tầng 2. Kể cả khi đặt `-num_stages 2..5`, phần mới của cây vẫn **rộng và nông**: khoảng 30 nhánh ICG song song dưới gốc.
   - Ngoại lệ duy nhất là `rdresp_en = pclken & (…)`. Về hình thức nó có thừa số AND `pclken`. Nhưng trong mỗi module (`ch_reg`, `dma_axi64_reg`), **ICG của `{pslverr, prdata}` là ICG duy nhất có `pclken` trong enable**. Các ICG khác của module dùng `gpwrite & addr` (không có `pclken`), hoặc dạng OR. Các dòng `pclken` còn lại chỉ nằm trong khối assertion `` `ifndef SYNTHESIS ``.
   - Multistage chỉ có lợi khi một thừa số được **nhiều** ICG lá dùng chung: khi nó bằng 0, một ICG tầng 2 chặn clock cho cả nhóm. Với `pclken`, tầng 2 sẽ chỉ cấp clock cho đúng một ICG lá. Như vậy chỉ tốn thêm một cell mà không tiết kiệm gì, nên PC sẽ giữ một ICG duy nhất với enable đầy đủ `pclken & (...)`:

     ```
     gpwrite (nhiều ICG dùng chung → tách được):        pclken (chỉ 1 ICG dùng → không có lợi):
                       ┌─ ICG(addr==STATIC_LINE0)
     clk ─ ICG(gpwrite)┼─ ICG(addr==STATIC_LINE1)        clk ─ ICG(pclken) ── ICG(acc|nz) ── {pslverr,prdata}
                       └─ ICG(addr==...)
     ```
2. **Các nhánh tầng 2 sẵn có không đổi.** Đó là cây con `gpwrite` của `ch_reg`, và cây con `fifo_push`/`WR` của các FIFO. `dma_axi64_reg` không có cây con `gpwrite` (xem mục 4.3).
   - Có một khác biệt nhỏ: `ch_enable` (enable `gpwrite & addr==CH_ENABLE`) trước đây trượt width. Bây giờ nó nằm trong nhóm `chst` có enable dạng OR, nên thuộc nhánh stage 1 trên gốc chứ không thuộc cây con `gpwrite`.
3. **Xuyên phân cấp không giúp thêm.** Ba chuỗi delay `ch_update` (trong `ch_reg`, `ch_calc_rd` và `ch_calc_wr`) có enable được tính từ các flop *riêng* của từng module. Chúng chỉ tương đương về mặt tuần tự, không tương đương tổ hợp, nên PC không gộp được thành một ICG chung.
4. **Enhanced clock gating hầu như không áp dụng được** cho các flop còn dưới ngưỡng (con trỏ FIFO 2 bit, `rd/wr_cmd_pending`, `rd_stall`, `joint_ctrl` …). Enable của chúng là các điều kiện set/clear dạng OR, không có EN chung kiểu AND.
5. **Phần còn chạy tự do** (theo audit tham khảo, khoảng 9 bit "always" và 37 bit dưới width) gồm:
   - 11 `prgen_delay` còn lại: `delay_ready/rvalid` (`axim_rd`), `delay_clr/clr2` (`axim_rdata`), `delay_cmd_pop`, `delay_clr_line` (`axim_wdata`), `delay_joint_in_prog` (`fifo_ptr`), `delay_ready` (`periph_mux` ×2), `delay_wr0/wr` (`wr_slicer`), `delay_pslverr1`.
   - `RREADY`, `RVALID_d`, `INT`.
   - Các flop 1–2 bit ở trên.

   Một số flop trong danh sách này không có tải, nên DC sẽ xoá chúng.

Hình dạng dự đoán của cây trong bản low-power:

```
clk ──┬── [ICG gpwrite]──┬── [ICG STATIC_LINEx] …                  (giữ nguyên, stage 2/1)
      ├── [ICG fifo_push]──┬── [ICG entry i] …                     (giữ nguyên, stage 2/1)
      ├── [ICG WR]─────────┬── [ICG WR_ADDR==i] … (ch_fifo)        (giữ nguyên, stage 2/1)
      ├── [ICG …] offsets / outs / timeout / axim cmd …            (giữ nguyên, stage 1)
      ├── [ICG pclken&(acc|nz)] ── {pslverr,prdata}                (enable hẹp hơn, stage 1)
      ├── [ICG |(chst^)]   ── 10 cờ trạng thái kênh                (mới, stage 1)
      ├── [ICG |(bsz^)]    ── burst_ready/size/joint req ×2         (mới)
      ├── [ICG rd_gap_en] [ICG wr_fullness_en] [ICG …size_valid ×2] (mới)
      ├── [ICG |(min^)] ×2, [ICG ctrl_en] ×2, [ICG jfsm_en] …       (mới)
      ├── [ICG |(xxx_dly^)] ×~10 (các nhóm delay 3–5 bit)           (mới)
      ├── [ICG wdt counter_en], [ICG rawstat_en]                    (mới)
      └── (không ICG) ── ~46 flop: 11 prgen_delay còn lại, RREADY, RVALID_d, INT, các cờ 1–2 bit
```

Tóm lại, với DC/PC **độ sâu của cây không đổi**: tầng 2 chỉ có ở `gpwrite` và FIFO. Thay đổi nằm ở **độ rộng**: số flop gắn thẳng vào gốc không qua ICG giảm mạnh, và có thêm khoảng 30 ICG stage 1. Hiệu quả tiết kiệm đến từ chỗ các ICG mới đóng trong phần lớn chu kỳ, kể cả khi DMA đang chạy, vì enable chỉ lên 1 khi dữ liệu thật sự đổi. Bản mới không tạo ra tầng gate thô (coarse-grain) theo kênh hoặc theo core như spec §4.16 mô tả.

### 4.5 Báo cáo DC nên dùng để kiểm chứng

```tcl
set_clock_gating_style -sequential_cell latch -positive_edge_logic integrated \
                       -minimum_bitwidth 3 -num_stages 2 \
                       -control_point before -control_signal scan_enable
# (tuỳ chọn) set compile_clock_gating_through_hierarchy true
compile_ultra -gate_clock
report_clock_gating -structure                       ;# số stage, ICG, fanout
report_clock_gating -ungated -verbose                ;# lý do không gate (enable/width)
report_clock_gating -enable_conditions               ;# kiểm tra enable có đúng dạng OR/AND như dự đoán
report_clock_gating -verbose -gating_elements -gated -multi_stage
```

Kỳ vọng: "Maximum number of stages" bằng 2 ở cả hai bản. Bản mới có nhiều ICG stage 1 hơn và ít "Ungated registers" hơn rõ rệt.

Lưu ý về `-minimum_bitwidth`: các nhóm 3 bit (`cmd_dly`, `upd_dly`, `wdat_dly`, `jst_dly`, `fflg`, `bresp`, `paddr_sel_d`) được thiết kế đúng bằng ngưỡng mặc định. Nếu flow dùng ngưỡng 4 trở lên, các nhóm này sẽ quay lại trạng thái không gate. Ước lượng ở mục 8: mất khoảng 235 µW với bản low-power.

### 4.6 Clock gating 2 tầng nằm ở đâu

**Trong RTL: không bản nào có clock gating 2 tầng.** Cả hai bản đều không instantiate ICG nào. `gclk` và `pclk` là dây nối thẳng vào `clk`. `clk_en` của kênh chỉ dùng để tạo `idle`, còn `clk_en` của core không có driver. Vì vậy chúng không tạo ra tầng gate nào.

**Sau synthesis:** tầng 2 chỉ xuất hiện khi đặt `set_clock_gating_style -num_stages 2` trở lên. Mặc định là 1 tầng. Power Compiler chỉ tách tầng trên khi nhiều ICG lá có chung một thừa số AND. Trong thiết kế này có đúng ba nơi như vậy, **đều là code gốc, giống hệt ở hai bản**:

| Nơi | File | Code tạo ra enable `common & local` | ICG tầng 2 | ICG tầng 1 |
|---|---|---|---|---|
| Thanh ghi cấu hình kênh | `dma_axi64_core0_ch_reg.v` | `wr_static_lineN = gpwrite & gpaddr == STATIC_LINEN;` `wr_int_enable = gpwrite & gpaddr == INT_ENABLE;` | `gpwrite = psel & ~penable & pwrite` | 5 ICG: `gpaddr == STATIC_LINE0/1/2/4`, `INT_ENABLE` (STATIC_LINE3 không có thanh ghi trong bản build này: `rd_static_line3` là hằng 0, `wr_static_line3` không có tải) |
| FIFO trong AXI master | `prgen_fifo.v`, các instance `axim_rresp.resp_fifo`, `axim_wresp.resp_fifo`, `axim_wdata.cmd_fifo`, `cmd_data_fifo`, `data_fifo` | `if (fifo_push) fifo[ptr_in] <= din;`, nên mỗi entry có enable `fifo_push & (ptr_in == i)` | `fifo_push`, một ICG cho mỗi FIFO | mỗi entry một ICG (3 entry; riêng `data_fifo` có 6). `ptr_in` (enable = `fifo_push`) có thể treo thẳng dưới ICG tầng 2 |
| FIFO dữ liệu của kênh | `dma_axi64_core0_ch_fifo.v` | `if (WR) Mem[WR_ADDR] <= DIN_BitSEL;`, nên mỗi hàng có enable `WR & (WR_ADDR == i)` | `WR` | 4 ICG, mỗi hàng 64 bit một ICG |

Cây đầy đủ dự đoán với `-num_stages 2` (giống nhau ở hai bản, chỉ khác phần tầng 1):

```
clk ─┬─ ICG(gpwrite) ──────────────┬─ ICG(gpaddr==STATIC_LINE0) ── static_line0 regs      dma_axi64_core0_ch_reg
     │  [tầng 2]                   ├─ ICG(gpaddr==STATIC_LINE1) ── static_line1 regs
     │                             ├─ ICG(gpaddr==STATIC_LINE2) ── static_line2 regs
     │                             ├─ ICG(gpaddr==STATIC_LINE4) ── static_line4 regs
     │                             └─ ICG(gpaddr==INT_ENABLE)   ── int_enable
     │
     ├─ ICG(fifo_push) ────────────┬─ ICG(ptr_in==0) ── fifo[0]                               axim_rresp.resp_fifo
     │  [tầng 2]                   ├─ ICG(ptr_in==1) ── fifo[1]                               (tương tự cho axim_wresp.resp_fifo,
     │                             ├─ ICG(ptr_in==2) ── fifo[2]                                cmd_fifo, cmd_data_fifo,
     │                             └─ (ptr_in, nếu PC treo thẳng vào)                          data_fifo có 6 entry)
     │
     ├─ ICG(WR) ───────────────────┬─ ICG(WR_ADDR==0) ── Mem[0][63:0]                         dma_axi64_core0_ch_fifo
     │  [tầng 2]                   ├─ ICG(WR_ADDR==1) ── Mem[1][63:0]
     │                             ├─ ICG(WR_ADDR==2) ── Mem[2][63:0]
     │                             └─ ICG(WR_ADDR==3) ── Mem[3][63:0]
     │
     ├─ mọi ICG khác: 1 tầng, gắn thẳng vào clk
     │    bản gốc:      khoảng 70 ICG (offsets, outs, timeout, axim cmd, slicer, prdata/pclken, CMD_LINE, PERIPH …)
     │    bản low-power: thêm khoảng 29 ICG mới (enable dạng OR / OR của XOR, mục 4.4)
     │
     └─ flop không qua ICG: bản gốc khoảng 280 bit, bản low-power khoảng 46 bit
```

Những chỗ **không** thành 2 tầng, dù trông giống:

| Trường hợp | Lý do |
|---|---|
| CMD_LINE0..3 (`wr_cmd_lineN \| load_wrN`) | Enable dạng OR, không tách được thừa số chung |
| `wr_ch_start`, `rawstat` (INT_RAWSTAT/INT_CLEAR) | Đều OR thêm sự kiện từ phía DMA |
| `dma_axi64_reg` | PERIPH_RX/TX có enable dạng OR với `clr`; `joint_mode` chỉ 1 bit |
| `rd_transfer_fifo` (`prgen_joint_stall`) | Chỉ có 1 entry, không có nhiều ICG lá để chia sẻ |
| `rdresp_en = pclken & (...)` | Dạng AND, nhưng chỉ có 1 ICG dùng `pclken` (mục 4.4) |
| Khoảng 29 ICG mới của bản low-power | Toàn enable dạng OR, hoặc OR của XOR |
| `gclk` của core và của kênh | Là dây nối, không có ICG; xem mục 9 về cách biến chúng thành tầng gate thật (Class C) |

Lợi ích ước lượng của ba cây con này: khoảng 66–100 µW, như nhau ở hai bản (mục 8.3). Yosys không mô hình multistage, nên audit có sẵn không cho thấy chúng. Muốn kiểm chứng thì xem `report_clock_gating -verbose -gating_elements -gated -multi_stage` sau khi chạy DC.

---

## 5. Cách viết code theo behavior ảnh hưởng tới cây clock gating khi synthesis

### 5.1 Bảng ánh xạ: mẫu code → SEQGEN → kết quả của PC

| # | Mẫu RTL | `synch_enable` của SEQGEN | Kết quả của PC | Có trong |
|---|---|---|---|---|
| P1 | `else q <= d;` | 1 | Không gate (enable condition) | Gốc: `prgen_delay`, `min3`, `rd_align` |
| P2 | `always @*` tính `ns`, và `else ps <= ns;` | 1 | Không gate, vì phần giữ nằm trong logic giải mã | Gốc: FSM |
| P3 | `else if (a) q <= x; else q <= 0;` | 1 | Không gate | Gốc: `*_burst_size_valid` |
| P4 | `else q <= q - a + b;` | 1 | Không gate | Gốc: `rd_gap`, `wr_fullness` |
| P5 | `else if (c) q <= 0;` với `c` là hằng 1 ở cha | `c`, rút gọn về 1 | Không gate | Gốc: `ch_update` (`clken`) |
| P6 | `else if (pclken) q <= 0;` | `pclken` | Gate về cấu trúc, nhưng nếu `pclken ≡ 1` thì ICG luôn mở | Gốc: `prdata` |
| P7 | Cờ 1–2 bit có enable riêng | khác nhau từng cờ | Trượt width | Gốc: `ch_in_prog`, các cờ joint … |
| N1 | `else if (event \| (\|q)) q <= event ? x : 0;` | `event \| (\|q)` | Gate. ICG chỉ mở khi có sự kiện hoặc cần xoá | Mới: D3, D4, D6, D9 |
| N2 | `en = \|(nxt ^ q); else if (en) q <= nxt;` | OR của XOR | Gate. ICG chỉ mở khi dữ liệu đổi | Mới: D5, D10–D23 |
| N3 | `else if (en) {a, b, c} <= {na, nb, nc};` | một enable chung | Đạt width; một ICG cho cả nhóm | Mới: các nhóm |
| N4 | `ctrl_en = (ns != ps) \| …; else if (ctrl_en) ps <= ns;` | so sánh | FSM được gate | Mới: D11, D12 |

### 5.2 Ý nghĩa của từng mẫu đối với hình dạng cây

1. **Có enable hay không là việc của RTL, không phải của tool.**
   - PC chỉ gate những gì HDL Compiler đã biểu diễn được thành `synch_enable`, hoặc thành một mux phản hồi Q→D tường minh.
   - Các mẫu P1–P5 làm mất thông tin "giữ giá trị": phần giữ nằm trong phép toán, trong khối `always @*` khác, hoặc trong nhánh xoá vô điều kiện.
   - Bản mới làm lộ thông tin này ra bằng cách viết enable thẳng vào `else if`. Đây là lý do số flop gắn vào gốc không qua ICG giảm mạnh.

2. **Hình dạng Boolean của enable quyết định độ sâu của cây.**
   - Enable dạng `common & local` (ví dụ `gpwrite & addr==X`, `push & ptr==i`) cho phép `-num_stages` tách `common` lên một ICG tầng trên. Đó là cây hai tầng mà bản gốc vốn đã có ở APB và FIFO.
   - Enable dạng OR (`set | clear`, `event | nonzero`) hoặc OR của XOR (`|(nxt ^ q)`) **không có thừa số AND**, nên luôn là ICG lá gắn thẳng vào gốc (PC guide, Figure 20 và Figure 35).
   - Vì bản mới dùng gần như toàn enable dạng OR, cây chỉ **rộng ra** chứ không sâu thêm.
   - Muốn có tầng gate theo kênh, RTL phải viết enable lá thành `ch_clk_en & local_en`, hoặc đặt một ICG tường minh tại `gclk` với `clk_en` rồi để `power_cg_auto_identify` nhận diện. Cả hai cách đều đòi hỏi chứng minh rằng khi `clk_en = 0` thì không flop nào đổi giá trị. Đây là thay đổi kiến trúc, bản mới chưa làm.

3. **Gom nhóm là mở rộng enable, không chỉ là ghép bit.**
   - PC vốn gom các thanh ghi có enable **tương đương Boolean**, nên viết `{a, b, c} <=` chỉ là cách trình bày.
   - Điểm cốt lõi là enable mới bằng OR của các điều kiện thay đổi từng bit. Mỗi bit có thể bị clock nhiều hơn mức tối thiểu của nó, nhưng vẫn đúng chức năng, vì nạp lại giá trị cũ cũng là giữ.
   - Cái giá: một bit ít hoạt động (ví dụ `ch_enable`, `simple_mem`) trong nhóm `chst` sẽ được clock mỗi khi `ch_update` hoặc `load_*` đổi.

4. **N2 là XOR self-gating viết tay ở mức RTL.**
   - PC cũng có XOR self-gating (`compile_ultra -self_gating`). Tính năng đó có nhiều giới hạn: chỉ chạy ở chế độ topographical, cần switching activity (SAIF), mặc định gom 4–8 bit, không hỗ trợ thanh ghi thuộc shift register, mặc định không áp dụng cho thanh ghi đã được gate, và chỉ được chèn khi tool ước lượng có lợi.
   - Bản viết tay chạy được với `compile_ultra -gate_clock` thường, áp dụng được cả cho chuỗi delay (vốn là shift register) và nhóm 3 bit, và cho kết quả tất định (không phụ thuộc SAIF).
   - Đổi lại, nhà thiết kế phải tự chịu chi phí logic XOR/OR, và tool không tự bỏ ICG ở những chỗ không có lợi.

5. **Mux phản hồi còn sót bên trong nhóm.** Sau khi gate, PC bỏ mux tương ứng với enable đã trích. Nhưng `nxt` của từng bit trong nhóm (ví dụ `ch_enable_nxt = wr_ch_enable ? pwdata[0] : ch_enable`) vẫn chứa nhánh giữ riêng của bit đó. DC thường không tận dụng điều kiện "khi `en = 0` thì D là don't-care", nên các mux nhỏ này vẫn còn: tốn thêm diện tích, không ảnh hưởng chức năng.

### 5.3 Rủi ro và đánh đổi khi đưa bản low-power qua DC

| Vấn đề | Giải thích | Gợi ý |
|---|---|---|
| Timing của enable vào ICG | Đường enable = toàn bộ logic `nxt` + XOR + cây OR, rồi tới chân EN của ICG. Clock-gating check được tính tại chân CK của ICG, chân này nằm sớm hơn flop trong cây clock. Trước CTS, DC coi clock là lý tưởng, nên dễ đánh giá thấp vấn đề này. Ví dụ đáng lưu ý: `bresp_en` đi thẳng từ port AXI. | `set_clock_gate_latency`, hoặc ước lượng latency cho ICG; kiểm tra `report_timing` trên các đường clock-gating |
| Công suất của logic enable | XOR/OR được tính lại ở mọi chu kỳ và chân CK của ICG luôn toggle. Với nhóm 3 bit, lợi ích chỉ có khi tỉ lệ thay đổi thấp. | Kiểm bằng `report_power` có SAIF |
| Bit ít hoạt động trong nhóm nhiều hoạt động | Bit đó bị clock theo nhịp của cả nhóm | Chấp nhận được; nếu cần thì tách nhóm khi bit đủ rộng |
| Chạy synthesis không có `-gate_clock` | `else if (en)` khi đó chỉ thành flop có enable hoặc mux cộng thêm XOR, nên **tệ hơn** bản gốc về diện tích và công suất | Bắt buộc phải bật clock gating trong flow |
| `-minimum_bitwidth` > 3 | Các nhóm 3 bit mất gate | Thống nhất ngưỡng với thư viện, hoặc gom thêm |
| DFT | Port `scan_en` có ở cả hai bản nhưng không nối vào đâu trong RTL. ICG cần chân test enable. | `-control_point before -control_signal scan_enable` và `set_dft_signal` cho `scan_en` |
| Formality | Thanh ghi đổi tên do gom nhóm | Thêm bảng ánh xạ tên (`set_user_match`). Các phương trình trạng thái kế tiếp tương đương tổ hợp (mục 3) |
| Mô phỏng | Có SVA trong file `.v` | Biên dịch `-sv`, hoặc `+define+SYNTHESIS` |

---

## 6. Phân loại rủi ro Class A / B / C

Đây không phải thuật ngữ chuẩn của Synopsys hay của ngành. Đó là cách phân loại mức rủi ro của mỗi biến đổi trong skill `rtl-power-opt`, là skill đã được dùng để tạo ra bản low-power (`SKILL.md` và `references/rtl_low_power_guide.md` của skill). `POWER_OPT_REPORT.md` dùng đúng các nhãn này.

| Class | Định nghĩa trong guide | Cách chứng minh | Cần người dùng duyệt? |
|---|---|---|---|
| **A** | Biến đổi cục bộ, máy móc: "equivalence is guaranteed by construction" | Đúng theo cách viết, cộng mô phỏng lockstep | Không |
| **B** | Mạch bên trong đổi hành vi, nhưng output không đổi khi dùng hợp lệ theo spec | Phải có lập luận hoặc chứng minh riêng vì sao output không thể khác | Không, nhưng lập luận phải ghi trong plan |
| **C** | Đổi giao diện, đổi timing nhìn thấy được, hoặc đổi kiến trúc clock | Không đảm bảo drop-in | **Có** |

- **Class A trong bản này:** cả 25 điểm khác biệt ở mục 2. Report dùng định nghĩa chặt hơn guide: "every register has the original value in every cycle". Đây cũng là lý do mục 3 kết luận rằng phương trình trạng thái kế tiếp tương đương tổ hợp.
- **Class B:** bản này không dùng. Ví dụ guide đưa ra: đóng băng một bộ đếm sau khi đã vượt ngưỡng so sánh cuối cùng. Giá trị bên trong khác bản gốc, nhưng mọi output vẫn như cũ.
- **Class C:** guide liệt kê các trường hợp:
  - thêm hoặc bỏ port ở top (ví dụ handshake dừng clock với SoC, xuất enable ra ngoài);
  - đổi latency của output;
  - bỏ reset của storage quan sát được;
  - đổi cách xử lý X ở output;
  - **viết tường minh một cây clock gate trong RTL**;
  - bỏ tính năng hoặc thanh ghi.

  `POWER_OPT_REPORT.md` có 4 khuyến nghị Class C, chưa làm:
  1. Dùng chung chuỗi delay `ch_update` (cần thêm port nội bộ).
  2. Dừng clock ở mức SoC dựa vào `idle`.
  3. **Gate cha cho từng kênh, đặt trên các ICG lá.** Đây chính là tầng gate theo spec §4.16 ở mục 9.
  4. Giữ `prdata`/`pready` giữa các lần truy cập.

Bản low-power dừng ở Class A là do phạm vi của skill: không đụng tới kiến trúc clock khi chưa được duyệt. Tầng gate theo spec bị bỏ qua vì lý do đó, không phải vì bị sót.

---

## 7. Phần công suất giảm được đến từ đâu

**Toàn bộ phần giảm là công suất clock**, nhờ clock gating nhiều hơn và tốt hơn:
- Mọi biến đổi đều là Class A: giá trị của mọi flop giống bản gốc ở mọi chu kỳ. Do đó toggle ở output của flop và ở toàn bộ logic tổ hợp phía sau cũng giống hệt. **Công suất datapath không đổi.**
- Phần giảm gồm:
  - Công suất chân clock của flop, cộng phần cây clock nằm sau ICG, ở những chu kỳ ICG đóng. Đây là phần chính.
  - Mux phản hồi bị bỏ, ở các thanh ghi 1–2 bit trước đây có enable nhưng không đủ ngưỡng để gate. Phần này nhỏ.
- Bỏ MSB của `prgen_delay` gần như không đóng góp, vì DC vốn đã xoá flop không có tải.
- Phần **tăng thêm**: khoảng 29 ICG mới (chân CK của chúng toggle mọi chu kỳ), logic XOR/OR của enable được tính mọi chu kỳ, và các mux nhỏ còn sót trong nhóm (mục 5.2 ý 5).

Ước lượng trong `rtl_power/analysis/clock_estimate.md`, dùng mô hình chi phí của guide (sky130hd, 50 MHz):
- flop không gate: 4,45 µW;
- ICG chạy tự do: 3,35 µW;
- flop được gate với enable duty d: 2,43·d µW.

| Phần | Bản gốc (µW) | Bản low-power (µW) |
|---|---:|---:|
| Flop không gate | 1246,0 | 204,7 |
| ICG | 338,4 | 435,5 |
| Flop được gate | 307,6 | 368,7 |
| **Tổng công suất clock** | **1892,0** | **1008,9** (−46,7 %) |

Giới hạn của con số này:
- Chỉ tính chân clock của flop và phần cây clock. Không tính datapath, không tính logic enable. Mức giảm tổng công suất thật sẽ nhỏ hơn 46,7 %.
- Duty lấy từ một test (`dma_random_test`, seed 1, 21 753 chu kỳ, DMA bận khoảng 89 % thời gian) và là "change duty": tỉ lệ chu kỳ có ít nhất một bit đổi. Với enable dạng so sánh, giá trị này **đúng bằng** enable duty, ví dụ đo trong VCD: `chst_en` 1,98 %, `bsz_en` 4,6 %/6,3 %, `rdly_en` 61,1 %. Với enable theo sự kiện, enable duty thật lớn hơn: `rawstat_en` 12,3 % so với change duty 0,9 %, `ctrl_en` (wr) 84,5 % so với 60,5 %, `rdresp_en` (ch_reg) 4,1 % so với 1,7 %.
- Các mảng nhớ (`prgen_fifo.fifo[]`, `ch_fifo.Mem[]`) không được dump vào VCD, nên công suất flop được gate của chúng được tính bằng 0 ở **cả hai bản**. Tổng tuyệt đối bị đánh giá thấp, nhưng chênh lệch giữa hai bản gần như không bị ảnh hưởng.
- Trong testbench này `pclken` luôn bằng 1 (đo được duty 100 %). Đó chính là trường hợp mẫu P6: ICG `prdata` của bản gốc luôn mở.

---

## 8. Các tổ hợp tuỳ chọn synthesis: có lợi thêm không?

### 8.1 Phương pháp

Mỗi tổ hợp được suy luận từ luật của DC/PC (mục 4.2), rồi ước lượng bằng cùng mô hình chi phí ở mục 7. Enable duty của các ICG cha lấy từ VCD của test trên:

| Tín hiệu (bản low-power) | Duty |
|---|---:|
| `ch_reg.gpwrite` | 2,04 % |
| `dma_axi64_reg.gpwrite` | 0,27 % |
| `fifo_push`: `axim_wresp.resp_fifo` / `cmd_data_fifo` | 13,8 % / 13,7 % |
| `fifo_push`: `axim_rresp.resp_fifo`, `cmd_fifo`, `data_fifo`, `rd_transfer_fifo` | 0 % (FIFO luôn đi đường bypass sang thanh ghi `dout` trong test này) |
| `ch_fifo.WR` | 12,1 % |
| `clk_en` của kênh (`ch.v`) | 89,3 % |
| `idle` (top) | 10,7 % |
| `pclken` | 100 % |

Thêm hai giả định cho multistage và cho gate Class C:
- một ICG lá nằm dưới một ICG cha có duty p tốn 3,35·p µW;
- một flop không gate nằm dưới ICG cha tốn 4,45·p µW.

**Mọi con số dưới đây là ước lượng theo mô hình cho một workload cụ thể, không phải kết quả synthesis.**

### 8.2 Bảng tổng hợp

| Tổ hợp (so với mặc định `-num_stages 1 -minimum_bitwidth 3`) | Bản gốc (µW) | Bản low-power (µW) | Nhận xét |
|---|---:|---:|---|
| Mặc định | 1892 | 1009 | Điểm xuất phát |
| `-num_stages 2` | −66 … −100 | −66 … −100 | Như nhau ở hai bản, vì chỉ dựa vào enable `common & local` của code gốc (8.3) |
| `-num_stages 3` (hoặc lớn hơn) | ≈ 0 thêm | ≈ 0 thêm | Không có thừa số chung lồng nhau (8.3) |
| `compile_clock_gating_through_hierarchy true` | ≈ 0 | ≈ 0 | Không có enable chung tổ hợp giữa các module (8.4) |
| Enhanced clock gating (`insert_clock_gating`) | nằm trong phần `ptr_in` của `-num_stages 2` | như bên trái | Chỉ có EN chung kiểu AND ở FIFO (8.4) |
| `-minimum_bitwidth 2` | −10 … −80 | −6 … −47 | Biên trên phụ thuộc enable duty thật. Trùng một phần với phần `ptr_in` ở trên (8.5) |
| `-minimum_bitwidth 1` | +35 … −115 | +19 … −66 | Có thể **lỗ** (8.5) |
| `-minimum_bitwidth 4` | +147 | **+235** | Lỗ lớn: các nhóm 3 bit mất gate (8.5) |
| XOR self-gating (`compile_ultra -self_gating`) | tối đa −455 | ≈ 0 | Chỉ có ý nghĩa với bản gốc (8.6) |
| `-max_fanout N` | ≥ 0 (tăng) | ≥ 0 (tăng) | Thêm ICG; chỉ dùng vì timing/CTS (8.7) |
| **Class C:** gate kênh (enable = `clk_en` của kênh) | −22 (p = 0,89) … −208 (p = 0,1) | −7 … −84 | Phụ thuộc mạnh vào tỉ lệ idle (mục 9) |
| **Class C:** gate core | −54 … −480 | −37 … −334 | Đòn bẩy lớn nhất khi DMA idle nhiều (mục 9) |

### 8.3 `-num_stages 2` và `3`

PC chỉ tách tầng trên khi nhiều ICG lá có chung một thừa số AND (mục 4.2 ý 4). Các ứng viên và ước lượng:

| ICG cha | ICG lá bên dưới | p | Tiết kiệm (µW) |
|---|---|---:|---:|
| `ch_reg.gpwrite` | 5 ICG `wr_static_line0/1/2/4`, `wr_int_enable` | 2,04 % | 13,1 |
| `data_fifo` `fifo_push` | 6 entry; ICG của `ptr_in` (enable = `fifo_push`) được gộp vào ICG cha | 0 % | 20,1 |
| `ch_fifo` `WR` | 4 hàng `Mem[i]` | 12,1 % | 8,4 |
| `resp_fifo` ×2, `cmd_data_fifo`, `cmd_fifo` | 3 entry mỗi FIFO | 0–13,8 % | 24,0 |
| (như trên) | `ptr_in` 2 bit (dưới ngưỡng, enable = `fifo_push`) treo thẳng dưới ICG cha, **nếu** PC làm vậy (enhanced CG) | | 34,3 |
| **Tổng** | | | **≈ 66 (khá chắc) đến ≈ 100** |

- Phần này **giống nhau ở cả hai bản**, vì enable `common & local` đều là code gốc. Nó không làm tăng khoảng cách giữa hai bản.
- Khoảng 29 ICG mới của bản low-power vẫn gắn thẳng vào gốc clock: chúng là enable dạng OR, xem mục 4.4.
- `-num_stages 3` chỉ có thêm lợi ích nếu PC tách được một thừa số chung **bên trong** phần giải mã địa chỉ của `wr_static_lineN` (ví dụ các bit cao của `paddr`). Phần đó chỉ có khoảng 5 ICG lá và duty 2 %, nên lợi ích tối đa vài µW. Ở FIFO, sau `push` không còn thừa số nào để tách. Thực tế coi như bằng 0.
- Chi phí đi kèm: các nhánh có tầng 2 có thêm độ trễ clock, nên cần `power_cg_balance_stages` hoặc CTS phải cân lại skew. Enable tầng trên lại đến từ input (`psel/penable/pwrite`, hoặc valid/ready của AXI) và đi vào một ICG nằm sớm trong cây clock, nên setup chặt hơn.
- Phần lợi ở FIFO phụ thuộc vào workload. Trong test này, nhiều FIFO không bao giờ ghi vào mảng (p = 0), nên lợi ích đạt mức tối đa. Với lưu lượng dồn ứ nhiều hơn, p tăng và lợi ích giảm.

### 8.4 Xuyên phân cấp và enhanced clock gating

- **`compile_clock_gating_through_hierarchy`:** PC chỉ gộp các enable **tương đương tổ hợp** nằm ở các module khác nhau.
  - Ba chuỗi delay `ch_update` (trong `ch_reg`, `ch_calc_rd`, `ch_calc_wr`) có enable tính từ flop riêng của từng module, nên chỉ tương đương về mặt tuần tự.
  - `gpwrite` của `ch_reg` và của `dma_axi64_reg` dùng hai `psel` khác nhau (`psel` của `ch_reg` được giải mã qua `apb_mux`).
  - Kết luận: không có gì để gộp, mà tuỳ chọn này còn có thể thêm port ở các module con. Không khuyến nghị.
- **Enhanced CG** (mặc định khi dùng `insert_clock_gating`): cần một EN chung kiểu AND cho các bank dưới ngưỡng, với tổng ≥ 6 bit. Trường hợp khớp duy nhất là `ptr_in` của FIFO (enable = `fifo_push`, cũng là thừa số chung của các entry), và đã được tính vào bảng ở 8.3. Các cờ dưới ngưỡng khác (`rd/wr_cmd_pending`, `rd_stall`, `joint_ctrl`, `AVALID_reg` …) có enable dạng set/clear OR, nên không áp dụng được.

### 8.5 `-minimum_bitwidth`

Theo mô hình, gate một nhóm b bit với enable duty d có lợi khi `4,45·b > 3,35 + 2,43·d·b`:

| b | Có lợi khi |
|---:|---|
| 1 | d < 45 % |
| 2 | luôn có lợi (kể cả d = 100 %, lợi 0,7 µW) |
| 3 | luôn có lợi |

Mô hình chưa tính diện tích ICG và công suất logic enable, nên ngưỡng mặc định 3 của DC là lựa chọn an toàn.

- **Ngưỡng 2:** gate thêm các nhóm 2 bit: `ptr_in/ptr_out` của resp/cmd FIFO và `load_wr_cycle`.
  - Ước lượng −6 µW nếu enable duty bằng 100 %, và −47 µW nếu enable duty bằng change duty, với bản low-power.
  - Thực tế nằm giữa hai mức. Với con trỏ FIFO, enable (`push`/`pop`) trùng với change duty, nên gần biên −47.
  - Phần này trùng với phần `ptr_in` của 8.3: không cộng dồn hai lần.
- **Ngưỡng 1:** gate thêm các cờ 1 bit. Trong số đó, `rd/wr_cmd_pending`, `M0_AWVALID`, `AVALID_reg` có change duty 17–30 %, còn enable duty thật chưa biết. Kết quả có thể **lỗ tới +19 µW**. Không khuyến nghị nếu chưa có `report_power` với SAIF.
- **Ngưỡng 4:** bản low-power có 26 nhóm đúng 3 bit, bản gốc có 16 nhóm. Tất cả sẽ mất gate: **+235 µW** với bản low-power (xoá gần một nửa phần giảm), +147 µW với bản gốc. Phải giữ ngưỡng ≤ 3.

### 8.6 XOR self-gating của Power Compiler

- **Với bản gốc:** đây là cách để tool **tự động** lấy lại một phần lợi ích mà bản low-power làm bằng tay. Các thanh ghi nhiều bit đang "always enabled", trong cùng một phân cấp:
  - `burst_size` ×2, `min_ab/min_c` ×2;
  - `rd/wr_burst_size_valid`, `rd_gap`, `wr_fullness`;
  - `int_rawstat`, `wdt.counter`;
  - `{ps, joint_ctrl_reg}` ×2, `{ps, joint_ready_out}` ×2, `rd_align`.

  Ước lượng tối đa −455 µW, chưa tính logic XOR, và chỉ khi PC (dựa trên SAIF) quyết định chèn. Phần **không** lấy lại được:
  - khoảng 100+ flop delay 1 bit, vì mỗi `prgen_delay` là một phân cấp riêng, và PC không hỗ trợ thanh ghi thuộc shift register (các `prgen_delay #(2)`);
  - các cờ 1–2 bit dưới ngưỡng, vì bank tối thiểu là 4 bit.

  Kết quả: bản gốc + self-gating vẫn còn khoảng ≥ 1437 µW, so với 1009 µW của bản low-power. Ngoài ra, self-gating cần chế độ topographical và SAIF.
- **Với bản low-power:** còn rất ít thanh ghi chưa gate (9 bit "always", 1 bit mỗi phân cấp), nên không gom đủ bank 4 bit. Có thể bật self-gating chồng lên các thanh ghi đã gate (`set_self_gating_options -interaction_with_clock_gating insert`). Nhưng chỉ những nhóm có enable duty lớn hơn nhiều so với change duty mới có lợi:
  - `rawstat`: khoảng 3,6 µW;
  - `ctrl_wr`: khoảng 2,3 µW;
  - `rdresp` ×2: khoảng 2 µW.

  Tổng chỉ vài µW, trước khi trừ chi phí XOR. Không đáng làm.

### 8.7 Các tuỳ chọn khác

- **`-max_fanout`:** chia một nhóm thành nhiều ICG. Mỗi ICG thêm tốn 3,35 µW. Chỉ nên dùng vì timing/CTS, không vì power.
- **`power_cg_balance_stages` / `power_cg_reconfig_stages`:** chỉ để cân độ trễ clock giữa các nhánh, không phải để giảm power.
- **Multibit (`hdlin_infer_multibit default_all`, multibit banking):** giảm điện dung chân clock nếu thư viện có flop multibit. Lợi ích độc lập với RTL, áp dụng cho cả hai bản. Không ước lượng được vì phụ thuộc thư viện.
- **Datapath:** vì mọi giá trị thanh ghi giống nhau ở mọi chu kỳ, không tổ hợp tuỳ chọn clock gating nào làm thay đổi công suất datapath. Power Compiler Q-2019.12 User Guide cũng không có tính năng operand isolation để khai thác ở đây.

### 8.8 Khuyến nghị cho flow DC của bản low-power

1. Giữ `-minimum_bitwidth 3`, tuyệt đối không dùng 4.
2. Thử `-num_stages 2`: lợi khoảng 7–10 % công suất clock theo ước lượng, rủi ro thấp. Kiểm bằng `report_clock_gating -multi_stage` và timing của các đường clock-gating.
3. Có thể thử `-minimum_bitwidth 2`, nhưng chỉ giữ nếu `report_power` với SAIF xác nhận có lợi.
4. Không cần through-hierarchy, self-gating hay `num_stages ≥ 3`.
5. Muốn giảm tiếp đáng kể, đặc biệt khi DMA idle nhiều, thì phải làm gate kiến trúc Class C (mục 9).

---

## 9. Gate kiến trúc theo spec §4.16: `clk_en` lấy từ đâu, và bản low-power có tính đến không

### 9.1 `clk_en` của kênh (`dma_axi64_core0_ch.v`)

```verilog
assign ch_active  = ch_in_prog | load_in_prog;
assign outs_empty = rd_outs_empty & wr_outs_empty;
assign clk_en     = ch_active | ch_update | (~outs_empty) | (~rd_wait_ready) | (~wr_wait_ready);
assign rd_wait_ready = 1'b1;   // trong bản build này
assign wr_wait_ready = 1'b1;
```

Vì hai số hạng `wait_ready` là hằng, ta có:

`clk_en = ch_in_prog | load_in_prog | ch_update | (rd_outs != 0) | (wr_outs != 0)`

| Số hạng | Nguồn | Miền clock của nguồn |
|---|---|---|
| `ch_in_prog`, `load_in_prog` | thanh ghi trong `ch_reg` (nhóm `chst` của bản low-power) | `pclk` (= `clk`), **không** nằm dưới `gclk` |
| `ch_update` | thanh ghi xung trong `ch_reg`, set bởi `wr_ch_start \| load_wr_last \| ch_retry` | `pclk` |
| `rd_outs`, `wr_outs` | bộ đếm lệnh AXI còn chờ trong `ch_outs_rd/wr`: tăng khi `cmd`, giảm khi `clr` | **`gclk`**: nằm ngay trong miền sẽ bị gate |

Nhận xét:
- Mọi nguồn đều là thanh ghi, không có đường nào từ port vào. Điều này thuận lợi cho timing của chân EN trên ICG.
- `ch_update` được đưa vào `clk_en` dưới dạng tổ hợp. Nhờ vậy gate mở **ngay trong chu kỳ** `ch_update = 1`, và các thanh ghi trong miền `gclk` (`calc`, `remain` …) nhận được cạnh clock cần để reset theo `ch_update`.
- `rd/wr_outs` nằm trong chính miền bị gate. Điều này vẫn đúng: khi gate đóng thì `outs = 0`, và `outs` chỉ đổi khi có `cmd` (đòi hỏi kênh đang active, nên gate đang mở) hoặc khi có `clr` (đòi hỏi `outs > 0`, nên gate cũng đang mở). Nhưng đây là một lập luận phải chứng minh, không tự đúng theo cách viết.
- Trong test đo được, `clk_en` có duty 89,3 %.

### 9.2 `clk_en` của core (`dma_axi64_core0.v`)

Tín hiệu này được khai báo nhưng **không có driver**. Spec nói "each core's clock stops when all of its channels have ended", nên có hai cách định nghĩa:

| Phương án | Định nghĩa | Ưu | Nhược |
|---|---|---|---|
| (a) | `core_clk_en = ~idle`, với `idle = &ch_idle` đã có sẵn trong `core0.v` | Không cần port mới | `ch_idle` là `!clk_en` đi qua một flop (`ch_dly_q[4]`), nên gate **mở trễ 1 chu kỳ** khi kênh bắt đầu. Phải chứng minh rằng miền core (`ctrl`, `arbiter`, `axim`, `wdt`) không cần cạnh clock ở chu kỳ `ch_update` |
| (b) | `core_clk_en` = OR các `clk_en` tổ hợp của từng kênh | Không có độ trễ | `clk_en` hiện không phải port của `ch`, nên phải thêm port nội bộ `ch` → `channels` → `core0` |

Trong bản build 1 kênh này, hai phương án gần như trùng nhau: duty khoảng 89 % trong test trên.

### 9.3 Bản low-power có tính đến tầng này không?

- **Về cấu trúc: không.** `assign gclk = clk`, `clk_en`, `pclk`, `scan_en` và `user_def_clkgate = 0` giống hệt bản gốc (đã so từng dòng: chỉ lệch số dòng). Report ghi rõ phạm vi là "Class A transforms only", và xếp việc này vào Class C.
- **Về hành vi: đạt một phần tác dụng ở mức ICG lá.** Khi DMA idle, enable của các ICG mới trong miền core và kênh đều bằng 0:
  - `wdt.counter_en` bằng 0 vì `idle = 1` và counter đã toàn 1;
  - `ctrl_en` bằng 0 vì FSM nằm yên ở IDLE;
  - các nhóm delay có enable bằng 0 vì đầu vào đứng yên.

  Nhưng cây clock tới các ICG, chân CK của khoảng 130 ICG, và các flop còn chạy tự do vẫn tiêu thụ. Đó chính là phần mà gate theo spec cắt được (bảng 8.2).
- **Bản low-power không cản trở việc thêm gate sau này:**
  - không thanh ghi nào bị chuyển giữa các miền `clk`, `gclk`, `pclk`;
  - hai nhóm mới trong `ch.v` (`jflg`, `ch_dly`) chạy bằng `clk`. Điều này cần thiết cho `ch_dly_q[4]` (`idle`): khi `clk_en` về 0 vẫn cần thêm một cạnh clock để chốt `idle = 1`, nên flop này không được nằm dưới gate.
- **Gate "khối thanh ghi kênh" (`pclk`) theo kiểu "chỉ mở khi có truy cập APB" sẽ sai chức năng** với nội dung hiện tại của `ch_reg`. `ch_reg` chứa cả những thanh ghi do DMA tự cập nhật:
  - các cờ trạng thái kênh (`ch_update`, `ch_in_prog`, `load_*_in_prog`);
  - `rawstat` (set bởi ngắt);
  - CMD_LINE (nạp từ command list qua `load_wr`).

  Muốn làm gate này thì phải tách các thanh ghi đó ra khỏi miền `pclk`, hoặc OR các sự kiện của chúng vào enable của gate.

### 9.4 Nghĩa vụ chứng minh nếu triển khai (Class C)

1. **Đánh thức:** mọi sự kiện có thể làm đổi một thanh ghi trong miền bị gate phải làm enable bằng 1 ngay trong chu kỳ đó. Một ví dụ cần kiểm tra: `periph_mux_rd/wr` nằm trong `gclk` của kênh, và các flop delay `rd/wr_periph_ready` lấy mẫu `periph_*_req` từ ngoài. Khi gate đóng, chúng bị đóng băng. Phải chứng minh giá trị cũ không gây khác biệt khi kênh mở lại, vì sau đó chỉ có 1 chu kỳ để chúng cập nhật.
2. **Tắt:** sau khi enable về 0, không thanh ghi nào trong miền còn cần đổi giá trị. Ví dụ: `ch_update_d..d3` trong `calc`, bộ đếm timeout trong `ch_outs`, `wdt.counter`.
3. Các flop tạo ra `idle` và tạo ra chính enable phải nằm ngoài gate.
4. **DFT:** nối `scan_en` vào chân test enable của ICG.
5. **CTS:** cân độ trễ cho nhánh có ICG kiến trúc.
6. **Verification:** lockstep theo từng chu kỳ không còn đủ, vì giá trị bên trong được phép khác bản gốc trong lúc bị gate. Cần chứng minh tương đương ở port, ví dụ SEC với Formality, hoặc lockstep chỉ so output.

---

## 10. Kết luận

- Hai bản giống nhau ở cấp port, kiến trúc và hành vi theo từng chu kỳ. Khác biệt chỉ nằm ở **cách biểu diễn enable của thanh ghi**: 21 file, 25 điểm khác nhau như liệt kê ở mục 2. Tất cả đều là Class A.
- Theo DC/PC, cả hai bản đều **không có tầng gate kiến trúc**: `gclk` và `pclk` là dây nối, `clken` là hằng, `clk_en` của core không có driver. Cây clock gating hoàn toàn do PC suy ra.
  - Bản gốc: cây nông. Có hai tầng ở đường ghi APB của `ch_reg` (`gpwrite`) và ở FIFO (`push`), còn lại khoảng 200+ flop của đường điều khiển burst gắn thẳng vào gốc.
  - Bản low-power: giữ nguyên các nhánh đó và thêm khoảng 30 ICG lá stage 1. 23/25 enable mới có dạng OR hoặc OR của XOR, chỉ mở khi dữ liệu đổi. Cây **rộng hơn nhưng không sâu hơn**, kể cả khi đặt `-num_stages`.
- Toàn bộ phần giảm là công suất clock (ước lượng −46,7 % theo mô hình). Công suất datapath không đổi.
- Về tuỳ chọn synthesis:
  - `-num_stages 2` cho thêm khoảng 66–100 µW ở **cả hai** bản;
  - `-minimum_bitwidth 2` có thể thêm vài chục µW, cần xác nhận bằng SAIF;
  - `-minimum_bitwidth 4` làm mất khoảng 235 µW;
  - `num_stages ≥ 3`, through-hierarchy, self-gating trên bản low-power: gần như không có lợi.
- Đòn bẩy lớn tiếp theo là gate kiến trúc theo spec §4.16 (Class C). Enable lấy từ `clk_en` của kênh (đã có sẵn) và một `clk_en` của core (cần định nghĩa). Lợi ích phụ thuộc mạnh vào tỉ lệ idle: −37 µW khi DMA bận 89 %, tới khoảng −334 µW khi DMA chỉ bận 10 %, cho gate core trên bản low-power. Cần được duyệt và kèm các chứng minh ở 9.4.
