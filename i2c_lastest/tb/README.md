# Testbench cho IP `apb_i2c`

Testbench SystemVerilog tự kiểm tra, không dùng UVM, theo `spec/architecture_spec_en.md`. Chỉ truy cập IP qua cổng.
Kế hoạch: `docs/verification_plan.md`. Danh sách test: `docs/testplan.md`.

## Chạy

QuestaSim, trong thư mục `sim/`:

    vsim -c -do run.do                                          # tất cả test
    vsim -c -do "set TEST 5; do run.do"                         # một test
    vsim -c -do "set GEN {-gSMBUS_EN=0 -gARP_EN=0}; do run.do"  # tham số khác
    vsim -c -do "set COV 1; do run.do"                          # coverage, lưu tb_top.ucdb

Verilator 5.020 trở lên (Linux hoặc WSL):

    sim/run_verilator.sh                                # build rồi chạy tất cả test
    sim/run_verilator.sh -t 5 -G SMBUS_EN=0 -G ARP_EN=0
    sim/run_verilator.sh -l                             # chỉ lint

| Plusarg | Ý nghĩa |
|---|---|
| `+TEST=n`, `+FIRST=a +LAST=b` | Một test, một đoạn test (để chạy song song) |
| `+SEED=n`, `+NRAND=n` | Test ngẫu nhiên |
| `+VERBOSE`, `+VCD` | In mọi phép kiểm và bin còn thiếu; ghi dạng sóng |
| `+NODUT_RUN` | Chạy các test dù không có IP, chỉ để thử testbench |

## Gắn RTL

Tạo `rtl/rtl.f` liệt kê file RTL, đường dẫn tính từ `sim/`, module top tên `apb_i2c`. Script tự thêm `+define+USE_RTL`, khi đó module rỗng trong `tb_top.sv` bị bỏ.

## Kết quả

| Dòng cuối | Ý nghĩa |
|---|---|
| `RESULT: PASS` | Mọi test đã chạy đều đạt |
| `RESULT: FAIL` | Có lỗi, hoặc testbench hỏng (test 0), hoặc không có test nào chạy |
| `RESULT: NO DUT` | Đang dùng module rỗng; chưa kiểm tra gì về IP |

Mã thoát của `run_verilator.sh`: 0, 1, 2 theo thứ tự trên.

## Cấu trúc

| File | Nội dung |
|---|---|
| `i2c_tb_pkg.sv` | Địa chỉ thanh ghi, vị trí bit, CRC-8 |
| `apb_master_bfm.sv`, `i2c_target_bfm.sv`, `i2c_controller_bfm.sv` | BFM |
| `i2c_bus_monitor.sv` | Giải mã bus, đo timing |
| `apb_i2c_checker.sv` | Assertion |
| `i2c_tb_cov.sv` | Functional coverage |
| `tb_top.sv` | Module DUT rỗng, bus, clock, hàm hỗ trợ |
| `tests_*.svh`, `test_list.svh` | Testcase, trình chạy |

## Khi sửa testbench

- Task có chú thích `/*verilator no_inline_task*/` để mã C++ sinh ra không phình lên hàng trăm MB. Verilator không kích hoạt `assign` khi một task như vậy ghi tín hiệu, nên tín hiệu do task điều khiển phải đi qua một tiến trình `always` tường minh như trong `tb_top.sv`.
- Trong nhánh `else` của assertion dùng `+= 1` và `$display`. Với Verilator 5.020, `++` gây lỗi nội bộ, còn `$error` dừng mô phỏng.
