# Testplan — IP `apb_i2c`

Chiến lược, cấu hình, coverage và truy vết ràng buộc nằm trong `docs/verification_plan.md`. Số mục là số mục của `spec/architecture_spec_en.md`.

**Quy ước**

- Mỗi test tự reset, tự khởi tạo và không phụ thuộc test khác. Chạy riêng bằng `+TEST=n`, chạy một đoạn bằng `+FIRST=a +LAST=b`.
- Test đạt khi mọi phép so sánh đúng và không có assertion nào vi phạm trong test đó.
- Mọi test đều so sánh chuỗi trên bus và dữ liệu nhận được khi có truyền. Cột "Kiểm tra chính" chỉ nêu phần riêng của test.
- Cột ĐK: điều kiện tham số. Không thỏa thì test báo `SKIPPED`. Test không ghi điều kiện vẫn có thể bỏ qua phần con thuộc khối không có mặt.
- Ưu tiên: **P1** phải đạt trước khi dùng IP, **P2** phải đạt trước khi bàn giao, **P3** góc hiếm.

## 1. Testbench

| Test | Task | Kịch bản | Kiểm tra chính |
|---|---|---|---|
| 0 | `t_selftest` | Controller BFM nói chuyện với target BFM ở Sm, Fm, Fm+, Hs, UFm; NACK, kéo giãn, STOP sai vị trí, hai thiết bị cùng kéo SDA, SMBALERT#, target kẹt, sườn chậm | BFM, monitor, `crc8()` = `0xF4` cho "123456789", parity APB. Không cần IP |

## 2. Thanh ghi, FIFO, ngắt — `tests_regs.svh`

| Test | Task | Kịch bản | Kiểm tra chính | Mục | ĐK | ƯT |
|---|---|---|---|---|---|---|
| 1 | `t_reset` | Đọc mọi thanh ghi sau reset | Giá trị reset, output trong reset, `PARAM`, `VERSION` | 2.4, 3.5, 5.1, 6.1.1 | | P1 |
| 2 | `t_regs` | Ghi/đọc từng thanh ghi, từng `PSTRB`, ghi khi `EN = 1`, offset không tồn tại | Bit có thật, khóa cấu hình, RO/WO, `PSLVERR` | 3.6, 3.7, 5.2 | | P1 |
| 3 | `t_fifo` | Nạp đầy CMD, TTX; ghi khi đầy, đọc khi rỗng; flush | Mức, ngưỡng, `FIFO_ERR`, `PSLVERR` | 3.7, 4.7, 5.2.4, 5.2.5 | | P1 |
| 4 | `t_intr` | `INTR_TEST` từng bit, mặt nạ, W1C | Bốn đường ngắt đúng nhóm | 4.8 | | P1 |

## 3. Controller — `tests_ctrl.svh`

| Test | Task | Kịch bản | Kiểm tra chính | Mục | ĐK | ƯT |
|---|---|---|---|---|---|---|
| 5 | `t_ctrl_write` | Ghi nhiều byte | Dữ liệu, `CMPL`, `CXFER` | 6.3 | | P1 |
| 6 | `t_ctrl_read` | Đọc nhiều byte | ACK/NACK, CRX, `LAST` | 6.4 | | P1 |
| 7 | `t_ctrl_wr_rd` | Ghi, Sr, đọc | Sr, đổi hướng | 6.5 | | P1 |
| 8 | `t_ctrl_nack` | NACK địa chỉ, NACK dữ liệu, `NAKOK` | `CSTAT`, STOP, khóa CMD FIFO (R22) | 4.4.4, 4.4.9, 6.8 | | P1 |
| 9 | `t_cmd_err` | Chuỗi lệnh sai E1–E9 | `CMD_ERR`, cách kết thúc transfer | 4.4.5, 4.15.5 | | P2 |
| 10 | `t_ctrl_stall` | CMD rỗng, CRX đầy, target ngoài kéo giãn | SCL giữ thấp, không mất byte (R2) | 4.4.1, 4.4.2 | | P1 |
| 11 | `t_abort` | `ABORT` khi ghi, khi đọc, khi chưa giữ bus; `CTRL_EN = 0` giữa chừng | Kết thúc byte rồi STOP, `CMPL` đúng quy tắc (R16) | 4.4.9 | | P1 |
| 12 | `t_timing` | Hai transfer liên tiếp ở Sm, Fm, Fm+ | Mọi tham số timing: giới hạn chuẩn và cửa sổ theo công thức | 4.11, 6.2 | | P1 |
| 13 | `t_ctrl_hs` | Mã controller, Hs ghi/đọc, trở về F/S | Timing Hs, `hs_mode_o`, `scl_cs_en_o` (R3) | 4.4.7, 4.3.4, 6.6 | | P1 |
| 14 | `t_start_byte` | START byte trước địa chỉ | `0x01` NACK rồi Sr | 4.4.8, 6.7 | | P2 |
| 15 | `t_arbitration` | Thua ở byte địa chỉ và byte dữ liệu; controller thắng gọi đúng địa chỉ IP; IP tự gọi mình | `ARB_LOST`, chuyển sang target, gửi lại được (R4) | 4.4.6, 4.6 | | P1 |
| 16 | `t_cnt` | Lệnh `CNT` ghi 5 byte, đọc 256 byte | Dữ liệu thô, `CXFER` | 4.15.2, 4.15.6 | | P1 |
| 17 | `t_quick` | Quick Command đọc/ghi, hai vai trò | `QUICK`, `QUICK_ERR` | 4.15.4, 4.19.4 | | P2 |

## 4. Target — `tests_tgt.svh`

| Test | Task | Kịch bản | Kiểm tra chính | Mục | ĐK | ƯT |
|---|---|---|---|---|---|---|
| 18 | `t_tgt_rx` | 4 slot, mặt nạ, địa chỉ lạ, Sr sau thiết bị khác, `TGT_EN = 0` giữa chừng | Thẻ TRX, mục kết thúc, `TRX_THR` (R5, R23) | 4.5.1–4.5.3, 4.19.1, 6.10 | | P1 |
| 19 | `t_tgt_tx` | Đọc thanh ghi, nạp thừa, nạp trước `TX_REQ`, `LAST`, `TTX_ACLR` 0/1 | `TX_REQ`, `TXFER`, độ trễ kéo SCL (R1, R25) | 4.5.4, 4.5.5, 6.11 | | P1 |
| 20 | `t_tgt_stretch` | TRX đầy, `NOSTRETCH`, TTX rỗng, `TNACK` | Không mất byte; `TRX_OVF`, `TTX_UNF`, `0xFF` | 4.5.2–4.5.4, 4.19.5 | | P1 |
| 21 | `t_general_call` | `0x00`, địa chỉ dành riêng | ACK general call theo `GC_EN`, `GC_SWRST` | 4.5.1, 4.5.3, 6.8 | | P2 |
| 22 | `t_addr10` | Địa chỉ 10-bit ghi/đọc, hai vai trò | Hai byte địa chỉ, Sr đọc | 4.19.3 | | P1 |
| 23 | `t_device_id` | Đọc Device ID, hai vai trò | 3 byte, điều kiện trả lời | 4.5.6, 6.9 | | P2 |
| 24 | `t_tgt_hs` | Controller ngoài ở Hs ghi và đọc IP | Dữ liệu ở 3,4 MHz | 4.3.4, 4.5.7 | | P1 |
| 25 | `t_tgt_arb` | Hai target cùng trả lời, IP thua | `TARB_LOST`, IP thả bus (R12) | 4.18 | | P2 |

## 5. SMBus/PMBus — `tests_smbus.svh`, `tests_alert.svh`

| Test | Task | Kịch bản | Kiểm tra chính | Mục | ĐK | ƯT |
|---|---|---|---|---|---|---|
| 26 | `t_pec_ctrl` | Write Word, Read Byte, Block Write/Read, Group Command; PEC sai; byte count quá lớn | CRC, `PEC_ERR`, `BLK_ERR` | 4.15.3, 4.16.3, 6.19 | `SMBUS_EN` | P1 |
| 27 | `t_pec_tgt` | Nhận PEC đúng/sai, phát PEC, kết quả theo gói | Bit `PEC` ở mục kết thúc | 4.16.4 | `SMBUS_EN` | P1 |
| 28 | `t_tack` | Giữ từng byte, `CNT`, `LAST`, `PEC`, NACK | `TACK.HOLD`, thời điểm kéo/thả SCL (R10, R11) | 4.17, 6.20 | `SMBUS_EN` | P1 |
| 29 | `t_ara` | Đọc ARA thắng và thua arbitration | `ARA_DONE`, `REQ` | 4.22, 6.22 | `SMBUS_EN` | P2 |
| 30 | `t_arp` | Prepare, Get UDID, Assign, Reset; PEC sai | `AV`, `AR`, `ADDR0` chỉ đổi tại STOP (R14) | 4.23, 6.23 | `ARP_EN` | P2 |
| 45 | `t_alert` | Chân SMBALERT# ở hai vai trò, vòng lặp ARA, bộ lọc, wake-up | Kéo/thả đúng điều kiện (R39), `LINE`, `ALERT` | 4.26, 6.22 | `SMBUS_EN` | P2 |
| 52 | `t_smb_proto` | Send/Receive Byte đến Read/Write 64, Process Call, block N = 0, Host Notify, Zone Read. Khi `SMBUS_EN = 0`: chạy `t_no_smbus` | PEC từng giao thức; hoặc E9 và địa chỉ `0x0C`, `0x61` bình thường | 4.15.3, 4.16.2, 6.19, 6.21, 2.4 | | P1 |
| 53 | `t_arp_modes` | `MODE` 0–3, lệnh directed, PTA, `DEF_ADDR`, địa chỉ cấm | `REJ`, địa chỉ không đổi khi bị từ chối | 4.23 | `ARP_EN` | P2 |

## 6. Lỗi bus và phục hồi — `tests_error.svh`, `tests_wait.svh`

| Test | Task | Kịch bản | Kiểm tra chính | Mục | ĐK | ƯT |
|---|---|---|---|---|---|---|
| 31 | `t_timeouts` | `SCL_TOUT`, `SDA_TOUT`, TEXT, CEXT ở hai vai trò, `TOUT_STOP` 0/1 | Thời điểm, `CSTAT`, mục kết thúc | 4.3.5, 4.5.9, 4.20 | | P1 |
| 32 | `t_bus_clear` | Bus clear thành công/thất bại, `BC_EARLY`, `BC_RST`, `SMBRST`, abort | Số xung, `BC_FAIL`, START chờ được gửi sau đó (R30) | 4.4.10, 4.21 | | P1 |
| 33 | `t_misplaced` | START/STOP giữa byte, controller biến mất | `BUS_ERR`, mục kết thúc, transfer sau đúng (R31) | 4.3.2, 4.5.9, 4.5.10 | | P2 |
| 34 | `t_bus_wait` | Bật IP khi bus bận, chờ controller khác, `BFT = 1` | `BUS_BUSY`, tBUF, `BUS_TOUT` (R7, R29, R32) | 4.3.3, 4.4.3 | | P1 |
| 35 | `t_glitch` | Xung hẹp trên SCL/SDA khi rảnh và khi truyền | Không có byte hay sự kiện sai | 4.2 | | P1 |
| 46 | `t_cmd_wait` | SDA thấp, SCL thấp hoặc bus đang dùng khi có START chờ; `CMD_FLUSH`, `ABORT`, `CTRL_EN = 0`, `BFT` 1–3 | `CTRL_WAIT`, không có START thừa (R22, R29, R40, R41) | 4.4.3, 4.4.9 | | P1 |
| 47 | `t_line_stuck` | SDA hở mạch lúc START, Sr, STOP; SDA bị giữ thấp; `SCL_TOUT` lần hai; `EN = 0` | Controller luôn về rảnh (R42) | 4.4.3, 4.20.2 | | P2 |
| 48 | `t_recovery` | Target kẹt ở từng bit có mức 0 của 6 giá trị byte, kẹt ở ô ACK, SDA lên chậm 120 ns, SCL thấp, `SMBRST` khi target đang được gọi | Tối đa hai vòng, không `BC_FAIL` nhầm (R30, R41) | 4.4.10, 4.21 | | P2 |

## 7. DMA — `tests_dma.svh`

| Test | Task | Kịch bản | Kiểm tra chính | Mục | ĐK | ƯT |
|---|---|---|---|---|---|---|
| 36 | `t_dma_ctrl` | Ghi `BLK = 4`, đọc `PFC` 0/1, `DENY`, abort | Chuỗi request như bảng 4.9.4, `DONE`, `CLR` (R8) | 4.9.2–4.9.4, 6.15.1, 6.15.2 | `DMA_CH ≥ 1` | P1 |
| 37 | `t_dma_tgt` | Nhận, ghi rồi đọc, phát theo `TX_REQ`, kết thúc bằng `end_req`, `END_EN = 0` | Phần dư được lấy (R26), khóa trường khi `EN = 1` | 4.9.1, 4.9.6, 4.9.7, 6.15.3–6.15.5 | `DMA_CH ≥ 1` | P1 |
| 38 | `t_dma_dual` | Kênh 0 ghi CMD, kênh 1 đọc CRX | Hai kênh độc lập, không trùng `SEL` | 4.24, 6.25 | `DMA_CH = 2` | P1 |
| 55 | `t_dma_sweep` | Quét `BLK` × độ dài khung; request treo qua `SWRST`; đổi `SEL` | R26, R8, quy tắc khóa giữa hai kênh | 4.9.2, 4.24 | `DMA_CH ≥ 1` | P2 |

## 8. Hệ thống và clock — `tests_sys.svh`, `tests_corner.svh`

| Test | Task | Kịch bản | Kiểm tra chính | Mục | ĐK | ƯT |
|---|---|---|---|---|---|---|
| 39 | `t_swrst` | `SWRST` giữa transfer | Bus được thả, cấu hình giữ nguyên, transfer cũ không chạy tiếp (R21) | 5.2.1, 6.1.2, 4.13.6 | | P1 |
| 40 | `t_wakeup` | `PCLK` dừng; đánh thức bằng địa chỉ, general call, START | `wakeup_o`, dữ liệu không mất | 4.25, 6.26 | | P1 |
| 41 | `t_clkmon` | `I2C_CLK` dừng, `BG_EN` 0/1 | `CLK_LOST`, giới hạn wait state (R19, R28) | 4.13.7, 6.27 | `ASYNC_CLK` | P1 |
| 42 | `t_override` | Điều khiển SCL/SDA bằng `BUSMON` | Chỉ có hiệu lực khi `EN = 0` | 4.10 | | P2 |
| 49 | `t_timing_corner` | 8 cặp `SCL_LOW`/`THD_DAT`; `IDLE_VAL` nhỏ hơn, bằng, lớn hơn tBUF | tLOW = max(…), R32 | 4.4.2, 4.3.3 | | P2 |
| 50 | `t_addr_corner` | Byte thứ hai 10-bit đặc biệt, header dở dang, `NAKOK`, mã Hs khi `HS_EN = 0` | Không nhận nhầm địa chỉ | 4.19.3, 4.4.4, 4.3.4 | | P2 |
| 51 | `t_quick_tgt`, `t_hold_end` | Quick/Receive Byte với TTX rỗng hoặc nạp trước; `TGT_EN = 0`; 4 cách kết thúc `TACK.HOLD` | `QUICK`, R5, R11 | 4.18, 4.19.4, 4.17 | | P2 |
| 54 | `t_clocks` | Chu kỳ `PCLK` 2,5–200 ns; dừng và đổi `PCLK` giữa transfer | Thứ tự trạng thái/sự kiện (R15, R27, R41), dạng sóng không đổi (R20) | 4.13.5, 4.12 | | P1 |
| 56 | `t_flush_swrst` | Đọc FIFO trong lúc flush và `SWRST`, `CG_DIS` × `EN`; ghi khi `I2C_CLK` dừng | `PSLVERR`, không wait state (R24), không để lại dấu vết | 3.7, 4.13.6, 4.13.7, 5.2.1 | | P2 |
| 57 | `t_dft` | Bốn chân DFT đổi ngẫu nhiên khi IP làm controller và target. Với `+DFT_NETLIST`: `dft_test_en_i = 1` khi đang giữ SCL | Dữ liệu, tLOW, tHIGH không đổi. Với `+DFT_NETLIST`: 5 output điều khiển pad bằng 0 | 3.10, 10.2 | | P2 |

## 9. Ultra Fast-mode — `tests_ufm.svh`

| Test | Task | Kịch bản | Kiểm tra chính | Mục | ĐK | ƯT |
|---|---|---|---|---|---|---|
| 43 | `t_ufm_ctrl` | Ghi, `CNT`, block, 10-bit, general call, START byte, địa chỉ đọc (E10), `BUSCLR`, SDA hở | Timing 4.27.4, push-pull, không `NACK` (R38, R42) | 4.27.1, 4.27.2, 4.27.4, 6.32 | | P1 |
| 44 | `t_ufm_tgt` | Ghi vào IP, địa chỉ lạ và địa chỉ đọc, tràn TRX, PEC | IP không kéo dây nào, `TRX_OVF`, khung sau đúng | 4.27.3 | | P1 |

## 10. Ngẫu nhiên — `tests_random.svh`

| Test | Task | Kịch bản | Kiểm tra chính | ƯT |
|---|---|---|---|---|
| 58 | `t_rand_ctrl` | `NRAND` transfer: 1–3 đoạn, 1–5 byte, địa chỉ, kéo giãn, NACK, ngắt quãng nạp lệnh | Bus, CRX, `CSTAT` | P1 |
| 59 | `t_rand_tgt` | `NRAND` khung: ghi, đọc, thiết bị khác; khung đầu ở Fm, 1/8 số còn lại ở Fm+ | TRX, dữ liệu phát, không có lỗi thừa | P1 |
| 60 | `t_rand_ctrl`, `t_rand_tgt` | Như 58 và 59 với seed khác; 1/8 số transfer ở Fm+ | Như trên | P2 |

## 11. An toàn chức năng — `tests_safety.svh`

Điều kiện chung: `SAFETY_LVL ≥ 1`.

| Test | Task | Kịch bản | Kiểm tra chính | Mục | ƯT |
|---|---|---|---|---|---|
| 61 | `t_sf_regs` | Thanh ghi `SF_*`, khóa `SF_KEY`, `CFG_LOCK`, tiêm lỗi khi khóa, `ID`/`ARG` không tồn tại | `LOCK_ERR`, không có tiêm lỗi khi khóa (R37) | 5.2.44–5.2.56, 12.9 | P1 |
| 62 | `t_sf_inject` | Từng dòng của bảng 12.8; ngưỡng lỗi đã sửa; tự kiểm tra bộ so sánh (mức 2) | Đúng bit `SF_FSTAT`, `SF_FFI`, output báo lỗi | 12.6–12.8, 6.29 | P1 |
| 63 | `t_sf_safe` | 6 loại lỗi × 3 pha của transfer; `SF_SEN = 0`; reset một miền | Thả bus đúng hạn (R33), phục hồi theo 6.30 | 12.7, 12.6.10, 6.30 | P1 |
| 64 | `t_sf_inputs` | Parity sai trên từng tín hiệu APB và DMA, SDA hở, watchdog, tỉ lệ clock lệch 10 % | `APB_PE`, `DMA_PE`, `PAD_SDA`, `WDG_TO`, `CLK_RATIO` | 12.6.1, 12.6.6–12.6.9, 12.6.11 | P1 |
| 65 | `t_sf_noalarm` | Chạy lại các test 5–7, 13–16, 18–20, 22, 24–30, 36, 52, 58, 59 với mọi cơ chế bật | `SF_FSTAT = 0` (R35) | 12.14 | P1 |

## 12. Quy tắc mới hoặc rõ hơn trong đặc tả 3.5 — `tests_v35.svh`

| Test | Task | Kịch bản | Kiểm tra chính | Mục | ĐK | ƯT |
|---|---|---|---|---|---|---|
| 66 | `t_rd_addr_abort` | Địa chỉ đọc đã được ACK, chưa đọc byte nào: lệnh START, Sr đọc, `ABORT`, `CTRL_EN = 0`, `SCL_TOUT`; mỗi loại với byte đầu `0x25` và `0xA5`. Địa chỉ đọc bị NACK với `NAKOK = 1` | Đọc bỏ đúng một byte với NACK rồi STOP; nguyên nhân, `CXFER = 0`, CRX rỗng, transfer sau đúng | 4.4.5, 4.4.9, 4.20.2 | | P1 |
| 67 | `t_ttx_flush` | `TTX_ACLR` 0/1: thua arbitration khi phát, Device ID, ARA, Get UDID; `TEXT_TOUT` khi phát và khi nhận; `NOSTRETCH` với TTX cạn; SDA bị kéo thấp trong byte `0xFF` do phần cứng chèn | Khi nào TTX bị xóa, `TARB_LOST`, `TXFER` | 4.5.5, 4.18, 4.20.1 | | P1 |
| 68 | `t_sr_states` | Sau khi được chọn bằng địa chỉ 10-bit: Sr tới địa chỉ khác, STOP, bus rảnh, `SCL_TOUT`, `EN = 0`, `SWRST`, rồi Sr `F5`; Device ID, UDID, PEC trong cùng transaction | Khi nào còn được chọn; `TAG = 11`, một mục kết thúc, bit `PEC` | 4.19.3, 4.5.6, 4.16.4, 4.23.2 | | P1 |
| 69 | `t_stall_refuse` | `I2C_CLK` dừng, `STALL` do kiểm tra nền hoặc do bắt tay, `EN` 0/1; ghi mọi loại thanh ghi cần miền I2C | `PSLVERR` ngay, không có tác dụng; `STALL` chỉ về 0 khi clock chạy lại | 4.13.7, 6.27 | `ASYNC_CLK` | P1 |
| 70 | `t_swrst_all` | Đưa mọi trạng thái và sự kiện khác giá trị reset rồi `SWRST` với `EN` 0/1; `SWRST` giữa `SMBRST` và `BUSCLR` | Danh sách xóa/giữ của 5.2.1 | 5.2.1 | | P1 |
| 71 | `t_dma_sel_rule` | Ghi `SEL` khi `SEL` bị khóa hoặc không, kênh kia đang phục vụ cùng FIFO | Quy tắc hai kênh dùng giá trị `SEL` sau khi ghi | 4.24 | `DMA_CH = 2` | P2 |

## 13. Mẫu ghi kết quả

| Ngày | Phiên bản RTL | Công cụ | Cấu hình | Seed | Đạt / chạy | Coverage | Ghi chú |
|---|---|---|---|---|---|---|---|
| 2026-12-29 | 3.2.1 (theo đặc tả cũ) | Questa 10.7c, Verilator 5.020 | C1 | 1 | 64/66, bỏ qua 5 | 227/236 bin | Test 67, 69 FAIL: RTL 3.2.1 khác đặc tả 3.5, xem mục 10 của `verification_plan.md` |
