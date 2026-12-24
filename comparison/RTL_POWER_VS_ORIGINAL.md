# So sánh RTL: `rtl_power/rtl` và bản gốc `ip-cores/src/dma_axi64`

Câu hỏi chính: vì sao `rtl_power` cho power thấp hơn khi cả hai bản cùng chạy Design Compiler (DC) với `-no_boundary_optimization` và `-no_autoungroup`?

## 1. Kết luận

1. **Bản gốc có nhiều thanh ghi nhận clock ở mọi chu kỳ dù giá trị không đổi.** `rtl_power` thêm enable cho khoảng 260 bit như vậy. Trong bài test đã đo, chúng giảm từ gần 100% xuống trung bình khoảng 12% số chu kỳ có clock.
2. **Mọi enable mới đều nằm trọn trong một module.** Vì vậy chúng vẫn dùng được khi DC không được tối ưu qua ranh giới module.
3. **Các flop lẻ 1–2 bit được gom thành nhóm từ 3 bit trở lên và có enable chung**, đủ điều kiện để DC chèn clock gate. Ở bản gốc chúng không có enable (`prgen_delay`), hoặc mỗi cờ 1 bit có một enable riêng.
4. **Phần thêm vào nhỏ:** khoảng 31 clock gate và 2,4% cổng logic theo mô hình Yosys.

Average number of stages giảm từ 1.9 xuống 1.8 nhưng power vẫn giảm. Average chỉ đếm số clock gate nối tiếp, không đo số xung clock bị chặn (mục 5).

### Mức chắc chắn

| Nội dung | Nguồn | Mức tin cậy |
|---|---|---|
| Khác biệt RTL | So sánh trực tiếp hai thư mục | Chắc chắn |
| Tỉ lệ thời gian enable mở | Đo từ VCD có sẵn của `rtl_power`, một bài test, 21.748 chu kỳ | Đúng cho bài test đó |
| Số bit được gate, số clock gate | Mô hình Yosys, không phải DC | Tham khảo |
| `rtl_power` có power thấp nhất | Báo cáo DC sau synthesis, không nạp SAIF | **Cần xác nhận lại**, xem mục 6 |

## 2. Vai trò của `-no_boundary_optimization` và `-no_autoungroup`

| Option hoặc quy định | Ảnh hưởng | Nguồn |
|---|---|---|
| `-no_autoungroup` | DC giữ nguyên mọi module | DC User Guide, trang 12-3 |
| `-no_boundary_optimization` | Không làm clock gating xuyên phân cấp; cũng tự bật `-no_autoungroup` | Power Compiler User Guide, trang 183; DC User Guide, trang 12-3 |
| Độ rộng tối thiểu | Nhóm cùng enable phải từ 3 bit (mặc định) mới được gate | Power Compiler User Guide, trang 122 |
| Điều kiện enable | Thanh ghi không có enable thì không được gate | Power Compiler User Guide, trang 121 |

**Hai option này không phải lý do chính khiến `rtl_power` tốt hơn bản gốc.** Theo mô hình Yosys, tỉ lệ gating gần như không đổi dù giữ hay bỏ phân cấp:

| | Bản gốc | `rtl_power` |
|---|---:|---:|
| Tỉ lệ gating, giữ phân cấp | 89,3% | 97,5% |
| Tỉ lệ gating, gộp phẳng | 89,2% | 97,3% |

Lý do là phần lớn thanh ghi chạy tự do của bản gốc **không có enable trong RTL**, nên gộp module cũng không gate được. Ví dụ:

```
BẢN GỐC                                    RTL_POWER
axim_resp                                  axim_resp
 |- prgen_delay: q <= din  (1 bit)          '- resp_dly_q[3:0] <- gate <- clk
 |- prgen_delay: q <= din  (1 bit)                                 ^
 |- prgen_delay: q <= din  (1 bit)                          resp_dly_en
 '- prgen_delay: q <= din  (1 bit)
 không có enable: không gate được           có enable, đủ 4 bit: gate được
```

Điểm có lợi của `rtl_power` là mọi enable mới nằm trọn trong một module, nên hai option trên **không làm mất** phần clock gating đó.

Số liệu chi tiết khi giữ phân cấp, đúng với cách bạn chạy:

| | Bản gốc | `rtl_power` |
|---|---:|---:|
| Bit được gate | 2052 | 2243 |
| Bit không gate (không có enable, hoặc nhóm dưới 3 bit) | 246 | 57 |
| Clock gate lá (fanout 16) | 178 | 209 |
| Cổng logic 2 ngõ vào | 16.553 | 16.954 |

## 3. Bảng tổng hợp

Có 53 file Verilog ở mỗi bản, trong đó **21 file khác nội dung**. 32 file còn lại chỉ khác khoảng trắng hoặc kiểu xuống dòng. Tên module và port giữ nguyên.

- **Mở (gốc)**, **Mở (mới)**: phần trăm chu kỳ thanh ghi nhận clock.
- **Tiết kiệm** = số bit × (mở gốc − mở mới): số flop trung bình được nghỉ clock mỗi chu kỳ. Chưa trừ chi phí của clock gate.

| # | File | Thanh ghi | Bit | Mở (gốc) | Mở (mới) | Tiết kiệm |
|---|---|---|---:|---:|---:|---:|
| 1 | `dma_axi64_reg.v` | `prdata`, `pslverr` | 33 | 100% | 0,7% | 32,8 |
| 2 | `ch_reg.v` | `prdata`, `pslverr` của kênh | 33 | 100% | 4,1% | 31,6 |
| 3 | `prgen_min3.v` (×2) | `min_ab`, `min_c` | 32 | 100% | 6,4% / 10,6% | 29,3 |
| 4 | `ch_calc_size.v` (×2) | `burst_size`, `burst_ready`, cờ joint | 26 | 100% | 4,6% / 6,3% | 24,6 |
| 5 | `ch_remain.v` | kích thước burst, `rd_gap_reg`, `wr_fullness_reg` | 30 | 100% | 17–30% | 22,8 |
| 6 | `prgen_rawstat.v` | `rawstat` | 13 | 100% | 12,3% | 11,4 |
| 7 | `wdt.v` | `counter` | 11 | 100% | 7,8% | 10,1 |
| 8 | `ch_reg.v` | 10 cờ trạng thái kênh | 10 | 100% | 2,0% | 9,8 |
| 9 | `ch_calc_joint.v` (×2) | FSM `ps`, `joint_ready_out` | 8 | 100% | 0,7% | 7,9 |
| 10 | `ch_rd_slicer.v` | `rd_align_*` / 5 flop trễ | 6 + 5 | 100% | 0,5% / 61,1% | 7,9 |
| 11 | `axim_resp.v` (×2) | 4 xung đáp ứng | 8 | 100% | 17,7% / 30,3% | 6,1 |
| 12 | `axim_cmd.v` (×2) | 3 xung lệnh | 6 | 100% | 0,1% | 6,0 |
| 13 | `ch_calc.v` (×2) | chuỗi trễ `ch_update` | 6 | 100% | 1,2% | 5,9 |
| 14 | `ch.v` | 5 cờ joint | 5 | 100% | 6,0% | 4,7 |
| 15 | `ctrl.v` (×2) | FSM `ps`, `joint_ctrl_reg` | 8 | 100% | 35,8% / 84,5% | 3,2 |
| 16 | `prgen_joint_stall.v` | 3 flop trễ | 3 | 100% | 0,0% | 3,0 |
| 17 | `channels_apb_mux.v` | `paddr_sel_d` | 3 | 96,8% | 3,2% | 2,8 |
| 18 | `ch_fifo_ptr.v` | 3 cờ FIFO | 3 | 100% | 5,8% | 2,8 |
| 19 | `ch.v` | 4 xung clear, `idle` | 5 | 100% | 45,5% | 2,7 |
| 20 | `axim_wdata.v` | 3 xung dữ liệu ghi | 3 | 100% | 30,3% | 2,1 |
| 21 | `axim_wr.v` | `BVALID_d`, `BRESP_d` | 3 | 100% | 30,3% | 2,1 |
| 22 | `prgen_delay.v` | bit cuối không ai đọc | – | – | – | xem 4.7 |
| 23 | `dma_axi64.v` | không có thanh ghi | 0 | – | – | 0 |
| | **Tổng** | | **260** | | **≈ 12%** | **≈ 230** |

Tên file rút gọn đều có tiền tố `dma_axi64_core0_`, trừ các file ghi đầy đủ và nhóm `prgen_*`.

**Năm mục đầu chiếm khoảng 61% phần tiết kiệm.** Với 31 clock gate thêm vào, kể cả khi mỗi cái tốn bằng 2 flop thì phần lời vẫn khoảng 168 flop mỗi chu kỳ. Con số 2 flop là giả định minh hoạ, không lấy từ thư viện của bạn.

## 4. Từng điểm khác nhau và lý do

### 4.1 Chỉ nạp khi có sự kiện (mục 1, 2, 5, 6, 7, 17)

**`prdata`, `pslverr`** (`dma_axi64_reg.v`, `dma_axi64_core0_ch_reg.v`)

```verilog
// Gốc: khi không có truy cập, vẫn ghi 0 đè lên 0 ở mỗi chu kỳ pclken
else if (gpread & pclken) prdata <= #1 prdata_pre;
else if (pclken)          prdata <= #1 {32{1'b0}};

// rtl_power: chỉ nạp khi có truy cập, hoặc khi còn giá trị khác 0 phải xoá
assign rdresp_en = pclken & (gpread | gpwrite | pslverr | (|prdata));
else if (rdresp_en) {pslverr, prdata} <= #1 rdresp_nxt;
```

**Vì sao giảm power:** đây là mục lợi nhất. Bản gốc vẫn có enable là `pclken`, nên DC có chèn clock gate và tính là "đã gate". Nhưng trong bài test `pclken` luôn bằng 1, nên gate đó không chặn xung nào. APB hiếm khi truy cập, nên enable mới chỉ mở 0,7% và 4,1%. Nếu hệ thống của bạn chia tần `pclken`, mức lợi sẽ nhỏ hơn.

`pslverr` 1 bit được ghép với `prdata` nên cũng được gate.

**Kích thước burst và bộ tích luỹ** (`dma_axi64_core0_ch_remain.v`)

```verilog
// Gốc: không có nhánh giữ giá trị, nên không có enable
else if (rd_burst_qual) rd_burst_size_valid <= #1 rd_burst_size;
else                    rd_burst_size_valid <= #1 {8{1'b0}};

// rtl_power
assign rd_burst_size_valid_en = rd_burst_qual | (|rd_burst_size_valid);
assign rd_gap_en = ch_update | (|rd_burst_size_valid) | (|wr_transfer_size_valid);
```

**Vì sao giảm power:** `else q <= 0` và `q <= q - 0 + 0` không đổi giá trị, nhưng DC không tự coi đó là "giữ nguyên". Thanh ghi không có enable thì không được gate. Bản mới viết rõ điều kiện này.

**`rawstat`** (`prgen_rawstat.v`)

```verilog
// Gốc
else rawstat <= #1 (rawstat | int_bus | write_bus) & (~clear_bus);
// rtl_power
assign rawstat_en = (|int_bus) | (|write_bus) | (|clear_bus);
else if (rawstat_en) rawstat <= #1 (rawstat | int_bus | write_bus) & (~clear_bus);
```

**Vì sao giảm power:** trạng thái ngắt chỉ đổi khi có ngắt, ghi hoặc xoá.

**Bộ đếm watchdog** (`dma_axi64_core0_wdt.v`)

```verilog
// Gốc: lúc rảnh vẫn nạp lại toàn 1
else if (advance | idle) counter <= #1 {`WDT_BITS{1'b1}};
else                     counter <= #1 counter - 1'b1;
// rtl_power
assign counter_en = (~(advance | idle)) | (counter != {`WDT_BITS{1'b1}});
```

**Vì sao giảm power:** nạp toàn 1 vào bộ đếm đang toàn 1 là thừa.

**`paddr_sel_d`** (`dma_axi64_core0_channels_apb_mux.v`)

```verilog
// Gốc
else if ((~psel) & pclken) paddr_sel_d <= #1 3'b000;
// rtl_power
assign paddr_sel_d_en = (psel & (~penable)) | ((~psel) & pclken & (|paddr_sel_d));
```

**Vì sao giảm power:** bản gốc có enable nhưng mở 96,8% thời gian để xoá một giá trị đã bằng 0.

### 4.2 Chỉ nạp khi giá trị thay đổi (mục 3, 4, 10)

**`min_ab`, `min_c`** (`prgen_min3.v`)

```verilog
// Gốc
else begin min_ab <= #1 min_ab_pre; ... end
// rtl_power
assign min_en = (min_ab_pre != min_ab) | (c != min_c);
else if (min_en) begin ... end
```

**Vì sao giảm power:** đầu vào chỉ đổi quanh lúc bắt đầu burst. Bộ so sánh 16 bit tốn thêm logic, nhưng đổi lại 16 flop được nghỉ khoảng 90% thời gian.

**Nhóm burst 13 bit** (`dma_axi64_core0_ch_calc_size.v`)

```verilog
// Gốc: 5 thanh ghi trong các khối always hoặc module riêng, phần lớn nạp ở mọi chu kỳ
else burst_size <= #1 burst_size_pre2;
// rtl_power: gom chung một enable
assign bsz_nxt = {burst_ready_nxt, burst_size_nxt, joint_burst_req_nxt, joint_line_req_nxt, fifo_not_ready_pre};
assign bsz_en  = |(bsz_nxt ^ bsz_q);
```

**Vì sao giảm power:** nhóm này chỉ đổi khoảng 5% số chu kỳ. Các cờ 1–2 bit đi kèm được gate nhờ chung nhóm với `burst_size`.

**`rd_align_valid`, `rd_align_d`** (`dma_axi64_core0_ch_rd_slicer.v`): cùng cách làm, chỉ đổi một lần mỗi lệnh (0,5%).

### 4.3 Thêm enable cho máy trạng thái (mục 9, 15)

```verilog
// Gốc (ctrl.v): nạp ps ở mọi chu kỳ
else ps <= #1 ns;
// rtl_power
assign ctrl_en = (ns != ps) | finish | ch_go;
else if (ctrl_en) {ps, joint_ctrl_reg} <= #1 {ns, joint_ctrl_nxt};
```

**Vì sao giảm power:** khi `ns == ps` thì nạp lại là thừa. Hiệu quả khác nhau nhiều:

- `ch_calc_joint.v`: rất tốt, chỉ mở 0,7%.
- `ctrl.v` phía đọc: trung bình, 35,8%.
- `ctrl.v` phía ghi: **gần như không có lợi**, mở 84,5% cho 4 bit. Clock gate thêm vào có thể tốn hơn phần tiết kiệm.

### 4.4 Gom các flop trễ 1 bit (mục 11, 12, 13, 16, 19, 20, 21 và phần trễ của mục 10)

```verilog
// Gốc (axim_resp.v): 4 module, mỗi module 1 flop
prgen_delay #(1) delay_clr      (... .din(clr_pre),      .dout(clr));
prgen_delay #(1) delay_clr_last (... .din(clr_last_pre), .dout(clr_last));
prgen_delay #(1) delay_slverr   (... .din(slverr_pre),   .dout(slverr));
prgen_delay #(1) delay_decerr   (... .din(decerr_pre),   .dout(decerr));

// rtl_power: 1 thanh ghi 4 bit
assign resp_dly_nxt = {decerr_pre, slverr_pre, clr_last_pre, clr_pre};
assign resp_dly_en  = |(resp_dly_nxt ^ resp_dly_q);
else if (resp_dly_en) resp_dly_q <= #1 resp_dly_nxt;
```

**Vì sao giảm power:** `prgen_delay` nạp `din` ở mọi chu kỳ và không có enable, nên DC không có gì để gate, kể cả khi được gộp module. Bản mới tạo enable "chỉ nạp khi có bit thay đổi". Phải gom nhiều flop thì nhóm mới đủ 3 bit, và một bộ so sánh cùng một clock gate mới được dùng chung.

Lợi ích mỗi nhóm nhỏ vì chỉ có 3–5 bit. Nhóm lợi rõ là các nhóm hiếm khi đổi: `axim_cmd` (0,1%), `ch_calc` (1,2%), `prgen_joint_stall` (0%). Nhóm `rdly_q` của `ch_rd_slicer` mở 61,1%, nên có thể chỉ hoà vốn.

### 4.5 Gom các cờ trạng thái rời rạc (mục 8, 14, 18)

```verilog
// Gốc (ch_reg.v): mỗi cờ 1 khối always, 1 enable riêng
else if (ch_update)      ch_in_prog <= #1 1'b1;
else if (ch_end & clken) ch_in_prog <= #1 1'b0;
// rtl_power: tính giá trị kế tiếp theo đúng luật cũ, rồi gom 10 cờ
assign ch_in_prog_nxt = ch_update ? 1'b1 : (ch_end & clken) ? 1'b0 : ch_in_prog;
assign chst_en = |(chst_nxt ^ chst_q);
```

**Vì sao giảm power:** từng cờ 1 bit có enable riêng thì không đạt 3 bit, nên chân clock vẫn chạy mọi chu kỳ. Gom 10 cờ thành một nhóm chỉ mở 2% thời gian. Cùng cách làm cho 5 cờ joint (`ch.v`) và 3 cờ FIFO (`ch_fifo_ptr.v`).

### 4.6 Code của các điểm còn lại

**Mục 9, FSM joint** (`dma_axi64_core0_ch_calc_joint.v`)

```verilog
// Gốc                                  // rtl_power
else if (joint_update) ps <= #1 IDLE;   assign ps_nxt  = joint_update ? IDLE : ns;
else                   ps <= #1 ns;     assign jfsm_en = (ps_nxt != ps) | (joint_ready_out_nxt != joint_ready_out);
// joint_ready_out ở khối riêng, 1 bit  else if (jfsm_en) {ps, joint_ready_out} <= #1 {ps_nxt, joint_ready_out_nxt};
```

Vì sao: FSM đứng yên gần như suốt thời gian, và `joint_ready_out` 1 bit được gate nhờ chung nhóm.

**Mục 10, đường đọc FIFO** (`dma_axi64_core0_ch_rd_slicer.v`)

```verilog
// Gốc                                  // rtl_power
prgen_delay #(1) delay_fifo_rd0 (...);  assign rdly_nxt = {rdly_q[3], rdly_q[2], fifo_rd, rdly_q[0], slice_rd_pre};
prgen_delay #(2) delay_fifo_rd_valid;   assign rdly_en  = |(rdly_nxt ^ rdly_q);
prgen_delay #(1) delay_fifo_rd1 (...);  else if (rdly_en) rdly_q <= #1 rdly_nxt;
prgen_delay #(1) delay_fifo_rd2 (...);
```

Vì sao: có enable chung cho 5 flop. Khi FIFO được đọc liên tục các bit này đổi thường xuyên, nên chỉ nghỉ được 39% thời gian.

**Mục 12, xung lệnh** (`dma_axi64_core0_axim_cmd.v`)

```verilog
// Gốc: 3 prgen_delay                   // rtl_power
delay_high_addr, delay_cross_start,     assign cmd_dly_nxt = {cmd_line_pre, cross_start, high_addr_pre};
delay_cmd_line                          assign cmd_dly_en  = |(cmd_dly_nxt ^ cmd_dly_q);
```

Vì sao: các xung này liên quan đến burst cắt trang 4KB và lệnh theo dòng, rất hiếm trong bài test (0,1%).

**Mục 13, chuỗi trễ `ch_update`** (`dma_axi64_core0_ch_calc.v`)

```verilog
// Gốc: 3 prgen_delay nối tiếp          // rtl_power
delay_calc0, delay_calc1, delay_calc2   assign upd_dly_nxt = {ch_update_d2, ch_update_d, ch_update};
                                        assign upd_dly_en  = |(upd_dly_nxt ^ upd_dly_q);
```

Vì sao: `ch_update` chỉ có xung khi nạp lệnh mới (1,2%).

**Mục 14, cờ joint của kênh** (`dma_axi64_core0_ch.v`)

```verilog
// Gốc: 5 khối always, mỗi khối 1 bit   // rtl_power
else if (ch_update)                     assign rd_joint_in_prog_nxt = ch_update ? 1'b0 : rd_burst_start ? joint_req :
  rd_joint_in_prog <= #1 1'b0;                 (rd_outs_empty & rd_clr_outs_d) ? 1'b0 : rd_joint_in_prog;
else if (rd_burst_start)                assign jflg_en = |(jflg_nxt ^ jflg_q);
  rd_joint_in_prog <= #1 joint_req;     else if (jflg_en) {...5 cờ...} <= #1 jflg_nxt;
```

Vì sao: từng cờ 1 bit không đủ 3 bit để gate; gom lại thì được.

**Mục 16, joint stall** (`prgen_joint_stall.v`)

```verilog
// Gốc                                  // rtl_power
prgen_delay #(2) delay_joint_fifo_rd;   assign jst_dly_nxt = {joint_not_ready_pre, jst_dly_q[0], rd_transfer_joint};
prgen_delay #(1) delay_joint_not_ready; assign jst_dly_en  = |(jst_dly_nxt ^ jst_dly_q);
```

Vì sao: chỉ hoạt động ở joint mode. Bài test đã đo không dùng nhóm này (0%), nên khi chạy joint mode mức lợi sẽ thấp hơn.

**Mục 18, cờ FIFO** (`dma_axi64_core0_ch_fifo_ptr.v`)

```verilog
// Gốc                                  // rtl_power
else if ((!fifo_overflow) &             assign fflg_nxt = {fifo_wr_ready_nxt, fifo_overflow_nxt, fifo_underflow_nxt};
         (!fifo_underflow))             assign fflg_en  = |(fflg_nxt ^ fflg_q);
  fifo_overflow <= #1 fifo_overflow_pre;
```

Vì sao: hai cờ lỗi gần như luôn bằng 0, nhưng bản gốc nạp lại 0 ở hầu hết chu kỳ.

**Mục 19, xung clear và `idle`** (`dma_axi64_core0_ch.v`)

```verilog
// Gốc: 5 prgen_delay                   // rtl_power
delay_rd_clr_outs, delay_wr_clr_outs,   assign ch_dly_nxt = {idle_pre, wr_clr, rd_clr, wr_clr_outs_d_pre, rd_clr_outs_d_pre};
delay_rd_clr, delay_wr_clr, delay_idle  assign ch_dly_en  = |(ch_dly_nxt ^ ch_dly_q);
```

Vì sao: có enable chung, nhưng các xung clear xuất hiện theo từng burst nên vẫn mở 45,5%.

**Mục 20, xung dữ liệu ghi** (`dma_axi64_core0_axim_wdata.v`)

```verilog
// Gốc: 3 prgen_delay                   // rtl_power
delay_pending, delay_wr_transfer,       assign wdat_dly_nxt = {wr_clr_line_stall_pre, wr_transfer_pre, data_pending_pre};
delay_stall                             assign wdat_dly_en  = |(wdat_dly_nxt ^ wdat_dly_q);
```

Vì sao: chỉ đổi quanh các beat ghi (30,3%). Lợi ích nhỏ vì nhóm chỉ có 3 bit.

**Mục 21, đáp ứng ghi** (`dma_axi64_core0_axim_wr.v`)

```verilog
// Gốc                                  // rtl_power
prgen_delay #(1) delay_bvalid (...);    assign bresp_nxt = {BVALID, (BVALID ? BRESP : BRESP_d)};
else if (BVALID) BRESP_d <= #1 BRESP;   assign bresp_en  = |(bresp_nxt ^ {BVALID_d_reg, BRESP_d});
```

Vì sao: ghép 1 bit với 2 bit thành nhóm 3 bit, vừa đủ ngưỡng để gate.

### 4.7 Các thay đổi gần như không ảnh hưởng power

- **`prgen_delay.v`:** thanh ghi đổi từ `[DELAY:0]` thành `[DELAY-1:0]`, bỏ một bit không ai đọc. DC thường tự xoá flop không có tải, nên đừng tính đây là lợi ích.
- **`dma_axi64.v`:** chuyển ba dòng `assign M0_*ID = 1'b0` xuống sau phần khai báo wire. Chỉ để tránh lỗi biên dịch.
- **Khối `a_cg_*`:** assertion nằm trong `` `ifndef SYNTHESIS ``, không tạo phần cứng.

## 5. Vì sao Average giảm mà power vẫn giảm

| | Bản gốc | `rtl_power` |
|---|---:|---:|
| Average number of stages (DC) | 1.9 | 1.8 |
| Bit được gate (mô hình) | 2052 | 2243 |

Average chỉ tính trên các thanh ghi **đã được gate**. `rtl_power` gate thêm khoảng 191 bit, hầu hết chỉ qua một tầng, nên mẫu số tăng và trung bình giảm. Trước đó các bit này không được gate, tức là tốn clock nhất, nhưng Average của bản gốc không tính đến chúng.

Phần có nhiều tầng, chủ yếu là hai FIFO dữ liệu, giống hệt nhau vì `prgen_fifo.v` và `dma_axi64_core0_ch_fifo.v` không đổi nội dung.

## 6. Giới hạn và cách xác nhận

- **Power đo không có SAIF.** DC giả định tín hiệu chưa có dữ liệu bằng 1 trong 50% thời gian và đổi trạng thái 10 chu kỳ một lần (Power Compiler User Guide, trang 93), kể cả `reset`. Kết luận "giảm bớt flop chạy tự do" dựa trên RTL và VCD nên vẫn đứng vững, nhưng **mức giảm và thứ hạng** cần SAIF để khẳng định.
- **Số đo VCD chỉ từ một bài test** với DMA gần như luôn bận và `pclken` luôn bằng 1.
- **Enable dạng `nxt != q` có giá của nó:** thêm bộ so sánh, có thể tạo glitch và làm đường timing vào clock gate dài hơn. Mô hình ở trên không tính glitch.

Để xác nhận, chạy hai bản cùng script và SAIF của từng bản, rồi so `report_power -hierarchy` và `report_clock_gating`. Năm mục đầu trong bảng ở mục 3 là nơi cần thấy chênh lệch rõ nhất.

### Hoạt động giả định ảnh hưởng thế nào tới hai bản này

Khi không có SAIF, tỉ lệ enable mở do DC suy ra từ giả định "mỗi ngõ vào bằng 1 trong 50% thời gian". Tỉ lệ này khác với tỉ lệ gating, vốn chỉ đếm bao nhiêu thanh ghi có clock gate.

| Phần | DC dễ hiểu thành | Thực tế đo được | Hướng sai lệch |
|---|---|---|---|
| `prdata` của bản gốc, enable là `pclken` | Mở khoảng 50% | Mở 100% | Bản gốc trông tốt hơn thật |
| Enable so sánh của `rtl_power`, ví dụ nhóm `burst_size` 13 bit | Mở khoảng 75% | Mở khoảng 5% | `rtl_power` trông kém hơn thật |
| Flop không có enable của bản gốc | Luôn nhận clock | Luôn nhận clock | Không sai |

Các số ở cột "DC dễ hiểu thành" là tính tay với giả định tín hiệu độc lập, không đọc từ DC. Ở những phần này sai lệch đều bất lợi cho `rtl_power`, nên mức lợi thật về clock có thể lớn hơn report. Đây là suy luận, cần SAIF để xác nhận.

Cả hai bản đều đã có VCD của cùng một bài test (`rtl_power/verify/uvm/orig_act` và `rtl_power/verify/uvm/new_act`), nên có thể đổi sang SAIF mà không cần chạy thêm mô phỏng. Tuy nhiên VCD không chứa mảng `Mem` (256 bit FIFO dữ liệu), nên kết quả chính thức nên lấy theo `DC_POWER_REPORT_GUIDE.md`. Cách làm và cách DC tính hoạt động mặc định: xem mục 6 của `RTL_V2_VS_ORIGINAL.md`.

## 7. Có thể cải thiện thêm

Hai nhóm đáng thử bỏ clock gate vì mở quá nhiều: `ctrl_en` phía ghi (84,5%, 4 bit) và `rdly_en` (61,1%, 5 bit). Tác động dự kiến nhỏ.
