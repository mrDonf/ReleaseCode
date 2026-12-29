# Kế hoạch kiểm thử chức năng — IP `apb_i2c`

| | |
|---|---|
| Đặc tả | `spec/architecture_spec_en.md`, IP `VERSION` = `0x0003_0201` |
| Testbench | `tb/`, top `tb_top` |
| Danh sách test | `docs/testplan.md` |
| Trạng thái | Testbench đã biên dịch và tự kiểm tra trên Verilator và QuestaSim. **Chưa chạy với RTL** (mục 10) |

## 1. Mục tiêu và phạm vi

Kiểm tra bằng mô phỏng rằng IP hoạt động đúng đặc tả ở mức cổng: APB, bus I2C/SMBus, DMA, ngắt, wake-up, cổng an toàn và DFT. Testbench không đọc tín hiệu nội bộ, nên dùng được với mọi cách viết RTL.

**Trong phạm vi:** chương 2–6, các ràng buộc R1–R42 (7.3), phần 10.2 quan sát được ở cổng, và các cơ chế an toàn quan sát được ở cổng hoặc thanh ghi (chương 12).

**Ngoài phạm vi, cần công cụ hoặc môi trường khác:**

| Nội dung | Cách làm |
|---|---|
| CDC/RDC, jitter của synchronizer | Công cụ CDC; mô hình flop có jitter |
| R17 và chương 9 (clock gating) | Assertion bên trong RTL, công cụ công suất |
| R18 (bộ đếm chỉ so sánh `==`) | Lint |
| Scan, ATPG, kiểm tra tương đương (10.3–10.6) | Công cụ DFT, LEC |
| Lật bit, stuck-at, đo DC/FDTI/FRTI (12.14) | Chiến dịch fault injection trên RTL/netlist |
| R36: so sánh từng chu kỳ `SAFETY_LVL` 0 với 1, 2 | Môi trường chạy song song hai RTL |
| Đặc tính điện của pad | Mô phỏng analog |

## 2. Môi trường

```
             +------------------ tb_top ------------------+
 APB BFM --->| APB        apb_i2c (DUT)     scl/sda oe, i |<--> bus wired-AND <--> target BFM
 DMAC model->| DMA                              smbalert  |          ^  ^-------> controller BFM
             |                                  irq, wake |          |  ^-------> mô hình target kẹt,
             +--------------------------------------------+          |            hold_*, glitch, cut_sda
                 checker (SVA)       coverage                    bus monitor
```

| Thành phần | File | Nhiệm vụ |
|---|---|---|
| APB BFM | `apb_master_bfm.sv` | Đọc/ghi APB, nhiều tiến trình dùng chung; parity lẻ, có thể cố ý làm sai; giới hạn wait state để không treo |
| Target BFM | `i2c_target_bfm.sv` | Target ngoài: ACK/NACK theo vị trí, kéo giãn SCL, dữ liệu trả về |
| Controller BFM | `i2c_controller_bfm.sv` | Controller ngoài: Sm, Fm, Fm+, Hs, UFm; nhường khi target kéo giãn; Sr, START/STOP sai vị trí |
| Bus monitor | `i2c_bus_monitor.sv` | Giải mã S/Sr/P/byte/ACK, byte dở dang; đo tLOW, tHIGH, tBUF, setup, hold, độ trễ kéo SCL |
| Checker | `apb_i2c_checker.sv` | Assertion ở cổng, bật trong mọi test (mục 5) |
| Coverage | `i2c_tb_cov.sv` | Bin viết tay chạy ở cả hai công cụ; covergroup chỉ có trong Questa (mục 7) |
| DMAC model | `tests_dma.svh` | Bắt tay request/ack, `LAST_OKAY`, `DENY`, kết thúc bằng `end_req` |
| Hàm hỗ trợ, scoreboard | `tb_top.sv` | Reset, khởi tạo theo 6.1–6.2, kỳ vọng và so sánh |

**Clock:** `I2C_CLK` = 100 MHz; `PCLK` ≈ 137 MHz không đồng bộ, đổi được chu kỳ và dừng được giữa lúc chạy. Khi `ASYNC_CLK = 0`, `PCLK` = 100 MHz.

**DUT rỗng:** `tb_top.sv` khai báo module `apb_i2c` chỉ có tham số và cổng. Khi biên dịch với `+define+USE_RTL`, module này bị bỏ và RTL thật được dùng. Với module rỗng, kết quả là `RESULT: NO DUT`, không bao giờ là PASS.

## 3. Chiến lược

1. **Test 0 – tự kiểm tra testbench.** BFM, monitor, CRC-8 và các mô hình lỗi được kiểm tra với nhau trước mọi lượt chạy. Test 0 lỗi thì dừng, không kết luận gì về IP.
2. **Test có hướng (1–57).** Mỗi nhóm chức năng có test riêng, gồm luồng bình thường, luồng lỗi và các góc nêu trong chương 11 của đặc tả.
3. **Test ngẫu nhiên (58–60).** Độ dài, hướng, địa chỉ, tốc độ, kéo giãn, vị trí NACK. Bộ sinh số cho cùng một chuỗi ở cả hai công cụ; đổi bằng `+SEED`, `+NRAND`.
4. **Test an toàn (61–65).** Chỉ chạy khi `SAFETY_LVL ≥ 1`.
5. **Assertion** hoạt động trong mọi test khi có IP.
6. **Nhiều cấu hình tham số** (mục 4).

Kỳ vọng luôn tính từ đặc tả (công thức 4.11, CRC-8, định dạng TRX/CRX), không lấy từ kết quả của DUT.

## 4. Cấu hình hồi quy

| # | Tham số khác mặc định | Kiểm tra thêm |
|---|---|---|
| C1 | (mặc định: hai clock, FIFO 16, SMBus, ARP, 2 kênh DMA, `SAFETY_LVL = 0`) | Toàn bộ chức năng; cổng an toàn bằng 0 |
| C2 | `SMBUS_EN=0 ARP_EN=0 DMA_CH=0` | Khối bị bỏ (2.4), lỗi lệnh E9 |
| C3 | `ASYNC_CLK=0 DMA_CH=1 ARP_EN=0` | Một clock, một kênh DMA |
| C4 | `FIFO_DEPTH=8 TFIFO_DEPTH=32 SYNC_STAGES=3` | Hai độ sâu khác nhau, `LAT` tăng 1 |
| C5 | `SAFETY_LVL=1` | Test 61–65 |
| C6 | `SAFETY_LVL=2 ASYNC_CLK=0` | Lockstep, một clock |
| C7 | `SAFETY_LVL=2` | Lockstep, hai clock |
| C8 | `CG_MODE=0` và `CG_MODE=2` | Chức năng không đổi theo mức clock gating |

Mỗi cấu hình nên chạy ít nhất 5 seed cho test 58–60, trong đó có một lượt `+NRAND=500`.

Giới hạn: các test có hướng được viết cho FIFO sâu ít nhất 16. Với độ sâu 4 hoặc 8, một FAIL phải được xem lại trước khi kết luận là lỗi IP, vì test có thể nạp nhiều hơn độ sâu FIFO.

## 5. Kiểm tra tự động

| Loại | Nội dung |
|---|---|
| Scoreboard bus | Chuỗi S, Sr, P, byte và ACK/NACK trên dây so với kỳ vọng |
| Scoreboard TRX | Thẻ địa chỉ (`01`, `11`), dữ liệu, mục kết thúc và nguyên nhân (R6, R23) |
| Scoreboard CRX | Dữ liệu, cờ `LAST`, `PEC` |
| Timing | tLOW, tHIGH, tHD;STA, tSU;STA, tSU;STO, tBUF, tSU;DAT, tHD;DAT theo 4.11 và 4.27.4 |
| DMA | Số phần tử, chuỗi loại request/ack |
| Trạng thái | `CSTAT`, `INTR_STAT`, `STATUS`, `CXFER`, `TXFER`, `PEC_STAT`, `ARP_STAT`, `SF_*` |

**Assertion trong `apb_i2c_checker.sv`**

| Assertion | Yêu cầu |
|---|---|
| `a_rd_nowait` | R24: đọc APB không có wait state |
| `a_slverr_wait`, `a_wr_nowait` | 3.7: `PSLVERR = 0` khi chờ; không chờ khi `ASYNC_CLK = 0` |
| `a_wait_lim` | R19: giới hạn wait state |
| `a_no_x_p`, `a_no_x_rd`, `a_no_x_i` | Output không có X (chỉ có tác dụng trong Questa, Verilator chỉ có hai trạng thái) |
| `a_cs_oe`, `a_cs_hs`, `a_cs_pp` | R3: nguồn dòng SCL; loại trừ với push-pull |
| `a_req_hold`, `a_req_drop`, `a_req_clr`, `a_no_early`, `a_gap` | R8, 4.9.3, 4.9.7 |
| `a_end_ack`, `a_absent` | 4.9.6; kênh DMA không có mặt |
| `a_pp`, `a_alert` | R38, R39 |
| Tiến trình R40 | Không kéo SDA khi SCL cao mà SDA đã thấp sẵn |
| `a_wait_act` | R41: START đang chờ hoặc đang chạy |
| `a_irq`, `a_irq_ctrl`, `a_irq_tgt`, `a_irq_err` | 4.8: đường ngắt khớp `INTR_STAT` và mặt nạ |
| `a_rdy_chk`, `a_rd_chk`, `a_irq_chk`, `a_dma_chk` | Parity ở output khi `SAFETY_LVL ≥ 1` |
| `a_code_p`, `a_code_i`, `a_safe`, `a_sf0` | R33, R34; cổng an toàn bằng 0 khi `SAFETY_LVL = 0` |

## 6. Truy vết ràng buộc → test

| Ràng buộc | Test | Ràng buộc | Test |
|---|---|---|---|
| R1 | 19 | R24 | assertion, 56 |
| R2 | 10 | R25 | 19 |
| R3 | assertion, 13 | R26 | 37, 55 |
| R4 | 15 | R27 | 54, `wait_cmpl` ở mọi test controller |
| R5 | 18, 51 | R28 | 41 |
| R6 | scoreboard, 5–7, 18, 58–60 | R29 | 34, 46 |
| R7 | 34 | R30 | 32, 48 |
| R8 | assertion, 36, 37, 55 | R31 | 33 |
| R10 | 28 | R32 | 34, 49 |
| R11 | 28, 51 | R33 | assertion, 63 |
| R12 | 25 | R34 | assertion, 61–65 |
| R14 | 30, 53 | R35 | 65 |
| R15 | 54 | R36 | 65 (một phần) |
| R16 | 11, 34, 46 | R37 | 61 |
| R17 | ngoài phạm vi | R38 | assertion, 43, 44 |
| R18 | ngoài phạm vi | R39 | assertion, 45 |
| R19 | assertion, 41 | R40 | tiến trình R40, 46 |
| R20 | 54 | R41 | assertion, 46, 48, 54 |
| R21 | 39, 56 | R42 | 43, 47 |
| R22 | 8, 46 | | |
| R23 | 18, 31, 33, 44 | | |

R9 và R13 không được dùng trong đặc tả.

## 7. Functional coverage

Bin viết tay được in cuối mỗi lượt chạy ở cả hai công cụ. Dùng `+VERBOSE` để liệt kê bin còn thiếu. Questa có thêm covergroup lưu vào UCDB (`set COV 1`).

| Nhóm (11.1) | Đang đo | Phần chưa đo tự động |
|---|---|---|
| CG1 | Vai trò × đọc/ghi × Sm, Fm, Fm+, Hs, UFm | Địa chỉ 10-bit (test 22, 50 có chạy nhưng không có bin) |
| CG2 | 14 nguyên nhân trong `CSTAT` | Nguyên nhân × thời điểm (địa chỉ, dữ liệu, ACK, Sr, STOP, chờ bus) |
| CG3 | 7 khoảng chu kỳ `PCLK`, từ dưới 3 ns đến trên 100 ns, `I2C_CLK` 10 ns | `PCLK` nhanh hơn 4 lần, jitter |
| CG4 | Tham số của lượt chạy | Gộp nhiều cấu hình phải làm bằng UCDB |
| CG5 | Không có bin; test 49 quét 8 cặp `SCL_LOW`/`THD_DAT` và 3 giá trị `IDLE_VAL` | Từng trường timing: 0, nhỏ nhất, điển hình, lớn nhất |
| CG6 | Mức 0, 1, giữa, đầy − 1, đầy của 4 FIFO; `SEL` × request × ack; `end_req` | Mức FIFO × sự kiện × `BLK` |
| CG7 | Không có | Hai sự kiện trong cùng một chu kỳ |
| CG8 | Từng `ID` của `SF_INJ` | `ARG`; bit `SF_SEN` × pha (test 63 có 6 lỗi × 3 pha) |
| CG9 | 16 loại lệnh | Giao thức × PEC đúng/sai × vai trò |

Ngoài ra còn đo: thanh ghi đã đọc/đã ghi, 32 nguồn ngắt, sự kiện ARP, wake-up.

## 8. Khoảng trống so với chương 11

Các tình huống sau của đặc tả **chưa có hoặc mới có một phần**. Cần bổ sung khi đã có RTL.

| Tình huống | Hiện trạng |
|---|---|
| Sự kiện trùng đúng một chu kỳ: W1C với set, `ABORT` với kết thúc, hết `BFT` với bus rảnh, ba lệnh với `SCL_TOUT`/`BUS_ERR` | Chưa có |
| `ABORT` theo từng nguyên nhân khi CPU và DMA vẫn ghi `CMD` | Một phần (8, 11, 36, 46) |
| Hai target cùng trả lời ARA/ARP | Dùng mô hình ép SDA, không có hai DUT |
| Bus clear với target kẹt ở mọi giá trị byte | Test 48 kẹt ở bit 0–7 với một số giá trị |
| Sleep 6.26 ở mọi pha của hai clock | Test 54 đọc trạng thái liên tục, không quét pha |
| Hai kênh DMA với mọi cặp `SEL` | Một số cặp (38, 55) |
| Target nhả bus do timeout khi bật an toàn (12.6.6) | Chưa có |
| Hồi quy an toàn với mọi tỉ lệ clock và jitter | Một tỉ lệ (65) |
| Quét liên tục t_r/t_f trên bus | Chỉ sườn lên chậm trong test 48 |

## 9. Tiêu chí hoàn thành

- Mọi cấu hình C1–C8: `RESULT: PASS`, không có lỗi assertion.
- Functional coverage của mục 7 đạt 100 %, bin loại trừ có lý do bằng văn bản.
- Code coverage (line, branch, condition, toggle, FSM) 100 % sau loại trừ (11.1).
- Mỗi R trong mục 6 có ít nhất một test đạt; mỗi assertion đã được kích hoạt.
- Các khoảng trống ở mục 8 đã được bổ sung hoặc có văn bản chấp nhận.

## 10. Trạng thái và rủi ro

| Đã kiểm tra | Kết quả |
|---|---|
| Biên dịch C1–C8 trên Verilator 5.020 và Questa 10.7c | Đạt |
| Test 0 trên C1–C8, cả hai công cụ | PASS |
| Module rỗng | `RESULT: NO DUT`, kết thúc bình thường |
| Module nháp chỉ trả lời APB, mọi output khác bằng 0 | Không test nào trong 1–65 PASS nhầm (C1 và C7, Verilator) |

**Rủi ro chính:** test 1–65 chưa từng chạy với RTL đúng. Kỳ vọng được suy ra từ đặc tả, nên vẫn có thể có lỗi trong chính testbench. Khi có RTL, mỗi FAIL phải được đối chiếu với đặc tả trước khi kết luận lỗi nằm ở IP hay ở testbench.
