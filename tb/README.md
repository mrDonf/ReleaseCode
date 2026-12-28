# Testbench cho IP `apb_i2c`

Testbench SystemVerilog thuần (không UVM), tự kiểm tra, viết theo `spec/architecture_spec_en.pdf`.
Chỉ truy cập IP qua cổng (chương 3), không dùng tín hiệu nội bộ của RTL.

## Cấu trúc

| File | Nội dung |
|---|---|
| `i2c_tb_pkg.sv` | Địa chỉ thanh ghi, vị trí bit, cờ lệnh CMD, CRC-8 |
| `apb_master_bfm.sv` | APB4 master, nhiều tiến trình dùng chung được |
| `i2c_target_bfm.sv` | Target I2C bên ngoài (khi IP là controller) |
| `i2c_controller_bfm.sv` | Controller I2C bên ngoài (khi IP là target) |
| `i2c_bus_monitor.sv` | Giải mã S/Sr/P/byte và đo timing trên bus |
| `apb_i2c_checker.sv` | SVA: APB, đường ngắt, handshake DMA, `scl_cs_en_o`, X trên output |
| `tb_apb_i2c.sv` | Top: clock, reset, bus open-drain, DUT, các hàm hỗ trợ, trình chạy test |
| `tests_*.svh` | Các test (gồm cả DMAC model trong `tests_dma.svh`) |

## Chạy

Tạo `rtl/rtl.f` liệt kê file RTL (đường dẫn tính từ `sim/`), module top tên `apb_i2c`, rồi:

    cd sim
    vsim -c -do run.do                      # tất cả test
    vsim -c -do "set TEST 5; do run.do"     # một test

Khi chưa có `rtl/rtl.f`, script chỉ biên dịch testbench. Plusarg: `+TEST=n`, `+VERBOSE`, `+VCD`.
Dòng cuối của log là `RESULT: PASS` hoặc `RESULT: FAIL`.

Tham số của top (`FIFO_DEPTH`, `TFIFO_DEPTH`, `SMBUS_EN`, `ARP_EN`, `ASYNC_CLK`, `DMA_CH`,
`SYNC_STAGES`, `CG_MODE`) được truyền xuống IP; test của chức năng không có mặt thì báo `SKIPPED`.
Test giả định FIFO sâu ít nhất 16. I2C_CLK = 100 MHz; PCLK ≈ 137 MHz, bất đồng bộ (bằng I2C_CLK khi `ASYNC_CLK = 0`).

## Test và mục đặc tả

| Test | Chức năng | Mục |
|---|---|---|
| 1 | Giá trị reset, output trong reset, PARAM/VERSION | 2.4, 3.5, 5.1, 6.1.1 |
| 2 | Đọc/ghi thanh ghi, PSTRB, khóa khi EN = 1, PSLVERR | 3.6, 3.7, 5.2 |
| 3 | FIFO: mức, ngưỡng, flush, FIFO_ERR | 3.7, 4.7, 5.2.4, 5.2.5 |
| 4 | Ngắt: W1C, INTR_TEST, mặt nạ, nhóm | 4.8 |
| 5–7 | Controller ghi, đọc, ghi rồi đọc (Sr) | 6.3–6.5 |
| 8 | NACK, NAKOK, khóa CMD FIFO | 4.4.4, 4.4.9 |
| 9 | Lỗi lệnh E1–E9 | 4.4.5, 4.15.5 |
| 10 | CMD rỗng / CRX đầy, target ngoài kéo giãn SCL | 4.4.1, 4.4.2 |
| 11 | ABORT, CTRL_EN = 0 giữa transfer | 4.4.9 |
| 12 | Timing Sm, Fm, Fm+ | 4.11, 6.2 |
| 13, 14 | Hs-mode, START byte | 4.4.7, 4.4.8 |
| 15 | Mất arbitration, chuyển vai trò, tự gọi địa chỉ mình | 4.4.6, 4.6 |
| 16, 17 | Lệnh CNT, CXFER; Quick Command | 4.15, 4.19.4 |
| 18–20 | Target nhận, phát, kéo giãn SCL, NOSTRETCH, AACK, TNACK | 4.5, 4.19.5 |
| 21–23 | General call, địa chỉ dành riêng, 10-bit, Device ID | 4.5.1, 4.5.6, 4.19.3 |
| 24, 25 | Target trong Hs-mode, target mất arbitration | 4.5.7, 4.18 |
| 26–28 | PEC, block, ACK từng byte (TACK) | 4.15.3, 4.16, 4.17 |
| 29, 30 | ARA, ARP | 4.22, 4.23 |
| 31 | SCL_TOUT, SDA_TOUT, TEXT, CEXT | 4.3.5, 4.20 |
| 32 | Bus clear, BC_EARLY, BC_RST, SMBRST | 4.4.10, 4.21 |
| 33, 34 | START/STOP sai vị trí, bus bận, giới hạn BFT | 4.3, 4.4.3, 4.5.9, 4.5.10 |
| 35 | Lọc nhiễu | 4.2 |
| 36–38 | DMA một và hai kênh, end handshake, CLR, DENY | 4.9, 4.24, 6.15 |
| 39 | SWRST | 5.2.1, 6.1.2 |
| 40, 41 | Wake-up khi PCLK dừng, mất I2C_CLK | 4.13.7, 4.25 |
| 42 | BUSMON override | 4.10 |

## Chưa kiểm tra

- Chức năng an toàn (chương 12, `SAFETY_LVL` ≥ 1), DFT, công suất/clock gating.
- PMBus Zone Read; ARP có địa chỉ (directed), MODE 1/2, PTA, DEF_ADDR.
- Đổi tần số PCLK lúc đang chạy, jitter CDC, nhiều tỉ lệ clock khác nhau, t_r/t_f khác 0 trên bus.
- Không có functional coverage và kích thích ngẫu nhiên.
