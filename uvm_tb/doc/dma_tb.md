# UVM testbench cho dma_axi64 (opencores AXI DMA, bản build PR200)

## 1. Cấu trúc

```
dma_axi/uvm_tb/
  tb/   dma_tb_top.sv      top: DUT dma_axi64 + VIP AXI5 (subordinate/memory) + VIP APB (requester) + dma_sys_if
        dma_sys_if.sv      periph_req/clr, INT, idle, probe white-box (chỉ cho coverage), assertion side-band
  env/  dma_defs.svh       tham số build, địa chỉ thanh ghi, bit ngắt, dma_static_cfg, dma_desc
        dma_reg_model.svh  RAL (reset/access đúng theo RTL)
        dma_scoreboard.svh checker end-to-end luồng dữ liệu DMA
        dma_periph_model.svh mô hình ngoại vi (periph_req/periph_clr), đo latency như dma_perf cũ
        dma_coverage.svh   mô hình functional coverage của DUT
        dma_env.svh        env: apb_env + axi5_env (VIP, không sửa) + RAL/predictor + scoreboard + coverage
  tests/ dma_vseq_lib.svh  virtual sequences (kịch bản)
        dma_tests.svh      các test UVM
  sim/  run.py             compile / run / regression / merge coverage (Questa 10.7c, UVM 1.2)
        regress.list       danh sách regression
        dma_rtl.v          danh sách RTL (filelist gốc bỏ dma_axi64_wrap và axi_slave nội bộ)
common/                    thư viện chung mà VIP phụ thuộc (vip_common_pkg, vip_clk_rst_if, vip_macros) - copy nguyên vẹn
```

Kết nối:

| Cổng DUT | Thành phần TB |
|---|---|
| APB3 (0x0000..0x1FFF) | `apb_env` (VIP APB, VIP_MASTER), front door của RAL qua `apb_reg_adapter` (VIP) |
| AXI master 64 bit | `axi5_env` (VIP AXI5, VIP_SLAVE = bộ nhớ) + `axi5_scoreboard` (VIP) + protocol checker của `vip_axi5_if` |
| periph_tx/rx_req/clr[31:1] | `dma_periph_model` |
| INT, idle | `dma_sys_if` + coverage + kiểm tra trong sequence |

## 2. Cách chạy

```
cd dma_axi/uvm_tb/sim
python run.py compile
python run.py run dma_mem2mem_test --seed 5 --plusargs "+DMA_N=100"
python run.py regress                 # chạy regress.list, merge coverage -> cov_report.txt, cov_report_details.txt
python run.py run dma_random_test --gui
```

`+DMA_N=<n>`: số lệnh của các test ngẫu nhiên. `+DMA_RTL_INT_MAP`: dma_axi_err_test kiểm thứ tự bit ngắt theo RTL.

## 3. Checker

* **dma_scoreboard** (nhận burst từ monitor của VIP AXI5):
  * đọc: địa chỉ từng byte theo RD_INCR (tăng / cố định), gom luồng dữ liệu đọc của mỗi lệnh;
  * ghi: địa chỉ theo WR_INCR, WSTRB đúng bằng các lane của transfer, mỗi byte ghi = byte đọc ở offset hoán vị theo END_SWAP;
  * burst: INCR, burst nhiều beat phải full-width, căn theo size, không vượt giới hạn burst hiệu dụng
    (RTL `ch_reg_size`: min(BURST_MAX_SIZE, luật FIFO 16/32 byte), 128 ở joint mode);
  * RD/WR_OUTS_MAX (đếm outstanding tự tính từ interface, xem hạn chế VIP #6);
  * command list: mỗi lần fetch là 2 beat x 64 bit ở địa chỉ căn 16 byte, nội dung phải là lệnh test đặt trong bộ nhớ;
  * cuối test: mọi lệnh phải đọc/ghi/kiểm xong; thêm kiểm tra toàn bộ buffer qua backdoor bộ nhớ.
* **axi5_scoreboard (VIP)**: dữ liệu đọc phải bằng bộ nhớ tham chiếu.
* **vip_axi5_if / vip_apb_if (VIP)**: protocol checker (4KB, WLAST, WSTRB, handshake, X ...).
* **RAL**: giá trị reset, bit-bash, PSLVERR theo bảng decode RTL (mọi địa chỉ của không gian 13 bit).
* **dma_sys_if**: periph_clr 1 chu kỳ, không X trên idle/INT/clr, WID = 0, lane WDATA có WSTRB=1 không X.
* **Sequence**: INT_RAWSTAT/INT_STATUS/INT0_STATUS/chân INT, INT_COUNT, BUFF_COUNT, CH_ACTIVE, IDLE, CMD_OUTS, timeouts, WDT.

## 4. Danh sách test

| Test | Nội dung |
|---|---|
| dma_reset_test | (port `apb_reset_test`) giá trị reset mọi thanh ghi, reset giữa mô phỏng, báo SPEC_DEV |
| dma_directed_reg_write_read_test | (port `apb_directed_reg_write_read_test`) đúng các giá trị ghi của test cũ (periph 1→1, 15 byte, burst 8, tokens 3, outs 4), đọc lại, chạy transfer, đo latency periph như dma_perf |
| dma_reg_access_test | bit-bash RAL, PSLVERR mọi địa chỉ đọc/ghi, địa chỉ lệch, PSTRB/PPROT, burst APB back-to-back |
| dma_mem2mem_test / _joint_test / _rand_test | memory→memory, quét 8x8 độ lệch địa chỉ, kích thước, burst max, tokens, outs, INCR/FIXED, swap |
| dma_burst_test | mọi tổ hợp RD/WR_BURST_MAX (luật FIFO), mọi độ dài AXI 1..16 ở joint mode |
| dma_4k_test | buffer vượt biên 4KB |
| dma_list_test | command list 1..7 lệnh, head rỗng / có dữ liệu, CMD_SET_INT none/some/all, CORE0_CH_START |
| dma_power_down_test | dừng list bằng CMD_LAST khi đang chạy (spec 5.7) |
| dma_endian_test | END_SWAP 16/32/64, independent/joint |
| dma_periph_test | ngoại vi RX/TX/cả hai, số periph thấp/cao, PERIPH_DELAY, handshake/luôn request, địa chỉ cố định |
| dma_swctrl_test | PERIPH_RX_CTRL / PERIPH_TX_CTRL (request bằng phần mềm, bit tự xoá) |
| dma_backpressure_test / dma_slow_mem_test | READY ngẫu nhiên, trễ B/R |
| dma_int_test | 13 nguồn ngắt (ghi INT_RAWSTAT), mask, clear từng bit, INT_COUNT sâu 6, chân INT |
| dma_axi_err_test | SLVERR/DECERR đọc/ghi (cửa sổ lỗi / vùng không map của VIP) |
| dma_timeout_test | timeout AW, W, B, AR, R (VIP subordinate giữ kênh > 1024 chu kỳ rồi hồi phục) |
| dma_wdt_test | watchdog (ngoại vi không request 2048 chu kỳ) RX và TX |
| dma_pause_test | pause (CH_ENABLE=0) / resume, không burst nào khi pause |
| dma_restart_test | restart theo spec 5.5 |
| dma_reset_active_test | reset khi đang truyền, sau đó truyền lại |
| dma_random_test | ngẫu nhiên tổng hợp |
| dma_endian_narrow_test, dma_joint_4k_test, dma_power_down_enable_test, dma_axi_err_test (không +DMA_RTL_INT_MAP) | tái hiện lỗi DUT (xfail) |

## 5. Hạn chế của VIP (VIP không bị sửa, xử lý trong testbench)

| # | VIP | Hạn chế | Cách xử lý trong TB |
|---|---|---|---|
| 1 | AXI5 + APB | Phụ thuộc thư viện `common/` (vip_common_pkg, vip_clk_rst_if, vip_macros) không đi kèm thư mục `axi5/`, `apb/` | copy nguyên vẹn vào `common/` của project |
| 2 | common | `vip_common_pkg` cần UVM 1.2 (`uvm_severity.name()`); Questa 10.7c mặc định UVM 1.1d | `run.py` biên dịch/chạy với thư viện UVM 1.2 có sẵn của Questa |
| 3 | AXI5 | Interface AXI5 không có WID (AXI3), AxLEN 8 bit / AxSIZE 3 bit, có AxBURST/LOCK/CACHE/ATOP...; DUT là AXI3-like (LEN 4 bit, SIZE 2 bit, WID, luôn INCR) | tie-off / zero-extend trong `dma_tb_top`; WID kiểm bằng assertion `A_WID` trong `dma_sys_if` |
| 4 | AXI5 + APB | Tín hiệu interface là biến `logic` được cả driver hai vai trò ghi thủ tục → nối DUT bằng `assign` sinh cảnh báo vsim-12003 ("continuous and procedural"), và `assign` từng phần (part-select) là lỗi | chỉ dùng `assign` cả vector; cảnh báo còn lại là tĩnh (driver vai trò ngược không được tạo) |
| 5 | AXI5 | Checker `AXI_A_NO_X` kiểm X trên toàn bộ WDATA, kể cả byte lane có WSTRB=0 (AXI cho phép giá trị bất kỳ); DUT để X ở các lane này (nội dung RAM FIFO) | TB ép các lane WSTRB=0 về 0 trước khi vào VIP; `dma_sys_if.A_WDATA_ACTIVE_NO_X` kiểm các lane WSTRB=1 trên tín hiệu thô của DUT |
| 6 | AXI5 | `axi5_item.outstanding` của monitor xử lý AW/AR trước B/R trong cùng chu kỳ → đếm dư 1 khi response và address mới trùng chu kỳ | scoreboard tự đếm outstanding từ interface (response trước) |
| 7 | AXI5 | Subordinate chỉ có knob toàn cục (ready %, trễ B/R), một cửa sổ SLVERR, một cửa sổ map (DECERR); không điều khiển theo từng giao dịch/kênh | lỗi/timeout tạo bằng cách đổi cấu hình lúc chạy (ready=0, trễ 1300 chu kỳ, err_lo/err_hi, unmapped_decerr) rồi khôi phục |
| 8 | AXI5 | Bộ nhớ subordinate (`cfg.mem`) và bộ nhớ tham chiếu của `axi5_scoreboard` (`ref_mem`) là hai đối tượng riêng | `dma_env.mem_write()` preload backdoor vào cả hai |
| 9 | AXI5 | Monitor chỉ phát item khi giao dịch hoàn tất, không có cổng phân tích pha địa chỉ | TB tự quan sát handshake (đếm outstanding, trace) |
| 10 | AXI5 + APB | Coverage chung của VIP có nhiều bin không thể đạt với DUT này (atomics, poison, WRAP/FIXED, lock, cache/prot/qos, AxLEN>15; APB wait state, PPROT, PSTRB) | tắt `coverage_en` của VIP, dùng mô hình coverage riêng của DUT (`dma_coverage`) |
| 11 | APB | VIP là APB4 (PSTRB/PPROT), DUT là APB3; VIP không hỗ trợ `pclken` | PSTRB/PPROT để VIP lái (DUT bỏ qua, test có kiểm); `pclken`=1 |
| 12 | APB | `apb_scoreboard` giả định completer kiểu bộ nhớ | tắt; dùng RAL + `uvm_reg_predictor` với `apb_reg_adapter` của VIP |

## 6. Lỗi / sai khác DUT phát hiện được

| # | Mức | Mô tả | Test tái hiện |
|---|---|---|---|
| 1 | Cao | Joint mode, vùng **đọc** vượt biên 4KB: DUT phát burst đọc vượt RD_BURST_MAX_SIZE (vd 112 byte khi max 64/72), mất dữ liệu, kênh treo (không bao giờ idle). Phụ thuộc burst max và khoảng cách tới biên. Spec 3.3: FIFO 32 byte không hạn chế joint mode, joint tự tách ở biên 4KB | dma_joint_4k_test (in bảng tổ hợp lỗi) |
| 2 | Cao | RD_INCR=0 (đọc địa chỉ cố định), khi có nhiều burst đọc outstanding (bộ nhớ có trễ): dữ liệu lấy sai byte lane nếu địa chỉ không căn 8 byte hoặc burst hẹp hơn bus | dma_fixed_addr_test (bảng tổ hợp) |
| 3 | Cao | Joint mode + END_SWAP 32/64 bit + RD_BURST_MAX_SIZE nhỏ hơn độ rộng swap: ghi dữ liệu sai (dữ liệu cũ của lệnh trước). Spec 4.20 không cấm cấu hình này | dma_endian_narrow_test |
| 4 | Trung bình | Thứ tự bit ngắt lỗi AXI: RTL [1]=RD_SLVERR,[2]=WR_SLVERR,[3]=RD_DECERR,[4]=WR_DECERR; spec [1]=RD_DECERR,[2]=RD_SLVERR,[3]=WR_DECERR,[4]=WR_SLVERR | dma_axi_err_test (không có +DMA_RTL_INT_MAP) |
| 5 | Trung bình | Pause bằng CH_ENABLE=0: hết giao dịch nhưng `ch_active` nội bộ vẫn 1 → chân idle / thanh ghi IDLE không bao giờ lên; luồng power-down spec 5.7 (cách 1) không hoàn tất | dma_power_down_enable_test |
| 6 | Thấp | Joint mode, RD_BURST_MAX_SIZE 1/2/4: burst đọc đầu tiên có thể là 8 byte (dữ liệu đúng) | dma_joint_small_burst_test (các test khác waiver theo đúng chữ ký, có đếm) |
| 7 | Spec | Reset: RD/WR_OUTS_MAX=0 (spec 4), STATIC2.JOINT=1 (spec 0), CMD_OUTS=0 (spec 63), CORE0_CLKDIV=0 (spec 1), WR_OUTSTANDING không có; RD/WR_ALLOW_FULL_BURST/FIFO [13:12] không ghi được (RTL tự tính); BURST_MAX_SIZE 8 bit (spec 10); CMD_NEXT_ADDR [31:2] | dma_reset_test (UVM_WARNING SPEC_DEV) |
| 8 | Ghi chú | WR_OUTS_MAX không áp cho write ở joint mode (`wr_stall` bị mask bởi `joint_req`); burst bị tách ở biên 4KB chỉ tính 1 lệnh với OUTS_MAX; thanh ghi shared chỉ decode paddr[7:0] → 0x1100..0x1FFF là alias của 0x1000..0x10FF | mô hình kiểm tra đã theo RTL |

Các test thường tránh cấu hình của lỗi 1, 2, 3 (ràng buộc trong `dma_base_vseq.new_desc`, có cờ `allow_*` để tắt) và waiver lỗi 6, để regression vẫn kiểm được mọi chức năng khác.

## 7. Functional coverage (`dma_coverage`)

| Covergroup | Nội dung |
|---|---|
| cg_xfer | mỗi lệnh hoàn tất: kích thước (8 lớp), độ lệch địa chỉ đọc/ghi 0..7, căn FIFO, RD/WR_BURST_MAX, independent/joint, END_SWAP, INCR/FIXED, ngoại vi (số thấp/cao, delay), tokens, OUTS_MAX, lệnh APB/list, CMD_SET_INT, lỗi AXI, vượt 4KB + các cross |
| cg_list | độ dài list, head rỗng/có dữ liệu, kiểu CMD_SET_INT, chế độ |
| cg_axi | chiều x AxLEN 0..15, AxSIZE, RESP (OKAY/SLVERR/DECERR), độ sâu outstanding, latency đọc/ghi, W stall, fetch lệnh |
| cg_reg | mọi thanh ghi + vùng trống / kênh rỗng / core1 / alias x đọc/ghi, lớp PSLVERR |
| cg_int / cg_int_clr / cg_int_cnt | 13 nguồn ngắt x phần cứng/phần mềm, mask/enable, clear từng bit, INT_COUNT 0/1/2-3/4+, chân INT |
| cg_ctrl | start CH_START / CORE0_CH_START, restart, pause, resume, reset khi đang chạy, PERIPH_RX/TX_CTRL, idle, joint burst, FIFO đầy, dừng bằng CMD_LAST |

Bin bị loại (ignore_bins, có lý do trong code): OVERFLOW/UNDERFLOW do phần cứng (build không có RD/WR_OUTSTANDING), END_SWAP với kích thước không căn theo swap (spec 4.20), list 1 lệnh có head dữ liệu (không tồn tại), bin latency ghi được đặt từ 6 chu kỳ (pipeline AW→W của DUT). Coverage chung của VIP bị tắt (xem mục 5, #10).
