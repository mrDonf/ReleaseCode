# So sánh RTL dma_axi64: bản gốc và bản low power

| | |
|---|---|
| Bản gốc | `ip-cores/src/dma_axi64/` (53 file `.v`) |
| Bản low power | `rtl_multistage_cg/rtl/` (54 file `.v`) |
| Đặc tả | `ip-cores/doc/PR200_trm_rev1.6.pdf`, mục 4.16 Clock gating |
| Cách review | Đọc tĩnh toàn bộ diff của 40 file thay đổi và 1 file mới. Số liệu cây gate lấy từ audit Yosys (`syn/cg_audit.py`). Không chạy mô phỏng trong lần review này. |

`ip-cores/src/dma_axi32` không có bản low power tương ứng nên không nằm trong so sánh.

**Mục lục:** [1. Kết luận](#1-kết-luận) · [2. So sánh tổng quan](#2-so-sánh-tổng-quan) · [3. Khác biệt từng mục](#3-khác-biệt-từng-mục) · [4. Clock gating tree](#4-clock-gating-tree) · [5. Đánh giá](#5-đánh-giá) · [Phụ lục](#phụ-lục-danh-sách-file)

---

## 1. Kết luận

- **Chức năng:** không tìm thấy khác biệt ở cổng ngoài khi hệ thống tuân thủ AXI/APB. Có một ngoại lệ ngoài giao thức: đáp ứng AXI đến lúc DMA đang nghỉ (mục 5.2, V1).
- **Cấu trúc:** bản gốc không có clock gating thật. Tín hiệu `gclk` tồn tại nhưng chỉ là `assign gclk = clk`. Bản low power thêm bộ điều khiển hoạt động và viết lại enable để công cụ suy ra cây gate nhiều tầng, đúng ba clock gate mà TRM 4.16 mô tả.
- **Hiệu quả:** số flip-flop được gate tăng từ 89,2 % lên 99,2 %. Số flip-flop nằm sau ít nhất 2 tầng gate tăng từ 40,7 % lên 98,9 %.
- **Con số cần sửa trong README:** mức clock trung bình "2,41 %" bị kéo xuống bởi một test có kênh bị treo. Bỏ test đó ra, mức đúng hơn là **6,74 %** (bản gốc 19,10 %), tức giảm khoảng 2,8 lần thay vì 6,7 lần.
- **Nên xử lý trước khi tổng hợp:** timing của các enable dạng so sánh, 12 flip-flop `tokens_counter` thừa, và tùy chọn gating xuyên phân cấp của Power Compiler (mục 5.2).

---

## 2. So sánh tổng quan

| Chỉ số | Bản gốc | Low power | Ghi chú |
|---|---:|---:|---|
| Flip-flop sau tối ưu | 2142 | 2176 | +34, giải thích ở mục 5.2, V3 |
| Cell tổ hợp (Yosys, 2 ngõ vào) | 11 385 | 11 695 | +2,7 % |
| Flip-flop được gate (nhóm từ 3 bit) | 1910 (89,2 %) | 2158 (99,2 %) | |
| Flip-flop luôn nhận clock | 186 | 6 | |
| Flip-flop thuộc nhóm nhỏ hơn 3 bit | 46 | 12 | không gate vì quá hẹp |
| Clock gate lá / tầng trên | 93 / 23 | 158 / 24 | tổng 116 và 182 |
| Clock gate nối thẳng vào `clk` | 70 | 8 | phần cây clock luôn chạy |
| Flip-flop sau 1 / 2 / 3 / 4 tầng | 1038 / 26 / 354 / 492 | 6 / 330 / 625 / 1197 | |
| Gate lá chỉ lái từ 4 bit trở xuống | 32 | 42 | |
| Flip-flop còn nhận clock khi nghỉ hoàn toàn | khoảng 260 | 10 | đếm tĩnh từ enable, `pclken = 1` |

Năm kỹ thuật được dùng lặp lại trong toàn bộ bản low power:

| Ký hiệu | Kỹ thuật | Dạng code |
|---|---|---|
| K1 | Enable lồng nhau, `act` dùng chung thành gate tầng trên | `else if (act) if (leaf_en) q <= d;` |
| K2 | Chỉ nạp khi giá trị thay đổi | `en = (nxt != cur)` |
| K3 | Gom nhiều cờ 1 bit thành một nhóm đủ rộng để gate | `{a,b,c} <= {a_nxt,b_nxt,c_nxt}` |
| K4 | Tách bộ đếm thành phần thấp và phần cao | `hi_en = (lo == 0)` |
| K5 | Tách bộ nhớ theo hàng, theo byte lane | `if (row_wr) if (byte_sel) byte_q <= ...` |

---

## 3. Khác biệt từng mục

Code dưới đây được rút gọn: bỏ nhánh reset và khai báo khi không ảnh hưởng nội dung so sánh. Số dòng trỏ vào file đầy đủ.

### 3.1 Kiến trúc và mức top

#### 1. Bộ điều khiển hoạt động (module mới)

Bản gốc nối thẳng clock, tín hiệu cho phép `clk_en` được tính nhưng chỉ dùng để tạo `idle`.

```verilog
// GỐC  dma_axi64_core0.v:320 và dma_axi64_core0_ch.v:432,437
assign gclk   = clk;
assign clk_en = ch_active | ch_update | (~outs_empty) | (~rd_wait_ready) | (~wr_wait_ready);
assign gclk   = clk;                       // clk_en không điều khiển clock
```

```verilog
// LOW POWER  dma_axi64_core0_act.v
assign rdm_nxt  = rdm_busy | (|ch_rd_wake) | joint_stall_lead;
assign wrm_nxt  = wrm_busy | (|ch_wr_wake);
assign ch_nxt   = cfg_wr | (|ch_busy) | rdm_nxt | wrm_nxt;
assign core_nxt = ch_nxt | ctrl_busy | wdt_busy;
// 4 thanh ghi, reset = 1, luôn nhận clock
assign core_act = core_act_reg;
assign ch_act   = {8{core_act & ch_act_reg}};
assign rdm_act  = core_act & rdm_act_reg;
assign wrm_act  = core_act & wrm_act_reg;
```

Mỗi cờ được tính trước một chu kỳ. Khối chỉ dừng khi không thanh ghi nào của nó vừa đổi và không ngõ vào nào sắp đổi.

#### 2. Cổng module mới, bỏ `gclk`

Mọi module con nhận thêm `act` và trả về `busy` (hoặc `*_wake`, `*_lead`). Tất cả dùng chung một `clk`.

```verilog
// GỐC                                         // LOW POWER
dma_axi64_core0_wdt dma_axi64_core0_wdt (      dma_axi64_core0_wdt dma_axi64_core0_wdt (
  .clk(gclk),                                    .clk(clk),
  .reset(reset),                                 .reset(reset),
                                                 .act(core_act),
                                                 .busy(wdt_busy),
```

`cfg_wr` (có ghi vào khối thanh ghi chung) đi từ `dma_axi64_reg` qua `dual_core`, `core0_top` xuống `core0` để đánh thức lõi. Cổng của module top `dma_axi64` không đổi.

#### 3. ID của AXI và `pslverr1`

Bản gốc gán `M0_AWID` trước khi khai báo và gán ở ngoài module sở hữu ngõ ra, nên net có hai nguồn lái (ngõ ra của `dual_core` bị bỏ trống).

```verilog
// GỐC  dma_axi64.v:103                        // LOW POWER  dma_axi64_dual_core.v:293
assign M0_AWID = 1'b0;                         assign M0_AWID = {`ID_BITS{1'b0}};
wire [`ID_BITS-1:0] M0_AWID;
```

```verilog
// GỐC  dma_axi64_dual_core.v:284              // LOW POWER  dma_axi64_dual_core.v:281
prgen_delay #(1) delay_pslverr1 (              else
  .din(psel1), .dout(pslverr1), ...);            pslverr1 <= #1 psel1;
```

#### 4. File định nghĩa

Thêm include guard, cho phép ghi đè `ID_BITS`, và macro kiểm tra gating trong mô phỏng.

```verilog
// LOW POWER  dma_axi64_defines.v:63
`ifdef SYNTHESIS
 `define CG_CHECK(ACT, EN, NAME)
`else
 `define CG_CHECK(ACT, EN, NAME) \
   always @(posedge clk) \
     if ((reset === 1'b0) & (((EN) & (~(ACT))) !== 1'b0)) \
       $display("CG_CHECK ERROR: %s (%m) stopped while active at %0t", NAME, $time);
`endif
```

Macro báo lỗi khi enable lá bật mà gate cha đang tắt, tức là một lần cập nhật bị mất.

### 3.2 Khối thanh ghi

#### 5. Yêu cầu ngoại vi (`dma_axi64_reg`)

```verilog
// GỐC  dma_axi64_reg.v:185
else if (wr_periph_rx | (|periph_rx_clr))
  periph_rx_req_reg <= #1 ({31{wr_periph_rx}} & pwdata[31:1]) & (~periph_rx_clr);
```

```verilog
// LOW POWER  dma_axi64_reg.v:257
assign periph_act = gpwrite | (|periph_rx_clr) | (|periph_tx_clr);          // gate cha
assign rx_sel     = wr_periph_rx | ((|periph_rx_clr) & (|periph_rx_req_reg));  // gate lá
else if (periph_act)
  if (rx_sel)
    periph_rx_req_reg <= #1 ({31{wr_periph_rx}} & pwdata[31:1]) & (~periph_rx_clr);
```

Khi thanh ghi đã bằng 0 thì `clr` không tạo xung clock nữa. Biểu thức dữ liệu giữ nguyên.

#### 6. Đáp ứng APB: `prdata`, `pslverr`, `joint_mode`

Bản gốc nạp `prdata` ở mọi chu kỳ `pclken`, kể cả khi không có truy cập. `ch_reg` có cùng thay đổi này.

```verilog
// GỐC  dma_axi64_reg.v:267
else if (gpread & pclken) prdata <= #1 prdata_pre;
else if (pclken)          prdata <= #1 {32{1'b0}};     // nạp 0 liên tục khi nghỉ
```

```verilog
// LOW POWER  dma_axi64_reg.v:277
assign rsp_act = pclken & (access | rsp_vld);          // truy cập, và thêm 1 nhịp để xóa
assign rsp_rd  = gpread | rd_vld;
else if (rsp_act)
  if (rsp_rd)
    prdata <= #1 gpread ? prdata_pre : {32{1'b0}};
```

Thêm 2 cờ `rd_vld`, `rsp_vld` cho mỗi khối. `joint_mode` chuyển từ `dma_axi64_reg_core0.v:159` sang `dma_axi64_reg.v:301`, nên `dma_axi64_reg_core0` thành module tổ hợp thuần:

```verilog
// GỐC                                         // LOW POWER
else if (wr_joint)                             else if (rsp_act)
  joint_mode <= #1 pwdata[0];                    joint_mode0 <= #1 wr_joint0 ? pwdata[0] : joint_mode0;
```

Điều kiện mới có thêm `pclken` nhưng không đổi hành vi, vì `dma_axi64_apb_mux` đã AND `pclken` vào `psel` trước khi giải mã.

#### 7. Thanh ghi lệnh CMD_LINE0..3 (`ch_reg`)

```verilog
// GỐC  dma_axi64_core0_ch_reg.v:350
else if (wr_cmd_line0) rd_start_addr <= #1 pwdata[32-1:0];
else if (load_wr0)     rd_start_addr <= #1 load_wdata[32-1:0];
```

```verilog
// LOW POWER  dma_axi64_core0_ch_reg.v:367
assign cmd_wr     = gpwrite & sel_cmd;
assign cmd_act    = cmd_wr | load_wr;                                     // gate cha chung cho 4 dòng
assign cmd_sel[0] = (load_wr & load_wr_cycle0) | (line[0] & (cmd_wr | (~load_wr)));
else if (cmd_act)
  if (cmd_sel[0])
    rd_start_addr <= #1 cmd_wr & line[0] ? pwdata[32-1:0] : load_wdata[32-1:0];
```

Thứ tự ưu tiên giữ nguyên: APB thắng command list khi ghi cùng lúc.

#### 8. Thanh ghi tĩnh và điều khiển

```verilog
// GỐC                                         // LOW POWER  dma_axi64_core0_ch_reg.v:404
assign wr_static_line0 =                       assign static_act    = gpwrite & sel_static;
  gpwrite & gpaddr == STATIC_LINE0;            assign static_sel[0] = (~gpaddr[5]) & line[0];
else if (wr_static_line0)                      else if (static_act)
  begin                                          if (static_sel[0])
    rd_burst_max_size_reg <= ...;                  begin
                                                     rd_burst_max_size_reg <= ...;
```

Giải mã địa chỉ được chia theo tầng: ghi, rồi nhóm thanh ghi, rồi dòng. `ch_enable` và `int_enable` được viết chung một khối:

```verilog
// LOW POWER  dma_axi64_core0_ch_reg.v:490
ch_enable  <= #1 wr_ch_enable  ? pwdata[0]           : ch_enable;
int_enable <= #1 wr_int_enable ? pwdata[INT_NUM-1:0] : int_enable;
```

#### 9. Cờ trạng thái và bộ đếm của kênh

Bản gốc viết mỗi cờ một khối `always`; phần lớn luôn nhận clock vì nhóm chỉ có 1 bit. Bản mới gom 13 cờ thành một nhóm (K2, K3).

```verilog
// GỐC (một trong nhiều khối tương tự)
else if (ch_update)                    rd_ch_in_prog <= #1 1'b1;
else if (fifo_underflow | fifo_overflow) rd_ch_in_prog <= #1 1'b0;
else if (rd_ch_end & clken)            rd_ch_in_prog <= #1 1'b0;
```

```verilog
// LOW POWER
assign sts_act           = act | gpwrite | ch_start;                      // dma_axi64_core0_ch_reg.v:497
assign rd_ch_in_prog_nxt = ch_update | (rd_ch_in_prog & (~fifo_error) & (~(rd_ch_end & clken)));
assign prog_en           = {ch_update_nxt, ..., rd_ch_in_prog_nxt, ...} != {ch_update, ..., rd_ch_in_prog, ...};
else if (sts_act)
  if (prog_en)
    begin  ch_update <= #1 ch_update_nxt;  ...  rd_ch_in_prog <= #1 rd_ch_in_prog_nxt;  ...  end
```

`sts_act` gồm cả `gpwrite` và `ch_start` để không mất chu kỳ ghi đầu tiên, khi `act` còn đang tắt. Bộ đếm ngắt không nạp khi tăng và giảm cùng lúc:

```verilog
// GỐC                                         // LOW POWER
else if ((ch_end_int & clken) | ch_end_clear)  assign int_counter_en = wr_ch_start |
  int_counter_reg <= #1 int_counter_reg                 ((ch_end_int & clken) ^ ch_end_clear);
    + (ch_end_int & clken) - ch_end_clear;
```

#### 10. Trạng thái ngắt thô (`prgen_rawstat`)

```verilog
// GỐC  prgen_rawstat.v:68  (13 bit, clock mọi chu kỳ)
else
  rawstat <= #1 (rawstat | int_bus | write_bus) & (~clear_bus);
```

```verilog
// LOW POWER  prgen_rawstat.v:66
assign rawstat_en = write | clear | (|(int_bus & (~rawstat)));    // chỉ khi có bit mới
else if (act)
  if (rawstat_en)
    rawstat <= #1 rawstat_nxt;
```

#### 11. Giới hạn kích thước burst (`ch_reg_size`)

```verilog
// GỐC  dma_axi64_core0_ch_reg_size.v:87       // LOW POWER  dma_axi64_core0_ch_reg_size.v:85
else if (update)                               assign burst_max_size_en = update & (burst_max_size_nxt != burst_max_size);
  burst_max_size <= #1                         else if (act)
    burst_max_size_pre > MAX_BURST               if (burst_max_size_en)
      ? MAX_BURST : burst_max_size_pre;            burst_max_size <= #1 burst_max_size_nxt;
```

Ở joint mode `update` giữ mức 1 liên tục, nên bản gốc nạp lại cùng giá trị ở mọi chu kỳ.

#### 12. Chọn kênh APB (`channels_apb_mux`)

```verilog
// GỐC                                         // LOW POWER
else if (psel & (~penable))                    assign sel_en = psel ? (~penable) : pclken & (|paddr_sel_d);
  paddr_sel_d <= #1 paddr_sel;                 else if (sel_en)
else if ((~psel) & pclken)                       paddr_sel_d <= #1 psel ? paddr_sel : 3'b000;
  paddr_sel_d <= #1 3'b000;
```

Khi đã bằng 0 thì không nạp 0 lặp lại.

### 3.3 Lõi: watchdog và bộ điều phối

#### 13. Watchdog (`core0_wdt`)

```verilog
// GỐC  dma_axi64_core0_wdt.v:92  (11 bit, clock mọi chu kỳ)
else if (advance | idle) counter <= #1 {`WDT_BITS{1'b1}};
else                     counter <= #1 counter - 1'b1;
```

```verilog
// LOW POWER  dma_axi64_core0_wdt.v:86
assign lo_en = reload ? (~(&counter_lo)) : 1'b1;                  // 3 bit thấp
assign hi_en = reload ? (~(&counter_hi)) : (counter_lo == 'd0);   // 8 bit cao, 1/8 số nhịp
else if (act)
  if (hi_en)
    counter_hi <= #1 reload ? {HI{1'b1}} : counter_hi - 1'b1;
```

Con trỏ `wdt_ch_num` 3 bit cố ý không nằm dưới `core_act`. Nó vẫn quay khi nghỉ như bản gốc, vì vị trí của nó quyết định chu kỳ báo timeout.

#### 14. FSM điều phối (`core0_ctrl`)

```verilog
// GỐC  dma_axi64_core0_ctrl.v:262             // LOW POWER  dma_axi64_core0_ctrl.v:266
else                                           assign ctl_en = {ns, joint_ctrl_nxt} != {ps, joint_ctrl_reg};
  ps <= #1 ns;                                 else if (act)
                                                 if (ctl_en)
                                                   begin ps <= #1 ns; joint_ctrl_reg <= #1 joint_ctrl_nxt; end
```

`tokens_counter` và `delay_counter` có enable riêng `tokens_en`, `delay_en`. Logic trạng thái kế tiếp `ns` không đổi.

### 3.4 Kênh: địa chỉ, kích thước, đếm outstanding

#### 15. Cờ của kênh (`core0_ch`)

```verilog
// GỐC                                         // LOW POWER  dma_axi64_core0_ch.v:780
prgen_delay #(1) delay_rd_clr (                assign flags_chg = {idle_pre, rd_clr_outs_d_pre, ...} !=
  .din(rd_clr), .dout(rd_clr_d), ...);                             {idle,     rd_clr_outs_d,     ...};
prgen_delay #(1) delay_idle (                  assign flags_en  = flags_chg | periph_chg;
  .din(idle_pre), .dout(idle), ...);           else if (act)
// + 5 khối always 1 bit                         if (flags_en)
                                                   begin idle <= #1 idle_pre; ... end      // 12 cờ
```

`periph_chg` không được tính vào `busy`: yêu cầu ngoại vi không đánh thức kênh đang dừng. Khi kênh khởi động, `periph_ready` được cập nhật lại trước khi dùng.

#### 16. Dùng chung chuỗi trễ `ch_update` (`ch_calc`)

```verilog
// GỐC  dma_axi64_core0_ch_calc.v:105  (lặp lại ở calc_rd, calc_wr; ch_reg có thêm 1 bản)
prgen_delay #(1) delay_calc0 (.din(ch_update),    .dout(ch_update_d),  ...);
prgen_delay #(1) delay_calc1 (.din(ch_update_d),  .dout(ch_update_d2), ...);
prgen_delay #(1) delay_calc2 (.din(ch_update_d2), .dout(ch_update_d3), ...);
```

```verilog
// LOW POWER: một bản duy nhất trong ch_reg (thuộc nhóm prog_en), đưa sang ch_calc qua cổng
input ch_update_d;
input ch_update_d2;
input ch_update_d3;
```

Cờ `single` cũng chuyển từ `ch_calc` sang nhóm cờ của `ch_calc_size`.

#### 17. Địa chỉ burst (`ch_calc_addr`)

```verilog
// GỐC  dma_axi64_core0_ch_calc_addr.v:75
else if (load_in_prog)        burst_addr <= #1 load_addr;        // nạp mọi chu kỳ trong lúc tải lệnh
else if (ch_update_d)         burst_addr <= #1 start_addr;
else if (burst_start & incr)  burst_addr <= #1 burst_addr + burst_size;
```

```verilog
// LOW POWER  dma_axi64_core0_ch_calc_addr.v:62
assign burst_addr_en = load_in_prog ? load_addr_en : ch_update_d | (burst_start & incr);
else if (act)
  if (burst_addr_en)
    burst_addr <= #1 load_in_prog ? load_addr : ch_update_d ? start_addr : burst_addr + burst_size;
```

`load_addr_en = ~load_addr_held` chỉ bật một lần cho mỗi địa chỉ lệnh mới.

#### 18. Kích thước burst và `prgen_min3`

Đây là khối luôn nhận clock lớn nhất của bản gốc: 32 bit `min3` và 16 bit `burst_size` cho hai chiều.

```verilog
// GỐC  prgen_min3.v:76                        // GỐC  dma_axi64_core0_ch_calc_size.v
else                                           else
  begin                                          burst_size <= #1 burst_size_pre2;
    min_ab <= #1 min_ab_pre;
    min_c  <= #1 c;
  end
```

```verilog
// LOW POWER
assign operand_chg   = burst_addr_en | ch_update | burst_start | burst_max_size_chg;  // dma_axi64_core0_ch_calc.v:102
assign min3_en       = operand_chg_d | joint_chg;                // 1 nhịp sau khi toán hạng đổi
assign burst_size_en = burst_size_nxt != burst_size;             // dma_axi64_core0_ch_calc_size.v:224
else if (act)
  if (en) begin min_ab <= #1 min_ab_pre; min_c <= #1 c; end      // prgen_min3.v:75
```

`operand_chg` phải liệt kê đủ mọi nguồn làm đổi ba toán hạng (`burst_addr`, `burst_max_size`, `x_remain`). Tôi đã đối chiếu và danh sách hiện tại đủ.

#### 19. FSM joint (`ch_calc_joint`)

```verilog
// GỐC  dma_axi64_core0_ch_calc_joint.v:263    // LOW POWER  dma_axi64_core0_ch_calc_joint.v:262
else if (joint_update) ps <= #1 IDLE;          assign ps_nxt = joint_update ? IDLE : ns;
else                   ps <= #1 ns;            assign busy   = {ps_nxt, joint_ready_out_nxt} != {ps, joint_ready_out};
                                               else if (act)
                                                 if (busy) begin ps <= #1 ps_nxt; ... end
```

#### 20. Phần còn lại của buffer (`ch_offsets`)

```verilog
// GỐC  dma_axi64_core0_ch_offsets.v:98        // LOW POWER  dma_axi64_core0_ch_offsets.v:89
else if (ch_update | go_next_line)             assign remain_en = ch_update | x_update | ch_end_pre;
  x_remain <= #1 x_size;                       else if (act)
else if (burst_start & (~load_req_in_prog))      if (remain_en)
  x_remain <= #1 x_remain - burst_size;            begin x_remain <= ...; ch_end <= ...; end
// ch_end ở khối always riêng
```

#### 21. Outstanding và timeout đáp ứng (`ch_outs`)

```verilog
// GỐC  dma_axi64_core0_ch_outs.v:87
else if (cmd | clr)   outs    <= #1 outs_pre;
else if (|outs)       counter <= #1 counter - 1'b1;               // 10 bit
```

```verilog
// LOW POWER  dma_axi64_core0_ch_outs.v:95
assign outs_en = (cmd ^ clr) | (stall_nxt ^ stall);               // cmd và clr cùng lúc: outs không đổi
assign cnt_act = clr | (~outs_empty);
assign hi_en   = clr ? (~(&counter_hi)) : (counter_lo == 'd0);
else if (act)
  if (cnt_act)
    if (lo_en)
      counter_lo <= #1 clr ? {LO{1'b1}} : counter_lo - 1'b1;      // 3 + 7 bit
```

#### 22. Theo dõi mức FIFO (`ch_remain`)

```verilog
// GỐC  dma_axi64_core0_ch_remain.v:89  (28 bit, clock mọi chu kỳ)
else if (rd_burst_qual) rd_burst_size_valid <= #1 rd_burst_size;
else                    rd_burst_size_valid <= #1 {8{1'b0}};
```

```verilog
// LOW POWER  dma_axi64_core0_ch_remain.v:87
assign rd_size_en = rd_burst_qual | rd_size_pend;                 // nhịp nạp và nhịp xóa
assign gap_en     = ch_update | rd_size_pend | wr_transfer;
else if (act)
  if (rd_size_en)
    rd_burst_size_valid <= #1 {8{rd_burst_qual}} & rd_burst_size;
```

#### 23. Mux ngoại vi (`ch_periph_mux`)

Module thành tổ hợp thuần. Thanh ghi `periph_ready` chuyển lên nhóm cờ của kênh (mục 15).

```verilog
// GỐC  dma_axi64_core0_ch_periph_mux.v:70     // LOW POWER  dma_axi64_core0_ch_periph_mux.v:48
periph_clr[periph_num] =                       assign periph_clr_full =
  clr & clr_valid & clken;                       {{31{1'b0}}, clr & clr_valid & clken} << periph_num;
prgen_delay #(1) delay_ready (                 assign periph_clr = periph_clr_full[31:1];
  .din(periph_ready_pre), ...);                assign periph_ready_pre = periph_req_full[periph_num];
```

Cách dịch bit cũng bỏ được phép ghi ra ngoài dải khi `periph_num = 0` (vector chỉ có bit 31..1).

### 3.5 Kênh: FIFO dữ liệu

#### 24. Bộ nhớ FIFO theo byte lane (`ch_fifo`)

```verilog
// GỐC  dma_axi64_core0_ch_fifo.v:61  (đọc, sửa, ghi cả 64 bit)
assign DIN_BitSEL = (Mem[WR_ADDR] & ~BitSEL) | (DIN & BitSEL);
always @(posedge CLK)
  if (WR) Mem[WR_ADDR] <= #1 DIN_BitSEL;
```

```verilog
// LOW POWER  dma_axi64_core0_ch_fifo.v:70  (4 hàng x 8 lane)
always @(posedge CLK)
  if (wr_act)
    if (row_wr)                    // WR & (WR_ADDR == r)
      if (byte_sel)                // BSEL[b]
        byte_q <= #1 DIN[b*8 +: 8];
```

Bỏ được mux đọc 64 bit phục vụ phép ghi. Lane không được chọn không nhận clock. Đổi lại, số gate lá của khối tăng từ 4 lên 32.

#### 25. Con trỏ và mức đầy (`ch_fifo_ptr`)

```verilog
// GỐC  dma_axi64_core0_ch_fifo_ptr.v:94       // LOW POWER  dma_axi64_core0_ch_fifo_ptr.v:88
else if (ch_update)                            assign wr_ptr_en = ch_update | slice_wr;
  wr_ptr <= #1 {5{1'b0}};                      else if (act)
else if (slice_wr)                               if (wr_ptr_en)
  wr_ptr <= #1 wr_ptr_pre;                         wr_ptr <= #1 ch_update ? {5{1'b0}} : wr_ptr + slice_wsize;
```

`rd_ptr` và `rd_line_remain` gộp chung một khối, `fullness` gộp với 3 cờ trạng thái. `joint_delay` bị bỏ vì không nơi nào dùng.

#### 26. Căn chỉnh ghi (`ch_wr_slicer`)

```verilog
// GỐC  dma_axi64_core0_ch_wr_slicer.v:149     // LOW POWER  dma_axi64_core0_ch_wr_slicer.v:215,250
else if (fifo_wr)                              assign leftover = slice_wsize_pre != join_wsize;
  align_wdata_d <= #1 align_wdata;             assign align_en = fifo_wr & leftover;
                                               assign wr_act   = act & wr_act_reg;     // gate của đường ghi
                                               else if (wr_act)
                                                 if (align_en)
                                                   align_wdata_d <= #1 align_wdata;
```

- `align_wdata_d` (64 bit) chỉ nạp khi beat còn byte dư cho dòng sau. Với truyền thẳng hàng nó không nhận clock.
- `wr_act_reg` bật trước dữ liệu một nhịp, nhờ `fifo_wr_lead` lấy từ `RVALID & RREADY`.

#### 27. Căn chỉnh đọc (`ch_rd_slicer`)

```verilog
// GỐC                                         // LOW POWER  dma_axi64_core0_ch_rd_slicer.v:186
prgen_delay #(1) delay_fifo_rd0 (...);         assign rd_act_nxt = slice_rd_pre | slice_rd;
prgen_delay #(2) delay_fifo_rd_valid (...);    assign rd_act     = act & rd_act_reg;
always ... else                                else if (act)
  begin                                          if (ctl_en)        // 1 nhóm cho toàn bộ pipeline
    rd_align_valid <= #1 rd_align_valid_pre;       begin fifo_rd_d <= #1 fifo_rd; ... end
    rd_align_d     <= #1 rd_align_valid;       else if (rd_act)
  end                                            if (slice_rd_d)
else if (slice_rd_d)                               next_rdata <= #1 next_rdata_pre;
  next_rdata <= #1 next_rdata_pre;
```

### 3.6 AXI master

#### 28. Kênh lệnh (`axim_cmd`)

```verilog
// GỐC                                         // LOW POWER  dma_axi64_core0_axim_cmd.v:138
prgen_delay #(1) delay_high_addr (...);        assign flags_en = {high_addr_pre, cross_start, next_burst_nxt, ...} !=
prgen_delay #(1) delay_cross_start (...);                        {high_addr,     cross_start_d, next_burst,   ...};
prgen_delay #(1) delay_cmd_line (...);         else if (act)
// + 3 khối always 1 bit                         if (flags_en) begin ... 6 cờ ... end
```

```verilog
// GỐC  dma_axi64_core0_axim_cmd.v:232
AADDR <= #1 {AADDR[32-1:12], {12{1'b1}}} + 1'b1;          // cộng 32 bit
// LOW POWER  dma_axi64_core0_axim_cmd.v:249
AADDR <= #1 next_burst_start ? {AADDR[32-1:12] + 1'b1, {12{1'b0}}} : AADDR_pre;   // cộng 20 bit
```

`AADDR` và `ALEN` dùng chung `addr_en`. `burst_reach` chỉ nạp khi giá trị đổi. Trong bản gốc nó nạp mọi chu kỳ khi địa chỉ ở 256 byte cuối của trang 4KB.

#### 29. Nhận dữ liệu đọc (`axim_rd`)

```verilog
// GỐC  dma_axi64_core0_axim_rd.v:134          // LOW POWER  dma_axi64_core0_axim_rd.v:152
else if (RVALID)                               assign rbeat_en = RVALID & RREADY_out;
  begin                                        else if (act)
    RDATA_d <= #1 RDATA;                         if (rbeat_en)
    ...                                            begin RDATA_d <= #1 RDATA; ... end
```

Khi `RREADY = 0`, bản gốc vẫn nạp lại 67 bit ở mỗi chu kỳ. `RREADY`, `RVALID_d` và `load_wr_cycle` gộp thành một nhóm 4 bit.

#### 30. Phân phối dữ liệu đọc (`axim_rdata`)

`load_wr_cycle` chuyển sang `axim_rd`. Bốn thanh ghi báo hết dòng gộp vào `line_busy`:

```verilog
// GỐC                                         // LOW POWER
prgen_delay #(1) delay_clr (                   assign line_busy = rd_clr_line_pre | rd_clr_line_pre_d | rd_clr_line;
  .din(rd_clr_line_pre), ...);                 else if (act)
prgen_delay #(1) delay_clr2 (...);               if (line_busy) begin ... end
```

Nhóm này chỉ có tác dụng khi build có block mode. Ở build hiện tại nó là hằng số 0 và bị tối ưu bỏ.

#### 31. Đáp ứng (`axim_resp`)

```verilog
// GỐC  dma_axi64_core0_axim_resp.v:95         // LOW POWER  dma_axi64_core0_axim_resp.v:78
prgen_delay #(1) delay_clr      (...);         assign pulse_en = resp_pop | clr;    // nhịp bật và nhịp tắt
prgen_delay #(1) delay_clr_last (...);         else if (act)
prgen_delay #(1) delay_slverr   (...);           if (pulse_en)
prgen_delay #(1) delay_decerr   (...);             begin clr <= #1 resp_pop; slverr <= ...; ... end
```

#### 32. Bộ đếm timeout (`axim_timeout`)

```verilog
// GỐC  dma_axi64_core0_axim_timeout.v:67      // LOW POWER  dma_axi64_core0_axim_timeout.v:70
else if (VALID & READY)                        assign lo_en = READY ? (~(&counter_lo)) : 1'b1;
  counter <= #1 {`TIMEOUT_BITS{1'b1}};         assign hi_en = READY ? (~(&counter_hi)) : (counter_lo == 'd0);
else if (VALID)                                else if (act)
  counter <= #1 counter - 1'b1;                  if (VALID)
                                                   if (lo_en) counter_lo <= ...;
```

Giao dịch được nhận ngay nhịp đầu không làm bộ đếm nhận clock.

#### 33. Đáp ứng ghi (`axim_wr`)

```verilog
// GỐC  dma_axi64_core0_axim_wr.v:118          // LOW POWER  dma_axi64_core0_axim_wr.v:229
prgen_delay #(1) delay_bvalid (                assign bresp_en = BVALID | BVALID_d;
  .din(BVALID), .dout(BVALID_d), ...);         else if (act)
else if (BVALID)                                 if (bresp_en)
  BRESP_d <= #1 BRESP;                             begin BVALID_d <= #1 BVALID;
                                                         BRESP_d  <= #1 BVALID ? BRESP : BRESP_d; end
```

#### 34. Dữ liệu ghi (`axim_wdata`)

```verilog
// GỐC  dma_axi64_core0_axim_wdata.v:241       // LOW POWER  dma_axi64_core0_axim_wdata.v:397
else if (wr_transfer_pre)                      assign size_en = wr_transfer_pre & (rd_in_count == 'd0);
  begin                                        else if (act)
    wr_transfer_num  <= ...;                     if (size_en)
    wr_transfer_size <= ...;                       begin wr_transfer_num <= ...; wr_transfer_size <= ...; end
  end
```

- Kích thước truyền không đổi trong một burst nên chỉ nạp ở beat đầu.
- Bộ đếm beat `rd_out_count`, `rd_in_count` không nhận clock với burst một beat.
- Thanh ghi `last_channel` và `cmd_pop_d` bị bỏ vì không nơi nào dùng.

### 3.7 Thư viện prgen

#### 35. FIFO chung (`prgen_fifo`)

```verilog
// GỐC  (1 khối cho dout + dout_empty, ghi mảng bằng chỉ số)
always @(posedge clk)
  if (fifo_push)
    fifo[ptr_in] <= #1 din;
```

```verilog
// LOW POWER  prgen_fifo.v:167
always @(posedge clk)                          // mỗi hàng một khối generate
  if (act)
    if (fifo_push)
      if (row_sel)                             // ptr_in == gi
        row_q <= #1 din;
```

`ptr_in`, `ptr_out`, `fullness` và `dout_empty` gộp vào nhóm `ctl_en = push | pop`. Trong bản gốc `dout_empty` luôn nhận clock, còn con trỏ 2 bit của các FIFO nhỏ quá hẹp để gate.

#### 36. Joint stall (`prgen_joint_stall`, `prgen_stall`)

```verilog
// GỐC                                         // LOW POWER  prgen_joint_stall.v:101
prgen_delay #(2) delay_joint_fifo_rd (...);    assign flags_en = {rd_transfer_joint, rd_transfer_joint_d, ...} !=
prgen_delay #(1) delay_joint_not_ready (...);                    {rd_transfer_joint_d, rd_transfer_joint_d2, ...};
always ... joint_stall_reg ...                 assign joint_stall_lead = joint_stall_nxt ^ joint_stall_reg;
```

`joint_stall_lead` đánh thức AXI read master trước khi `joint_stall` đổi giá trị. `prgen_stall` có thêm `act` và gộp enable thành `count_en = stall ? din : pend`.

### 3.8 Logic bị bỏ

| Thành phần | File gốc | Lý do |
|---|---|---|
| 39 instance `prgen_delay` | toàn bộ | thay bằng thanh ghi viết trực tiếp để gom nhóm được |
| `last_channel`, `cmd_pop_d` | `axim_wdata` | không ai đọc |
| `joint_delay_reg`, `joint_in_prog_d` | `ch_fifo_ptr` | ngõ ra không dùng |
| `frame_width_diff`, `go_next_line_d` | `ch_calc_addr` | hằng số 0 khi không có block mode |
| `int_proc_num_reg`, `ch_retry_wait_reg`, `fifo_wdata_d` và một số net | `ch_reg`, `ch_fifo_ctrl` | khai báo nhưng không dùng |

---

## 4. Clock gating tree

### 4.1 Bản gốc

![Cây clock gating bản gốc](images/cg_tree_orig.svg)

Dạng rút gọn, số trong ngoặc là số flip-flop phía sau:

```
clk (2142)
|- không gate: luôn nhận clock .......... (186)  min3, ch_remain, burst_size, int_rawstat, wdt, FSM, cờ
|- không gate: nhóm < 3 bit ............. ( 46)
|- 62 CG lá nối thẳng clk ............... (1038) slicer, burst_addr, CMD_LINE, prdata, periph_req, AADDR, WDATA ...
|- CG push data_fifo .................... (387)
|  |- CG ~ptr_in[2] -> 4 CG hàng ........ (256)
|  |- CG ptr_in[2] & ~ptr_in[1] -> 2 CG   (128)
|  `- CG ptr_in ......................... (  3)
|- CG slice_wr_fifo ..................... (256)
|  |- CG ~slice_wr_ptr[4] -> 2 CG hàng .. (128)
|  `- CG  slice_wr_ptr[4] -> 2 CG hàng .. (128)
|- CG gpwrite & bit địa chỉ chung ....... ( 70)  STATIC_LINE, int_enable
|- CG RVALID_d & ~RID[3] ................ ( 68)  align_wdata_d
|- CG AWREADY & AWVALID ................. ( 63)  cmd_fifo, cmd_data_fifo
`- CG ps / AR handshake / ~data_empty ... ( 28)  12 + 9 + 7
```

Đặc điểm:

- Các tầng trên xuất hiện **ngẫu nhiên**: chúng là phần chung của giải mã địa chỉ hoặc con trỏ FIFO, không phải điều kiện "khối đang nghỉ".
- 70 gate nối thẳng vào `clk`, nên phần gần gốc của cây clock không bao giờ dừng.
- Khi DMA nghỉ, khoảng 260 flip-flop vẫn nhận clock: 186 luôn chạy, 64 của hai `prdata`, 3 của `wdt_ch_num`, 3 của `paddr_sel_d` và vài cờ.
- Ba clock gate của TRM 4.16 không có tín hiệu điều khiển riêng. Thanh ghi cấu hình chỉ có enable ghi thông thường, còn lõi và khối đáp ứng APB không dừng khi nghỉ.

### 4.2 Bản low power

![Cây clock gating bản low power](images/cg_tree_new.svg)

```
clk (2176)
|- không gate ........................... (  18)  4 cờ act, INT, pslverr1, nhóm < 3 bit (12)
|- CG core_act .......................... (1802)  TRM 4.16, clock gate 1
|  |- CG ch_act ......................... ( 888)
|  |  |- CG wr_act ...................... ( 462)  35 CG lá: slicer ghi + 32 byte lane
|  |  |- CG rd_act ...................... ( 128)   2 CG lá: DOUT, next_rdata
|  |  |- CG cnt_act (x2), burst_max_size_update ( 36)
|  |  `- CG lá .......................... ( 262)  địa chỉ, kích thước, remain, outs, con trỏ, cờ
|  |- CG wrm_act ........................ ( 702)
|  |  |- CG fifo_push -> 6 CG hàng ...... ( 384)  data_fifo
|  |  |- CG AWVALID -> 8 CG ............. (  73)  cmd_fifo, cmd_data_fifo, timeout AW
|  |  |- CG WVALID, CG joint_req_out .... (  25)
|  |  `- CG lá .......................... ( 220)  AWADDR, WDATA, điều khiển FIFO, cờ
|  |- CG rdm_act ........................ ( 175)  RDATA_d, ARADDR, resp_fifo, timeout AR
|  `- 8 CG lá ........................... (  37)  wdt.counter, ctrl rd / wr
|- CG periph_act ........................ (  62)  TRM 4.16, clock gate 2
|- CG rsp_act (gốc pclken) .............. (  70)  TRM 4.16, clock gate 2 và 3: prdata, cờ đáp ứng
|- CG cmd_act ........................... ( 106)  TRM 4.16, clock gate 3
|- CG gpwrite ........................... (  70)  TRM 4.16, clock gate 3: STATIC_LINE, int_enable
|- CG sts_act ........................... (  42)  trạng thái, ngắt, bộ đếm của kênh
`- 2 CG lá .............................. (   6)  paddr_sel_d, wdt_ch_num
```

Yosys được đặt giới hạn 4 tầng. RTL lồng sâu hơn ở FIFO kênh (`core_act`, `ch_act`, `wr_act`, hàng, byte lane), nên công cụ cho phép 5 tầng có thể tách thêm một mức.

### 4.3 Cách sinh các cờ hoạt động

```
 ghi APB (cfg_wr, gpwrite) ----------------------------+
 ch_in_prog, load_in_prog, thanh ghi kênh vừa đổi -----+--> ch_busy --+
                                                                      |
 rd_ch_in_prog, burst_addr/size đổi --> ch_rd_wake --+                |
 lệnh AR, đáp ứng, RVALID ------------> rdm_busy ----+--> rdm_nxt ----+--> ch_nxt --+
 joint_stall sắp đổi -------> joint_stall_lead ------+       |        |      |      |
                                                             v        |      v      +--> core_nxt
 wr_ch_in_prog, burst_addr/size đổi --> ch_wr_wake --+    rdm_act     |    ch_act   |       |
 lệnh AW, FIFO, BVALID ---------------> wrm_busy ----+--> wrm_nxt ----+             |       v
                                                             |          ctrl_busy --+    core_act
                                                             v          wdt_busy ---+
                                                          wrm_act
```

Mỗi mũi tên xuống `*_act` là một thanh ghi. Quan hệ bao hàm `rdm_nxt, wrm_nxt ⊆ ch_nxt ⊆ core_nxt` bảo đảm gate cha luôn mở khi gate con mở.

### 4.4 So sánh hai cây

| Tiêu chí | Bản gốc | Low power |
|---|---|---|
| Nguồn của tầng trên | phần chung của giải mã địa chỉ, con trỏ | cờ hoạt động có tên, là thanh ghi |
| Gate nối vào `clk` | 70 | 8 |
| Dừng cả lõi khi nghỉ | không | có, `core_act` phủ 1802 FF (82,8 %) |
| Tách kênh / đọc / ghi | không | có: `ch_act`, `rdm_act`, `wrm_act`, `wr_act`, `rd_act` |
| FIFO kênh | 4 gate, 64 bit | 32 gate, 8 bit, theo byte lane |
| Bộ đếm timeout / watchdog | nguyên khối 10 và 11 bit | tách 3 + 7 và 3 + 8 bit |
| Số tầng của phần lớn FF | 1 (48,5 %) | 4 (55,0 %) |

Mức clock tới flip-flop, tính lại từ log regression có sẵn `verify/uvm_new_ls_gated/summary.txt` (netlist Yosys đã chèn gate):

| Tập test | Chu kỳ | FF nhận clock: gốc | FF nhận clock: low power | Xung tại clock gate mỗi chu kỳ: gốc / low power |
|---|---:|---:|---:|---:|
| Cả 41 lần chạy (số trong README) | 1 980 184 | 16,08 % | 2,41 % | 11,2 / 9,1 |
| **Bỏ `dma_joint_4k_test`** | 452 409 | **19,10 %** | **6,74 %** | 14,8 / 21,0 |
| Chỉ 18 lần chạy có tải truyền liên tục | 244 123 | 20,44 % | 8,24 % | 16,4 / 23,8 |

`dma_joint_4k_test` tái hiện lỗi DMA-001 làm treo kênh. Test này chiếm 77 % tổng số chu kỳ và gần như không có truyền dữ liệu.

---

## 5. Đánh giá

### 5.1 Tương đương chức năng

Các điểm dễ sai đã được soát tĩnh và không thấy vấn đề:

| Điểm soát | Kết luận |
|---|---|
| `joint_mode0` có thêm điều kiện `pclken` | tương đương, `psel` đã AND `pclken` từ `apb_mux` |
| Chu kỳ ghi APB đầu tiên khi kênh đang dừng | không mất: thanh ghi cấu hình không phụ thuộc `act`; `sts_act` gồm `gpwrite` và `ch_start` |
| `RDATA_d` không nạp khi `RREADY = 0` | an toàn, beat chỉ được dùng khi `RVALID_d & RREADY` |
| `align_wdata_d` chỉ nạp khi có byte dư | an toàn, giá trị cũ chỉ được chọn khi `append = 1` |
| `wr_transfer_size` chỉ nạp ở beat đầu | an toàn, `WID_data` không đổi trong một burst |
| Ưu tiên giữa các nhánh `if / else if` khi đổi thành biểu thức `_nxt` | giữ nguyên ở mọi khối đã sửa |
| `prgen_stall`: `din` và `pend` cùng lúc khi không stall | giữ nguyên hành vi gốc (vẫn giảm 1) |
| Lỗi có sẵn trong `BUG_LIST.md` | không bị sửa, đúng phạm vi đã thống nhất |

Một số thanh ghi nội bộ có giá trị khác bản gốc ở những chu kỳ không ai đọc (`RDATA_d`, `align_wdata_d`). Khi so waveform nội bộ cần bỏ qua các chênh lệch này.

Log có sẵn ghi 0 sai khác lockstep trên 1 980 184 chu kỳ và 1 055 684 chu kỳ seed ngẫu nhiên. Tôi không chạy lại các test đó.

### 5.2 Vấn đề và rủi ro

| ID | Mức | Vấn đề | Đề xuất |
|---|---|---|---|
| V1 | Trung bình | Đáp ứng AXI đến lúc AXI master đang nghỉ bị mất | ghi thành ràng buộc tích hợp |
| V2 | Trung bình | Enable dạng so sánh nằm trên đường tới clock gate | kiểm tra timing sớm |
| V3 | Thấp | `tokens_counter` 12 FF không có tác dụng nhưng bị giữ lại | bỏ khỏi build 1 kênh |
| V4 | Trung bình | Lợi ích phụ thuộc tùy chọn của Power Compiler | bật gating nhiều tầng và xuyên phân cấp |
| V5 | Thấp | Nhiều gate nhỏ, xung tại clock gate tăng khi có tải | đo công suất trước khi chốt |
| V6 | Thấp | README nêu 2,41 % là số bị lệch | dùng 6,74 % |
| V7 | Thấp | Chú thích "dùng chung clock gate" không đúng với kết quả audit | sửa chú thích hoặc cách viết |
| V8 | Thấp | Gate chưa đóng khi kênh chờ | cải tiến sau |
| V9 | Thấp | `CG_CHECK` chưa phủ hết, `pclken` chưa được kích thích | bổ sung khi có đợt kiểm chứng sau |

**V1. Đáp ứng AXI ngoài giao dịch.** Khi `rdm_act = 0`, `RVALID` không được nạp ở chu kỳ đó vì `RVALID_d` nằm dưới `act`. Trong khi đó `RREADY` vẫn bằng 1 nên slave coi beat đã được nhận. `busy` chỉ mở gate từ chu kỳ sau. `BVALID` cũng vậy vì `BREADY` luôn bằng 1.

```verilog
// dma_axi64_core0_axim_rd.v
else if (act)              // act = 0: beat đầu tiên không được ghi nhận
  if (flags_en)
    RVALID_d <= #1 RVALID;
```

Slave tuân thủ AXI không gây ra trường hợp này, vì `resp_fifo` khác rỗng luôn giữ `busy = 1`. Tình huống thực tế cần tránh là reset riêng DMA trong khi slave còn nợ đáp ứng.

**V2. Timing.** `burst_size_en = (burst_size_nxt != burst_size)` nối tiếp chuỗi min3, chọn kích thước, mux joint rồi bộ so sánh 8 bit, sau đó mới tới chân EN. Tín hiệu này còn đi tiếp qua `ch_rd_wake`, `rdm_nxt`, `ch_nxt` tới `core_nxt`. Các đường tương tự gồm `reach_en`, `burst_max_size_en` và `flags_en` của `ch_calc_size`. Một số enable phụ thuộc trực tiếp ngõ vào `ARREADY`, `WREADY`, `RVALID`. Nếu vi phạm, có thể thay so sánh bằng điều kiện sự kiện, chấp nhận vài xung clock thừa.

**V3. `tokens_counter`.** Trong build 1 kênh, `ch_last` là hằng số 1 (`dma_axi64_core0_arbiter.v:99`) nên `tokens_remain` luôn bằng 1 và bộ đếm không ảnh hưởng gì. Với bản gốc, Yosys bỏ được 12 FF này. Ở bản mới `tokens_en` đi vào `act_busy`, rồi tới `core_act`, nên công cụ buộc phải giữ:

```verilog
// dma_axi64_core0_ctrl.v
assign act_busy = ctl_en | tokens_en | delay_en;
```

Trong 34 FF tăng thêm, 20 FF thuộc loại thanh ghi thừa mà bản gốc tối ưu bỏ được (12 FF này và 8 FF lẻ khác). Chỉ 14 FF là chức năng gating mới thật sự.

**V4. Công cụ tổng hợp.** Theo Power Compiler User Guide (trang 183 đến 187), `-num_stages` mặc định là 1, và gom enable xuyên phân cấp cần `compile_clock_gating_through_hierarchy = true` cùng boundary optimization. `act` đi qua nhiều cổng module, nên thiếu một trong hai thì cây ở mục 4.2 sẽ không hình thành. Toàn bộ số liệu cây trong tài liệu này là từ Yosys, chưa phải từ Power Compiler.

**V5. Chi phí của clock gate.** Tổng số gate tăng từ 116 lên 182; 42 gate lá chỉ lái từ 4 bit trở xuống. Khi có tải, số xung tại clock gate mỗi chu kỳ tăng từ 14,8 lên 21,0, đổi lại số xung tại flip-flop giảm từ khoảng 409 xuống 147. Cân đối vẫn có lợi rõ ràng, nhưng nhóm 3 đến 4 bit có thể không bù được chi phí của chính gate đó. Nên thử `-minimum_bitwidth` lớn hơn 3 và so công suất.

**V6. Số 2,41 %.** Xem bảng ở mục 4.4.

**V7. Dùng chung clock gate.** `joint_mode0` và `ch_enable` được viết dạng `q <= sel ? d : q` để đi chung nhóm. Yosys nhận ra mux giữ giá trị và tách thành enable riêng 1 bit, nên chúng rơi vào nhóm "nhỏ hơn 3 bit" và không được gate. `ch_end` và `BRESP_d` cũng vậy. Ảnh hưởng chỉ vài bit, nhưng chú thích tại `dma_axi64_reg.v` chưa đúng với kết quả này.

**V8. Chưa gate khi chờ.** `rd_wake` giữ mức 1 suốt thời gian `rd_ch_in_prog`, nên `rdm_act`, `ch_act` và `core_act` vẫn mở khi kênh chờ ngoại vi, bị pause hoặc bị treo. Lúc đó chỉ enable lá có tác dụng. Ngoài ra `ch_act` là một cờ chung cho cả 8 vị trí kênh; build nhiều kênh cần tách riêng từng kênh.

**V9. Độ phủ kiểm tra.** `ch_fifo` và khối thanh ghi `dma_axi64_reg` không có `CG_CHECK`. Macro chỉ in thông báo, nên script chạy test phải tự đếm lỗi. Hai testbench hiện có đều cố định `pclken = 1`. Đọc tĩnh cho thấy tỉ lệ `pclken` khác vẫn đúng, nhưng chưa có mô phỏng xác nhận.

Lưu ý chung: `scan_en` không được dùng ở cả hai bản. Khi chèn clock gate thật, chân test của gate phải được nối trong bước DFT.

### 5.3 Chấm điểm theo tiêu chí

| Tiêu chí | Nhận xét |
|---|---|
| Đúng TRM 4.16 | **Đạt.** Cả ba clock gate có mặt, bản gốc không có |
| Giữ hành vi gốc | **Đạt** theo review tĩnh, với ràng buộc V1 |
| Chất lượng gating | **Tốt.** 98,9 % FF sau từ 2 tầng gate; lõi dừng hẳn khi nghỉ |
| Sẵn sàng tổng hợp | **Có điều kiện.** RTL thuần, không latch hay logic trên clock; cần xử lý V2 và V4 |
| Dễ bảo trì | **Trung bình.** Điều kiện `operand_chg`, `*_wake`, `*_lead` phải cập nhật mỗi khi thêm thanh ghi; `CG_CHECK` giúp bắt một phần |
| Diện tích | Tăng nhẹ: +34 FF, +2,7 % cell tổ hợp, +66 clock gate |

**Thứ tự nên làm:** chạy thử tổng hợp để trả lời V2 và V4, đo công suất để quyết định V5, sau đó dọn V3, V6 và V7.

---

## Phụ lục: danh sách file

**File mới (1):** `dma_axi64_core0_act.v`

**Giống hệt bản gốc (13):** `dma_axi64_apb_mux`, `dma_axi64_ch_reg_params`, `dma_axi64_reg_params`, `dma_axi64_core0_arbiter`, `dma_axi64_core0_channels_mux`, `prgen_delay` (còn trong filelist nhưng không được dùng), `prgen_demux8`, `prgen_min2`, `prgen_mux8`, `prgen_or8`, `prgen_scatter8_1`, `prgen_swap_32`, `prgen_swap_64`

**Thay đổi (40):**

| Nhóm | File | Mục |
|---|---|---|
| Top và kết nối | `dma_axi64`, `dual_core`, `core0_top`, `core0`, `channels`, `ch_empty` (chỉ thêm cổng), `defines` | 1 đến 4 |
| Thanh ghi | `reg`, `reg_core0`, `ch_reg`, `ch_reg_size`, `channels_apb_mux`, `prgen_rawstat` | 5 đến 12 |
| Lõi | `core0_wdt`, `core0_ctrl` | 13, 14 |
| Kênh | `ch`, `ch_calc`, `ch_calc_addr`, `ch_calc_size`, `ch_calc_joint`, `ch_offsets`, `ch_outs`, `ch_remain`, `ch_periph_mux`, `prgen_min3` | 15 đến 23 |
| FIFO kênh | `ch_fifo`, `ch_fifo_ctrl` (chỉ nối dây), `ch_fifo_ptr`, `ch_wr_slicer`, `ch_rd_slicer` | 24 đến 27 |
| AXI master | `axim_cmd`, `axim_rd`, `axim_rdata`, `axim_resp`, `axim_timeout`, `axim_wr`, `axim_wdata` | 28 đến 34 |
| Thư viện | `prgen_fifo`, `prgen_joint_stall`, `prgen_stall` | 35, 36 |
