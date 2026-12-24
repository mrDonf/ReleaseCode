# So sánh RTL: `rtl_multistage_cg/rtl_v2` và bản gốc `ip-cores/src/dma_axi64`

Nội dung: khác biệt RTL và lý do, ảnh hưởng của option compile, và cách đọc power report bằng Design Compiler (DC) khi chưa có SAIF.

## 1. Kết luận

1. **v2 giảm clock thừa bằng hai cách:** enable lá chính xác hơn, và thêm tầng `act` để dừng cả khối khi rảnh.
2. **Average phụ thuộc option compile.** Với `-no_boundary_optimization`, v2 chỉ đạt 1.5. Bỏ option này thì đạt 2.6.
3. **Kết quả "v2 tốn power hơn bản gốc" chưa đáng tin**, vì report không có dữ liệu hoạt động thật. Mô phỏng có sẵn của bản `rtl` (bản trước v2) cho kết quả ngược lại ở phần clock: số xung clock tới flop chỉ bằng khoảng 44% bản gốc.
4. **Average cao không đồng nghĩa power thấp.** Khi DMA bận, phần lớn lợi ích đến từ enable lá, không phải từ các tầng trên.

### Nguồn số liệu

| Số liệu | Nguồn |
|---|---|
| Average 1.5 / 2.6, tỉ lệ gating 99,4% | Báo cáo DC của bạn |
| Xung clock tới flop và clock gate | Mô phỏng có sẵn của `rtl`, netlist gate bằng Yosys, `rtl_multistage_cg/verify/uvm_new_ls_gated/summary.txt`. **Không phải v2, không phải DC** |
| Hoạt động của ngõ vào | VCD có sẵn của bản gốc, một bài test, khoảng 21.750 chu kỳ |
| Bản gốc 2142 flop, v2 2176 flop | Mô hình Yosys |

v2 có cùng enable với `rtl`, trừ bộ nhớ FIFO (mục 3.6). Vì vậy số của `rtl` dùng để tham khảo cho v2 được, nhưng không phải số đo trên v2.

## 2. Kiến trúc clock gating

```
BẢN GỐC                                   RTL_V2
clk                                       clk
 |- flop không gate (luôn chạy)            |- 4 cờ act và vài flop lẻ (luôn chạy)
 |- gate lá nối thẳng clk                  |- core_act
 |- gate push FIFO -> gate hàng            |   |- ch_act  -> wr_act / rd_act -> gate lá
 '- gate giải mã địa chỉ -> gate lá        |   |- rdm_act -> gate lá (AXI đọc)
                                           |   '- wrm_act -> gate lá (AXI ghi)
                                           '- periph / rsp / cmd / static / sts_act -> gate lá
```

- **Bản gốc:** nhiều tầng chỉ xuất hiện tình cờ, ở chỗ có phần chung của địa chỉ hoặc con trỏ FIFO. Lõi có tính `clk_en` nhưng không dùng để dừng clock (`assign gclk = clk`).
- **v2:** mỗi khối có một cờ `act` làm enable chung. Đây là RTL thuần, không khai báo ICG; DC tự tách `act` thành tầng trên.

```verilog
// v2: dma_axi64_core0_act.v (module mới)
assign rdm_nxt  = rdm_busy | (|ch_rd_wake) | joint_stall_lead;
assign wrm_nxt  = wrm_busy | (|ch_wr_wake);
assign ch_nxt   = cfg_wr | (|ch_busy) | rdm_nxt | wrm_nxt;
assign core_nxt = ch_nxt | ctrl_busy | wdt_busy;
```

`act` chỉ tắt khi không thanh ghi nào trong khối còn cần đổi. Do đó `act & leaf_en` luôn cho cùng kết quả với `leaf_en`: **nếu DC không tách `act` thành tầng riêng thì `act` không chặn thêm xung nào**, chỉ thêm logic.

## 3. Từng điểm khác nhau

Các đoạn code đã rút gọn, bỏ nhánh reset. Cột trái là bản gốc, cột phải là v2.

### 3.1 Khối thanh ghi và APB

| # | Phần | Bản gốc | v2 | Vì sao có lợi |
|---|---|---|---|---|
| 1 | `prdata` (2 × 32 bit) | Nạp 0 ở mọi chu kỳ `pclken` | `rsp_act & rsp_rd` | Chỉ nạp khi đọc và một nhịp để xoá |
| 2 | Yêu cầu ngoại vi (2 × 31 bit) | `wr \| (\|clr)` | `periph_act & rx_sel` | Không xoá thanh ghi đã bằng 0 |
| 3 | CMD_LINE0..3 | Mỗi dòng một enable | `cmd_act & cmd_sel[i]` | Có tầng chung cho 4 dòng |
| 4 | STATIC_LINE | So sánh cả địa chỉ | `static_act & static_sel[i]` | Giải mã chia tầng |
| 5 | 13 cờ trạng thái kênh | Mỗi cờ một khối 1 bit | Một nhóm `sts_act & prog_en` | Đủ 3 bit để gate |
| 6 | `rawstat` (13 bit) | Nạp mọi chu kỳ | `write \| clear \| (\|(int_bus & ~rawstat))` | Chỉ nạp khi có bit mới |
| 7 | `burst_max_size` | Nạp mỗi khi `update` | Thêm điều kiện giá trị đổi | Tránh nạp lại giá trị cũ ở joint mode |
| 8 | `paddr_sel_d` | Nạp 0 khi nghỉ | Chỉ xoá khi khác 0 | Bớt nạp thừa |

```verilog
// Gốc                                       // v2
else if (gpread & pclken)                    assign rsp_act = pclken & (access | rsp_vld);
  prdata <= #1 prdata_pre;                   assign rsp_rd  = gpread | rd_vld;
else if (pclken)                             else if (rsp_act & rsp_rd)
  prdata <= #1 {32{1'b0}};                     prdata <= #1 gpread ? prdata_pre : {32{1'b0}};
```

### 3.2 Watchdog và bộ điều phối

| # | Phần | Bản gốc | v2 | Vì sao có lợi |
|---|---|---|---|---|
| 9 | Bộ đếm watchdog (11 bit) | Chạy mọi chu kỳ | Tách 3 bit thấp và 8 bit cao | Phần cao chỉ nạp 1/8 số nhịp |
| 10 | FSM `ps`, `joint_ctrl_reg` | `ps <= ns` mọi chu kỳ | `act & ctl_en` | Chỉ nạp khi trạng thái đổi |

```verilog
// Gốc                                       // v2
else if (advance | idle)                     assign hi_en = reload ? (~(&counter_hi)) : (counter_lo == 'd0);
  counter <= #1 {`WDT_BITS{1'b1}};           else if (act & hi_en)
else counter <= #1 counter - 1'b1;             counter_hi <= #1 reload ? {HI{1'b1}} : counter_hi - 1'b1;
```

### 3.3 Kênh: địa chỉ, kích thước, đếm

| # | Phần | Bản gốc | v2 | Vì sao có lợi |
|---|---|---|---|---|
| 11 | 12 cờ của kênh | `prgen_delay` và khối 1 bit | Một nhóm `act & flags_en` | Có enable và đủ độ rộng |
| 12 | Chuỗi trễ `ch_update` | Ba bản sao | Một bản dùng chung | Ít flop hơn |
| 13 | `burst_addr` (2 × 32 bit) | Nạp suốt lúc tải lệnh | Nạp một lần cho mỗi địa chỉ | Nhóm rộng, lợi đáng kể |
| 14 | `prgen_min3` (2 × 16 bit) | Nạp mọi chu kỳ | `operand_chg_d \| joint_chg` | Nạp theo sự kiện, không cần bộ so sánh 16 bit |
| 15 | `burst_size` (2 × 8 bit) và cờ | Nạp mọi chu kỳ | Nạp khi giá trị đổi | Bớt nạp thừa |
| 16 | FSM joint | `ps <= ns` mọi chu kỳ | `act & busy` | Như mục 10 |
| 17 | `x_remain`, `ch_end` | Hai khối riêng | Một nhóm `remain_en` | `ch_end` cũng được gate |
| 18 | `outs` và bộ đếm timeout | Nạp cả khi `cmd` và `clr` cùng lúc | `cmd ^ clr`; bộ đếm tách 3 + 7 bit | Bớt nạp thừa |
| 19 | `ch_remain` (28 bit) | Nạp mọi chu kỳ | Bốn enable theo sự kiện | Bớt flop chạy tự do |
| 20 | `periph_ready` | Hai `prgen_delay` | Gộp vào nhóm cờ mục 11 | Đủ độ rộng để gate |

```verilog
// Gốc                                       // v2
else if (load_in_prog)                       assign burst_addr_en = load_in_prog ? load_addr_en
  burst_addr <= #1 load_addr;                                     : ch_update_d | (burst_start & incr);
else if (ch_update_d)                        else if (act & burst_addr_en)
  burst_addr <= #1 start_addr;                 burst_addr <= #1 load_in_prog ? load_addr :
else if (burst_start & incr)                                    ch_update_d  ? start_addr :
  burst_addr <= #1 burst_addr + burst_size;                                    burst_addr + burst_size;
```

### 3.4 Đường dữ liệu trong kênh

| # | Phần | Bản gốc | v2 | Vì sao có lợi |
|---|---|---|---|---|
| 21 | `align_wdata_d` (64 bit) | Nạp mỗi beat | Chỉ khi còn byte dư | Truyền thẳng hàng thì không nạp |
| 22 | Pipeline đọc FIFO | `prgen_delay`, `rd_align` nạp mọi chu kỳ | Một nhóm `act & ctl_en`; `next_rdata` dưới `rd_act` | Bớt flop chạy tự do |
| 23 | Con trỏ và mức đầy | Nhiều khối nhỏ | Gộp nhóm; bỏ `joint_delay` không dùng | Đủ độ rộng, ít flop hơn |

### 3.5 AXI master

| # | Phần | Bản gốc | v2 | Vì sao có lợi |
|---|---|---|---|---|
| 24 | Dữ liệu đọc (67 bit) | Nạp khi `RVALID` | Nạp khi `RVALID & RREADY_out` | Không nạp lại khi đang bị chặn |
| 25 | Cờ kênh lệnh | `prgen_delay` | Một nhóm `flags_en` | Có enable |
| 26 | Bộ cộng `AADDR` | Cộng 32 bit | Cộng 20 bit | Ít logic chuyển mạch hơn |
| 27 | Xung đáp ứng | 4 `prgen_delay` | Một nhóm `resp_pop \| clr` | Đủ độ rộng để gate |
| 28 | Bộ đếm timeout (3 × 10 bit) | Nạp khi `VALID` | Tách 3 + 7 bit | Handshake ngay nhịp đầu thì không nạp |
| 29 | `BVALID_d`, `BRESP_d` | Hai khối | Một nhóm 3 bit | Đủ độ rộng để gate |
| 30 | Kích thước truyền ghi, bộ đếm beat | Nạp mỗi beat | Nạp ở beat đầu | Giá trị không đổi trong burst |

```verilog
// Gốc                                       // v2
else if (RVALID)                             assign rbeat_en = RVALID & RREADY_out;
  RDATA_d <= #1 RDATA;                       else if (act & rbeat_en)
                                               RDATA_d <= #1 RDATA;
```

### 3.6 FIFO và thư viện

| # | Phần | Bản gốc | v2 | Vì sao |
|---|---|---|---|---|
| 31 | Bộ nhớ `ch_fifo` (256 bit) | `if (WR)` | `if (mem_wr)`, với `mem_wr = wr_act & WR` | Dừng được cả tầng trên khi FIFO nghỉ |
| 32 | Bộ nhớ `prgen_fifo` | `if (fifo_push)` | `if (push_act)`, với `push_act = act & fifo_push` | Như trên |
| 33 | Điều khiển `prgen_fifo` | Khối nhỏ; `dout_empty` nạp mọi chu kỳ | Một nhóm `push \| pop` | Đủ độ rộng để gate |
| 34 | `prgen_joint_stall` | `prgen_delay` | Một nhóm `flags_en` | Có enable |

v2 vẫn ghi cả hàng 64 bit như bản gốc. Bản `rtl` trước đó gate riêng từng byte, nên khi ghi lẻ byte v2 có thể tốn clock hơn `rtl` một chút.

### 3.7 Thay đổi không nhằm giảm power

- Đường ID của AXI được gán bên trong `dual_core` để tránh hai nguồn lái. ID vẫn bằng 0.
- Thêm include guard và macro kiểm tra `CG_CHECK`; macro không tạo phần cứng.
- Bỏ các thanh ghi không ai đọc như `last_channel`, `cmd_pop_d`. DC thường cũng tự xoá chúng.
- Các port ở top `dma_axi64` không đổi. Port của các module bên trong có thêm `act`, `busy` và tín hiệu đánh thức.

## 4. Clock thực sự giảm bao nhiêu

Số xung clock trung bình, lấy từ mô phỏng có sẵn của **`rtl`** so với bản gốc:

| Bài test | Flop nhận clock, gốc | Flop nhận clock, `rtl` | Clock gate nhận clock mỗi chu kỳ, gốc → `rtl` |
|---|---:|---:|---:|
| `dma_random_test`, seed 1 (DMA bận) | 20,67% | 8,88% | 17,3 → 25,3 |
| `dma_burst_test` | 21,54% | 9,47% | 17,4 → 26,7 |
| `dma_slow_mem_test` | 17,79% | 4,50% | 13,3 → 17,8 |
| `dma_periph_test`, seed 1 | 16,37% | 3,57% | 10,9 → 14,5 |
| `dma_int_test` (rảnh nhiều) | 14,75% | 2,66% | 8,9 → 8,2 |
| Toàn bộ regression | 16,08% | 2,41% | 11,2 → 9,1 |

Dòng tổng bị chi phối bởi `dma_joint_4k_test`, bài dài nhất và phần lớn thời gian rảnh, nên không đại diện cho lúc DMA bận.

Ở `dma_random_test`, đổi ra số flop mỗi chu kỳ:

- Bản gốc: 20,67% × 2142 ≈ **443** flop nhận clock.
- `rtl`: 8,88% × 2176 ≈ **193** flop nhận clock.
- Đổi lại, có thêm khoảng **8** clock gate nhận clock mỗi chu kỳ.

Con số clock gate này chưa tính việc DC nhân thêm gate do `max_fanout = 16`, và cũng chưa gồm power của logic tổ hợp. Dù vậy, chênh lệch khoảng 250 flop là lý do để nghi ngờ kết luận "v2 tốn hơn bản gốc".

## 5. Ảnh hưởng của option compile

### 5.1 Kết quả thực tế

| Bản v2 | `-no_autoungroup` | `-no_boundary_optimization` | Average |
|---|:---:|:---:|---:|
| Lần 1 | Có | Có | 1.5 |
| Lần 2 | Có | Không | **2.6** |

### 5.2 Vì sao

| Option hoặc biến | Tác dụng | Khuyến nghị cho v2 |
|---|---|---|
| `compile_clock_gating_through_hierarchy true` | Cho phép gating xuyên module (Power Compiler UG trang 184) | **Bật**, đặt trước lệnh compile |
| `-no_boundary_optimization` | Chặn gating xuyên module dù biến trên đã bật (Power Compiler UG trang 183); tự bật `-no_autoungroup` (DC UG trang 12-3) | **Không dùng** |
| `-no_autoungroup` | Giữ nguyên phân cấp | Dùng được, không cản gating xuyên module |
| `-num_stages 3` | Tối đa 3 tầng | Giữ. Tăng nữa làm Average cao hơn nhưng thêm gate |
| `-max_fanout 16` | Mỗi gate tối đa 16 tải | Giữ khi so sánh. Giá trị nhỏ làm tăng số gate |

`act` được tạo ở `dma_axi64_core0_act` rồi đi xuống nhiều module. Muốn đặt một clock gate chung cho chúng, DC phải đưa clock đã gate qua ranh giới module, nên cần thêm port. `-no_boundary_optimization` cấm việc đó.

Bản gốc ít bị ảnh hưởng hơn, vì các tầng của nó chủ yếu nằm trong từng module FIFO.

### 5.3 Điều kiện để so công bằng

Bản gốc và v2 phải dùng **cùng một bộ option**. Không so v2 không có `-no_boundary_optimization` với bản gốc có option đó, vì boundary optimization còn thay đổi logic và diện tích.

Nếu bắt buộc phải giữ `-no_boundary_optimization`, không nên chọn v2: `act` không thành tầng riêng đầy đủ và chỉ còn là logic thêm vào.

### 5.4 `-no_boundary_optimization` là gì

Đây là option của `compile_ultra`, yêu cầu DC tối ưu từng module riêng, không tối ưu xuyên qua port giữa các module. Mặc định (không có option), DC được làm các việc sau (DC User Guide, chương 12):

| Kiểu tối ưu | Ví dụ |
|---|---|
| Truyền hằng số | Port vào luôn bằng 0 thì logic bên trong được rút gọn |
| Truyền tín hiệu bằng nhau hoặc ngược nhau | Hai port luôn giống nhau thì chỉ cần dùng một |
| Bỏ phần không dùng | Port ra không nối đi đâu thì logic tạo ra nó bị xoá |
| Đẩy bộ đảo qua port | Đổi cực tín hiệu để bớt cổng đảo |

Khi có option, các tối ưu này bị tắt, riêng truyền hằng số vẫn chạy theo mặc định. Lợi ích của option là giữ nguyên port và chức năng từng module, nên dễ kiểm tra tương đương và debug. Đổi lại, diện tích, timing và power thường kém hơn.

## 6. Cách report power bằng tool hiện tại

### 6.1 Report hiện tại đang tính gì

Khi không có SAIF, DC tự giả định hoạt động cho ngõ vào: bằng 1 trong 50% thời gian và đổi trạng thái 0,1 lần mỗi chu kỳ (Power Compiler UG trang 93). Sau đó DC tự suy ra hoạt động bên trong.

So với hoạt động đo từ VCD có sẵn của bản gốc:

| Ngõ vào | DC giả định: thời gian bằng 1 | Thực tế đo được | Hậu quả |
|---|---:|---:|---|
| `reset` | 50% | 0% | Mạch bị coi như reset nửa thời gian |
| `psel` | 50% | 7,4% | APB bị coi là truy cập liên tục |
| `pclken` | 50% | 100% | `prdata` của bản gốc trông tiết kiệm hơn thực tế |
| `RVALID0` | 50% | 9,8% | AXI đọc bị coi là bận hơn nhiều |
| `BVALID0` | 50% | 15,1% | AXI ghi bị coi là bận hơn nhiều |
| `periph_*_req` | 50% | dưới 0,3% | Ngoại vi bị coi là yêu cầu liên tục |

Giả định này **làm khối trông bận hơn thực tế**, nên các tầng `act` ít có cơ hội tắt trong report. Đây là một lý do có thể khiến v2 trông tốn power hơn.

### 6.2 Phần nào của report dùng được

| Mục | Dùng để so sánh? |
|---|---|
| Average, tỉ lệ gating, số clock gate | Được |
| Diện tích, cell leakage | Được, ở mức tương đối |
| Internal power, net switching power, tổng dynamic | **Không nên**, khi chưa có dữ liệu hoạt động |

### 6.3 Cách 1: gán hoạt động cho ngõ vào (không cần mô phỏng)

Đây là cách nhanh nhất để cải thiện report hiện tại. Các giá trị lấy từ VCD có sẵn. Chạy sau compile, **giống hệt nhau cho mọi bản**, với `clk` là tên clock trong `create_clock`:

```tcl
set_switching_activity [get_ports {reset scan_en}] -static_probability 0 -toggle_rate 0 -base_clock clk
set_switching_activity [get_ports {pclken AWREADY0 WREADY0 ARREADY0}] -static_probability 1 -toggle_rate 0 -base_clock clk
set_switching_activity [get_ports psel]    -static_probability 0.074 -toggle_rate 0.0154 -base_clock clk
set_switching_activity [get_ports penable] -static_probability 0.037 -toggle_rate 0.0736 -base_clock clk
set_switching_activity [get_ports pwrite]  -static_probability 0.968 -toggle_rate 0.0131 -base_clock clk
set_switching_activity [get_ports paddr*]  -static_probability 0.183 -toggle_rate 0.0080 -base_clock clk
set_switching_activity [get_ports pwdata*] -static_probability 0.057 -toggle_rate 0.0131 -base_clock clk
set_switching_activity [get_ports RVALID0] -static_probability 0.098 -toggle_rate 0.1765 -base_clock clk
set_switching_activity [get_ports RLAST0]  -static_probability 0.989 -toggle_rate 0.0194 -base_clock clk
set_switching_activity [get_ports RDATA0*] -static_probability 0.492 -toggle_rate 0.0234 -base_clock clk
set_switching_activity [get_ports BVALID0] -static_probability 0.151 -toggle_rate 0.3025 -base_clock clk
set_switching_activity [get_ports {RID0* RRESP0* BID0* BRESP0*}] -static_probability 0 -toggle_rate 0 -base_clock clk
set_switching_activity [get_ports {periph_tx_req* periph_rx_req*}] -static_probability 0.002 -toggle_rate 0.0003 -base_clock clk
```

Không gán cho port clock.

**Giới hạn:** cách này chỉ sửa ngõ vào. Hoạt động của thanh ghi bên trong vẫn do DC suy ra bằng vector ngẫu nhiên, trong khi User Guide (trang 89) yêu cầu có cả dữ liệu cho phần tử tuần tự. Một chuỗi ghi cấu hình rồi khởi động DMA không thể xuất hiện đúng với vector ngẫu nhiên. Kết quả tốt hơn mặc định, nhưng chưa đủ để kết luận bản nào thắng.

### 6.4 Cách 2: dùng SAIF (đáng tin nhất trước layout)

> Quy trình đầy đủ nằm ở `DC_POWER_REPORT_GUIDE.md`. Nên dùng cách ghi SAIF trực tiếp từ Questa trong file đó: VCD tạo bằng `$dumpvars` không chứa mảng `Mem` (256 bit FIFO dữ liệu), nên SAIF đổi từ VCD bằng `vcd2saif` dưới đây sẽ thiếu phần này.

1. Đổi VCD sang SAIF trên máy có DC:

   ```sh
   vcd2saif -input dma_tb.vcd -output orig.saif
   ```

2. Trong script DC:

   ```tcl
   saif_map -start                       ;# trước khi đọc RTL
   read_saif -auto_map_names -input orig.saif -instance_name dma_tb_top/u_dut -verbose   ;# trước compile
   report_saif -hier -rtl_saif -missing  ;# kiểm tra tỉ lệ khớp
   ```

VCD của bản gốc đã có ở `rtl_power/verify/uvm/orig_act/dma_tb.vcd`. **SAIF của cả ba bản, gồm v2, đã có trong `saif/`** (800 MHz, cùng một kịch bản); với các file đó `-instance_name` là `dma_axi64_scenario_tb/u_dut`. Không dùng SAIF của bản gốc thay cho v2, vì các thanh ghi bên trong khác tên và khác cấu trúc.

### 6.5 Các lệnh report nên lấy

```tcl
report_clock_gating -multi_stage -verbose
report_power -analysis_effort high -verbose
report_power -hierarchy
report_area -hierarchy
```

Khi đọc kết quả, xem power tăng ở đâu:

| Nơi v2 cao hơn bản gốc | Nguyên nhân nên nghĩ tới |
|---|---|
| Clock gate hoặc mạng clock | Nhiều gate và nhiều tầng hơn, nhưng `act` hiếm khi tắt trong giả định |
| Thanh ghi | Hoạt động giả định quá cao; kiểm tra lại mục 6.3 |
| Logic tổ hợp | Bộ so sánh `nxt != cur` và logic `busy`, `act` |

Power sau synthesis cũng chưa có cây clock thật. Vì clock gating thay đổi chính cây clock, thứ hạng cuối cùng cần kiểm tra lại sau place & route.

### 6.6 DC tự đặt hoạt động như thế nào khi không có SAIF

Không có file SAIF mặc định. DC làm hai bước (Power Compiler UG trang 92–93):

**Bước 1: gán giá trị cho tín hiệu đầu nguồn**

| Loại tín hiệu | Giá trị |
|---|---|
| Ngõ vào chưa có dữ liệu, ngõ ra của black box | Bằng 1 trong 50% thời gian, đổi trạng thái 0,1 lần mỗi chu kỳ |
| Clock | Lấy từ `create_clock` |
| Hằng số | Không đổi trạng thái |

Hai con số nằm trong biến `power_default_static_probability` (0.5) và `power_default_toggle_rate` (0.1). Xem giá trị đang dùng bằng `printvar power_default_*`.

**Bước 2: suy ra phần bên trong.** DC tạo vector ngẫu nhiên theo các giá trị trên, chạy qua netlist bằng bộ mô phỏng không độ trễ, rồi ước tính hoạt động của từng net.

Cách này sai với DMA vì ba lý do:

1. Giá trị từng ngõ vào khác xa thực tế (bảng ở mục 6.1).
2. DC không biết các ngõ vào liên quan với nhau (UG, phần *Switching Activity Propagation and Accuracy*). Ví dụ `penable` chỉ bật sau `psel`, `RVALID` chỉ có sau lệnh đọc.
3. Vector ngẫu nhiên khó tạo ra trình tự ghi cấu hình, khởi động, chạy rồi nghỉ.

Đổi hai biến mặc định không giải quyết được, vì mọi ngõ vào vẫn chung một giá trị. Mục 6.3 sửa được lý do 1; lý do 2 và 3 cần SAIF từ mô phỏng.

### 6.7 Tỉ lệ enable mở khi không có testbench

Cần phân biệt hai tỉ lệ:

| Tỉ lệ | Ý nghĩa | Cần dữ liệu hoạt động? |
|---|---|---|
| Tỉ lệ gating (99,4% của v2) | Bao nhiêu phần trăm thanh ghi có clock gate | Không, chỉ là đếm cấu trúc |
| Tỉ lệ enable mở | Bao nhiêu phần trăm thời gian gate cho clock đi qua | **Có** |

Power của clock phụ thuộc vào tỉ lệ thứ hai. Khi không có testbench, tỉ lệ này **không có giá trị cố định**; DC suy ra cho từng gate từ logic của enable. Các số dưới đây tính tay, coi mọi tín hiệu độc lập, chỉ để hình dung:

| Dạng enable | Cách tính | Enable mở |
|---|---|---:|
| Một ngõ vào trực tiếp | 0,5 | 50% |
| `a & b` | 0,5² | 25% |
| AND của 6 tín hiệu, như giải mã địa chỉ APB | 0,5⁶ | 1,6% |
| OR của 4 tín hiệu | 1 − 0,5⁴ | 94% |
| OR của nhiều tín hiệu, như `busy` hoặc `act` | 1 − 0,5ⁿ | gần 100% |
| `nxt != cur`, nhóm 13 bit | 1 − 0,9¹³ | 75% |

- `act` là OR của nhiều tín hiệu bận, nên DC dễ coi nó gần như luôn mở.
- Enable so sánh cũng dễ bị đoán quá cao. Nhóm `burst_size` 13 bit của `rtl_power` thực tế chỉ mở khoảng 5%, đo từ VCD.

Để xem số DC đang dùng, chạy lệnh dưới và tìm net nối vào chân enable của clock gate. Static probability của net đó là tỉ lệ enable mở mà DC giả định:

```tcl
report_power -net -verbose
```

### 6.8 So sánh theo tình huống khi chưa có SAIF

Không nên dựa vào một con số duy nhất. Report mọi bản với ít nhất hai tình huống, cùng option compile:

| Tình huống | Gán cho ngõ vào |
|---|---|
| Rảnh | `reset`, `psel`, `RVALID0`, `BVALID0`, `periph_*_req` bằng 0; `pclken` bằng 1 |
| Bận | Các giá trị ở mục 6.3 |

Một bản thắng ở cả hai tình huống là dấu hiệu tốt, nhưng chưa phải kết luận chắc chắn, vì hoạt động của thanh ghi bên trong vẫn do DC đoán.

## 7. Vì sao report cho thấy v2 tốn power hơn, và nhiều tầng có kém không

### 7.1 Nhiều tầng không tự nó là kém

Tầng trên không giảm thêm clock tới flop, vì gate lá đã chặn phần đó. Nó chỉ dừng clock tới **các gate lá bên dưới**, còn bản thân nó thì tốn thêm clock.

Nếu coi mỗi gate tốn như nhau, một gate cha điều khiển n gate con chỉ có lời khi tỉ lệ mở thấp hơn 1 − 1/n. Với n = 16, ngưỡng là khoảng 94%:

| Tầng trong v2 | Thời gian mở khi DMA bận | Kết quả |
|---|---:|---|
| Core | 98% | Lỗ nhẹ |
| Kênh | 97% | Lỗ nhẹ |
| AXI ghi | 72% | Có lời |
| AXI đọc | 46% | Có lời |

Thời gian mở là ước tính từ VCD của bản gốc (có thanh ghi nào trong khối thay đổi quanh chu kỳ đó hay không), không phải đo trực tiếp tín hiệu `act`.

Theo mô hình Yosys, v2 có khoảng 218 clock gate, bản gốc 180. Chênh lệch này khó một mình làm v2 tốn hơn bản gốc.

### 7.2 Các nguyên nhân đáng nghi hơn

1. **Hoạt động giả định.** `act` bị coi là gần như luôn mở, enable lá cũng mở nhiều hơn thật. Report khi đó tính đủ chi phí của v2 nhưng thiếu phần lợi.
2. **Logic thêm vào.** Bộ so sánh `nxt != cur` và logic `busy`, `act` chuyển mạch nhiều với dữ liệu ngẫu nhiên.
3. **Khác option.** Số của bản gốc và v2 có thể lấy từ hai lần chạy khác option.

Đây là các khả năng, **chưa được xác nhận**. Bảng phân nhóm trong `report_power` của hai bản sẽ cho biết phần nào tăng (mục 6.5).

## 8. Khuyến nghị

- **Muốn Average cao:** dùng v2, bỏ `-no_boundary_optimization`, bật `compile_clock_gating_through_hierarchy`.
- **Muốn biết bản nào ít power hơn:** compile lại bản gốc cùng option với v2, gán hoạt động ngõ vào theo mục 6.3, rồi so lại. Muốn kết luận chắc thì cần SAIF của từng bản.
- **Chưa nên loại v2 chỉ vì report hiện tại.** Report đó dùng hoạt động giả định khác xa hoạt động đo được.

### Đã và chưa kiểm tra

- `rtl_v2` được chứng minh tương đương với `rtl` theo từng module bằng Yosys. Chứng minh trên toàn thiết kế chưa chạy xong vì quá thời gian.
- `rtl` khớp với bản gốc trong regression có sẵn: 41/41 kết quả như mong đợi, 0 sai lệch.
- `rtl_v2` PASS với `dma_axi64_scenario_tb.sv` ở ba mức nghỉ, số chu kỳ giống bản gốc. Đây chỉ là một kịch bản; v2 **chưa chạy regression UVM**.
