# Hướng dẫn report power bằng DC và testbench

Mục tiêu: so sánh power của ba bản `dma_axi64` trên **cùng một kịch bản hoạt động**, thay cho hoạt động mà DC tự giả định.

| Tên | Thư mục RTL |
|---|---|
| `orig` | `ip-cores/src/dma_axi64` |
| `power` | `rtl_power/rtl` |
| `v2` | `rtl_multistage_cg/rtl_v2` |

**Điều kiện test:** clock 800 MHz (chu kỳ 1.25 ns), input delay và output delay 0.2 ns.

**SAIF RTL đã có sẵn** trong `saif/`, tạo đúng với điều kiện này, nên có thể bắt đầu ngay từ bước 3:

| Mức nghỉ | orig | power | v2 | Số chu kỳ (cả ba bản) |
|---|---|---|---|---:|
| Bận | `orig_idle10.saif` | `power_idle10.saif` | `v2_idle10.saif` | 913 |
| Trung bình | `orig_idle200.saif` | `power_idle200.saif` | `v2_idle200.saif` | 1673 |
| Gần như rảnh | `orig_idle5000.saif` | `power_idle5000.saif` | `v2_idle5000.saif` | 20873 |

Cả 9 lần chạy đều PASS. Nếu sửa RTL, kịch bản, tần số hoặc delay thì phải tạo lại SAIF theo bước 2.

## 1. Tổng quan

```
  RTL từng bản + tb ──(Questa)──► SAIF riêng của từng bản
                                        │
  RTL từng bản ──(DC, cùng option)──────┴──► compile ──► kiểm tra annotation ──► report_power
                                                 │
                                                 └──► netlist ──(Questa, cùng tb)──► SAIF gate-level
                                                                                       │
                                                            report_power lần cuối ◄────┘
```

| Mức | Nguồn hoạt động | Độ tin cậy | Dùng để |
|---|---|---|---|
| 0 | Không có SAIF (DC giả định) | Không dùng để so sánh power | Chỉ xem diện tích, gating |
| 1 | SAIF từ mô phỏng RTL (bước 2–4) | Khá. Thanh ghi và port có dữ liệu đo, logic ở giữa do DC suy ra | So sánh hằng ngày |
| 2 | SAIF từ mô phỏng netlist (bước 5) | Tốt nhất trước layout. Có cả net bên trong và chân enable của clock gate | **Số liệu kết luận** |

Xếp hạng này theo Power Compiler User Guide Q-2019.12, phần *Generating SAIF Files*.

## 2. Tạo SAIF từ RTL bằng Questa (chỉ khi cần tạo lại)

Chạy trong một thư mục làm việc riêng. Ví dụ cho bản gốc, `<root>` là thư mục gốc của project:

```sh
vlib work_orig
vlog -work work_orig -sv -mfcu -suppress 2388 -timescale 1ps/1ps \
     +incdir+<root>/ip-cores/src/dma_axi64 <root>/ip-cores/src/dma_axi64/*.v \
     <root>/comparison/dma_axi64_scenario_tb.sv

vsim -c work_orig.dma_axi64_scenario_tb -voptargs=+acc -onfinish stop +IDLE=200 \
     -do "run 12.5 ns; power add -r /dma_axi64_scenario_tb/u_dut/*; run -all; power report -all -bsaif orig_idle200.saif; quit -f"
```

Làm lại với `power` và `v2`: chỉ đổi thư mục RTL, tên `work_*` và tên file `.saif`.

| Tuỳ chọn | Vì sao cần |
|---|---|
| `-gCLK_PERIOD`, `-gIO_DELAY` (không ghi ở trên) | Tb mặc định 1.25 ns và 0.2 ns. Chỉ thêm khi muốn đổi. **Phải bằng giá trị trong DC** |
| `run 12.5 ns` trước `power add` | Bỏ đoạn reset khỏi phép đo. Đoạn này dài 10 chu kỳ, nên nếu đổi chu kỳ thì đổi thành 10 × `CLK_PERIOD` |
| `-timescale 1ps/1ps` | RTL có trễ `#1`. Với timescale này trễ là 1 ps; nếu dùng 1 ns thì trễ chiếm gần hết chu kỳ 1.25 ns |
| `-onfinish stop` | Không có thì `$finish` thoát vsim trước khi file SAIF được ghi |
| `-voptargs=+acc` | Giữ lại các tín hiệu bên trong để ghi hoạt động |
| `-suppress 2388` | Chỉ bản gốc cần: `dma_axi64.v` dùng ba tín hiệu trước khi khai báo |

Dùng SAIF trực tiếp, không đi qua VCD: **VCD không chứa mảng `Mem`** (256 bit FIFO dữ liệu), nên SAIF đổi từ VCD sẽ thiếu nhóm thanh ghi này.

Tb đưa ngõ vào tới DUT 0.2 ns sau cạnh clock và nhận ngõ ra trễ thêm 0.2 ns, tương ứng với `set_input_delay` và `set_output_delay`. Tb tự đặt timescale riêng nên không bị `-timescale` ảnh hưởng.

**Kiểm tra trước khi sang bước 3:**

- [ ] Log có dòng `RESULT: PASS`.
- [ ] Số chu kỳ của ba bản bằng nhau (1673 với `+IDLE=200`). Nếu khác, xem mục 6.
- [ ] Trong file SAIF, `reset` có `T1` bằng 0:

  ```sh
  grep -m1 "(reset (T0" orig_idle200.saif
  grep -c "(Mem" orig_idle200.saif        # bản gốc: 256
  ```

  `v2` chia FIFO theo cách viết khác, nên tên và số dòng có thể khác 256.

## 3. Tổng hợp trong DC với SAIF

Mỗi bản chạy trong một phiên DC riêng, **cùng thư viện, cùng constraint, cùng option**. Chèn các lệnh sau vào đúng vị trí trong flow bạn đang dùng.

**3.1 Trước khi đọc RTL**

```tcl
saif_map -start
```

Lệnh này lưu ánh xạ tên từ RTL sang netlist. Thiếu nó thì nhiều thanh ghi không nhận được hoạt động sau compile.

**3.2 Sau khi đọc RTL và link, trước compile**

Constraint cho 800 MHz và delay 0.2 ns. Các số dưới đây giả sử thư viện dùng đơn vị ns; nếu thư viện dùng ps thì là 1250 và 200 (xem bằng `report_lib`):

```tcl
create_clock -name clk -period 1.25 [get_ports clk]
set_input_delay  0.2 -clock clk [remove_from_collection [all_inputs] [get_ports clk]]
set_output_delay 0.2 -clock clk [all_outputs]
```

Đọc SAIF:

```tcl
read_saif -auto_map_names -input saif/orig_idle200.saif -instance_name dma_axi64_scenario_tb/u_dut -verbose
report_saif -hierarchy -rtl_saif -missing
```

**3.3 Compile, giống nhau cho cả ba bản**

```tcl
set compile_clock_gating_through_hierarchy true
set_clock_gating_style -num_stages 3 -max_fanout 16
compile_ultra -gate_clock -no_autoungroup
```

Nếu flow của bạn đã có thêm tuỳ chọn cho `set_clock_gating_style` thì giữ nguyên chúng. Không dùng `-no_boundary_optimization`, vì nó chặn gating xuyên module và làm Average của `v2` rơi từ 2.6 xuống 1.5. Nếu bắt buộc phải có, hãy dùng nó cho cả ba bản.

SAIF đọc trước compile cũng có thể ảnh hưởng tới cách DC tối ưu power. Điều đó hợp lệ, miễn là cả ba bản đều làm như vậy.

**3.4 Lưu netlist (dùng cho bước 5)**

```tcl
change_names -rules verilog -hierarchy
write -format verilog -hierarchy -output orig_netlist.v
write_sdf orig.sdf
write -format ddc -hierarchy -output orig.ddc
```

## 4. Kiểm tra annotation rồi mới report

**4.1 Kiểm tra**

```tcl
report_saif -hierarchy -rtl_saif
get_switching_activity [get_ports reset]
get_switching_activity [get_ports psel]
```

- [ ] Cột **User Annotated** của các đối tượng RTL gần 100%. Nếu thấp, xem mục 7.
- [ ] `reset` có probability 0, không phải 0.5.
- [ ] `psel` khoảng 0.06 với `+IDLE=200`, không phải 0.5.

Nếu `reset` hoặc `psel` vẫn là 0.5 thì SAIF chưa được nhận và report power **không dùng được**.

**4.2 Report**

```tcl
report_power -analysis_effort high -verbose         ;# tổng, internal, switching, leakage
report_power -hierarchy -levels 6                   ;# theo từng khối
report_clock_gating -multi_stage                    ;# Average, tỉ lệ gating
report_area -hierarchy
report_qor                                          ;# timing phải đạt 1.25 ns ở cả ba bản
```

Tuỳ phiên bản DC, bảng theo nhóm (`clock_network`, `register`, `combinational`) có sẵn trong `report_power` mặc định, hoặc lấy bằng:

```tcl
report_power -groups "clock_network register combinational"
```

## 5. Số liệu kết luận: SAIF từ netlist

SAIF từ RTL không có hoạt động của net sinh ra khi tổng hợp, ví dụ chân enable của clock gate. Để so sánh clock gating, đây là phần quan trọng nhất, nên hãy lấy số cuối cùng từ netlist.

**5.1 Mô phỏng netlist với cùng tb**

`<lib>.v` là file Verilog mô phỏng của thư viện cell, do bên cung cấp thư viện đưa kèm:

```sh
vlib work_orig_gate
vlog -work work_orig_gate -sv -timescale 1ns/1ps <lib>.v orig_netlist.v <root>/comparison/dma_axi64_scenario_tb.sv

vsim -c work_orig_gate.dma_axi64_scenario_tb -voptargs=+acc -onfinish stop +notimingchecks +IDLE=200 \
     -do "run 12.5 ns; power add -r /dma_axi64_scenario_tb/u_dut/*; run -all; power report -all -bsaif orig_gate.saif; quit -f"
```

- Log phải có `RESULT: PASS`, cùng số chu kỳ như RTL.
- Để tính cả glitch, thêm `-sdfmax /dma_axi64_scenario_tb/u_dut=orig.sdf`. Clock vẫn là lý tưởng trước layout, nên vẫn giữ `+notimingchecks`.
- Nếu ra X hoặc FAIL khi không có SDF, nguyên nhân thường gặp là cell không có trễ, làm dữ liệu chạy đua với clock đi qua clock gate. Hãy dùng mô hình có trễ đơn vị hoặc dùng SDF.

**5.2 Report lại với SAIF này**

Trong phiên DC còn mở, hoặc sau khi đọc lại `orig.ddc`:

```tcl
reset_switching_activity
read_saif -input orig_gate.saif -instance_name dma_axi64_scenario_tb/u_dut -verbose
report_saif -hierarchy
report_power -analysis_effort high -verbose
report_power -hierarchy -levels 6
```

Ở bước này `report_saif` không cần `-rtl_saif`, và tỉ lệ User Annotated của Nets nên gần 100%.

## 6. So sánh kết quả

**Chạy ít nhất ba mức nghỉ.** Clock gating có lời nhiều hay ít phụ thuộc vào tỉ lệ rảnh:

| Tình huống | Plusarg | Thời gian `idle` bằng 1 (bản gốc) |
|---|---|---:|
| Bận | `+IDLE=10` | khoảng 20% |
| Trung bình | `+IDLE=200` | 57% |
| Gần như rảnh | `+IDLE=5000` | 97% |

Chỉ compile **một lần** cho mỗi bản, với SAIF của `+IDLE=200`. Hai mức còn lại chỉ cần `reset_switching_activity`, `read_saif` rồi `report_power`. Nếu compile lại với SAIF khác, netlist có thể đổi và không còn so được.

**Bảng cần điền cho mỗi mức:**

| | orig | power | v2 |
|---|---:|---:|---:|
| Số chu kỳ mô phỏng | | | |
| User Annotated (%) | | | |
| clock_network | | | |
| register | | | |
| combinational | | | |
| Leakage | | | |
| **Tổng** | | | |
| Diện tích | | | |
| Average stages / tỉ lệ gating | | | |

**Cách đọc:**

| Dấu hiệu | Ý nghĩa |
|---|---|
| `clock_network` của v2 cao hơn | Các tầng thêm vào tốn hơn phần chúng tiết kiệm được ở mức tải đó |
| `register` thấp hơn bản gốc | Enable đóng đúng lúc, đây là lợi ích mong muốn |
| `combinational` cao hơn | Giá của bộ so sánh và logic `busy`, `act` |
| Thứ hạng thay đổi theo mức nghỉ | Chọn theo tỉ lệ nghỉ thật của hệ thống |

- Nếu một bản không đạt timing ở 800 MHz, chưa nên so power: DC có thể đã dùng nhiều cell lớn hơn để cố đạt timing.
- Với bộ SAIF có sẵn, ba bản có cùng số chu kỳ nên so công suất trực tiếp được. Nếu số chu kỳ khác nhau, hãy so **năng lượng = công suất × số chu kỳ × chu kỳ clock**, không so công suất.
- Chênh lệch chỉ vài phần trăm chưa đủ để kết luận trước layout.

## 7. Lỗi thường gặp

| Hiện tượng | Nguyên nhân | Cách xử lý |
|---|---|---|
| Không có file `.saif` | Thiếu `-onfinish stop` | Thêm vào lệnh vsim |
| `read_saif` báo không đọc được gì | Sai `-instance_name` | Dùng `dma_axi64_scenario_tb/u_dut` |
| User Annotated thấp sau compile | Thiếu `saif_map -start`, hoặc đặt sau khi đọc RTL | Chạy lại từ đầu |
| Một số thanh ghi không khớp | Tên bị đổi | Xem `report_saif -rtl_saif -missing`, thêm tay bằng `saif_map -add_name` |
| `reset` bằng 0.5 | SAIF chưa được nhận | Kiểm tra lại mục 4.1 |
| Power cao hoặc thấp theo đúng một tỉ lệ | Chu kỳ clock của tb khác `create_clock` | Sửa `-gCLK_PERIOD`, tạo lại SAIF |
| Dùng SAIF của bản này cho bản khác | Tên và cấu trúc thanh ghi khác nhau | Mỗi bản dùng SAIF của chính nó |

## 8. Giới hạn

- Sau synthesis chưa có cây clock thật. Clock gating thay đổi chính cây clock, nên thứ hạng cuối cùng cần kiểm tra lại sau place & route.
- Kịch bản của tb là một ví dụ: copy bộ nhớ, joint mode và command list. Nó không có truyền với ngoại vi. Nếu sản phẩm dùng DMA khác thế, hãy sửa kịch bản cho giống.

### Đã và chưa kiểm tra

| Nội dung | Trạng thái |
|---|---|
| Mô phỏng RTL ba bản, ba mức nghỉ, 800 MHz, delay 0.2 ns | Đã chạy trên Questa 10.7c, 9/9 PASS, số chu kỳ giống nhau |
| 9 file SAIF | Đã kiểm tra: `reset` luôn bằng 0, thời lượng khớp ở mọi net, có thanh ghi FIFO |
| Ba bản có đạt 800 MHz không | **Chưa biết**, cần DC với thư viện của bạn |
| Lệnh DC | **Chưa chạy** (không có DC). Các lệnh SAIF, `report_power` và `report_clock_gating` đối chiếu với Power Compiler User Guide Q-2019.12 |
| Mô phỏng netlist ở bước 5 | **Chưa chạy** (chưa có netlist và thư viện cell) |
