# APB I2C Controller/Target IP — Microarchitecture Specification

| Item | Value |
|---|---|
| Document version | 3.6 |
| IP | `apb_i2c` |
| Date | 2026-12-28 |

This document tells **how the IP is built**: modules, ports, FSMs, internal registers, equations. The goal is that a person (or an agent) can write the RTL from this document without having to decide anything else about the behavior.

All internal block diagrams, flop names, encoded FSMs and equations of the IP are in this document. The names of ports, registers and register fields are the names that a user of the IP sees; all other names exist only inside the IP.

**Conventions**

| Notation | Meaning |
|---|---|
| `r_*` | Flop |
| `*_nxt` | Next value of a flop (combinational) |
| `st_*` | One-hot decoding of the FSM state |
| `ev_*` | 1-cycle event pulse |
| `clk_p` | `PCLK` (apb_clk) |
| `clk_i` | Clock of the I2C part (i2c_clk): `I2C_CLK` when `ASYNC_CLK = 1`, `PCLK` when `ASYNC_CLK = 0` |
| `min1(x)` | `x == 0 ? 1 : x` |

## Contents

1. [Module hierarchy](#1-module-hierarchy)
2. [Block diagram and connections](#2-block-diagram-and-connections)
3. [Glue logic at the top](#3-glue-logic-at-the-top)
4. [`i2c_in_filter`](#4-i2c_in_filter--synchronizer--glitch-filter)
5. [`i2c_bus_mon`](#5-i2c_bus_mon--bus-monitor)
6. [FIFO](#6-fifo)
7. [`i2c_ctrl`](#7-i2c_ctrl--controller-engine)
8. [`i2c_tgt`](#8-i2c_tgt--target-engine)
9. [`i2c_dma_ch`](#9-i2c_dma_ch--dma-channel)
10. [`i2c_regs`](#10-i2c_regs--apb-slave--csr--interrupt)
11. [Output stage, status](#11-output-stage-and-status)
12. [`i2c_pec`](#12-i2c_pec--crc-8-block)
13. [`i2c_smb` and `i2c_wake`](#13-i2c_smb-and-i2c_wake)
14. [Blocks across the clock boundary](#14-blocks-across-the-clock-boundary)
15. [Clock gating](#15-clock-gating)
16. [DFT](#16-dft)
17. [Latency](#17-latency)
18. [Flop inventory](#18-flop-inventory)
19. [RTL rules, assertions and implementation order](#19-rtl-rules-assertions-and-implementation-order)
20. [Functional safety mechanisms](#20-functional-safety-mechanisms)

---

## 1. Module hierarchy

```
apb_i2c                            top: glue logic, output stage, status flops
├── u_regs       : i2c_regs         clk_p  APB4 slave, CSR, INTR, IRQ
├── u_dma_ch0/1  : i2c_dma_ch       clk_p  DMA channels; DMA_CH instances (0, 1 or 2)
├── u_cmd_fifo   : i2c_fifo         WIDTH=17, MARK=0   write clk_p, read clk_i
├── u_ttx_fifo   : i2c_fifo         WIDTH=10, MARK=0   write clk_p, read clk_i
├── u_crx_fifo   : i2c_fifo         WIDTH=10, MARK=1   write clk_i, read clk_p, mark = LAST
├── u_trx_fifo   : i2c_fifo         WIDTH=11, MARK=1   write clk_i, read clk_p, mark = TAG STOP
│     ├── (ASYNC_CLK=0) i2c_sync_fifo
│     ├── (ASYNC_CLK=1) i2c_async_fifo
│     │   DEPTH: CMD, CRX = FIFO_DEPTH; TTX, TRX = TFIFO_DEPTH
│     └── i2c_fifo_mem              memory array, 1 write port, 1 asynchronous read port
├── u_scl_filt, u_sda_filt : i2c_in_filter   clk_i
├── u_alert_filt : i2c_in_filter    clk_i  SMBALERT#                     (SMBUS_EN = 1)
├── u_bus_mon    : i2c_bus_mon      clk_i  START/STOP, busy/free, bit_cnt, Hs, timeout
├── u_ctrl       : i2c_ctrl         clk_i  controller FSM (10 states), byte sequencer
├── u_tgt        : i2c_tgt          clk_i  target FSM (9 states)
├── u_pec        : i2c_pec          clk_i  CRC-8                         (SMBUS_EN = 1)
├── u_smb        : i2c_smb          clk_i  ARA, ARP, TEXT/CEXT timers    (SMBUS_EN = 1)
├── u_wake       : i2c_wake         clk_i  WAKE_STAT, wakeup_o, SMBALERT#
├── u_cfg_sync   : i2c_cfg_sync     both domains; direct connection when ASYNC_CLK = 0
├── u_evt_sync   : i2c_evt_sync     both domains; direct connection when ASYNC_CLK = 0
├── u_srst       : i2c_srst_sync    both domains; direct connection when ASYNC_CLK = 0
├── u_clkmon     : i2c_clkmon       clk_p  wait time limit, background check of I2C_CLK (ASYNC_CLK = 1)
├── u_lvl_*      : i2c_sync2        level synchronizer, 1 bit
├── u_icg_*      : i2c_icg          block-level ICG                      (CG_MODE ≥ 1)
│     u_cg_tree  : i2c_cg_tree      leaf-level ICG                       (CG_MODE = 2)
└── u_sf_*       : i2c_sf_*         safety mechanisms, chapter 20        (SAFETY_LVL ≥ 1; lockstep: 2)
```

Package `apb_i2c_pkg`: struct `i2c_timing_t`, CMD / CSTAT / INTR bit positions, TRX tags, FSM enums, DMA request/ack codes, function `min1()`; also `crc8_bit()`, the register indices of `i2c_cfg_sync`, the payload struct of `i2c_evt_sync`, enums `xseq_t`, `arp_state_t`.

**Parameters**

| Parameter | Default | Legal values | Meaning |
|---|---|---|---|
| `FIFO_DEPTH` | 16 | 4, 8, 16, 32 | Depth of the CMD FIFO and the CRX FIFO |
| `TFIFO_DEPTH` | `FIFO_DEPTH` | 4, 8, 16, 32 | Depth of the TTX FIFO and the TRX FIFO |
| `APB_AW` | 12 | 12 | Width of `PADDR` |
| `DEVID_RST` | `24'h000000` | 24 bits | Reset value of `DEVID` |
| `VERSION` | `32'h0003_0600` | 32 bits | Value of register `VERSION` |
| `UDID_RST` | `128'h0` | 128 bits | Reset value of `UDID3`–`UDID0` |
| `SMBUS_EN` | 1 | 0, 1 | 0: removes `u_pec`, `u_smb`, `u_alert_filt` and the two SMBALERT# flops of `u_wake` (10.5) |
| `ARP_EN` | 1 | 0, 1 | 0: removes ARP (10.5). 1 is legal only with `SMBUS_EN = 1` |
| `ASYNC_CLK` | 1 | 0, 1 | 1: the I2C part runs on `I2C_CLK` (chapter 14). 0: the whole IP runs on `PCLK` |
| `DMA_CH` | 2 | 0, 1, 2 | Number of DMA channels (chapter 9, 10.5) |
| `SYNC_STAGES` | 2 | 2, 3 | Number of flops of each synchronizer (14.1) |
| `CG_MODE` | 1 | 0, 1, 2 | Number of levels of explicit ICGs (chapter 15). 0: the synthesis tool infers both levels |
| `SAFETY_LVL` | 0 | 0, 1, 2 | 0: no safety mechanisms. 1: chapter 20 without lockstep. 2: adds lockstep (20.9) |

Elaboration checks (`$fatal`): `ARP_EN & ~SMBUS_EN`; `FIFO_DEPTH` or `TFIFO_DEPTH` outside {4, 8, 16, 32}; `DMA_CH`, `SYNC_STAGES`, `CG_MODE`, `SAFETY_LVL` out of range.

---

## 2. Block diagram and connections

### 2.1 Block diagram

<p align="center"><img src="figures/fig_uw_block_diagram.svg" alt="Figure 2-1 Block diagram"></p>
<p align="center"><em>Figure 2-1 Block diagram</em></p>

### 2.2 Connection matrix

| Source → Destination | Signal | Note |
|---|---|---|
| `u_regs` → `u_ctrl` | `cfg_ctrl_en`, `cfg_hs_en`, `cfg_sb_en`, `mcode[2:0]`, `abort_req`, `busclr_req`, `tim_fs`, `tim_hs` | |
| | `smbrst_req`, `smbus_on`, `tout_stop`, `bc_early`, `bc_rst`, `blk_max[7:0]`, `cfg_cmd_lock`, `sw_flush_cmd`, `cfg_bft[1:0]`, `tout_val[23:0]` | |
| `u_regs` → `u_tgt` | `cfg_tgt_en`, `taddr0/1`, `taddr0_en/1_en`, `gc_en`, `nostretch`, `tnack`, `devid_en`, `devid[23:0]`, `soft_rst` | |
| | `taddr2/3` and enables, `tmask0..3[6:0]`, `ta10[9:0]`, `ta10_en`, `aack`, `ackctl`, `quick_rd`, `ttx_aclr`, `ackcnt[7:0]`, `tack_wr`, `tack_cmd[15:0]` | |
| `u_regs` → `u_bus_mon` | `fs_tbuf`, `idle_val`, `tout_en`, `tout_val`; `tout_stop`, `sda_tout_en`, `rstlow[15:0]` | The last three signals all come from `RECOV` |
| `u_regs` → filter | `spklen_fs`, `spklen_hs` (multiplexed by `hs_active`) | `u_alert_filt` always uses `spklen_fs` |
| `u_regs` → `u_smb` | `smbus_on`, `text_en`, `cext_en`, `ara_en`, `ara_pec`, `tlow_text[15:0]`, `tlow_cext[15:0]`, `alert_req`, `arp_mode[1:0]`, `arp_pta`, `arp_def_en`, `arp_def_addr[6:0]`, `udid[127:0]`, `taddr0`, `taddr0_en` | |
| `u_regs` → glue (3) | `cfg_ufm_en` | Creates `ufm`, which goes to `u_bus_mon`, `u_ctrl`, `u_tgt`, the output stage |
| `u_regs` → `u_wake` | `wake_ctrl[4:0]`, W1C of `WAKE_STAT`, `alert_oe_cfg`, `smbus_on`, `alert_req` | 13.6, 13.7 |
| `u_alert_filt` → `u_wake` | `alert_f` | Level only |
| `u_wake` → `u_regs` | `r_wake[4:0]`, `r_alert_low` | Through level synchronizers when `ASYNC_CLK = 1` (14.7) |
| `u_regs` → FIFO | `cmd_push/cmd_wdata[16:0]`, `ttx_push/ttx_wdata[9:0]`, `crx_pop`, `trx_pop`, `sw_flush_*` | |
| `u_regs` ↔ `u_dma_ch*` | `en`, `pfc`, `end_en`, `sel`, `blk`, `clr` → ; ← `done`, `deny`, `end_ev`, `state` | One set per channel |
| filter → `u_bus_mon`, `u_ctrl`, `u_tgt` | `scl_f`, `sda_f`, and edges | `u_ctrl` uses only the levels |
| `u_bus_mon` → `u_ctrl` | `stop_det`, `bus_free`, `hs_active`, `scl_tout`, `bus_err`; `rstlow_done` | |
| `u_bus_mon` → `u_tgt` | `start_det`, `stop_det`, `bus_busy`, `scl_tout`, `hs_active`; `idle_end` | |
| `u_ctrl` → `u_bus_mon` | `busclr_active`; `st_rst`, `owner` | `owner` is used for 5.5 |
| `u_bus_mon` → `u_pec` | `start_det`, `bit_cnt[3:0]` | |
| `u_ctrl` → `u_tgt` | `owner` | Blocks the target while the controller of the IP owns the bus |
| `u_ctrl` ↔ `u_pec` | `pec_exp` → ; ← `pec_byte[7:0]`, `crc_zero`, `crc_pre[7:0]` | |
| `u_tgt` ↔ `u_pec` | `rx_byte[7:0]`, `addr_seen`, `pec_exp` → ; ← `pec_byte`, `crc_zero`, `crc_nxt_zero`, `crc_pre` | |
| `u_tgt` ↔ `u_smb` | see 13.1 | |
| `u_clkmon` ↔ `u_regs` | `cfg_busy`, `srst_busy`, `cfg_en`, `bg_en`, `lim[15:0]`, `lost_clr` → ; ← `x_stall`, `lost`, `lost_set` | 14.6; only when `ASYNC_CLK = 1` |
| `u_ctrl`, `u_tgt` → `u_smb` | `ctrl_own`, `ctrl_scl_oe`, `ctrl_hold`, `tgt_scl_oe` | For the timers |
| `u_smb` → `u_ctrl`, `u_tgt` | `text_tout`, `cext_tout` | |
| `u_ctrl` → CMD FIFO | `cmd_pop`, `cmd_flush`, `cmd_lock` (to port `discard`); ← `cmd_empty`, `cmd_rdata[16:0]` | |
| `u_ctrl` → CRX FIFO | `crx_push`, `crx_wdata[9:0]`; ← `crx_full` | |
| `u_tgt` ↔ TTX FIFO | `ttx_pop`, `ttx_flush`; ← `ttx_empty`, `ttx_rdata[9:0]` | |
| `u_tgt` → TRX FIFO | `trx_push`, `trx_wdata[10:0]`; ← `trx_free1`, `trx_free2` | |
| engine → `u_regs` | events, `cstat_set[13:0]`, `tstat`, `cxfer`, `txfer`, `pec_stat`, ARP status, `cmd_lock`, `wait_set`, `wait_drop`, bit clear commands | Through `u_evt_sync` when `ASYNC_CLK = 1` |
| every block → `u_sf_fcu` | `flt_*`, one pulse per mechanism | 20.11; only when `SAFETY_LVL ≥ 1` |
| `u_sf_fcu` → top, `u_regs` | `r_safe`, `r_safe_n`; `SF_FSTAT`, `SF_FFI`, `SF_STAT`; ports `sf_*` | |
| CMD and TTX FIFOs, `u_ctrl`, `u_tgt`, `u_pec` → `u_sf_bus` | `cmd_pop`, decoded `cmd_rdata`, `ttx_pop`, `tx_val`, `pec_byte`, `crx_wdata`, `trx_wdata`, `r_*_oe`, `st_idle`, `owner`, `tgt_scl_tout`, `tg_tout` | 20.7; `u_sf_bus` returns nothing to the engines |

---

## 3. Glue logic at the top

| Block | Logic | Note |
|---|---|---|
| **Core enable** | `core_en = cfg_en & ~swrst_i`; `SAFETY_LVL ≥ 1`: also `& ~r_safe` (20.11) | `en` of every engine; an SWRST cycle counts as disabled. `r_core_en_d`: `core_en` delayed by 1 cycle, one shared flop in `clk_i`, not under any ICG; goes to `u_bus_mon`, `u_ctrl` (port `en_d`) and the enables in 15.2 |
| **Static configuration gate** | In each engine, X1 registers (static configuration, chapter 14) enter the logic only through an AND with `core_en` | Guarantees that a value that changes while `EN = 0` does not reach the D input of any flop of the `clk_i` domain |
| **UFm** | `ufm = core_en & cfg_ufm_en`. Forced to 0 while `ufm = 1`: `hs_en`, `ackctl`, `aack`, `quick_rd`, `devid_en`, `ara_on`, `arp_on`, the read direction of `ta10` (8.11). Forced to 1: `nostretch`. `tgt_en = cfg_tgt_en & ~(ufm & cfg_ctrl_en)` | The masks are at the top, so the engines need a port `ufm` only for what cannot be derived from the configuration. `UFMCFG` is of type X1: `ufm` is stable the whole time `core_en = 1` |
| **FIFO flush** | CMD: `sw_flush_cmd \| swrst \| ctrl_cmd_flush`; TTX: `sw_flush_ttx \| swrst \| tgt_ttx_flush`; CRX/TRX: `sw_flush_x \| swrst` | TTX is flushed by the target when it loses arbitration or exceeds tLOW:TEXT while answering a read with data from TTX (8.15), or according to `TTX_ACLR` (8.16) |
| **Timeout to the target** | `tgt_scl_tout = scl_tout \| rstlow_done`, connected to the port `scl_tout` of `u_tgt` | `u_bus_mon` masks `scl_tout` in `C_RST`, so the target of the IP itself must be returned to idle by `rstlow_done`, like every other device on the bus. `INTR_STAT.SCL_TOUT` and `u_ctrl` still use only `scl_tout` |
| **CMD FIFO discard** | `discard = ctrl_cmd_lock` | The FIFO looks empty and drops every new entry by itself (6.1, 14.4). For the other FIFOs it is tied to 0 |
| **FIFO mark** | CRX: `wmark = crx_wdata[8]` (LAST); TRX: `wmark = (trx_wdata[9:8] == TAG_STOP)` | Serves DMA LAST. Every end entry has a mark, whatever its `DATA` |
| **Threshold comparison** `lvl_irq[3:0]` | `[0] cmd_lvl <= clamp(thr_cmd)`; `[1] crx_lvl > clamp(thr_crx)`; `[2] trx_lvl > clamp(thr_trx)`; `[3] ttx_lvl <= clamp(thr_ttx)` | `DEPTH` is the depth of that FIFO (6). CMD, CRX, TTX: `clamp(v) = min(v, DEPTH-1)`. TRX: `min(v, DEPTH-2)`, because TRX holds at most `DEPTH-1` entries before there is an end entry. The threshold is configuration, not a time counter, so magnitude comparison is allowed |
| **Mux spike length** | `spklen = hs_active ? spklen_hs : spklen_fs` | |
| **Timing multiplexer of the target** | `t_hddat`, `t_sudat` according to `hs_active` | The controller has its own multiplexer |
| **TRX free** | `trx_free1 = ~trx_full`; `trx_free2 = trx_lvl_w <= TFIFO_DEPTH-2` | Level seen from the write side |
| **DMA multiplexer** (each channel) | `sel`: 0 → `avail = FIFO_DEPTH - cmd_lvl`, `lpos = 0`; 1 → `crx_lvl`, `crx_mpos`; 2 → `TFIFO_DEPTH - ttx_lvl`, 0; 3 → `trx_lvl`, `trx_mpos` | `depth = sel[1] ? TFIFO_DEPTH : FIFO_DEPTH`; `pfc = cfg_pfc & sel[0]`; `blk = min(cfg_blk, depth)`; `sel_trx = (sel == 3)`; `tgt_hold` is the `clk_p` copy of `STATUS.TGT_HOLD` |
| **APB ready** | `PREADY = ~apb_wait`; `apb_en = PENABLE & PREADY` | `apb_wait` in 10.1; it is 0 when `ASYNC_CLK = 0`, so `PREADY` is a constant 1 |
| **Output stage** | 11.1 | |

---

## 4. `i2c_in_filter` — synchronizer + glitch filter

Three identical instances: `u_scl_filt` (`scl_i`), `u_sda_filt` (`sda_i`) and, with `SMBUS_EN = 1`, `u_alert_filt` (`smbalert_i`).

### 4.1 Ports

| Port | Dir | W | Description |
|---|---|---|---|
| `din` | in | 1 | Asynchronous pad input |
| `spklen` | in | 8 | Pulses ≤ `spklen` cycles are removed |
| `dout` | out | 1 | Filtered level (`r_filt`) → `scl_f` / `sda_f` / `alert_f` |
| `rise` / `fall` | out | 1 | 1-cycle pulse when `dout` goes 0→1 / 1→0. Left open in `u_alert_filt` |

### 4.2 Datapath

```
din ─► [r_sync1] ─► [r_sync2] ──┬──────────────────────────► (≠) ─ differ ─┐
        ASYNC_REG    ASYNC_REG  │                             ▲            │
                                │                         r_filt           ▼
                                │                             │     accept = differ & (cnt_now == 0)
                                │      ┌──────────┐           │            │
                                └─────►│ r_filt   │◄── en=accept           │
                                       └────┬─────┘                        │
                                            ├──► dout ───► [r_filt_d]
                                            │                  │
                                            └─► rise =  r_filt & ~r_filt_d
                                                fall = ~r_filt &  r_filt_d
```

The counter counts **down** from `spklen` to 0:

```
cnt_now = r_run ? r_cnt : spklen          // the first cycle of a count uses spklen directly
accept  = differ & (cnt_now == 8'd0)
```

| Flop | W | Reset | Update |
|---|---|---|---|
| `r_sync1`, `r_sync2` | 1 | 1 | Shift `din` (attribute `ASYNC_REG`). With `SYNC_STAGES = 3` there is one more stage; `r_sync2` below is the last stage |
| `r_run` | 1 | 0 | `differ & ~accept` |
| `r_cnt` | 8 | 0 | `cnt_now − 1` when `differ & ~accept`; otherwise unchanged |
| `r_filt` | 1 | 1 | `r_sync2` when `accept` |
| `r_filt_d` | 1 | 1 | `r_filt` |

- Why it counts down: `spklen` can change during a count (`hs_active` changes, or software writes `FILTER`). Counting up and comparing with `== spklen` would miss the new limit if it were below the current count. When counting down, the limit is read only in the first cycle, and the comparison target is always the constant 0. A new value of `spklen` takes effect from the next count.
- A new level is accepted in the `spklen + 1`th consecutive cycle in which it differs from `r_filt`. The limit is read exactly once per count.
- Latency pad → `dout`: **spklen + 1 + `SYNC_STAGES`** `clk_i` cycles (spklen + 3 by default).
- The filter also runs while `CTRL.EN = 0`.
- All timing formulas of the IP use `LAT = spklen + SYNC_STAGES + 1`. A pad edge arrives at any time relative to `clk_i`, so the actual time lies between LAT − 1 and LAT cycles.

### 4.3 Circuit diagram

<p align="center"><img src="figures/fig_input_path.svg" alt="Figure 4-1 Input signal path"></p>
<p align="center"><em>Figure 4-1 Input signal path</em></p>

| Part | Why it exists |
|---|---|
| `r_sync1`, `r_sync2` | Give the first flop a full cycle to leave a metastable state. Reset to 1 because a free bus is high: reset must not create a false edge |
| `differ`, `r_cnt`, `r_run` | The new level must differ from `r_filt` for `spklen + 1` consecutive cycles. A single equal cycle restarts the count |
| `r_filt_d` | Each edge creates exactly one pulse, so the following blocks react once |

SCL and SDA share the same `spklen`, so both paths have the same latency and the order of the edges is preserved.

SMBALERT# has no timing relation with SCL and SDA. `u_alert_filt` always uses `spklen_fs`, also in Hs-mode, because this line is a slow line with a pull-up. It resets to 1 (free line), so a line that is low during reset creates exactly one high-to-low change after the filter starts.

---

## 5. `i2c_bus_mon` — Bus monitor

There is no enum FSM; the block consists of 5 independent groups of flops.

<p align="center"><img src="figures/fig_bus_mon_uarch.svg" alt="Figure 5-1 Bus monitor"></p>
<p align="center"><em>Figure 5-1 Bus monitor</em></p>

### 5.1 Ports

| Port | Dir | W | Description |
|---|---|---|---|
| `en` | in | 1 | `core_en` |
| `busclr_active` | in | 1 | The controller is performing a bus clear or an SMBus reset (resets the bit counter, blocks bus_err) |
| `st_rst` | in | 1 | The controller is in `C_RST` |
| `en_d` | in | 1 | `r_core_en_d` (chapter 3) |
| `own_mc` | in | 1 | The controller of the IP is sending the Hs controller code: `owner & (r_kind == K_MC)` (7.10) |
| `ufm` | in | 1 | UFm (chapter 3): the Hs controller code is not recognized |
| `tout_stop`, `sda_tout_en` | in | 1 | `RECOV.TOUT_STOP`, `RECOV.SDA_TOUT_EN`; independent of `SMB_CTRL.SMBUS` and `SMBUS_EN` |
| `rstlow` | in | 16 | `RECOV.RSTLOW` |
| `scl_f, sda_f, scl_rise, scl_fall, sda_rise, sda_fall` | in | 1 | From the filters |
| `tbuf`, `idle_val` | in | 16 | `TIM_STO.TBUF`, `BUSIDLE.IDLE_VAL` (0 ≡ 1) |
| `tout_en`, `tout_val` | in | 1 / 24 | `TIMEOUT` |
| `start_det`, `stop_det` | out | 1 | Pulse (combinational) |
| `bus_busy`, `bus_free` | out | 1 | Level |
| `hs_active` | out | 1 | Level (flop) |
| `hs_det`, `bus_err`, `scl_tout` | out | 1 | Pulse (combinational) |
| `sda_tout`, `rstlow_done` | out | 1 | Pulse |
| `idle_end` | out | 1 | Pulse: `bus_busy` is about to return to 0 because the bus has been free for `IDLE_VAL`, without a STOP |
| `bit_cnt` | out | 4 | `r_bit_cnt`, for `u_pec` and `u_smb` |

### 5.2 START / STOP detection (combinational)

```
start_det = en & sda_fall & scl_f & ~scl_rise
stop_det  = en & sda_rise & scl_f & ~scl_rise
```
(SDA changes while SCL is high in both this cycle and the previous one.)

### 5.3 Bus busy / free / tBUF

| Flop | W | Reset | Logic (priority from top to bottom) |
|---|---|---|---|
| `r_idle_cnt` | 16 | 0 | `0` if `!en \|\| !(scl_f & sda_f)`; unchanged if `bus_free & ~stop_det`; otherwise `+1`. Counts the number of consecutive cycles with SCL=SDA=1; after a STOP it is also the tBUF counter |
| `r_busy` | 1 | 0 | `!en`→0; `!en_d`→1 (just enabled, the bus state is not known yet); `start_det`→1; `stop_det`→0; `idle_hit`→0; `~scl_f`→1 (SCL low without a START) |
| `r_tbuf_done` | 1 | 0 | cleared when `!en \|\| !en_d \|\| stop_det`; set when `!start_det && ((r_busy && idle_hit) \|\| (!r_busy && tbuf_hit))` |

```
idle_hit = (r_idle_cnt == min1(idle_val))                       // 16 bit
tbuf_lim = (tbuf == 16'hFFFF) ? 16'hFFFF : min1(tbuf) + 16'd1    // static configuration
tbuf_hit = (r_idle_cnt == tbuf_lim)                             // 16 bit
bus_busy = r_busy
bus_free = ~r_busy & r_tbuf_done
idle_end = en & en_d & r_busy & idle_hit & ~start_det           // 5.4, 5.5, 8.5, 13.2
```

`idle_end` is true exactly in the cycle in which `r_busy` goes from 1 to 0 because of `idle_hit`, and only for one cycle. It cannot coincide with `stop_det`, because `stop_det` requires that SDA has just gone high, and then `r_idle_cnt = 0`. Right after `EN` is set, `r_busy` also returns to 0 in this way; the target is not addressed yet, so this has no effect.

**SCL low while the bus is free**. An SCL line that is stuck low, or an SMBus reset by another host, does not begin with a START. If `r_busy` went high only on `start_det`, the controller would see a free bus and generate a START that does not exist on the bus. The term `~scl_f` makes the bus busy in the next cycle; after that the bus becomes free again only through a STOP or through `IDLE_VAL`. In exactly one cycle before `r_busy` changes, `bus_free` is still 1, so `w_go` (7.7) also looks at the levels of the two lines. `r_bit_valid` does not change, because there has been no START.

**Why `==` is sufficient**: the counter starts at 0 and increments by exactly 1 per cycle, so it cannot jump over the limit; `idle_val` and `tbuf` are locked while `EN = 1`. The result of reaching the limit is kept in `r_busy` and `r_tbuf_done`, so `idle_hit` and `tbuf_hit` need to be true for only one cycle. Three points need care:

- The `stop_det` cycle is always counted, even when `bus_free` is 1. If the counter stood still in this cycle, tBUF would be one cycle too short.
- `tbuf = 0xFFFF`: `min1(tbuf) + 1` does not fit in 16 bits, so `tbuf_lim` stops at `0xFFFF` and tBUF is one cycle shorter. The addition is on the static configuration path, not on the counter path.
- `idle_hit` is effective only when `r_busy = 1`. After a STOP, `r_busy` is already 0, so the waiting time is always the full tBUF, even when `IDLE_VAL` is smaller than `TBUF`.

### 5.4 Bit counter and bus error

| Flop | W | Reset | Logic |
|---|---|---|---|
| `r_bit_cnt` | 4 | 0 | `0` when `!en \| busclr_active \| start_det \| stop_det \| idle_end`; `+1` when `scl_rise && r_bit_cnt != 9`; `0` when `ack_clk_end` |
| `r_bit_valid` | 1 | 0 | set at `start_det`; cleared at `stop_det`, `!en`, `busclr_active`, `idle_end` |

```
ack_clk_end = scl_fall & (r_bit_cnt == 9)          // falling edge of the 9th clock
bus_err     = ~busclr_active & r_bit_valid & (start_det | stop_det) & ~((r_bit_cnt == 0) | (r_bit_cnt == 1))
```

**Why `idle_end` clears these two flops**. A transaction can stop in the middle of a byte without a STOP: the external controller loses power, or the IP releases the bus because of `SCL_TOUT` when `TOUT_STOP = 0`. The bus becomes free again through `IDLE_VAL`, but if `r_bit_cnt` still had its old value, the next START would be regarded as misplaced. If that START came from the IP, `g_berr` would abort the new transfer at once. Invariant to maintain: `bus_free |-> ~r_bit_valid`.

### 5.5 Hs-mode detection

The first byte after a START (F/S) is compared **bit by bit** with the pattern `0000_1xxx` + NACK:

| `r_bit_cnt` at `scl_rise` | Required `sda_f` |
|---|---|
| 0..3 | 0 |
| 4 | 1 |
| 5..7 | any (MCODE) |
| 8 (ACK) | 1 (NACK); any level when `own_mc = 1` |

| Flop | Logic |
|---|---|
| `r_hs_code` | cleared when `!en \| stop_det \| idle_end`; at `start_det` ← `~r_hs_active & ~ufm`; cleared when `scl_rise & !hs_bit_ok`; cleared at `ack_clk_end` (when there is no `scl_rise`) |
| `r_hs_active` | cleared when `!en \| stop_det \| idle_end`; set when `hs_det` |

`hs_bit_ok` in the last row is `sda_f | own_mc`. When the IP is the controller, `u_ctrl` continues with Hs timing after the controller code without examining bit 9. If a faulty device ACKed this code and the bus monitor did not enter Hs, the two blocks would use different timing sets in the same transaction. When the IP is not the controller, the pattern still requires the NACK. `own_mc` is true only when the byte being sent is `K_MC`: with `own_bus` instead, an IP with `HS_EN = 0` that sends to an address `0x04`–`0x07` and gets an ACK would also put the bus monitor into Hs-mode.

`idle_end` returns the bus to F/S-mode because an Hs controller can disappear without a STOP. If `r_hs_active` stayed 1 on a bus that is already free, the next transfer would use the Hs timing set and filter, disable arbitration, and not send the controller code.

`hs_det = en & r_hs_code & ack_clk_end` → `hs_active` goes to 1 until the STOP, or until the bus becomes free through `IDLE_VAL`. `hs_active` controls: selection of the Hs timing set (ctrl/tgt), selection of `spklen_hs`, disabling of arbitration, `hs_mode_o`. In UFm, `r_hs_code` is always 0, so a byte `0000_1xxx` (reserved address) is an ordinary byte and `hs_active = 0`.

### 5.6 SCL timeout, SDA timeout and SMBus reset counter

The three conditions exclude each other, so they share one 24-bit counter:

| Condition | Expression | Limit | Output |
|---|---|---|---|
| `w_scl` | `en & tout_en & ~st_rst & ~scl_f` | `tout_val` | `scl_tout` |
| `w_sda` | `en & sda_tout_en & ~st_rst & scl_f & ~sda_f` | `tout_val` | `sda_tout` |
| `w_rst` | `en & st_rst` (the controller is in `C_RST`) | `{min1(rstlow), 8'h00}` | `rstlow_done` |

The counter counts **down** from the limit to 1:

```
cnt_run  = w_scl | w_sda | w_rst
lim      = w_rst ? {min1(rstlow), 8'h00} : min1(tout_val)                  // limit, read at the load
restart  = scl_rise | scl_fall | (w_rst ^ r_rst_d) | (cnt_run & ~r_run_d)
cnt_now  = restart ? lim  : r_low_cnt
hit_now  = restart ? 2'd0 : r_hit_n
n_max    = (tout_stop & w_scl) ? 2 : 1
rep      = cnt_run & (cnt_now == 24'd1) & (hit_now != n_max)
scl_tout = rep & w_scl ;  sda_tout = rep & w_sda ;  rstlow_done = rep & w_rst      // 1-cycle pulses
```

| Flop | W | Reset | Logic |
|---|---|---|---|
| `r_low_cnt` | 24 | 0 | `~cnt_run` → unchanged; `rep` → `lim`; `hit_now == n_max` → unchanged; otherwise `cnt_now − 1` |
| `r_hit_n` | 2 | 0 | `~cnt_run` → 0; `rep` → `hit_now + 1`; otherwise `hit_now` |
| `r_rst_d`, `r_run_d` | 1, 1 | 0 | `w_rst`, `cnt_run`. Both include the term `en`, so they return to 0 in the first cycle with `en = 0`, before `cg_bus` closes |

- Why it counts down: `TIMEOUT` can be written while the IP is running. Counting up and comparing with `== tout_val` would miss the limit if software reduced `TOUT_VAL` below the current count; the timeout would then occur only after the 24-bit counter has wrapped around. When counting down, a new `TOUT_VAL` takes effect from the next count, and the comparison is always with the constant 1.
- `w_sda` does not depend on `tout_en`: software can enable the detection of a stuck SDA without enabling tTIMEOUT. The limit `TOUT_VAL` is shared.
- With `TOUT_STOP = 0` and `SDA_TOUT_EN = 0`, `scl_tout` is one pulse per SCL-low interval.
- With `TOUT_STOP = 1`, the second pulse comes after SCL has been low for another `tout_val` cycles. The controller uses it to give up (7.14). Both pulses set `INTR_STAT.SCL_TOUT`.

---

## 6. FIFO

`i2c_fifo` is a wrapper: it selects `i2c_sync_fifo` (`ASYNC_CLK = 0`) or `i2c_async_fifo` (`ASYNC_CLK = 1`, section 14.4) and instantiates `i2c_fifo_mem`. Four instances; `AW = log2(DEPTH)` is calculated separately for each FIFO.

| Instance | DEPTH | WIDTH | MARK | Entry | Writer → Reader |
|---|---|---|---|---|---|
| `u_cmd_fifo` | `FIFO_DEPTH` | 17 | 0 | `{QUICK, BLK, CNT, PEC, NAKOK, NACK, READ, STOP, START, DATA[7:0]}` | APB (`CMD`) → `u_ctrl` |
| `u_crx_fifo` | `FIFO_DEPTH` | 10 | 1 | `{PEC, LAST, DATA[7:0]}`; mark = LAST | `u_ctrl` → APB (`CRXDATA`) |
| `u_ttx_fifo` | `TFIFO_DEPTH` | 10 | 0 | `{PEC, LAST, DATA[7:0]}` | APB (`TTXDATA`) → `u_tgt` |
| `u_trx_fifo` | `TFIFO_DEPTH` | 11 | 1 | `{PEC, TAG[1:0], DATA[7:0]}`; mark = `TAG == STOP` | `u_tgt` → APB (`TRXDATA`) |

With `SAFETY_LVL ≥ 1`, `i2c_fifo_mem` has 6 more check bits in each FIFO; encoded on the write side, decoded on the read side, and the pointers have parity (20.4).

TRX TAG: `00` DATA, `01` START+addr, `11` RSTART+addr, `10` STOP. The two single-byte data FIFOs of the transmit side and the receive side (TTX, CRX) have the same layout `{PEC, LAST, DATA}`.

### 6.1 Structure

```
          wdata ──►┌───────────────────────┐
  wr_en=push&~full │ mem[DEPTH] (RAM,       │──► rdata = mem[r_rptr]  (show-ahead, async read)
     ┌────────────►│ no reset, 1W/1R)       │
     │             └───────────────────────┘
     │   r_wptr[AW:0] (+1 on wr_en, 0 on flush)
     │   r_rptr[AW:0] (+1 on rd_en=pop&~empty, 0 on flush)
     │   count = r_wptr - r_rptr ; level = count (zero-ext 6 bit)
     │   empty = (r_wptr == r_rptr)
     │   full  = MSB different & lower part equal
     │
     └── MARK=1: r_mark[DEPTH] (flops, wmark written at wptr)
                 mpos = 1-based position (from the head) of the first entry with a mark, 0 = none
                 (priority encoder rotated by r_rptr, limited by level)
```

- `flush` has priority over push/pop (it resets only the pointers). A push when full / a pop when empty is ignored.
- `i2c_fifo_mem`: no reset, synchronous write, asynchronous read (LUTRAM on an FPGA, flop array on an ASIC). Each row is one clock gating group.
- `level_w` and `level_r` are equal in the synchronous version; the asynchronous version has two separate values (14.4).
- **`discard`**: when it is 1, the FIFO looks empty on the read side and every entry written into it is dropped. Synchronous version: `flush_int = flush | discard`; because flush wins over push, the pointers stay at 0. Asynchronous version: 14.4. The write side sees no error: `full = 0` most of the time, and pushes are still accepted.

### 6.2 Circuit diagram

<p align="center"><img src="figures/fig_fifo_uarch.svg" alt="Figure 6-1 Microarchitecture of one FIFO"></p>
<p align="center"><em>Figure 6-1 Microarchitecture of one FIFO</em></p>

- The pointers are 1 bit wider than the address to distinguish full from empty. The difference of the two pointers is `level`.
- A `push` when full and a `pop` when empty are blocked in the FIFO itself, without relying on the outside.
- The dashed frame (`r_mark`, `mpos`) exists only in CRX and TRX. Mark search circuit: rotate `r_mark` by `r_rptr`, mask with `level`, then priority-encode. `mpos` is the input `lpos` of the DMA channel.

---

## 7. `i2c_ctrl` — controller engine

### 7.1 Ports

| Group | Port | Dir | W | Description |
|---|---|---|---|---|
| Config | `en` | in | 1 | `core_en` |
| | `ctrl_en`, `hs_en`, `sb_en` | in | 1 | `CTRL.CTRL_EN / HS_EN / STARTBYTE_EN` |
| | `mcode` | in | 3 | `HSCFG.MCODE` |
| | `en_d` | in | 1 | `r_core_en_d` (chapter 3) |
| | `ufm` | in | 1 | UFm (chapter 3) |
| | `abort_req`, `busclr_req` | in | 1 | `CTRL.ABORT`, `CTRL.BUSCLR`: **levels**, held until `abort_clr`, `busclr_clr` (14.2) |
| Recovery, SMBus | `smbrst_req` | in | 1 | `CTRL.SMBRST`: level, held until `smbrst_clr` |
| | `smbus_on`, `tout_stop`, `cfg_bc_early`, `cfg_bc_rst`, `cfg_cmd_lock` | in | 1 | `SMB_CTRL.SMBUS`, `RECOV.*` |
| | `sw_flush_cmd`, `soft_rst` | in | 1 | Pulse of `CTRL.CMD_FLUSH` when it is applied in `clk_i`; soft reset |
| | `blk_max` | in | 8 | `SMB_CTRL.BLK_MAX` |
| | `cfg_bft`, `tout_val` | in | 2, 24 | `RECOV.BFT`, `TIMEOUT.TOUT_VAL` (7.19) |
| | `tim_fs`, `tim_hs` | in | 7×16 | F/S and Hs timing sets |
| CMD FIFO | `cmd_empty`, `cmd_rdata[16:0]` | in | | Show-ahead |
| | `cmd_pop`, `cmd_flush` | out | 1 | |
| | `cmd_lock` | out | 1 | `= r_cmd_lock` (7.18) |
| CRX FIFO | `crx_full` | in | 1 | |
| | `crx_push`, `crx_wdata[9:0]` | out | | `{PEC, LAST, data}` |
| Bus | `scl_f`, `sda_f`, `stop_det`, `bus_free`, `hs_active`, `scl_tout`, `bus_err` | in | 1 | |
| | `rstlow_done`, `text_tout`, `cext_tout` | in | 1 | |
| PEC | `pec_byte[7:0]`, `crc_zero`, `crc_pre[7:0]` | in | | |
| | `pec_exp` | out | 1 | `= r_is_pec` |
| Drive | `scl_oe`, `sda_oe`, `cs_en` | out | 1 | `1` = pull low (open-drain) |
| Status | `owner`, `busclr_active`, `hold`, `ctrl_wait`, `wait_set`, `wait_drop` | out | 1 | |
| | `st_rst`, `own_mc`, `smbrst_active`, `cxfer[23:0]` | out | | |
| CSR | `abort_clr`, `busclr_clr`, `smbrst_clr` | out | 1 | Clears the W1SC bits in CTRL |
| Events | `ev_cmpl`, `ev_nack`, `ev_arb`, `ev_cmderr`, `ev_stall`, `ev_bcdone` | out | 1 | |
| | `ev_pec_err`, `pec_chk` | out | 1 | |
| | `cstat_set` | out | 14 | Sets the CSTAT bits |

### 7.2 Internal organization

The RTL is divided into 5 layers:

```
 ┌─────────────┐   ┌─────────────┐   ┌──────────────────┐   ┌──────────────────────┐   ┌─────────────┐
 │ 1. Decode   │──►│ 2. Timers   │──►│ 3. Decisions     │──►│ 4. Registers         │──►│ 5. Outputs  │
 │ st_* one-hot│   │ r_cnt cmp   │   │ strobe/event     │   │ FSM, cnt, byte eng., │   │ FIFO hs,    │
 │ kind, bit,  │   │ vs tim.*    │   │ (flat AND terms) │   │ cmd attr, SDA, flags │   │ events,CSTAT│
 │ tim mux     │   │ watchdog    │   │                  │   │                      │   │ scl/sda/cs  │
 └─────────────┘   └─────────────┘   └──────────────────┘   └──────────────────────┘   └─────────────┘
```

### 7.3 FSM `r_state` (`ctrl_state_t`, 4 bits)

| Code | State | SCL by ctrl | Meaning |
|---|---|---|---|
| 0 | `C_IDLE` | released | Bus not owned |
| 1 | `C_WAITBUS` | released | A valid START command has been taken, waiting for `w_go`. A bus clear and an SMBus reset can also start from here |
| 2 | `C_STA` | released | SDA has been pulled (START), hold `THD_STA` |
| 3 | `C_LOW` | **pulled** | SCL-low phase: change SDA (after `THD_DAT`), fetch a command, wait for the end of `SCL_LOW` |
| 4 | `C_HIGH` | released | SCL-high phase of 1 bit: sample SDA, arbitration, wait for `SCL_HIGH` |
| 5 | `C_SR_H` | released | Repeated START: SDA released, SCL high, wait for `TSU_STA` |
| 6 | `C_SR_B` | released | Repeated START: SDA has been pulled, hold `THD_STA` |
| 7 | `C_P_H` | released | STOP: SDA is pulled, SCL high, wait for `TSU_STO` |
| 8 | `C_P_W` | released | STOP: SDA released, wait for `stop_det` (or the end of the bus clear) |
| 9 | `C_RST` | **pulled** | SMBus reset: SCL low for `RSTLOW` × 256 cycles |

```mermaid
stateDiagram-v2
    [*] --> C_IDLE
    C_IDLE --> C_WAITBUS : i_go (valid START command, pop)
    C_IDLE --> C_LOW : i_bc_go (bus clear)
    C_WAITBUS --> C_IDLE : w_abort | w_flush | w_tout
    C_WAITBUS --> C_STA : w_go / pull SDA
    C_WAITBUS --> C_LOW : w_bc_go (bus clear, keep START)
    C_WAITBUS --> C_RST : w_rst_go (SMBus reset, keep START)
    C_STA --> C_LOW : begin_byte (sta_end | sta_sync)
    C_LOW --> C_HIGH : low_end & N_BIT
    C_LOW --> C_SR_H : low_end & N_SR
    C_LOW --> C_P_H : low_end & N_STOP
    C_HIGH --> C_LOW : bit_done (hi_done | hi_sync)
    C_SR_H --> C_SR_B : srh_end / pull SDA
    C_SR_B --> C_LOW : begin_byte (srb_end | srb_sync)
    C_P_H --> C_P_W : ph_end / release SDA
    C_P_W --> C_IDLE : pw_cmpl | pw_bc_end & ~go_wait
    C_P_W --> C_WAITBUS : go_wait (pw_bc_end & r_bc_ret)
    C_P_W --> C_LOW : bc_again | qk_fall
    C_P_W --> C_RST : bc_to_rst
    C_IDLE --> C_RST : i_rst_go
    C_RST --> C_LOW : rst_end (N_STOP)
    note right of C_IDLE
      go_idle (highest priority) from every state:
      ~en | g_tout & ~go_wait | g_berr | do_arb | bc_abort | illegal state
    end note
```

<p align="center"><img src="figures/fig_ext_fsm.svg" alt="Figure 7-1 Extended FSM"></p>
<p align="center"><em>Figure 7-1 Extended FSM</em></p>

**Complete state transition table** (priority: `go_idle` > `go_wait` > conditions of the state itself):

| From | Condition | To | Main actions |
|---|---|---|---|
| * | `go_idle` | `C_IDLE` | release SDA, `r_action=N_WAIT`, clear `r_abort_pend/r_dummy/r_stall` |
| states of a bus clear or an SMBus reset | `go_wait` (7.15) | `C_WAITBUS` | release SCL, SDA; `r_kind=K_ADDR`; reload the bus wait counter; `r_byte`, `r_quick` and the attributes of the START command unchanged |
| `C_IDLE` | `i_bc_go` = `busclr_req & ctrl_en` | `C_LOW` | `r_kind=K_BC`, `r_cnt=CNT_0`, `N_BIT`, release SDA |
| `C_IDLE` | `i_rst_go` = `~busclr_req & smbrst_req & ctrl_en` | `C_RST` | `r_kind=K_BC`, release SDA, `r_smbrst←1` |
| `C_IDLE` | `i_rst_rej` (`smbrst_req & ~ctrl_en`) | `C_IDLE` | `smbrst_clr` |
| `C_IDLE` | `i_go` = valid command (E1, E5–E7) | `C_WAITBUS` | `cmd_pop`, `r_byte←DATA`, latch STOP/NAKOK, `r_kind=K_ADDR` |
| `C_IDLE` | `i_err` (illegal command, 7.7) | `C_IDLE` | flush CMD, `CMD_ERR` |
| `C_IDLE` | `i_abort` | `C_IDLE` | flush CMD, `USER_ABORT`, `abort_clr` |
| `C_IDLE` | `i_bc_rej` (`busclr_req & ~ctrl_en`) | `C_IDLE` | `busclr_clr` |
| `C_WAITBUS` | (1) `w_abort` = `abort_req \| ~ctrl_en` | `C_IDLE` | flush, `USER_ABORT`; the waiting START command is dropped |
| `C_WAITBUS` | (2) `w_flush` = `sw_flush_cmd` | `C_IDLE` | the waiting START command is dropped, no event |
| `C_WAITBUS` | (3) `w_bc_go` = `busclr_req` | `C_LOW` | as `i_bc_go`, plus `r_bc_ret←1` |
| `C_WAITBUS` | (4) `w_rst_go` = `smbrst_req` | `C_RST` | as `i_rst_go`, plus `r_bc_ret←1` |
| `C_WAITBUS` | (5) `w_go` = `bus_free & scl_f & sda_f` | `C_STA` | `sda_pull` (START), `r_cnt=CNT_0` |
| `C_WAITBUS` | (6) `w_tout` (`RECOV.BFT` expired, 7.19) | `C_IDLE` | flush, `BUS_TOUT`, `CMPL`; nothing is sent |
| `C_STA` | `sta_end` = SCL=1, SDA=0, `cnt_hit` (`THD_STA` counted) | `C_LOW` | `begin_byte` |
| `C_STA` | `sta_sync` = SCL=0, SDA=0 (another device also generated a START) | `C_LOW` | `begin_byte`, `r_cnt=cnt_sync` |
| `C_STA` | `sta_arb` = SCL=0, SDA=1; `sta_miss` = SCL=1, SDA=1 beyond the watchdog (7.20) | `C_IDLE` | `ARB_LOST` |
| `C_LOW` | `low_end` (SDA has been set, `cnt_hit`: `SCL_LOW` counted) | according to `r_action` | Release SCL |
| `C_HIGH` | `hi_arb` (ctrl releases SDA=1 but bus=0, not Hs) | `C_IDLE` | `ARB_LOST` |
| `C_HIGH` | `hi_done` (`cnt_hit`: `SCL_HIGH` counted) | `C_LOW` | `bit_done` |
| `C_HIGH` | `hi_sync` (SCL pulled low early — clock sync) | `C_LOW` | `bit_done`, `r_cnt=cnt_sync` |
| `C_SR_H` | `srh_end` (SCL=1, `cnt_hit`: `TSU_STA` counted) | `C_SR_B` | `sda_pull` |
| `C_SR_H` | `srh_arb` (F/S: SDA=0 while SCL=1, or SCL falls early) | `C_IDLE` | `ARB_LOST` |
| `C_SR_H` | `srh_restart` (Hs: SCL falls early) | `C_SR_H` | `r_cnt=CNT_0` |
| `C_SR_B` | `srb_end` / `srb_sync` | `C_LOW` | `begin_byte` (`K_ADDR`) |
| `C_SR_B` | `srb_arb` (SCL=0, SDA=1, F/S); `sta_miss` (7.20) | `C_IDLE` | `ARB_LOST` |
| `C_P_H` | `ph_end` (SCL=1, `cnt_hit`: `TSU_STO` counted) | `C_P_W` | `sda_rel` |
| `C_P_H` | `ph_arb` (SCL falls early, F/S, not busclr) | `C_IDLE` | `ARB_LOST` |
| `C_P_H` | `ph_restart` (busclr or Hs: SCL falls early) | `C_P_H` | `r_cnt=CNT_0` |
| `C_P_W` | `pw_cmpl` (`stop_det`, not busclr) | `C_IDLE` | `CMPL` |
| `C_P_W` | `pw_bc_end & ~go_wait` (7.15) | `C_IDLE` | `BUSCLR_DONE`, `busclr_clr`, `smbrst_clr` |
| `C_P_W` | `bc_again` | `C_LOW` | round 2: `K_BC`, `r_bit_idx=0`, `N_BIT`, `r_cnt=CNT_0`, `r_sda_set=0` |
| `C_P_W` | `bc_to_rst` | `C_RST` | `r_smbrst←1` |
| `C_P_W` | `qk_fall` | `C_LOW` | read the rest of the byte (7.13), `QUICK_ERR` |
| `C_RST` | `rst_end` | `C_LOW` | `r_action=N_STOP`, `r_sda_set=0`, `r_cnt=CNT_0` |
| `C_P_W` | `pw_arb` (F/S: SCL=0; or the watchdog has expired without a STOP, except in the case of `qk_fall`) | `C_IDLE` | `ARB_LOST` |

The numbers in parentheses for `C_WAITBUS` are the priority order; each row applies only if the rows before it are false.

### 7.4 Byte kind (`r_kind`) and low-phase action (`r_action`)

| `r_kind` | Code | Byte | Who drives SDA in the data bits / ACK |
|---|---|---|---|
| `K_ADDR` | 0 | Address byte `{A[6:0], R/W}` | ctrl / target |
| `K_WR` | 1 | Data, controller-transmitter (including the byte count and a transmitted PEC) | ctrl / target |
| `K_RD` | 2 | Data, controller-receiver (including the byte count and a received PEC) | target / ctrl (ACK/NACK) |
| `K_MC` | 3 | Hs controller code `0000_1` + `mcode` | ctrl / nobody (NACK expected) |
| `K_SB` | 4 | START byte `0x01` | ctrl / nobody |
| `K_BC` | 5 | Bus clear: up to 9 clocks per round, SDA released; also used in the SMBus reset | nobody / nobody |

| `r_action` | Code | Action at the end of the `C_LOW` phase | SDA is set to (`sda_act`) |
|---|---|---|---|
| `N_WAIT` | 0 | Fetch the next command (hold SCL low) | release SDA after `THD_DAT` |
| `N_BIT` | 1 | Transmit/receive the next bit → `C_HIGH` | `~bit_val` |
| `N_SR` | 2 | Repeated START → `C_SR_H` | release (1) |
| `N_STOP` | 3 | STOP → `C_P_H` | pull (0) |

Priority of the `r_action` update (one-hot `unique case`): `a_wait` > `a_bit` > `a_sr` > `a_stop`.

```
a_wait = go_idle | go_wait | bd_to_wait
a_bit  = bc_go | begin_byte | (bit_done & ~ack_bit & ~bc_early) | do_dummy | f_byte | bc_again | qk_fall
a_sr   = bd_to_sr | (f_pop & START)
a_stop = bd_to_stop | (f_end & ~rd_ack_pending) | rst_end
```

`f_byte` in 7.12; `rst_end = run & st_rst & rstlow_done`.

### 7.5 Decode (layer 1)

```
busclr     = (r_kind == K_BC) & ~st_idle
own_bus    = ~st_idle & ~st_wait & ~busclr            // → owner; C_RST has r_kind = K_BC, so it is not included
kind_rd    = (r_kind == K_RD)
tx_kind    = ~kind_rd & (r_kind != K_BC)              // ADDR, WR, MC, SB
ack_bit    = r_bit_idx[3]                             // idx 8 = bit ACK
drives_bit = ack_bit ? kind_rd : tx_kind              // the current bit is driven by ctrl
tx_byte    = K_MC ? {5'b00001, mcode} : K_SB ? 8'h01 : r_byte
bit_val    = ack_bit ? (kind_rd ? r_rd_nack : 1) : tx_kind ? tx_byte[7 - r_bit_idx] : 1
rd_ack_pending  = (kind_rd & ~r_rd_nack) | (K_ADDR & r_dir_rd & ~r_sda_smp)  // target transmits
rd_nack_no_stop = kind_rd & r_rd_nack & ~r_cmd_stop                          // an Sr must follow
tsel_nxt   = hs_active & ~busclr & ~(bc_go | rst_go)          // timing set of the next phase
tim        = r_tsel_hs ? tim_hs : tim_fs              // MUX of the timing set of the current phase
no_arb     = hs_active | ufm                          // no other controller to arbitrate or synchronize the clock with
```

`r_tsel_hs` (1 bit, reset 0) loads `tsel_nxt` at every state transition (`state_nxt != r_state`) and then stays unchanged until the next transition. The timing set is not selected directly by `hs_active`: this signal can return to 0 within a phase when a misplaced STOP appears in Hs-mode, and the limit of the counter would change during a count. For an `==` comparison, the limit must be stable during the whole count. The last low phase of the controller code starts before `hs_active` goes to 1, so it still uses the F/S set.

### 7.6 Phase counter and timers (layer 2)

A single counter `r_cnt[17:0]` serves every phase (the phases exclude each other). `r_cnt = phase_count + 1`.
Constants: `CNT_0 = 2` (the new level has not been observed yet), `CNT_1 = 3`.

**Principle**: each state waits for exactly one limit, so the whole controller needs only **one** limit multiplexer and **one** `==` comparator. In addition there is one comparison with `SCL_LOW`, used only in `C_LOW` (see "SCL-low phase" below).

<p align="center"><img src="figures/fig_teq_cnt.svg" alt="Figure 7-2 Phase counter and equality comparison"></p>
<p align="center"><em>Figure 7-2 Phase counter and equality comparison</em></p>

```
cnt_hit = (r_cnt == cnt_lim)
cnt_inc = cnt_hit ? r_cnt : r_cnt + 1          // stops at the limit
```

Because the counter stops at the limit, `cnt_hit` is a **level** that stays until the phase is left, and equals `r_cnt >= cnt_lim` exactly in every cycle. This is true as long as the following three conditions hold:

| Condition | Guaranteed by |
|---|---|
| The counter starts at a value not above the limit | The smallest `cnt_lim` is 2 = `CNT_0`; an entry into a phase by clock synchronization uses `cnt_sync`. The only case in which this condition does not hold is `hd_load > SCL_LOW`; it is handled by `r_low_seen` |
| The counter increments only in steps of 1 | `cnt_inc` |
| The limit is stable during the count | `TIM_*`, `HS_TIM_*` are locked while `EN = 1`; `r_tsel_hs` changes only at a state transition (7.5) |

**Limit multiplexer** (`tim` selected by `r_tsel_hs`; every `+1` is placed before that multiplexer, on the static configuration path):

| State | Additional condition | `cnt_lim` | `cnt_hit` means | Name in 7.7, 7.8 |
|---|---|---|---|---|
| `C_STA`, `C_SR_B` | | `min1(THD_STA) + 1` | tHD;STA reached | `hdsta_done` |
| `C_LOW` | `~r_sda_set` | `min1(THD_DAT) + 1` | SDA may change | `hd_reached` |
| `C_LOW` | `r_sda_set` | `SCL_LOW` | End of the low phase | `low_done` |
| `C_HIGH` | | `SCL_HIGH`; the values 0 and 1 are decoded to 2 | End of the high phase | `high_done` |
| `C_SR_H` | | `min1(TSU_STA) + 1` | tSU;STA reached | `susta_done` |
| `C_P_H` | | `min1(TSU_STO) + 1` | tSU;STO reached | `susto_done` |
| `C_P_W` | `busclr` | `r_wd_fs` (`r_tsel_hs = 0` during bus clear) | End of one bus clear round | `bc_end` |
| `C_P_W` | `~busclr` | `r_tsel_hs ? r_wd_hs : r_wd_fs` | STOP watchdog | `wd_expired` |
| all others | | `CNT_0` | not used | |

Decoding of 0 and 1 for `SCL_HIGH`: `(SCL_HIGH[15:1] == 0) ? 18'd2 : SCL_HIGH`.

**Derived signals**

| Signal | Expression | Meaning |
|---|---|---|
| `cnt_is0` | `r_cnt == CNT_0` | The new level has not been observed yet |
| `scl_rose` | `scl_f & cnt_is0` | First cycle in which SCL is seen high (`C_HIGH`) |
| `hi_rose` | `run & st_high & scl_rose` | Rising SCL edge of a bit: SDA sampling, `crx_push` |
| `hd_reached` | `st_low & ~r_sda_set & ~scl_f & cnt_hit` | SDA may change |
| `low_see` | `st_low & ~scl_f & (r_cnt == SCL_LOW \| SCL_LOW[15:2] == 0)` | SCL has been low for `SCL_LOW` |
| `low_done` | `st_low & r_sda_set & ~scl_f & (cnt_hit \| r_low_seen)` | End of the low phase |
| the other names in the table above | `cnt_hit` in the corresponding state | |

**Load and count** (`cnt_ld` is the OR of all load rows; `cnt_run` is the "count" row of the state)

| State | Counts when | Load |
|---|---|---|
| `C_STA`, `C_SR_B` | SCL high and SDA observed low | `CNT_0` while SDA is not low yet and SCL is high (`r_bft_cnt` limits this time, 7.20), or at the end; `cnt_sync` on `sta_sync`, `srb_sync` |
| `C_LOW` | SCL observed low | `hd_load` on `low_setsda`; `CNT_0` on `low_end` or while SCL is not low yet |
| `C_HIGH` | SCL observed high | `cnt_sync` on `hi_sync`; `CNT_0` on `hi_done & ~hi_sync`. The two strobes can fall in the same cycle; SCL is then already low, so `hi_sync` wins |
| `C_SR_H`, `C_P_H` | SCL observed high | `CNT_0` at the end or on a restart |
| `C_P_W` | SDA has been released | `CNT_0` when the state is left |

```
hd_load  = min1(THD_DAT) + 2                             // tim of the current phase
cnt_sync = (THD_DAT[15:1] == 0) ? CNT_0 : CNT_1          // tim by tsel_nxt: set of the next phase
```

- **Waiting for a command** (`N_WAIT`): `r_sda_set = 0`, so the counter stops at `min1(THD_DAT) + 1` and waits. When a command is available, `low_setsda` loads `hd_load` and the count continues to `SCL_LOW`. The time from the change of SDA to the release of SCL is therefore independent of the waiting time.
- **Clock synchronization**: SCL falls in this cycle, so the low phase already has one cycle and the counter loads `CNT_1`. Only when `THD_DAT` is 0 or 1 is the limit 2, and loading 3 would pass the limit; in that case `CNT_0` is loaded, and `cnt_hit` is true in the very next cycle.

Waveform of one bit sent by the controller, `SCL_LOW = 8`, `THD_DAT = 2`, `SCL_HIGH = 6`:

<p align="center"><img src="figures/fig_uw_ctrl_bit.svg" alt="Figure 7-3 Phase counter within one bit"></p>
<p align="center"><em>Figure 7-3 Phase counter within one bit</em></p>

`r_wd_fs / r_wd_hs [17:0]` = `min1(SCL_LOW) + min1(SCL_HIGH) + min1(TSU_STO) + 1` — precomputed flops that already include the `+1`, so that the comparison path has only one `==`. They are loaded only once, on `en & ~en_d`, instead of in every cycle. `en_d` is `r_core_en_d`, which is outside every ICG: if the controller had its own delay flop under `cg_ctrl`, that flop would not see the `EN = 0` interval while `cg_ctrl` is closed, and the watchdog would keep the value of the old configuration after a change of speed. The largest sum is `0x2_FFFE`, which fits in 18 bits.

**SCL-low phase when `SCL_LOW < min1(THD_DAT) + 2`**. `hd_load` is then already greater than `SCL_LOW`, so the counter never meets the limit. One flop records that `SCL_LOW` has been counted:

| Flop | W | Reset | Update (priority from top to bottom) |
|---|---|---|---|
| `r_low_seen` | 1 | 0 | `go_idle \| (state_nxt != C_LOW)` → 0; `low_see` → 1; otherwise unchanged |

- Result: the low phase lasts exactly `max(SCL_LOW, min1(THD_DAT) + 2)` for every value written to the registers. SDA always changes before SCL is released.
- When `SCL_LOW ≥ min1(THD_DAT) + 2`, the waveform is identical, cycle by cycle, to a design without `r_low_seen` (19.4).
- Term `SCL_LOW[15:2] == 0`: the counter starts at 2 or 3, so it may never pass a value below 4. The values 0–3 are never greater than `min1(THD_DAT) + 2`, so they are regarded as already reached.
- The comparison with `SCL_LOW` is the second comparison on `r_cnt`, because during the wait for the SDA change `cnt_lim` is `min1(THD_DAT) + 1`.

### 7.7 Decisions (layer 3)

Global priority: `EN` > `SCL_TOUT` > `BUS_ERR` > FSM.

```
g_tout = en & (own_bus | busclr) & t_rel              // t_rel: 7.14; TOUT_STOP = 0 → scl_tout
g_berr = en & ~g_tout & bus_err & own_bus
run    = en & ~g_tout & ~g_berr
abort_acc  = run & own_bus & (abort_req | ~ctrl_en) & ~r_abort_pend   // accept an abort while the bus is owned
w_abort    = run & st_wait & (abort_req | ~ctrl_en)                   // waiting: nothing sent yet
w_flush    = run & st_wait & ~w_abort & sw_flush_cmd                  // CTRL.CMD_FLUSH: drop the waiting START command
w_bc_go    = run & st_wait & ~w_abort & ~w_flush &  busclr_req        // bus clear, keep the waiting START command
w_rst_go   = run & st_wait & ~w_abort & ~w_flush & ~busclr_req & smbrst_req
w_go       = run & st_wait & ~w_abort & ~w_flush & ~w_bc_go & ~w_rst_go & bus_free & scl_f & sda_f
bc_go      = i_bc_go | w_bc_go ;  rst_go = i_rst_go | w_rst_go
bc_abort   = run & busclr  & (abort_req | ~ctrl_en)                   // cancel a bus clear or an SMBus reset
i_abort    = run & st_idle & ~busclr_req & ~smbrst_req & abort_req
busclr_rej = run & busclr_req & own_bus                               // refused only while the bus is owned; UFm: below
```

- A bus clear and an SMBus reset are accepted in every state in which the controller does not own the bus. The most important case is `C_WAITBUS`: when SDA is stuck low the bus never becomes free, and the waiting START command is exactly what needs the bus clear. What happens to that command is described in 7.15.
- `CTRL.CMD_FLUSH` also cancels the waiting START command, because to software that command has not run yet. `w_flush` sets no event and no `CSTAT` bit, just like removing an entry that is still in the FIFO. If the pulse `sw_flush_cmd` arrives in exactly the cycle in which the bus becomes free, `w_flush` wins over `w_go` and no START is generated.
- `ABORT` written at the same time as `BUSCLR` is not a legal command. In `C_WAITBUS`, `w_abort` first drops the START command and then the bus clear runs; in `C_IDLE`, the bus clear starts and is stopped at once by `bc_abort`. Software must use two writes.

- Both `g_tout` and `g_berr` include the term `own_bus` (or `busclr`). While the controller is only in `C_WAITBUS`, `SCL_TOUT` and `BUS_ERR` caused by other devices do not affect it: the command keeps waiting for a free bus.
- `CTRL_EN = 0` while the controller is in `C_IDLE`: no command is taken, and the CMD FIFO is unchanged. Both `i_go` and `i_err` include the term `ctrl_en`.
- **UFm**: all equations of this chapter use `busclr_req & ~ufm` and `smbrst_req & ~ufm`. A masked request is cleared at once: `busclr_clr` has the additional term `ufm & busclr_req`, `smbrst_clr` the additional term `ufm & smbrst_req`. There is no event. A UFm target does not drive SDA, so there is nothing to release, and targets would take the 9 SCL pulses as data.

**End of a byte** (`byte_done = bit_done & ack_bit`):

| Strobe | Condition | Consequence |
|---|---|---|
| `bd_tx` | ADDR or WR byte done | |
| `bd_rd` | RD byte done | |
| `bd_nack` | `bd_tx & ~tx_ok` | STOP, flush CMD, `NACK`, CSTAT `NACK_ADDR`/`NACK_DATA` |
| `bd_tx_end` | `bd_tx & tx_ok & (r_abort_pend \| ~ctrl_en \| r_cmd_stop)` | STOP (or dummy read) |
| `bd_dummy` | `bd_tx_end & K_ADDR & R/W=1 & ACK & ~r_quick` | The target has entered transmit mode → 1 dummy byte must be read + NACK + STOP |
| `bd_to_sr` | MC or SB byte done | Repeated START |
| `bd_to_stop` | `bd_nack \| (bd_tx_end & ~bd_dummy) \| (bd_rd & r_rd_nack & r_cmd_stop) \| ((byte_done \| bc_early) & K_BC)` | `N_STOP` |
| `bd_to_wait` | `(bd_tx & tx_ok & ~bd_tx_end) \| (bd_rd & ~(r_rd_nack & r_cmd_stop))` | `N_WAIT` (fetch) |

`tx_ok = ~smp_now | r_cmd_nakok | ufm`: the byte was ACKed, or it was NACKed and the command has `NAKOK = 1`. In UFm the controller itself drives the 9th bit high (`bit_val = 1`), so the sampled value carries no information and `bd_nack` is always 0. `bd_nack`, `bd_tx_end` and `bd_to_wait` cover all cases of `bd_tx`, so the FSM always has a way to continue after the ACK bit. Only `bd_dummy` requires a real ACK: the target enters transmit mode only when it has ACKed the read address.

**Command fetch** (in `C_LOW`, `r_action == N_WAIT` → `low_wait`):

| Strobe | Condition | Consequence |
|---|---|---|
| `f_abort` | `low_wait & (r_abort_pend \| ~ctrl_en)` | end (`f_end`) |
| `f_cmd` | `low_wait & ~abort & SQ_SGL & ~cmd_empty` | command available |
| `f_stall` | 7.12 | event `CMD_STALL` (once), hold SCL low |
| `f_bad` | E5 `START&READ` \| E3 `START & rd_ack_pending` \| E4 `~START & rd_nack_no_stop` \| E2 `~START & READ≠r_dir_rd` \| E6 `START & (PEC\|CNT\|BLK)` \| E7 `QUICK & (~START\|~STOP\|READ\|~DATA[0])` \| E8 `CNT & BLK` \| E9 `(PEC\|BLK) & ~smbus_on` \| E10 `ufm & START & DATA[0]` | |
| `f_err` | `f_cmd & f_bad` | flush, `CMD_ERR`, end |
| `f_pop` | `f_cmd & ~f_bad & (START \| ~READ \| CNT \| ~crx_full)` | pop the command. READ while CRX is full → **no pop**, hold SCL low |
| `f_raw`, `f_rdn`, `f_pec` | 7.12 | next byte of a multi-byte command |
| `f_end` | `f_abort \| f_err` | STOP, or a dummy read if `rd_ack_pending` |
| `f_dummy` | `f_end & rd_ack_pending` | |
| `do_dummy` | `bd_dummy \| f_dummy` | `r_kind=K_RD`, `r_rd_nack=1`, `r_cmd_stop=1`, `r_dummy=1` |

**Why `rd_ack_pending` includes the address byte.** After a read address that was ACKed, the target puts bit 7 of the first byte on SDA at once, although the controller has not fetched any READ command yet. If this bit is 0, neither an Sr nor a STOP can be generated. A START command at this point is therefore E3, and `f_abort` and `bd_tx_end` at this point go through the dummy byte with NACK. A Quick Command read (`r_quick = 1`) does not go through the dummy byte; `qk_fall` handles a target that sends a 0 bit.

In `C_IDLE`: `i_cmd_bad = ~START | READ | PEC | CNT | BLK | (QUICK & (~STOP | ~DATA[0])) | (ufm & DATA[0])` (E1, E5, E6, E7, E10). `i_cmd` is true only when no `abort_req`, `busclr_req` or `smbrst_req` is pending and `sw_flush_cmd = 0`; the last term prevents a START command from leaving the FIFO in exactly the cycle in which the FIFO is flushed. E10 stops every read in UFm at the START command, so `r_dir_rd = 0` throughout UFm and `K_RD` and `do_dummy` never occur.

**Arbitration**: `do_arb = sta_arb | srb_arb | hi_arb | srh_arb | ph_arb | pw_arb | sta_miss` (all disabled while `no_arb`, except the watchdog term of `pw_arb`, 7.13, and `sta_miss`, 7.20).
`go_idle = ~en | (g_tout & ~go_wait) | g_berr | do_arb | bc_abort | (run & ~st_valid)`. `go_wait` is in 7.15.

### 7.8 Registers (layer 4)

| Group (always block) | Flop | W | Reset | Next-state |
|---|---|---|---|---|
| `p_state` | `r_state` | 4 | `C_IDLE` | see 7.3 |
| `p_cnt` | `r_cnt` | 18 | `CNT_0` | see 7.6 |
| | `r_tsel_hs` | 1 | 0 | `tsel_nxt` at a state transition (7.5) |
| | `r_low_seen` | 1 | 0 | 7.6 |
| `p_bft` | `r_bft_cnt`, `r_bft_n` | 24, 4 | 0 | 7.19, 7.20 |
| `p_wd_limit` | `r_wd_fs`, `r_wd_hs` | 18 ×2 | 0 | sum of 3 timing fields + 1, on `en & ~en_d` |
| `p_byte_engine` | `r_kind` | 3 | `K_ADDR` | priority: `bc_go\|rst_go`→BC; `i_go\|begin_addr\|go_wait`→ADDR; `begin_mc`→MC; `begin_sb`→SB; `do_dummy\|qk_fall`→RD; `f_byte`→RD/WR |
| | `r_bit_idx` | 4 | 0 | `1` on `qk_fall`; `0` on `bc_go\|begin_byte\|byte_done\|bc_early\|bc_again\|f_pop\|f_byte\|do_dummy`; `+1` on `bit_done` |
| | `r_byte` | 8 | 0 | `pec_byte` on `f_pec` or on `f_pop` of a single command with `PEC & ~READ`; `cmd_rdata[7:0]` on `load_cmd\|f_raw`; `{r_byte[6:0], smp_now}` on `rx_shift` |
| | `r_dir_rd` | 1 | 0 | `r_byte[0]` on `begin_addr` |
| `p_cmd_attr` | `r_cmd_stop` | 1 | 0 | `1` on `do_dummy\|qk_fall`; otherwise according to the attribute table in 7.12 |
| | `r_cmd_nakok` | 1 | 0 | `NAKOK` on `load_cmd` (unchanged on `f_raw`, `f_pec`) |
| | `r_rd_nack` | 1 | 0 | `1` on `do_dummy\|qk_fall`; table in 7.12; at the last bit of a read: `\|= r_abort_pend \| ~ctrl_en` |
| `p_sda` | `r_action` | 2 | `N_WAIT` | see 7.4 |
| | `r_sda_set` | 1 | 0 | `0` on `bc_go\|begin_byte\|bit_done\|go_idle\|go_wait\|bc_again\|qk_fall\|rst_end`; `1` on `low_setsda` |
| | `r_sda_oe` | 1 | 0 | `0` on `sda_rel`; `1` on `sda_pull`; `sda_act` on `low_setsda` |
| | `r_sda_smp` | 1 | 1 | `sda_f` on `hi_rose` (sampled at the rising edge of SCL) |
| `p_flags` | `r_abort_pend` | 1 | 0 | clear on `go_idle\|pw_cmpl`; set on `abort_acc\|t_abort`. **Clear wins over set** |
| | `r_tout_pend` | 1 | 0 | 7.14 |
| | `r_dummy` | 1 | 0 | set `do_dummy\|qk_fall`; clear `go_idle\|bd_rd\|f_byte` |
| | `r_stall` | 1 | 0 | set `f_stall`; clear `go_idle\|pw_cmpl\|f_cmd\|f_raw` |
| `p_xseq` | `r_xseq`, `r_xcnt`, `r_x_*`, `r_is_pec` | 15 | 0 | 7.12 |
| | `r_quick`, `r_bc_round`, `r_smbrst`, `r_bc_ret` | 4 | 0 | 7.13, 7.15 |
| | `r_bytes`, `r_blklen`, `r_cxfer` | 48 | 0 | 7.16 |

Auxiliary strobes:
```
begin_first = st_sta                                     // first byte after a START from idle
begin_mc    = begin_byte & begin_first & hs_en & ~hs_active
begin_sb    = begin_byte & begin_first & ~(hs_en & ~hs_active) & sb_en
begin_addr  = begin_byte & ~begin_mc & ~begin_sb
load_cmd    = i_go | f_pop                               // cmd_pop = load_cmd | f_raw
rx_shift    = bit_done & ~ack_bit & kind_rd
smp_now     = scl_rose ? sda_f : r_sda_smp
low_setsda  = run & st_low & (r_action != N_WAIT) & ~r_sda_set & hd_reached
low_end     = run & st_low & (r_action != N_WAIT) &  r_sda_set & low_done
sda_rel     = bc_go | rst_go | (low_wait & hd_reached) | ph_end | go_idle | go_wait
sda_pull    = w_go | srh_end
```

**`ABORT` arrives exactly in the `pw_cmpl` cycle**. `abort_acc` and `pw_cmpl` are both 1. Because clear wins over set, `r_abort_pend` becomes 0 and does not leak into the next transfer. `abort_req` is a level and `abort_clr` has not been issued, so in the next cycle `i_abort` handles it in `C_IDLE`: flush the CMD FIFO, set `USER_ABORT`, clear the bit. The transfer that has just finished still gets its `CMPL`.

### 7.9 Controller datapath

<p align="center"><img src="figures/fig_ctrl_datapath.svg" alt="Figure 7-4 Datapath of the controller"></p>
<p align="center"><em>Figure 7-4 Datapath of the controller</em></p>

Figure 7-4 has four rows: (1) byte/bit datapath and SDA drive; (2) SDA sampling, CRX entry, command attributes; (3) FSM; (4) phase counter and equality comparison.

| Element | Role |
|---|---|
| `r_byte[7:0]` and load multiplexer | Loads `DATA` of the command (`load_cmd`, `f_raw`), loads `pec_byte` when the next byte is a transmitted PEC, or shifts in the bit just sampled (`rx_shift`, from `smp_now`). Shared by transmit and receive |
| Mux `tx_byte` | Selects the byte to transmit according to `r_kind`: `r_byte`, the Hs controller code `{00001, MCODE}`, or the START byte `0x01` |
| Bit select multiplexer, ACK multiplexer | Selects bit `7 − r_bit_idx`. In pulse 9: when transmitting, SDA is released; when receiving, `r_rd_nack` is sent |
| Mux `sda_act`, `r_sda_oe` | Decides, according to `r_action`, whether SDA is pulled or released. `r_sda_oe` changes only when the FSM allows it |
| `r_sda_smp`, `smp_now` | Samples SDA at the rising edge of `scl_f`; used for received bits, the ACK bit and arbitration |
| CRX entry | `{r_is_pec, r_rd_nack \| blk_last, r_byte[6:0], sda_f}`, 10 bits |
| `r_cmd_stop`, `r_cmd_nakok`, `r_rd_nack` | Attributes of the current command, latched when the command is taken |
| `r_cnt[17:0]`, multiplexer `cnt_lim`, `==` comparator | Each state waits for exactly one limit. The counter stops at the limit, so `cnt_hit` stays 1 until the FSM leaves the phase |

### 7.10 Outputs (layer 5)

```
cmd_pop    = load_cmd | f_raw
cmd_flush  = (g_tout & own_bus) | g_berr | abort_acc | t_abort | i_abort | i_err | w_abort | w_tout | bc_abort
           | bd_nack | blk_bad | f_err | do_arb
crx_push   = hi_rose & kind_rd & (r_bit_idx == 7) & ~r_dummy
crx_wdata  = {r_is_pec, r_rd_nack | blk_last, r_byte[6:0], sda_f}
abort_clr  = (~en & abort_req) | i_abort | ((w_abort | bc_abort) & abort_req) | ((g_tout|g_berr|pw_cmpl|do_arb) & r_abort_pend)
busclr_clr = (~en & busclr_req) | (g_tout & busclr) | bc_abort | busclr_rej | i_bc_rej | pw_bc_end
smbrst_clr = (~en & smbrst_req) | (g_tout & busclr) | bc_abort | rst_rej | i_rst_rej | pw_bc_end
cmd_lock   = r_cmd_lock                         // 7.18
own_mc     = own_bus & (r_kind == K_MC)         // to u_bus_mon (5.5)
scl_oe     = st_low | st_rst                         // SCL is pulled in every low phase
sda_oe     = r_sda_oe
hold       = st_low & (r_action == N_WAIT) & own_bus // CTRL_HOLD: waits for a command / CRX
ctrl_wait  = st_wait | st_sta | r_bc_ret             // STATUS.CTRL_WAIT: a START command waits for the bus
wait_set   = ctrl_wait | i_go                        // rises on the same edge as the read pointer of CMD
wait_drop  = w_flush | (r_bc_ret & sw_flush_cmd & ~bc_abort)     // CMD_FLUSH drops the START command without an event; 14.7
cs_en      = (hs_active & own_bus & st_high) ? (scl_f | r_bit_idx != 0)
           :  hs_active & own_bus & (st_sr_h|st_sr_b|st_p_h|st_p_w) & scl_f
```

| Event / CSTAT | Source |
|---|---|
| `ev_cmpl` | `pw_cmpl \| w_tout` |
| `ev_nack` | `bd_nack` |
| `ev_arb` / `CS_ARB_LOST` | `do_arb` |
| `ev_cmderr` / `CS_CMD_ERR` | `i_err \| f_err` |
| `ev_stall` | `f_stall` |
| `ev_bcdone` | `(g_tout & busclr) \| pw_bc_end \| bc_abort` |
| `CS_NACK_ADDR` / `CS_NACK_DATA` | `bd_nack & K_ADDR` / `bd_nack & K_WR` |
| `CS_USER_ABORT` | `abort_acc \| i_abort \| w_abort \| bc_abort` |
| `CS_SCL_TOUT` | `g_tout & own_bus \| t_abort & scl_tout` |
| `CS_BUS_ERR` | `g_berr` |
| `ev_pec_err`, `CS_PEC_ERR` | `pec_bad` |
| `CS_BLK_ERR` | `blk_bad` |
| `CS_TEXT_TOUT`, `CS_CEXT_TOUT` | `t_abort & text_tout`, `t_abort & cext_tout` |
| `CS_QUICK_ERR` | `qk_fall` |
| `CS_BC_FAIL` | `(bc_fail & ~bc_to_rst) \| (g_tout & busclr) \| bc_abort` |
| `CS_BUS_TOUT` | `w_tout` |

### 7.11 Typical flows (state sequences)

| Scenario | Sequence |
|---|---|
| Write `S A+W D0 D1 P` | IDLE →(i_go) WAITBUS →(bus_free) STA → [LOW↔HIGH]×9 (addr) → LOW(N_WAIT, fetch D0) → [LOW↔HIGH]×9 → LOW(fetch D1, STOP) → … → LOW(N_STOP) → P_H → P_W →(stop_det) IDLE |
| Read `S A+R Rd Rd(STOP)` | … addr ACK → LOW(fetch READ) → 9 bits (ctrl drives ACK in bit 9) → … last byte NACK → LOW(N_STOP) → P_H → P_W → IDLE |
| Repeated START | LOW(fetch command with START=1, `a_sr`) → LOW(N_SR) → SR_H → SR_B → LOW (new addr byte) |
| Hs-mode (`HS_EN=1`) | STA → byte `K_MC` (F/S timing) → NACK, bus_mon sets `hs_active` → `bd_to_sr` → SR_H → SR_B → ADDR byte (Hs timing) … STOP leaves Hs |
| START byte (`SB_EN=1`) | STA → byte `K_SB` (0x01) → `bd_to_sr` → SR_H → SR_B → ADDR |
| Bus clear | IDLE →(i_bc_go) LOW → 9 clocks `K_BC` (SDA released) → LOW(N_STOP) → P_H → P_W →(stop_det \| bc_end) IDLE |
| Bus clear while a START command is waiting | IDLE →(i_go) WAITBUS →(w_bc_go) LOW → 9 clocks `K_BC` → … → P_W →(`go_wait`) WAITBUS →(bus_free) STA; `BUSCLR_DONE` before the START, no `CMPL` until the transfer has finished |
| Cancel a bus clear, an SMBus reset | any state of the bus clear →(`bc_abort`) IDLE; SCL and SDA released at once, no STOP; `BUSCLR_DONE`, `BC_FAIL`, `USER_ABORT` |
| Bus not free, `BFT ≠ 0` | IDLE →(i_go) WAITBUS →(w_tout) IDLE; `BUS_TOUT`, `CMPL`, no START |
| Abort while the target is transmitting | `abort_acc` → … the last bit of the read is forced to NACK; or `f_dummy`/`bd_dummy` → read 1 dummy byte (no CRX push) + NACK + STOP |
| CMD empty in the middle of a transfer | LOW(N_WAIT) holds SCL low, `CMD_STALL` once, `CTRL_HOLD=1` until a command is available |

### 7.12 Byte sequencer

<p align="center"><img src="figures/fig_xseq_fsm.svg" alt="Figure 7-5 Byte sequencer FSM"></p>
<p align="center"><em>Figure 7-5 Byte sequencer FSM</em></p>

`CNT`/`BLK` commands generate several bytes. `r_xseq` tells the **type of the byte in progress, or of the byte about to be loaded** when the controller is in `C_LOW`/`N_WAIT`.

| `r_xseq` | Code | Byte | Source |
|---|---|---|---|
| `SQ_SGL` | 0 | Single command; also the state that waits for a command | CMD FIFO |
| `SQ_BLK` | 1 | Byte count of a block command | Command (write) / target (read) |
| `SQ_DATA` | 2 | Data byte number `N − r_xcnt + 1` | CMD FIFO, raw entry (write) / target (read) |
| `SQ_PEC` | 3 | PEC byte after the last data byte | `i2c_pec` / target |

**Loading the next byte** (only when `lw = low_wait & ~(r_abort_pend | ~ctrl_en)`):

| Strobe | Condition | Action |
|---|---|---|
| `f_cmd` | `lw & SQ_SGL & ~cmd_empty` | check `f_bad` (7.7) |
| `f_pop` | `f_cmd & ~f_bad & (START \| ~READ \| CNT \| ~crx_full)` | pop the command; load the attributes |
| `f_raw` | `lw & SQ_DATA & ~r_dir_rd & ~cmd_empty` | pop a raw entry; `r_byte ← cmd_rdata[7:0]`; `K_WR` |
| `f_rdn` | `lw & SQ_DATA & r_dir_rd & ~crx_full` | `K_RD` |
| `f_pec` | `lw & SQ_PEC & (~r_dir_rd \| ~crx_full)` | `r_dir_rd` ? `K_RD` : `K_WR` with `r_byte ← pec_byte`; `r_is_pec ← 1` |
| `f_stall` | `lw & (SQ_SGL \| SQ_DATA & ~r_dir_rd) & cmd_empty & ~r_stall` | `CMD_STALL` |

```
f_byte  = (f_pop & ~START & ~CNT) | f_raw | f_rdn | f_pec      // new byte → a_bit, r_bit_idx ← 0
cmd_pop = i_go | f_pop | f_raw
```

A software `CMD_FLUSH` does not affect `r_xseq` or `r_xcnt`. `f_pop` of a `CNT` command generates no byte: it only sets `r_xseq = SQ_DATA`. The first byte is loaded in the next cycle, still within the SCL-low phase.

<p align="center"><img src="figures/fig_uw_xseq.svg" alt="Figure 7-6 Byte loading in a block command"></p>
<p align="center"><em>Figure 7-6 Byte loading in a block command</em></p>

**Registers:**

| Flop | W | Reset | Update (priority from top to bottom) |
|---|---|---|---|
| `r_xseq` | 2 | `SQ_SGL` | `x_clr` → `SQ_SGL`; `f_pop & CNT` → `SQ_DATA`; `f_pop & BLK` → `SQ_BLK`; `xs_adv` → table below |
| `r_xcnt` | 9 | 0 | `f_pop & CNT` → `{DATA == 0, DATA}`; `f_pop & BLK & ~READ` → `{0, DATA}`; `blk_dec` → `{0, n}`; `xs_adv & SQ_DATA` → `− 1` |
| `r_x_stop`, `r_x_nack`, `r_x_pec` | 3 | 0 | `f_pop & (CNT \| BLK)` → `STOP`, `NACK \| STOP`, `PEC` |
| `r_is_pec` | 1 | 0 | `f_pop & ~START & ~CNT & ~BLK` → `PEC`; `f_pec` → 1; `f_raw \| f_rdn \| other f_pop \| do_dummy \| go_idle` → 0 |

```
x_clr  = go_idle | bd_to_stop | f_end | do_dummy | i_go
xs_adv = byte_done & ~bd_to_stop & ((r_kind == K_WR) | (r_kind == K_RD))
```

| `r_xseq` at `xs_adv` | Next `r_xseq` |
|---|---|
| `SQ_BLK` | `r_xcnt != 0` → `SQ_DATA`; `r_x_pec` → `SQ_PEC`; otherwise `SQ_SGL` |
| `SQ_DATA` | `r_xcnt != 1` → `SQ_DATA`; `r_x_pec` → `SQ_PEC`; otherwise `SQ_SGL` |
| `SQ_PEC`, `SQ_SGL` | `SQ_SGL` |

**Attributes of each byte.** `STOP` and `NACK` of a command apply only to the last byte. `r_cmd_stop` and `r_rd_nack` (7.8) are therefore loaded for each byte:

| Loaded at | `r_cmd_stop` | `r_rd_nack` |
|---|---|---|
| `i_go`, `f_pop` of a single command or START | `STOP` | `NACK \| STOP` |
| `f_pop & CNT` | kept | kept |
| `f_pop & BLK & ~READ` | `STOP & (DATA == 0) & ~PEC` | kept |
| `f_pop & BLK & READ` | 0 | 0 |
| `f_raw` | `r_x_stop & x_last` | kept |
| `f_rdn` | `r_x_stop & x_last` | `r_x_nack & x_last` |
| `f_pec` | `r_x_stop` | `r_x_nack` |
| `blk_dec` (last bit of a received byte count) | `n > BLK_MAX` → 1; `n == 0 & ~r_x_pec` → `r_x_stop`; otherwise 0 | `n > BLK_MAX` → 1; `n == 0 & ~r_x_pec` → `r_x_nack`; otherwise 0; then OR with `r_abort_pend \| ~ctrl_en` |
| `do_dummy` | 1 | 1 |

with `x_last = (r_xcnt == 1) & ~r_x_pec`.

**Byte count of a block read:**

```
n        = {r_byte[6:0], smp_now}
blk_dec  = rx_shift & (r_bit_idx == 7) & (r_xseq == SQ_BLK)
blk_bad  = blk_dec & (n > blk_max)                    // flush CMD, CSTAT.BLK_ERR; the following byte_done → STOP
r_blklen <= n on blk_dec
```

`crx_push` occurs at `hi_rose` of bit 7, earlier than `blk_dec`. The `LAST` flag of the byte count is therefore computed combinationally from `sda_f`:

```
n_now     = {r_byte[6:0], sda_f}
blk_last  = (r_xseq == SQ_BLK) & ((n_now > blk_max) | ((n_now == 0) & ~r_x_pec & r_x_nack))
crx_wdata = {r_is_pec, r_rd_nack | blk_last, r_byte[6:0], sda_f}
```

**Received PEC**: `pec_bad = bd_rd & r_is_pec & ~crc_zero` → `ev_pec_err`, `CSTAT.PEC_ERR`, load `PEC_STAT`. No flush, no change of the flow.

### 7.13 Quick Command read

| Flop | W | Reset | Update |
|---|---|---|---|
| `r_quick` | 1 | 0 | `i_go \| f_pop & START` → `QUICK` (`DATA[0] = 1` has been checked by E7); `qk_fall \| go_idle \| pw_cmpl` → 0 |

```
bd_dummy = bd_tx_end & (r_kind == K_ADDR) & r_dir_rd & ~smp_now & ~r_quick
pw_arb   = run & st_p_w & ~busclr & ~stop_det & ((~scl_f & ~no_arb) | (wd_expired & (sda_f | ~r_quick)))
qk_fall  = run & st_p_w & ~busclr & ~stop_det & scl_f & ~sda_f & wd_expired & r_quick
```

- Normal case: address ACKed → `bd_to_stop` → `C_P_H` → `C_P_W` → `stop_det` → `CMPL`.
- `qk_fall`: SDA does not go high within the watchdog limit because the target sends a 0 bit. The SCL pulse just generated is bit 7 of a read byte. The controller returns to `C_LOW` with `r_kind = K_RD`, `r_bit_idx = 1`, `r_action = N_BIT`, `r_sda_set = 0`, `r_cnt = CNT_0`, `r_rd_nack = r_cmd_stop = r_dummy = 1`; it sets `CSTAT.QUICK_ERR`. After the remaining 7 data bits and the NACK, the STOP is generated as usual. This byte does not enter CRX and is not counted in `r_bytes`, because `r_dummy = 1`.
- Term `sda_f` of `pw_arb`: SDA high when the watchdog expires without a `stop_det` means that SDA never went low, or went high while SCL was low. There is no STOP on the bus, so the controller must leave this state with `ARB_LOST`; without this term it would wait for `stop_det` forever.
- In UFm, the term `wd_expired` of `pw_arb` occurs only when the line is shorted or another device drives SDA. The result is still `ARB_LOST`.

### 7.14 STOP after a timeout

```
t_rel   = scl_tout & (~tout_stop | r_tout_pend | busclr)
g_tout  = en & (own_bus | busclr) & t_rel
t_stop  = tout_stop & own_bus & ((scl_tout & ~r_tout_pend) | text_tout | cext_tout)
t_abort = run & t_stop
```

| Actions of `t_abort` | |
|---|---|
| `cmd_flush` | as `abort_acc` |
| `r_abort_pend ← 1` | the ending is identical to an abort: a byte being read is NACKed, a byte being sent runs to its end, then STOP, `CMPL` |
| `CSTAT` | `SCL_TOUT`, `TEXT_TOUT` or `CEXT_TOUT` according to the source; `USER_ABORT` is not set |
| `r_tout_pend ← 1` | only when the source is `scl_tout`; cleared by `go_idle \| pw_cmpl` |

- The second `scl_tout` while `r_tout_pend = 1` creates `g_tout`: release the bus, no STOP, no `CMPL`.
- `text_tout` and `cext_tout` with `tout_stop = 0` go only to `INTR_STAT`, not to `CSTAT`.
- The second `scl_tout` sets `INTR_STAT.SCL_TOUT` and `CSTAT.SCL_TOUT` again if software has cleared them after the first one.
- `INTR_STAT.SCL_TOUT`, `TEXT_TOUT`, `CEXT_TOUT` come directly from the pulses of `u_bus_mon` and `u_smb`.

### 7.15 Two-round bus clear and SMBus reset

| Flop | W | Reset | Set | Clear |
|---|---|---|---|---|
| `r_bc_round` | 1 | 0 | `bc_again` | `bc_go \| go_idle \| go_wait \| pw_bc_end` |
| `r_smbrst` | 1 | 0 | `rst_go \| bc_to_rst` | `go_idle \| go_wait \| pw_bc_end` |
| `r_bc_ret` | 1 | 0 | `w_bc_go \| w_rst_go`: a START command is waiting, kept in `r_byte` | `go_idle \| go_wait \| sw_flush_cmd` |

```
i_rst_go  = run & st_idle & ~busclr_req & smbrst_req &  ctrl_en
i_rst_rej = run & st_idle &               smbrst_req & ~ctrl_en
rst_rej   = run & smbrst_req & (own_bus | (busclr & ~r_smbrst))      // the bus is owned, or a bus clear is running

bc_early  = bit_done & (r_kind == K_BC) & cfg_bc_early & ~r_bc_round & smp_now     // round 1 only; SDA has gone high: → N_STOP
bc_ok     = run & st_p_w & busclr & (stop_det | (bc_end & sda_f))
bc_miss   = run & st_p_w & busclr & ~stop_det & bc_end & ~sda_f
bc_again  = bc_miss & cfg_bc_early & ~r_bc_round & ~r_smbrst         // → C_LOW, K_BC, round 2
bc_fail   = bc_miss & ~bc_again                                      // SDA still low after the last round
bc_to_rst = bc_fail & cfg_bc_rst & ~r_smbrst                         // → C_RST
pw_bc_end = bc_ok | (bc_fail & ~bc_to_rst)                           // BUSCLR_DONE; → C_WAITBUS or C_IDLE
go_wait   = en & r_bc_ret & ~sw_flush_cmd & ~bc_abort & (pw_bc_end | (g_tout & busclr))      // → C_WAITBUS
```

**Waiting START command**. When a bus clear or an SMBus reset starts from `C_WAITBUS`, the START command has already been taken from the CMD FIFO and is in `r_byte`. No byte of the bus clear writes `r_byte`, `r_quick`, `r_cmd_stop` or `r_cmd_nakok`, so keeping the command needs only the additional flop `r_bc_ret`:

| End of the bus clear by | The controller goes to | START command and CMD FIFO |
|---|---|---|
| `pw_bc_end`, SDA has gone high or `BC_FAIL` | `C_WAITBUS` | kept; the START is generated when `w_go = 1` |
| `g_tout` (SCL stuck low) | `C_WAITBUS` | kept; keeps waiting, limited by `RECOV.BFT` |
| `bc_abort` (`ABORT` or `CTRL_EN = 0`) | `C_IDLE` | the command is dropped, the CMD FIFO is flushed |
| `CTRL.CMD_FLUSH` while the bus clear is running (`sw_flush_cmd`) | the bus clear continues and then goes to `C_IDLE` | the command is dropped, `r_bc_ret ← 0`; the CMD FIFO is flushed |

- The STOP at the end of the bus clear lets the bus monitor see a free bus, so the START goes out after exactly one tBUF. When the bus clear fails, the controller waits as it did before; the `BFT` counter starts again from the beginning (7.19).
- `r_kind` returns to `K_ADDR` at the same edge as `r_state`. Otherwise `busclr` would still be 1 in `C_WAITBUS` and `STATUS.CTRL_ACTIVE` would be wrong.

- `BC_EARLY = 0`: one round of 9 pulses. If SDA is still low after that round, `bc_fail = 1` at once, so `BC_RST` is effective for both values of `BC_EARLY`.
- **Round 2 does not end early** (`~r_bc_round` in `bc_early`). SDA = 1 in round 1 can be just a data bit of 1 from a target that is transmitting. If the next bit is 0, the target pulls SDA low again and the STOP does not occur (`bc_miss`). Nine consecutive pulses with SDA released always contain an ACK slot, whatever bit the target is at: the target reads a NACK there and releases the bus. If round 2 also stopped at the first bit of 1, it could fail exactly like round 1. Sweep over every repeated data byte and every position in which the target holds SDA low (1024 cases): without `~r_bc_round`, 72 cases report a false `BC_FAIL`, for example byte `0x0A`; with it: 0. About 100 000 random byte sequences: 7.0 % wrong against 0.
- Round 1 still needs the early end: a target that is receiving and is stuck in the ACK slot releases SDA right after the first pulse, and a full 9 pulses would take it to exactly the next ACK slot.
- `bc_fail` ends the nine pulses, but not always the command. `BC_RST = 0`: `CSTAT.BC_FAIL` and `BUSCLR_DONE` are set at once. `BC_RST = 1`: `bc_to_rst` starts the SMBus reset, and neither of the two bits is set yet, because `CS_BC_FAIL` has the term `~bc_to_rst` (7.10) and `pw_bc_end = 0`. During the SMBus reset `CTRL.BUSCLR` and `STATUS.CTRL_ACTIVE` are still 1, `STATUS.BUSCLR_ACTIVE` returns to 0 and `STATUS.SMBRST_ACTIVE` becomes 1. When the SMBus reset ends, `BUSCLR_DONE` is set, and `BC_FAIL` only if SDA is still low.
- `bc_end` uses `r_wd_fs`, the same limit as the STOP watchdog: `min1(SCL_LOW) + min1(SCL_HIGH) + min1(TSU_STO) + 1` cycles after SDA is released. The high level of SDA is seen only after 1 + t_r / T + LAT cycles. A limit of only `SCL_HIGH + 1` would be too short in Fm+: 100 MHz, t_r = 120 ns, `SCL_HIGH` = 19 needs 21 cycles but would wait only 20. Sweep over 22 806 minimum configurations (Sm, Fm, Fm+, 4–400 MHz, `SYNC_STAGES` 2 and 3): `SCL_HIGH + 1` reports a wrong `BC_FAIL` in 2779 configurations; `r_wd_fs` in none, and it is at least 2.2 times as long as needed.
- `bc_abort` (7.7) ends the whole sequence in any state: `go_idle` releases SCL and SDA, without a STOP.
- `bd_to_stop` of `K_BC` is `byte_done | bc_early`. When SDA is still low after pulse 9, the controller still tries a STOP before it goes on to round 2. In round 2 only `byte_done` remains.
- `C_RST`: `scl_oe = 1`, SDA released, `r_kind = K_BC` (therefore `busclr = 1`, F/S timing, no arbitration). `u_bus_mon` counts and returns `rstlow_done` (→ `rst_end`) → `C_LOW` with `r_action = N_STOP`, `r_sda_set = 0`, `r_cnt = CNT_0`.
- SCL held low by another device for longer than `TOUT_VAL` during a bus clear: `g_tout` ends the bus clear (`BUSCLR_DONE`) and sets `BC_FAIL`, whatever SDA is: the bus has not been released. No SMBus reset follows, even with `BC_RST = 1`. When `r_bc_ret = 1`, the controller returns to `C_WAITBUS` instead of `C_IDLE`.
- `STATUS.BUSCLR_ACTIVE = busclr & ~r_smbrst`; `STATUS.SMBRST_ACTIVE = r_smbrst`.

### 7.16 Byte counter `CXFER`

| Flop | W | Reset | Update |
|---|---|---|---|
| `r_bytes` | 16 | 0 | `i_go \| begin_addr` → 0; `+1` on `(bd_tx & (r_kind == K_WR) & (~smp_now \| ufm) \| bd_rd & ~r_dummy) & ~r_is_pec`; saturates at `0xFFFF` |
| `r_blklen` | 8 | 0 | `n` on `blk_dec` |
| `r_cxfer` | 24 | 0 | `{r_blklen, r_bytes}` on `cx_upd = en & own_bus & (go_idle \| pw_cmpl)`; 0 on SWRST |

`w_abort`, `w_tout` and `bc_abort` occur while `own_bus = 0`, so they do not change `CXFER`. `go_idle` is also 1 when `EN` goes to 0 in the middle of a transfer, while `own_bus` is still 1; the term `en` keeps `CXFER` at the value of the last completed transfer. With `SAFETY_LVL ≥ 1`, `en` is `core_en`, so the safe state does not change `CXFER` either.

### 7.17 Typical sequences of the extended commands

| Scenario | `r_xseq` byte by byte | Note |
|---|---|---|
| Block Write N = 2, PEC, STOP | `SGL`(address) `SGL`(command code) `BLK` `DATA`(2) `DATA`(1) `PEC` → STOP | 5 pops: 3 commands + 2 raw entries |
| Block Read N = 2, PEC, STOP | … `BLK`(receive N) `DATA`(2) `DATA`(1) `PEC`(NACK) → STOP | 1 pop for the whole block |
| `CNT` read of 256 bytes, STOP | `DATA`(256) … `DATA`(1, NACK) → STOP | `DATA = 0` means 256 |
| `CNT` write, the target NACKs byte 3 | `DATA` … `bd_nack` → STOP, `x_clr` | The CMD FIFO is flushed, including the remaining raw entries; `CXFER.BYTES = 2` |
| Abort in the middle of a `CNT` read | current byte NACK → `f_abort` → STOP | `x_clr` at `f_end` |

### 7.18 CMD FIFO lock after an abort

`cmd_flush` removes only the commands that are already in the FIFO. Software or a DMAC that does not yet know about the abort can still write the remaining commands of the old transfer. There can be a `START` command among them, and the controller would run a transaction that nobody requested. `r_cmd_lock` closes this gap.

| Flop | W | Reset | Update (in order of priority) |
|---|---|---|---|
| `r_cmd_lock` | 1 | 0 | `soft_rst` → 0; `cmd_flush & cfg_cmd_lock` → 1; `sw_flush_cmd` → 0; `en & ~cfg_cmd_lock` → 0; otherwise unchanged |

- `cmd_flush` is the signal in 7.10, that is, every cause of an abort, including `i_err` and `i_abort` while the controller is idle. `cmd_flush` always comes with `en = 1`, so `cfg_cmd_lock` (type X1) is used only while it is stable.
- Set wins over clear: a `CTRL.CMD_FLUSH` that arrives exactly in the cycle of the abort does not unlock, because software wrote it before it knew about the error.
- `en = 0` and clearing `CSTAT` do not unlock.
- While locked, `cmd_empty = 1`. The FSM aborts normally (STOP, `CMPL`) and stops in `C_IDLE`. A bus clear and an SMBus reset do not use the CMD FIFO, so they still run.
- `sw_flush_cmd` both clears `r_cmd_lock` and starts `r_drain` of the FIFO in the same cycle. `empty` therefore has no cycle of 0 between the two states, and an entry written while the FIFO was locked cannot escape. The same pulse cancels a START command that waits for the bus (`w_flush`, 7.7).
- `STATUS.CMD_LOCKED` is the synchronized copy of `r_cmd_lock` (14.7).

### 7.19 Limit of the wait for a free bus

The counter runs only in `C_WAITBUS`. It counts down one `TOUT_VAL` and repeats this the number of times selected by `RECOV.BFT`, so neither a multiplication nor a 28-bit counter is needed.

```
bft_on   = (cfg_bft != 2'd0)
bft_hit  = st_wait & bft_on & (r_bft_cnt == 24'd1)
w_tout   = run & bft_hit & (r_bft_n == 4'd0) & ~w_go & ~w_abort & ~w_flush & ~w_bc_go & ~w_rst_go
```

| Flop | W | Reset | Update |
|---|---|---|---|
| `r_bft_cnt` | 24 | 0 | In order of priority: (1) `w_go \| srh_end` → `{6'd0, r_wd_*}` (7.20); (2) `(i_go \| go_wait) & bft_on \| bft_hit` → `min1(tout_val)`; (3) `st_wait & bft_on \| sta_run` → `− 1` (7.20); otherwise unchanged |
| `r_bft_n` | 4 | 0 | on `(i_go \| go_wait) & bft_on`: `BFT` = 1 → 0, 2 → 3, 3 → 15; `− 1` on `bft_hit & (r_bft_n != 0)`; otherwise unchanged |

- `w_tout` occurs in cycle number `TOUT_VAL × {1, 4, 16}` of `C_WAITBUS`. If `w_go` is true in exactly that cycle, `w_go` wins and the START is generated. The term is `~w_go`, not `~bus_free`: a free bus with one line low still counts as not started. After a bus clear that started from `C_WAITBUS`, the limit counts again from the beginning.
- **`w_go` must come before `bft_hit`.** Both conditions are true in the same cycle when the bus becomes free exactly when a `TOUT_VAL` expires. The controller then enters `C_STA`, and the counter must hold the limit of the START phase. If `bft_hit` won, the counter would be loaded with `TOUT_VAL` (about 35 ms), and with SDA stuck high `sta_miss` would come only after that time instead of after `r_wd_*` cycles. `srh_end` never coincides with `bft_hit`, because `bft_hit` needs `st_wait`.
- Type B (19.4): `TIMEOUT` can be written while the IP is running, so the limit is read only in the load cycle. `RECOV` is locked while `EN = 1`.
- There is no `tout_en` or `smbus_on` term.
- `cmd_flush` locks the CMD FIFO according to `CMD_LOCK` as in every other abort (7.18), and clears `EN` of the DMA channel with `SEL = CMD`.
- `CMPL` is set so that the driver has to wait for only one event for every kind of end of a transfer that has not started; `CSTAT.BUS_TOUT` distinguishes it from a successful transfer.

### 7.20 Limit of the START phase

In `C_STA` and `C_SR_B`, `r_cnt` counts only after SDA has gone low. If SDA cannot go low (broken output, open line or short to the supply), SCL and SDA are both high: no edge appears, `scl_tout` and `sda_tout` do not run, and `abort_acc` takes effect only at the end of a byte. `r_bft_cnt` is not used in these two states, so it serves as the watchdog, with the same limit as the STOP watchdog:

```
sta_run  = (st_sta | st_sr_b) & scl_f & sda_f & (r_bft_cnt != 24'd1)
sta_miss = run & (st_sta | st_sr_b) & scl_f & sda_f & (r_bft_cnt == 24'd1)      // → do_arb: C_IDLE, ARB_LOST
load     : w_go → {6'd0, r_wd_fs} ;  srh_end → {6'd0, r_tsel_hs ? r_wd_hs : r_wd_fs}
```

- It expires after exactly `min1(SCL_LOW) + min1(SCL_HIGH) + min1(TSU_STO) + 1` cycles in which SCL and SDA are both high. A working SDA goes low after 1 + t_f / T + LAT cycles, which is much shorter.
- The counter is not reloaded within the phase, so the total waiting time is limited even if SDA flickers. SCL held low by another device is the task of `scl_tout`.
- `sta_miss` does not depend on `no_arb`: it is also needed in Hs-mode and UFm. `w_go` loads `r_wd_fs` directly, because `r_tsel_hs` can still be 1 in `C_WAITBUS` when another controller has just used Hs-mode.
- The result is `ARB_LOST`, as for the STOP watchdog: the level on the bus is not the level that the IP drives.

---

## 8. `i2c_tgt` — target engine

### 8.1 Ports

| Group | Port | Dir | W | Description |
|---|---|---|---|---|
| Ctrl | `en`, `soft_rst`, `tgt_en` | in | 1 | `core_en`, `swrst`, `CTRL.TGT_EN` |
| Bus | `scl_f, sda_f, scl_rise, scl_fall, start_det, stop_det, bus_busy, scl_tout` | in | 1 | |
| | `idle_end` | in | 1 | Bus free for `IDLE_VAL` without a STOP (5.3) |
| | `ctrl_owner` | in | 1 | The internal controller owns the bus |
| Config | `addr0/addr1`, `addr0_en/addr1_en` | in | 7/1 | `TADDR` |
| | `gc_en, nostretch, tnack, devid_en` | in | 1 | `TCFG` |
| | `devid` | in | 24 | `DEVID` |
| Address, ACK | `sl_addr[2:3]`, `sl_en[2:3]`, `tmask[0:3]` | in | 7 / 1 / 7 | `TADDR2`, `TMASK` |
| | `ta10[9:0]`, `ta10_en` | in | | `TADDR10` |
| | `aack`, `ackctl`, `quick_rd`, `ttx_aclr`, `ackcnt[7:0]`, `smbus_on` | in | | `TCFG`, `SMB_CTRL.SMBUS` |
| | `tack_wr`, `tack[15:0]` | in | | A write to `TACK` |
| | `text_tout`, `hs_active` | in | 1 | |
| | `ufm` | in | 1 | UFm (chapter 3) |
| | `scl_tout` | in | 1 | Connected to `tgt_scl_tout` (chapter 3): SCL low beyond the limit, or an SMBus reset by the controller of the IP has just held SCL long enough |
| PEC | `pec_byte`, `crc_nxt_zero`, `crc_zero`, `crc_pre` | in | | |
| | `rx_byte = r_byte`, `addr_seen = r_addr_seen`, `pec_now` | out | | |
| SMBus | 13.1 | | | |
| | `t_hddat`, `t_sudat` | in | 16 | F/S-Hs multiplexing already done at the top |
| TRX | `trx_free1`, `trx_free2` | in | 1 | ≥1 / ≥2 free entries |
| | `trx_push`, `trx_wdata[10:0]` | out | | `{PEC, TAG, data}` |
| TTX | `ttx_empty`, `ttx_rdata[9:0]` | in | | `{PEC, LAST, data}`. In this chapter `ttx_empty` always means the masked value `ttx_empty_t` (8.16) |
| | `ttx_pop`, `ttx_flush` | out | 1 | |
| Drive | `scl_oe`, `sda_oe` | out | 1 | |
| Events | `ev_tx_req, ev_taddr, ev_tstop, ev_ttx_done, ev_gc_swrst, ev_trx_ovf, ev_ttx_unf` | out | 1 | |
| | `ev_tack_req, ev_tarb, ev_quick, ev_pec_err` | out | 1 | |
| | `ev_addr_own`, `ev_addr_gc` | out | 1 | `ad_ack` of an own address (slot 0–3, 10-bit); `ad_ack` of a general call. To `u_wake` (13.6) |
| Status | `active, rw, hold` | out | 1 | |
| | `ackw`, `tack_data[7:0]` | out | | `st_ackw & ~r_ack_go`, `r_byte`; read in `TACK.HOLD`, `TACK.DATA` |
| | `txfer[15:0]` | out | 16 | `r_txfer` (8.16) |
| | `tstat` | out | 14 | `{SLOT[1:0], A10, DEVID_ACTIVE, ADDR1_HIT, GC, RW, MATCH_ADDR[6:0]}` |

### 8.2 FSM `r_state` (`tgt_state_t`, 4 bits)

| Code | State | SCL | SDA | Meaning |
|---|---|---|---|---|
| 0 | `T_IDLE` | released | released | Not taking part |
| 1 | `T_ADDR` | released | released | Receives an address byte (after S / Sr) |
| 2 | `T_RX` | released | released | Receives a data byte |
| 3 | `T_RXACK` | released | ACK | ACK clock driven by the target |
| 4 | `T_TX` | released | data | Transmits a data byte |
| 5 | `T_TXACK` | released | released | Receives the ACK/NACK of the controller |
| 6 | `T_HOLD` | **pulled** | — | Clock stretching (waiting for space in TRX / data in TTX / setup) |
| 7 | `T_WAIT` | released | released | Not addressed / has NACKed / lost arbitration: waits for S/Sr/P |
| 8 | `T_ACKW` | **pulled** | released, then ACK | 8 bits received, waiting for `TACK` |

```mermaid
stateDiagram-v2
    [*] --> T_IDLE
    T_IDLE --> T_ADDR : g_start
    T_ADDR --> T_RXACK : a_end & (ad_ack | ad_drop | a_sp | a_a10w | a_deva | a_devt)
    T_ADDR --> T_WAIT : a_end & NACK
    T_RX --> T_RXACK : r_end & (r_data | r_deva_ack | ad_ack | ad_drop | sp_rx_ack)
    T_RX --> T_ACKW : r_ackw
    T_ACKW --> T_RXACK : k_go
    T_ACKW --> T_WAIT : tk_nak | tg_tout
    T_TX --> T_WAIT : tarb
    T_HOLD --> T_WAIT : tg_tout
    T_RX --> T_WAIT : r_end & NACK
    T_RXACK --> T_HOLD : rxack_fall & (RX & hold_valid | TX & (l_hold | l_req))
    T_RXACK --> T_RX : rxack_fall & (M_RX | M_DEVA | M_A10 | M_SPRX)
    T_RXACK --> T_WAIT : rxack_fall & M_DEVW
    T_RXACK --> T_TX : rxack_fall & TX byte loaded
    T_TX --> T_TXACK : tx_last
    T_TXACK --> T_WAIT : txack_fall & NACK
    T_TXACK --> T_HOLD : txack_fall & ACK & (l_hold | l_req)
    T_TXACK --> T_TX : txack_fall & ACK & loaded
    T_HOLD --> T_RX : h_rx_go
    T_HOLD --> T_TX : h_go
    note right of T_IDLE
      From every state (by priority):
      g_rel (~en | scl_tout) -> T_IDLE
      tg_tout (only in T_HOLD, T_ACKW) -> T_WAIT
      g_stop or g_idle -> T_IDLE
      g_start (S or Sr) -> T_ADDR
    end note
```

### 8.3 Modes (`r_mode`, `tgt_mode_t`)

| Code | Mode | Meaning |
|---|---|---|
| 0 | `M_RX` | Target receiver |
| 1 | `M_TX` | Target transmitter |
| 2 | `M_DEVA` | Device ID: `0xF8` ACKed, receiving the target address byte |
| 3 | `M_DEVW` | Device ID: armed, waiting for Sr + `0xF9` |
| 4 | `M_DEVT` | Device ID: transmitting the 3 `DEVID` bytes |
| 5 | `M_A10` | Header `11110xx0` ACKed, receiving the second address byte |
| 6 | `M_SPTX` | Transmitting the ARA or Get UDID response |
| 7 | `M_SPRX` | Receiving an ARP command |

`mode_nxt`: `g_start`→RX; `a_devt`→DEVT; `a_deva`→DEVA; `r_deva_ack`→DEVW; `ad_ack`, `ad_drop`, `a_a10w`, `a_sp` → table in 8.11.

`g_start` never coincides with another strobe of the list, because those strobes need `run = 1` (8.5). Every address byte is therefore decoded with `r_mode = M_RX`, however the previous transaction ended: a second byte that does not match, a STOP or an Sr within the 10-bit header, a NACK, or a timeout. State that must survive an Sr is in separate flops: `r_a10_sel` is the only part of the 10-bit decoding that is kept (its clear condition is in 8.11). The flops of the whole transaction are also kept: `r_devid_armed`, `r_addr_seen`, `r_addressed`, `r_pec_res` (8.6), and state `A_SEL` of the ARP block (13.5).

### 8.4 Decode

```
rx_addr      = r_byte[7:1]
rsvd_addr    = rx_addr[6:3] == 4'b0000 | rx_addr[6:3] == 4'b1111
slot[3:0], hit_slot, hit_ara, hit_arpw, hit_arpr, hit_a10w, hit_a10r                       // 8.11
hit_gc       = r_cfg_gc_en    & r_byte == 8'h00
hit_devid_wr = r_cfg_devid_en & r_byte == 8'hF8
hit_devid_rd = r_cfg_devid_en & r_devid_armed & r_byte == 8'hF9
devid_byte   = MUX(r_devid_idx: 0→devid[23:16], 1→[15:8], 2→[7:0])
addr_entry   = {r_pec_res, r_is_sr, 1'b1, ad_byte}  // TAG 01 START / 11 RSTART; ad_byte: 8.11; r_pec_res: 8.9
data_entry   = {r_pok, 2'b00, r_byte}             // bit 10: this byte is a correct PEC
held_entry   = r_first_data ? addr_entry : {r_hold_pec, 2'b00, r_byte}   // addr_entry is rebuilt with r_hold_a10
low_cnt      = scl_fall ? 1 : r_cnt
hd_hit       = ~scl_f & ~r_hd_ok & (low_cnt == min1(t_hddat))
hd_ok        = ~scl_f & (r_hd_ok | hd_hit)                  // SDA may change
tx_setup     = st_hold & r_tx_loaded & (r_sda_oe == r_want) // the TX bit is on SDA, count TSU_DAT
su_run       = tx_setup | (st_ackw & r_ack_go & r_sda_oe)   // counting tSU;DAT
su_hit       = su_run & (r_cnt == min1(t_sudat))
byte_end     = scl_fall & (r_bit_cnt == 8)
```

- `t_hddat` and `t_sudat` are selected by `r_tsel` (1 bit, reset 0): it follows `hs_active` while SCL is high and is stable while SCL is low. Every count of the target lies within an SCL-low phase, so the limit does not change during a count.
- `t_act = ~(st_idle | st_wait) | r_sda_oe`: the target still has something to do in the current SCL-low phase. `r_cnt`, `r_hd_ok` and `r_tsel` change only when `t_act | g_start` (15.2). The term `r_sda_oe` is needed for the Device ID flow: the target goes from `T_RXACK` to `T_WAIT` while it is still pulling SDA for the ACK bit, and SDA may be released only after `THD_DAT`.
- `r_hd_ok` keeps the result "`THD_DAT` reached" until the end of the SCL-low phase. This flop is needed because `r_cnt` is then reused to count `TSU_DAT`.

### 8.5 Decisions

Priority: `EN`, `SCL_TOUT` > `TEXT_TOUT` > `STOP`, `START` > free bus > bit events.

```
g_rel   = ~en | scl_tout
tg_tout = ~g_rel & text_tout & ~ctrl_owner & (st_hold | st_ackw)      // 8.15
g_stop  = ~g_rel & ~tg_tout & stop_det
g_start = ~g_rel & ~tg_tout & ~stop_det & start_det
g_idle  = ~g_rel & ~tg_tout & idle_end      // the external controller has gone, without a STOP
run     = ~(g_rel | tg_tout | g_stop | g_start | g_idle)      // release_bus = ~run
new_txn = g_start & ~bus_busy               // START from idle (not an Sr)
shift_en = run & scl_rise & (st_addr | st_rx | st_tx | st_txack)
```

| Group | Strobe | Condition | Meaning |
|---|---|---|---|
| T_ADDR | `a_end` | `run & st_addr & byte_end` | Address byte done |
| | `a_blocked` | `~r_cfg_en \| ctrl_owner` | No response |
| | `a_devt` | `a_end & ~blocked & hit_devid_rd` | Device ID read → ACK |
| | `a_deva` | `a_end & ~blocked & ~devid_rd & hit_devid_wr` | Device ID write → ACK |
| | `ad_ack`, `ad_drop`, `ad_ovf`, `a_sp`, `a_a10w` | 8.11 | Address match |
| | `a_nak` | `a_end & ~(a_devt \| a_deva \| ad_ack \| ad_drop \| a_sp \| a_a10w)`, or `r_end & M_A10` with no match | NACK, `T_WAIT` |
| | `act_clr` | `(a_end \| r_end & mode_a10) & ~ad_ack` | `active←0`: this address byte does not address the target of the IP |
| T_RX | `r_end` | `run & st_rx & byte_end` | |
| | `r_deva_ack` | `r_end & M_DEVA & hit_slot` | ACK, → `M_DEVW` |
| | `r_data`, `r_ovf`, `r_pbad`, `r_lnak`, `r_ackw` | 8.12 | |
| | `sp_rx` | `r_end & M_SPRX` | ACK on `sp_rx_ack`, otherwise `T_WAIT` |
| T_ACKW | `tk_ack`, `tk_nak`, `k_go` | 8.13 | |
| ACK/TX | `rxack_fall` | `run & st_rxack & scl_fall` | End of the ACK clock |
| | `tx_fall` / `tx_last` | `run & st_tx & scl_fall` / `& r_bit_cnt==8` | |
| | `txack_fall` | `run & st_txack & scl_fall` | |
| | `tx_more` | `txack_fall & ~r_byte[0]` | The controller ACKs → continue transmitting |
| Load TX | `do_load`, `l_devt`, `l_sp`, `l_ff`, `l_hold`, `l_ttx`, `l_unf`, `l_req` | 8.14 | A new TX byte is needed |
| T_HOLD | `h_push` | `run & st_hold & r_hold_valid & trx_free2` | Push the held entry |
| | `h_rx_go` | `run & st_hold & ~hold_valid & M_RX & (r_sda_oe==r_want)` | Release SCL → T_RX |
| | `h_tx` | `run & st_hold & ~hold_valid & ~M_RX` | |
| | `h_load` | `h_tx & ~r_tx_loaded & ~ttx_empty` | Pop TTX while stretching |
| | `h_req` | `h_tx & ~r_tx_loaded & ttx_empty & ~r_tx_req_sent & ~r_qk_first` | `TX_REQ` (once) |
| | `h_ff` | `h_tx & ~r_tx_loaded & ttx_empty & r_qk_first` | Load `0xFF` |
| | `h_go` | `h_tx & su_hit` | Setup reached → release SCL → T_TX |

### 8.6 Registers

| Group | Flop | W | Reset | Next-state |
|---|---|---|---|---|
| `p_state` | `r_state` | 4 | `T_IDLE` | see 8.2 |
| `p_cnt` | `r_cnt` | 16 | 0 | Only when `t_act`: `2` on `scl_fall`; `1` on `tsu_start`; `+1` when `~scl_f & ~(su_run ? su_hit : hd_ok)`; otherwise unchanged (stops at the limit) |
| | `r_hd_ok`, `r_tsel` | 1, 1 | 0 | `hd_ok` when `t_act \| g_start`; `hs_active` when `g_start \| (scl_f & t_act)` |
| `p_byte_engine` | `r_bit_cnt` | 4 | 0 | `0` on `g_start\|do_load\|h_rx_go\|h_go\|rxack_fall&(RX&~hold\|DEVA\|A10\|SPRX)`; `+1` on `shift_en & ~st_txack` |
| | `r_byte` | 8 | 0 | `{r_byte[6:0], sda_f}` on `shift_en`; `tx_val` (8.14) on `h_load\|l_ttx`; `devid_byte` on `l_devt`; `sp_tx_byte` on `l_sp`; `0xFF` on `l_unf\|l_ff\|h_ff` |
| `p_mode` | `r_mode` | 3 | `M_RX` | `M_RX` on `g_start`; otherwise 8.3, 8.11 |
| | `r_devid_idx` | 2 | 0 | `0` on `a_devt`; `+1` (wraps 2→0) on `l_devt` |
| `p_sda` | `r_want` | 1 | 0 | wanted SDA value (1 = pull); see 8.7 |
| | `r_sda_oe` | 1 | 0 | `0` on `release_bus`; `want_nxt` on `hd_ok`; otherwise unchanged |
| `p_stretch` | `r_hold_valid` | 1 | 0 | set `(ad_ack\|r_data) & ~trx_free2`; clear `release_bus\|h_push\|tg_tout` |
| | `r_tx_loaded` | 1 | 0 | set `h_load\|h_ff`; clear `release_bus\|h_go\|do_load\|tg_tout` |
| | `r_tx_req_sent` | 1 | 0 | set `h_req\|l_req`; clear `release_bus\|(do_load&~l_req)` |
| `p_txn` | `r_is_sr` | 1 | 0 | at `g_start`: `bus_busy & r_addr_seen` |
| | `r_addr_seen` | 1 | 0 | at `a_end`: byte ≠ `0x01` and ≠ `0000_1xxx`; clear on `txn_clr` |
| | `r_addressed` | 1 | 0 | set `ad_ack`; clear `txn_clr` |
| | `r_active` | 1 | 0 | set `ad_ack`; clear `txn_clr\|act_clr` |
| | `r_devid_armed` | 1 | 0 | set `r_deva_ack`; clear `txn_clr\|(a_end & ~hit_devid_rd)` |
| | `r_first_data` | 1 | 0 | set `ad_ack`; clear `r_data` |
| | `r_pec_res` | 1 | 0 | `txn_clr` → 0; `pkt_end` → `smbus_on & crc_zero & ~r_frm_ovf` (8.9) |
| | `r_frm_ovf` | 1 | 0 | `txn_clr` → 0; `trx_lost` → 1; `txn_clr` has priority (8.9) |
| `p_ext` | `r_a10_sel, r_hold_a10, r_drop, r_ackcnt, r_pec_exp, r_last, r_nak_rest, r_ack_go, r_tx_last, r_qk_first, r_ff, r_qk_cand` | 19 | 0 | 8.11–8.15 |
| | `r_hold_pec` | 1 | 0 | loads `r_pok` on `r_data`: PEC bit of the waiting entry |
| `p_cfg` (latched at every S/Sr) | `r_cfg_en, r_cfg_addr0[6:0], r_cfg_addr0_en, r_cfg_addr1[6:0], r_cfg_addr1_en, r_cfg_gc_en, r_cfg_devid_en`; `r_cfg_ackctl, r_cfg_ackcnt[7:0]` | 28 | 0 | ← CSR configuration on `g_start` |
| `p_tstat` | `r_match_addr[6:0], r_rw, r_gc, r_addr1_hit`; `r_a10, r_slot[1:0]` | 13 | 0 | cleared on `soft_rst`; updated on `ad_ack`. `r_match_addr ← ad_byte[7:1]`; `r_rw ← ad_byte[0]`; `r_gc ← hit_gc & ~mode_a10`; `r_addr1_hit ← hit_slot & ~mode_a10 & (slot_no == 1)` |

`txn_clr = g_rel | g_stop | g_idle | new_txn`. The flops of `TTX_ACLR` and `TXFER` are in 8.16. `nostretch`, `tnack`, `aack`, `quick_rd`, `ttx_aclr` and `devid` are **not** latched: a new value takes effect at once, even in the middle of a transaction.

### 8.7 SDA drive (`r_want` → `r_sda_oe`)

Priority of `want_nxt`:

| Condition | `want_nxt` |
|---|---|
| `release_bus \| ufm` | 0 |
| `a_devt \| a_deva \| ad_ack \| ad_drop \| a_sp \| a_a10w \| r_deva_ack \| r_data \| tk_ack \| sp_rx & sp_rx_ack` | 1 (ACK) |
| `tarb \| tg_tout \| tk_nak` | 0 |
| `tx_fall & ~tx_last` | `~r_byte[7]` (next bit; `r_byte` has already been shifted at the rising edge) |
| `h_load \| l_ttx` | `~tx_val[7]` |
| `l_devt`, `l_sp` | `~devid_byte[7]`, `~sp_tx_byte[7]` |
| `rxack_fall & ~do_load`, `tx_last`, `txack_fall & ~tx_more`, `l_hold`, `l_unf`, `l_req`, `l_ff`, `h_ff` | 0 |

`tsu_start` is the cycle in which SDA takes the value to be sent; `r_cnt` loads 1 at that edge to count `TSU_DAT`:

```
tsu_start = run & ~su_run & ( st_hold & (h_load | h_ff | r_tx_loaded) & (sda_oe_nxt == want_nxt)
                            | st_ackw & ~r_sda_oe & sda_oe_nxt )
```

Term `h_ff`: when `QUICK_RD` loads `0xFF` in `T_HOLD`, `r_cnt` must also return to 1. Without this term, `r_cnt` would keep the value of the `THD_DAT` count; if that value had already passed `TSU_DAT`, the `==` comparison would wait until the 16-bit counter wraps around.

`r_sda_oe` takes `want_nxt` only when `hd_ok` (SCL has been low for `THD_DAT`) → this guarantees the hold time.

**UFm.** `want_nxt = 0` always holds, so `r_sda_oe = 0` and every "ACK" strobe in the tables above only means "match" or "accept". No state that pulls SCL can be reached: `T_HOLD` and `T_ACKW` need `~nostretch`, `T_TX` and `T_TXACK` need a read address (A72). The remaining flow is `T_ADDR` → `T_RXACK` → `T_RX` → `T_RXACK` … and `T_WAIT`.
Note: the same shift register `r_byte` is used for both RX (shift in `sda_f`) and TX (bit 7 to SDA, shift in the bus value at the rising edge — in `T_TXACK` the ACK bit is shifted into `r_byte[0]`).

### 8.8 Target datapath

<p align="center"><img src="figures/fig_tgt_datapath.svg" alt="Figure 8-1 Datapath of the target"></p>
<p align="center"><em>Figure 8-1 Datapath of the target</em></p>

- `r_byte` is the shift register shared by receive and transmit. Load sources when transmitting: `tx_val` (`ttx_rdata[7:0]` or `pec_byte`, 8.14), `devid_byte`, `sp_tx_byte` (ARA, ARP), or `0xFF`. `want_nxt` takes bit 7 of exactly the value being loaded.
- `want_nxt` is the `sda_oe` value that the target wants for the next bit. `r_sda_oe` takes it only when `hd_ok = 1`, so the data hold time is always met.
- The address comparison block consists of four slots with masks, the 10-bit address, general call, Device ID, `0x0C` and `0x61`. The address configuration is latched at the START.
- The multiplexer `trx_wdata` creates the 11-bit entry `{PEC, TAG, DATA}`: address, data, held entry, or end entry (8.9).

### 8.9 Outputs

```
stop_entry = g_stop & r_addressed
tout_entry = en & scl_tout & r_addressed              // the bus is released because of SCL_TOUT
idle_entry = g_idle & r_addressed                     // bus free through IDLE_VAL, without a STOP
end_entry  = stop_entry | tout_entry | idle_entry     // the three terms exclude each other
pkt_end    = r_active & ~st_addr & (g_stop | (g_start & ~new_txn))            // end of a packet sent to the IP
pec_res_n  = pkt_end ? (smbus_on & crc_zero & ~r_frm_ovf) : r_pec_res
trx_lost   = ad_ovf | ad_drop | r_ovf | ((tg_tout | en & scl_tout) & r_hold_valid)     // a byte sent to the target is lost
frm_ovf_n  = r_frm_ovf | trx_lost
end_wdata  = {stop_entry & pec_res_n & ~frm_ovf_n, TAG_STOP, frm_ovf_n, 5'b0, idle_entry, tout_entry}
trx_push   = (end_entry & trx_free1) | ((ad_ack | r_data) & trx_free2) | h_push
trx_wdata  = end_entry ? end_wdata : ad_ack ? addr_entry : r_data ? data_entry : held_entry
ttx_flush  = (tarb & mode_tx & ~r_ff) | (tg_tout & mode_tx) | aclr_flush                    // aclr_flush: 8.16; ASYNC_CLK = 0: also | rq_done
ttx_pop    = h_load | l_ttx
scl_oe     = st_hold | st_ackw
sda_oe     = r_sda_oe
hold       = st_hold | st_ackw                       // STATUS.TGT_HOLD
active     = r_active                                // STATUS.TGT_ACTIVE, i2c_dma_ch, i2c_sf_buschk
rw         = r_rw                                    // direction of the transaction, also part of tstat
tstat      = {r_slot, r_a10, r_devid_armed, r_addr1_hit, r_gc, r_rw, r_match_addr}
```

| Event | Source |
|---|---|
| `ev_tx_req` | `h_req \| l_req` |
| `ev_taddr` | `ad_ack` |
| `ev_tstop` | `stop_entry \| idle_entry` |
| `ev_ttx_done` | `txack_fall & ~tx_more & M_TX & ~r_drop` (the NACK of the controller ends the transmission) |
| `ev_gc_swrst` | `r_data & r_gc & r_first_data & r_byte == 0x06` |
| `ev_trx_ovf` | `(end_entry & ~trx_free1) \| trx_lost` |
| `ev_ttx_unf` | `l_unf`, or the `0xFF` byte of `QUICK_RD` has been read completely (8.14) |
| `ev_tack_req`, `ev_tarb`, `ev_quick`, `ev_pec_err` | `r_ackw`; 8.15; 8.15; `r_pbad` |

**End entry**. Every frame that has written an address entry has exactly one end entry, unless software disables the IP, performs a soft reset or flushes TRX in the middle:

| The frame ends because of | `DATA[1:0]` | Written when | `TSTOP` |
|---|---|---|---|
| STOP | `2'b00` | immediately | yes |
| `scl_tout` | `2'b01` | at once, in the same cycle as `SCL_TOUT`, or as `rstlow_done` of an SMBus reset by the IP itself | no |
| Bus free through `IDLE_VAL`, no STOP | `2'b10` | at once, in the same cycle as `idle_end` | yes |

- Entry `0x02` is written as soon as `bus_busy` returns to 0, without waiting for the next START: if the external controller never came back, software and the DMA channel would wait forever, and `TGT_ACTIVE` would be stuck at 1. In return, a controller that keeps SCL high for longer than `IDLE_VAL` within a transaction is treated as gone. `IDLE_VAL` must be longer than the longest SCL-high phase on the bus.
- After `g_idle`, the target is in `T_IDLE` and ignores every SCL edge until the next START, so the rest of a transaction that was cut is not ACKed.
- While the target pulls SCL or SDA the bus is not free, so `g_idle` occurs only when the target drives no line and there is no held entry.
- **SMBus reset by the controller of the IP**: the target of the IP can itself be the device that holds SDA low, when an external controller has left in the middle of a read byte. `rstlow_done` returns it to `T_IDLE` and releases SDA before `u_ctrl` generates the STOP, so the STOP can appear on the bus.
- `r_addressed` becomes 0 at the next clock edge (through `txn_clr`), so the entry is not written twice. With `RECOV.TOUT_STOP = 1`, the second `scl_tout` does not create another entry.
- There is always space: every other entry is written only when `trx_free2 = 1`. The term `end_entry & ~trx_free1` of `ev_trx_ovf` never occurs and is kept as a safety net.
- A held entry (`r_hold_valid`) is dropped on `scl_tout`, as on `tg_tout`; the event `TRX_OVF` reports this.
- All three types have `wmark = 1`, so a DMA channel with `PFC = 1` ends exactly one frame in every case.

**A frame that has lost a byte: `DATA[7]`**. The event `TRX_OVF` is common to the whole FIFO: when TRX holds several frames, it does not tell which frame lacks a byte. The end entry therefore carries `frm_ovf_n` in bit 7, and `DATA` has the additional values `0x80`, `0x81`, `0x82`.

- The rule is the same in every mode: bit 7 is 1 if, and only if, `trx_lost` occurred in this very transaction. In UFm the causes are `ad_ovf` and `r_ovf`; in the bidirectional modes there are also `ad_drop` and a held entry dropped by a timeout. A byte NACKed on purpose by software (`TNACK`, `TACK`, `LAST`, wrong PEC) is not a lost byte.
- `r_frm_ovf` has the scope of the transaction, like `r_addressed`: it is kept across an Sr, because each transaction has only one end entry.
- `trx_lost` does not need `r_addressed`. If an address is dropped (`ad_ovf`) and another address is then accepted after an Sr in the same transaction, the frame also carries bit 7 = 1.
- `frm_ovf_n` is used instead of `r_frm_ovf` because `scl_tout` drops the held entry and writes the end entry in the same cycle. `DATA` is then `0x81`.
- When `TEXT_TOUT` drops the held entry, the frame ends later, at the STOP, with `DATA = 0x80`.
- A transaction with no address entry in TRX (`r_addressed = 0`) has no end entry. The whole frame is lost, and only `TRX_OVF` reports it.
- **The PEC bit must be 0 when a byte is lost.** `r_crc` is computed on the bus, not on the bytes that entered the FIFO. A packet with a correct PEC still gives `crc_zero = 1` when TRX lacks a byte; without the gate, software would execute a command with missing data. `~r_frm_ovf` in `pec_res_n` also gates the PEC bit of an entry with `TAG = 11`.

**PEC result of each packet**. `crc_zero` is meaningful only at the end of a packet. In a Group Command, `r_crc` continues through the packets sent to other devices, so the value at the STOP belongs to the last packet on the bus, not to the packet sent to the IP.

- `r_active` is 1 from the time the IP is addressed until another address byte ends that is not the address of this target: the address of another device, ARA, ARP, Device ID, a 10-bit header, or an address dropped for lack of space (`ad_drop`) (`act_clr`, 8.5). `pkt_end` therefore occurs only at the Sr or STOP right after the packet of the IP. The term `~st_addr` excludes the case of an Sr followed by a STOP with no address byte in between.
- The PEC bit of an entry with `TAG = 11` is `r_pec_res`: the result of the previous packet sent to the IP in the same transaction, 0 if there is none or if the transaction has already lost a byte. With `TAG = 01`, `r_pec_res` is always 0 because `new_txn` has cleared it.
- An end entry whose `DATA` is not 0 has a PEC bit of 0.

### 8.10 Device ID flow

```
S → 0xF8 (a_deva, ACK, M_DEVA) → T_RX: byte {addr, x} (r_deva_ack if it matches a slot, ACK, M_DEVW, armed)
  → T_WAIT → Sr → 0xF9 (a_devt, ACK, M_DEVT) → T_TX: DEVID[23:16], [15:8], [7:0], repeated … until NACK
```

### 8.11 Extended address decode

```
sp61      = arp_on & (rx_addr == 7'h61)
sp0c      = ara_on & (rx_addr == 7'h0C)
slot[n]   = sl_en[n] & (((rx_addr ^ sl_addr[n]) & ~tmask[n]) == 0) & ~rsvd_addr & ~sp61 & ~sp0c & ~(ufm & r_byte[0])     // n = 0..3
hit_slot  = |slot ;  slot_no = lowest index n with slot[n] = 1
hit_ara   = sp0c &  r_byte[0] & ara_rdy
hit_arpw  = sp61 & ~r_byte[0]
hit_arpr  = sp61 &  r_byte[0] & arp_rd_rdy
a10_hdr   = ta10_en & (r_byte[7:3] == 5'b11110) & (r_byte[2:1] == ta10[9:8])
hit_a10w  = a10_hdr & ~r_byte[0]
hit_a10r  = a10_hdr &  r_byte[0] & r_a10_sel & ~ufm
```

- Slots 0 and 1 use the copies latched at the START (`r_cfg_*`). Slots 2 and 3, the masks, the 10-bit address, `arp_on` and `ara_on` are static configuration and are used directly.
- The `hit_*` signals exclude each other: `0xF8`, `0xF9`, `0xF0`–`0xF7` are in the `rsvd_addr` range, so they never match a slot.
- `r_deva_ack` uses `hit_slot` (all four slots).
- UFm has no read direction: with the term `ufm & r_byte[0]` no read address matches, and the target goes to `T_WAIT`. `hit_ara`, `hit_arp*`, `hit_devid_*` are already 0 because of the masks of chapter 3; the general call is a write address, so it still matches.
- In UFm `nostretch = 1`, so `room = trx_free2`. If TRX has no space, an address byte gives `ad_ovf` and a data byte `r_ovf`: the byte is lost, `TRX_OVF`, `T_WAIT`, and the end entry of the frame carries `DATA[7] = 1` (8.9). The last free entry is reserved for the end entry, as in every mode.

**Address acceptance.** The three sources share one path and create the strobes `ad_*`:

```
a_free   = a_end & ~a_blocked & ~hit_devid_rd & ~hit_devid_wr
ad_hit   = a_free & (hit_gc | hit_slot | hit_a10r)  |  r_end & mode_a10 & (r_byte == ta10[7:0])
room     = trx_free2 | ~nostretch
ad_ack   = ad_hit &  room                    // ACK, write the address entry, TADDR, TSTAT
ad_drop  = ad_hit & ~room &  aack            // ACK, r_drop ← 1, TRX_OVF
ad_ovf   = ad_hit & ~room & ~aack            // NACK, TRX_OVF
a_sp     = a_free & (hit_ara | hit_arpw | hit_arpr)      // ACK, no entry, no event
a_a10w   = a_free & hit_a10w                 // ACK, wait for the second address byte
```

| Result | `r_mode` |
|---|---|
| `ad_ack`, `ad_drop` | `ad_byte[0]` → `M_TX`; otherwise `M_RX` |
| `a_a10w` | `M_A10` |
| `hit_arpw` | `M_SPRX` |
| `hit_ara`, `hit_arpr` | `M_SPTX` |
| `g_start` | `M_RX` |

| Flop | W | Reset | Set | Clear |
|---|---|---|---|---|
| `r_a10_sel` | 1 | 0 | `(ad_ack \| ad_drop) & mode_a10` | `txn_clr \| (a_end & ~hit_a10r)` |
| `r_hold_a10` | 1 | 0 | loads `mode_a10` on `ad_ack` | — |
| `r_drop` | 1 | 0 | `ad_drop` | `release_bus` |
| `r_slot`, `r_a10` (TSTAT) | 2 + 1 | 0 | loaded on `ad_ack`: `(hit_slot & ~mode_a10) ? slot_no : 0`; `mode_a10 \| hit_a10r` | `soft_rst` |

Address entry: `{r_pec_res, r_is_sr, 1, ad_byte}` (8.4) with `ad_byte = mode_a10 ? {5'b11110, ta10[9:8], 1'b0} : r_byte`. If the entry has to wait (no space in TRX), `held_entry` uses `r_hold_a10` to rebuild `ad_byte`, because `r_byte` is then the second byte.

**The second byte of a 10-bit address is not a 7-bit address byte**. When `mode_a10 = 1`, `r_byte` is `ta10[7:0]`, which can be any value. Every place that needs the address or the R/W bit must use `ad_byte`, and `hit_gc` and `hit_slot` must be ANDed with `~mode_a10`. Otherwise:

| 10-bit address | Wrong use | Consequence |
|---|---|---|
| `0x2A5` (last bit is 1) | `r_byte[0]` as the R/W bit | The write is treated as a read: TTX is flushed, `TXFER` becomes 0, `TSTAT.RW = 1` |
| `0x200` (low byte is `0x00`) | `hit_gc` | `TSTAT.GC = 1`; a first data byte of `0x06` creates a false `GC_SWRST` |
| low byte equal to `{ADDR1, x}` | `hit_slot` | `TSTAT.SLOT` and `ADDR1_HIT` are wrong |

**The opposite must hold as well: `mode_a10` must not still be 1 when a new address byte is received.** When another 10-bit device with the same `A9 A8` is on the bus, the target of the IP ACKs the header and then NACKs the second byte. If `r_mode` stayed at `M_A10`, `ad_byte` of the next frame would be the old 10-bit header instead of the byte just received:

| Next frame | Consequence if `r_mode` does not return to `M_RX` at the START |
|---|---|
| Read of a 7-bit address | The read is treated as a write: the target enters `T_RX` and pulls SDA for its ACKs while the controller waits for data |
| Write to a 7-bit address | Wrong address entry in TRX and wrong `TSTAT.MATCH_ADDR` |
| General call, then `0x06` | `TSTAT.GC` and `GC_SWRST` are lost |

### 8.12 Decision for a received data byte

Everything is evaluated at `r_rx = r_end & mode_rx`:

```
nk    = tnack | r_drop | r_nak_rest
ctl   = r_cfg_ackctl & ~hs_active & ~nostretch
free  = ~ctl | (r_ackcnt != 0)               // may be ACKed automatically
```

| Strobe | Condition (plus `r_rx & ~nk`) | Action |
|---|---|---|
| `r_data` | `free & room`, or `r_pok` | ACK; write the entry |
| `r_ovf` | `free & ~room` | NACK, `T_WAIT`, `TRX_OVF` |
| `r_pok` | `~free & r_pec_exp & crc_nxt_zero` | is a case of `r_data`; the entry has bit `PEC = 1`; `r_nak_rest ← 1` |
| `r_pbad` | `~free & r_pec_exp & ~crc_nxt_zero` | NACK, `T_WAIT`, `PEC_ERR`, load `PEC_STAT` |
| `r_lnak` | `~free & ~r_pec_exp & r_last` | NACK, `T_WAIT` |
| `r_ackw` | `~free & ~r_pec_exp & ~r_last` | `T_ACKW`, `TACK_REQ` |

`r_rx & nk` → NACK, `T_WAIT`, no event.

| Flop | W | Reset | Update |
|---|---|---|---|
| `r_ackcnt` | 8 | 0 | `ad_ack` → `r_cfg_ackcnt`; `tk_ack` → `tack.CNT`; `r_data & (r_ackcnt != 0)` → `− 1` |
| `r_pec_exp` | 1 | 0 | `tk_ack` → `tack.PEC & smbus_on`; `ad_ack \| release_bus \| r_pok` → 0 |
| `r_last` | 1 | 0 | `tk_ack` → `tack.LAST`; `ad_ack \| release_bus` → 0 |
| `r_nak_rest` | 1 | 0 | `r_pok` → 1; `ad_ack \| release_bus` → 0 |
| `r_cfg_ackctl`, `r_cfg_ackcnt` | 1 + 8 | 0 | loaded on `g_start` |

`pec_now = st_rx & mode_rx & r_pec_exp & (r_ackcnt == 0)`, sent to `i2c_pec` to latch `r_crc_pre`.

### 8.13 `T_ACKW`: waiting for the ACK decision

<p align="center"><img src="figures/fig_uw_ackw.svg" alt="Figure 8-2 Details of T_ACKW"></p>
<p align="center"><em>Figure 8-2 Details of T_ACKW</em></p>

| Strobe | Condition | Action |
|---|---|---|
| `tk_nak` | `run & st_ackw & ~r_ack_go & tack_wr & tack.NACK` | → `T_WAIT`; SCL, SDA released |
| `tk_ack` | `run & st_ackw & ~r_ack_go & tack_wr & ~tack.NACK` | `r_ack_go ← 1`; `r_want ← 1`; writes the entry like `r_data` (or `r_hold_valid ← 1` when TRX has no space: the ACK bit is still sent, and SCL is held after pulse 9); loads `r_ackcnt`, `r_pec_exp`, `r_last` |
| `k_go` | `run & st_ackw & r_ack_go & su_hit` | → `T_RXACK`; release SCL |

- `scl_oe = st_hold | st_ackw`. `r_ack_go` (reset 0) is cleared by `release_bus | k_go`.
- `r_cnt` loads 1 at the same clock edge at which `r_sda_oe` goes from 0 to 1 in `T_ACKW` (the same `tsu_start` mechanism as in `T_HOLD`).
- `ackw = st_ackw & ~r_ack_go` is the source of `TACK.HOLD` (with `ASYNC_CLK = 1` through `r_tack_hold`, 14.7); `TACK.DATA = r_byte`. `r_byte` does not change in `T_ACKW`.
- In all other equations of 8.5–8.9 (`r_first_data`, `ev_gc_swrst`, `trx_push`, `r_hold_valid`), `r_data` means `r_data | tk_ack`.

**Late `TACK`.** The condition `run & st_ackw & ~r_ack_go` is examined in the very `clk_i` cycle in which the pulse `tack_wr` appears, not when software reads or writes on the APB:

| State in the cycle with `tack_wr` | Result |
|---|---|
| No byte is held: a timeout has occurred, waiting for S/Sr/P, receiving a byte, idle | The write is dropped. No flop of the target changes, no event, no `PSLVERR` |
| Same cycle as `tg_tout` or `scl_tout` | The timeout has priority (`run = 0`); the write is dropped |
| `r_ack_go = 1`: the held byte already has a decision | The write is dropped |
| Same cycle as `r_ackw` (the byte has just been received) | The write is dropped, because `st_ackw` becomes 1 one cycle later |
| A byte is held and has no decision yet, even a byte of a new frame | The write is accepted and applied to the byte that is held **now** |

- The write is not stored for a later hold. `tk_ack` and `tk_nak` are the only sources that take the value of `TACK` into `r_ackcnt`, `r_pec_exp`, `r_last` and `r_state`.
- Hardware does not know which byte the write was meant for. The last row of the table is the only case in which a late decision takes effect; software avoids it by checking `HOLD` and the timeout flags again right before the write.
- After a timeout, the next hold needs at least one address byte and one data byte on the bus, that is 18 SCL cycles.

### 8.14 Loading the transmit byte

`do_load = (rxack_fall & (mode_tx | mode_devt | mode_sptx)) | tx_more`. The branches exclude each other:

| Strobe | Condition (plus `do_load`) | Byte | Event |
|---|---|---|---|
| `l_devt` | `mode_devt` | `devid_byte` | |
| `l_sp` | `mode_sptx` | `sp_tx_byte` | |
| `l_ff` | `mode_tx & (r_drop \| r_tx_last)`, or `mode_tx & ~r_hold_valid & ttx_empty & r_qk_first` | `0xFF`, `r_ff ← 1` | |
| `l_hold` | `mode_tx & ~r_drop & ~r_tx_last & r_hold_valid` | — (→ `T_HOLD`) | |
| `l_ttx` | `mode_tx`, none of the rows above, `~ttx_empty` | `tx_val` | |
| `l_unf` | as above, `ttx_empty & nostretch` | `0xFF` | `TTX_UNF` |
| `l_req` | as above, `ttx_empty & ~nostretch` | — (→ `T_HOLD`) | `TX_REQ` |

In `T_HOLD` there is also `h_ff = h_tx & ~r_tx_loaded & ttx_empty & r_qk_first`: it loads `0xFF` like `h_load` but without a pop; `h_req` is blocked while `r_qk_first = 1`.

```
tx_pec = ttx_rdata[9] & smbus_on                     // TTXDATA.PEC; bit 8 is LAST
tx_val = tx_pec ? pec_byte : ttx_rdata[7:0]          // for r_byte and want_nxt (~tx_val[7])
```

| Flop | W | Reset | Update |
|---|---|---|---|
| `r_tx_last` | 1 | 0 | `h_load \| l_ttx` → `ttx_rdata[8] \| tx_pec`; `ad_ack \| release_bus` → 0 |
| `r_qk_first` | 1 | 0 | `ad_ack` → `quick_rd & r_byte[0] & ~mode_a10 & ~r_is_sr`; `h_load \| l_ttx \| tx_last \| release_bus` → 0 |
| `r_ff` | 1 | 0 | `l_ff \| h_ff` → 1; other `do_load`, `h_load`, `release_bus` → 0 |

`ev_ttx_unf = l_unf | (tx_last & r_ff & r_qk_first)`. `ev_ttx_done = txack_fall & ~tx_more & mode_tx & ~r_drop`.

### 8.15 Arbitration, timeout and Quick Command

```
tarb    = run & st_tx & ~r_sda_oe & ~hs_active                                // → T_WAIT
        & ( ~r_qk_cand & scl_rise & ~sda_f                                    // the bits after the first one
          |  r_qk_cand & scl_fall & ~r_byte[0] )                              // first bit after a 7-bit address: decided at the falling edge
tg_tout = ~g_rel & text_tout & ~ctrl_owner & (st_hold | st_ackw)      // → T_WAIT, release SCL, SDA
```

| | `tarb` | `tg_tout` |
|---|---|---|
| Event | `TARB_LOST` when `(mode_tx \| mode_devt) & ~r_ff` | `TEXT_TOUT` (from `u_smb`); `TRX_OVF` if `r_hold_valid = 1`, because the waiting entry is dropped; the end entry of the frame carries `DATA[7] = 1` (8.9) |
| `ttx_flush` | when `mode_tx & ~r_ff` | when `mode_tx` |
| Report to `u_smb` | `sp_lost` when `mode_sptx` | — |
| Flags | `r_want`, `r_hold_valid`, `r_tx_loaded`, `r_ack_go` become 0 | as on the left |

Row `ttx_flush` does not depend on `ttx_aclr`. A receiving target (`T_ACKW`, or `T_HOLD` waiting for room in TRX) has `mode_tx = 0`, so `tg_tout` keeps the data loaded in advance in TTX. The Device ID (`mode_devt`) sets `TARB_LOST` but does not flush TTX. ARA and ARP (`mode_sptx`) do neither.

`r_addressed` does not change, so the end entry is still written when the transaction ends. `tg_tout` comes before STOP and START (priority in 8.5); these two events cannot fall in the same cycle, because the target is holding SCL low. `tg_tout` makes `run = 0`, so no bit event of `T_HOLD` or `T_ACKW` (`h_push`, `h_go`, `tk_ack`) is processed in the same cycle.

**First bit after a read address.** In this bit, SDA low at the rising edge of SCL has two meanings: another target sends a 0, or the controller creates the STOP of a Quick Command read. Only the next edge can tell them apart: SDA rising while SCL is still high is a STOP, SCL falling is a data bit. While `r_qk_cand = 1`, `tarb` is therefore postponed to `scl_fall` and uses the bit sampled in `r_byte[0]`. The target drives no line between these two edges, and in the `scl_fall` cycle the `tarb` row of 8.7 comes before `tx_fall`, so the next bit is never driven after a loss. The result of the arbitration is the same as with a decision at the rising edge, only one SCL-high phase later.

**Event `QUICK`:**

| Flop | W | Reset | Set | Clear |
|---|---|---|---|---|
| `r_qk_cand` | 1 | 0 | `ad_ack & hit_slot & ~mode_a10` | `(st_rx \| st_tx) & scl_fall \| release_bus` |

`ev_quick = r_qk_cand & (g_stop | (g_start & ~new_txn))`. The flag is still 1 while there has been no falling edge of SCL for the first data bit. `hit_slot` excludes the 10-bit address and the general call: `S 0x00 A P` is not a Quick Command, it only creates the address entry, the end entry and `TSTOP`.

If TTX is not empty when a Quick Command read is received, the first byte has already been popped and is lost; software flushes the TTX FIFO when it sees `QUICK`.

If that first byte has MSB = 0, the target pulls SDA low in the first bit and the controller cannot create the STOP; the target hardware cannot avoid this, because at that time it cannot tell a Quick Command from a byte read. Software leaves a byte in TTX in advance only if that address does not receive Quick Command reads, or if the byte has MSB = 1.

### 8.16 Automatic TTX flush and counter `TXFER`

When the external controller reads fewer bytes than were loaded, the rest stays in TTX. If software does not flush it in time, the next read sends old data. With `TTX_ACLR = 1` hardware does this.

```
tx_ph_set  = ad_ack & ad_byte[0]                         // read address of the target itself; not Device ID, ARA, ARP
tx_ph_end  = r_tx_ph & ( (txack_fall & ~tx_more) | tarb | tg_tout | g_stop | g_start | g_idle | g_rel )
aclr_flush = ttx_aclr & tx_ph_end                                // drop the remaining bytes when a transmission ends
hide_set   = ttx_aclr & tx_ph_set & ~nostretch & ~(quick_rd & ~r_is_sr & ~mode_a10)
ttx_empty_t = ttx_empty | r_ttx_hide                             // the value used by all equations of chapter 8
tx_cnt_inc = r_tx_ph & txack_fall & mode_tx & r_tx_dat
tx_bytes_n = tx_cnt_inc & ~&r_tx_bytes ? r_tx_bytes + 1 : r_tx_bytes
```

| Flop | W | Reset | Update |
|---|---|---|---|
| `r_tx_ph` | 1 | 0 | `tx_ph_end` → 0; `tx_ph_set` → 1 |
| `r_ttx_hide` | 1 | 0 | `tx_ph_end` → 0; `hide_set` → 1; `rq_done` → 0 |
| `r_rq_wait` | 1 | 0 | `tx_ph_end \| tx_ph_set` → 0; `ev_tx_req & r_ttx_hide` → 1; `launch` → 0. Only with `ASYNC_CLK = 1` |
| `r_rq_fly` | 1 | 0 | `tx_ph_end \| tx_ph_set` → 0; `launch & r_rq_wait` → 1; `rq_done` → 0. Only with `ASYNC_CLK = 1` |
| `r_tx_dat` | 1 | 0 | `h_load \| l_ttx` → `~tx_pec`; any other `do_load`, `h_ff`, `release_bus` → 0. 1 means: the byte being sent comes from TTX and is not the PEC |
| `r_tx_bytes` | 16 | 0 | `tx_ph_set \| soft_rst` → 0; otherwise `tx_bytes_n` |
| `r_txfer` | 16 | 0 | `soft_rst` → 0; `tx_ph_end` → `tx_bytes_n` |

**The rule that hiding TTX guarantees.** The first byte sent after a read address must have been written **after** `INTR_STAT.TX_REQ` of that same read was set. Flushing TTX when the address is received is not enough: about one SCL cycle passes from that moment until the first byte is loaded, and with two clocks the write pointer seen by the target is late as well. TTX is therefore **hidden** from the ACK of the address until the `TX_REQ` mark has been fixed on the software side:

| Step | Domain | Action |
|---|---|---|
| 1 | I | `hide_set`: the target sees an empty TTX, whatever is inside. It always enters `T_HOLD` and issues `ev_tx_req` |
| 2 | I | `launch` of the transfer that carries `TX_REQ` (14.3): `r_rq_fly = 1` |
| 3 | P | `ev_take`: `INTR_STAT.TX_REQ ← 1`, and at the same edge `r_ttx_snap ← wbin_nxt` of TTX: the write pointer, including a write in this very cycle |
| 4 | I | `rq_done = r_rq_fly & idle_hs`: `r_drain_to ← r_ttx_snap`, `r_drain ← 1`, `r_ttx_hide ← 0` |
| 5 | I | All bytes before the mark are dropped. The byte written after the mark becomes the head of the FIFO; the target loads it and releases SCL after `TSU_DAT` |

- `ASYNC_CLK = 0`: steps 2–4 reduce to `rq_done = ev_tx_req & r_ttx_hide` and the `flush` command of `i2c_sync_fifo` in that cycle. `flush` wins over `push`, so a byte written in exactly this cycle is dropped as well.
- `r_ttx_snap` is captured at **every** `ev_take`, without looking at whether the payload has `TX_REQ`: a transfer with a parity error (20.5) therefore leaves no old mark behind.
- `r_rq_fly` is a term of `drain_busy` (14.2): a `TTX_FLUSH` command from software is applied only after step 4. `r_drain_to` therefore never moves behind the read pointer, whatever the order in which the two handshakes arrive.
- The cost is one event handshake, a few cycles of each clock, while SCL is being held. Software loads its data in the `TX_REQ` interrupt, which is much slower.
- Random two-clock model (`SYNC_STAGES` 2 and 3, ratios 1:20 to 20:1, synchronizers with jitter, random late writes from software), 90 000 reads per variant: with only a flush at the address, 122 201 of 159 404 bytes violate this rule; with `r_wbin` captured instead of `wbin_nxt`, 6813; the scheme above, 0. With `TTX_FLUSH` commands from software at random times, 32 400 reads: 0 violations, 0 hangs.
- The hiding is skipped when `NOSTRETCH = 1`, or for a 7-bit address after a START when `QUICK_RD = 1`. In these two modes the data must be loaded before the address, so the rule does not apply.
- While `r_drain = 1` (at most `TFIFO_DEPTH` cycles of `clk_i`), TTX looks empty. The target stretches SCL and sets `TX_REQ` as for an empty TTX.
- `g_start` is part of `tx_ph_end`, but `tx_ph_set` occurs only at the end of an address byte, so the two signals never fall in the same cycle.
- `r_txfer` takes `tx_bytes_n`, not `r_tx_bytes`: the last, NACKed byte is counted in the `tx_ph_end` cycle itself.
- `TXFER` counts neither the PEC nor any `0xFF` byte inserted by the hardware: `l_ff`, `h_ff` and `l_unf`. `~r_ff` is not used to exclude these bytes: `r_ff` is set only on `l_ff` and `h_ff`, so a byte sent while TTX is empty with `NOSTRETCH = 1` (`l_unf`, event `TTX_UNF`) would be counted, and software would move its pointer past the real number of bytes. The meaning of `r_ff` in 8.14 and 8.15 does not change.
- `r_txfer` and `r_tx_bytes` also run when `TTX_ACLR = 0`.
- `tx_ph_end` also sets `r_ev_any` of `i2c_evt_sync` (14.3). The new value therefore reaches `TXFER` even when the transmission is cut by an Sr that comes with no event.

---

## 9. `i2c_dma_ch` — DMA channel

`DMA_CH` selects the number of instances (0, 1 or 2); each instance has its own ports, registers and FIFO multiplexer (chapter 3). The text below describes one instance.

Each channel consists of **two independent 4-phase handshakes**:

| Handshake | Request side | Signal | Arm DMA-350 equivalent |
|---|---|---|---|
| **Request** | IP | `req_o`/`req_type_o` → ; ← `ack_i`/`ack_type_i` | trigger input (`trig_in_<TI>_*`) |
| **End** | DMAC | `end_req_i` → ; ← `end_ack_o` | trigger output (`trig_out_<TO>_*`) |

### 9.1 Ports

| Port | Dir | W | Description |
|---|---|---|---|
| `en` | in | 1 | `DMA_CTRL.EN` |
| `pfc` | in | 1 | Peripheral flow control (top gate: `dma_pfc_cfg & dma_sel[0]`, RX only) |
| `end_en` | in | 1 | `DMA_CTRL.END_EN`: an end event completes the channel (when `en = 1`) |
| `clr` | in | 1 | Pulse of the SW command `DMA_CTRL.CLR`: withdraws the pending request |
| `blk` | in | 6 | Block size (0 = no BLOCK), already limited at the top to the depth of the selected FIFO (3) |
| `avail` | in | 6 | RX: number of entries; TX: number of free entries |
| `sel_trx` | in | 1 | `SEL = TRX` (used only in 9.4) |
| `tgt_hold` | in | 1 | The target is holding SCL: `clk_p` copy of `STATUS.TGT_HOLD` (used only in 9.4) |
| `lpos` | in | 6 | 1-based position of the first LAST entry (0 = none) |
| `req_o`, `req_type_o[1:0]` | out | | `00` SINGLE, `01` LAST_SINGLE, `10` BLOCK, `11` LAST_BLOCK |
| `ack_i`, `ack_type_i[1:0]` | in | | `00` OKAY, `01` DENY, `10` LAST_OKAY, `11` reserved (= OKAY) |
| `end_req_i` | in | 1 | The DMAC reports the end of the DMA operation (4-phase level or 1-cycle pulse) |
| `end_ack_o` | out | 1 | = `end_req_i` delayed by 1 cycle (flop `r_end_ack`) |
| `done` | out | 1 | Pulse: the channel is complete (through `ack_type` or through an end event) |
| `deny` | out | 1 | Pulse: the request was answered with DENY |
| `end_ev` | out | 1 | Pulse: end event from the DMAC (whatever `en`/`end_en` are) |
| `state` | out | 2 | `r_state` |

### 9.2 Internal block diagram

<p align="center"><img src="figures/fig_dma_channel.svg" alt="Figure 9-1 Microarchitecture of a DMA channel"></p>
<p align="center"><em>Figure 9-1 Microarchitecture of a DMA channel</em></p>

(a) selection of `avail` and `lpos` according to `SEL`, located at the top; (b) `want`, `want_type` (9.4); (c) handshake FSM (9.3); (d) `done`, `deny`, `end_ev`; equations in 9.5 and 9.6. `dma_busy = (r_state != D_IDLE)`.

### 9.3 Request handshake FSM

| Code | State | `req_o` | Behavior |
|---|---|---|---|
| `00` | `D_IDLE` | 0 | `ack_i = 1` (late ack of a withdrawn request) → `D_ACK`, `ack_type` is **not** processed; otherwise `issue` → `D_REQ` |
| `01` | `D_REQ` | 1 (`req_o = r_state[0]`) | `ack_i = 1` → `D_ACK`, process `ack_type` (`ack_seen`); otherwise `clr = 1` → `D_ACK` (request withdrawal, nothing is processed) |
| `10` | `D_ACK` | 0 | Wait for `ack_i = 0` → `D_IDLE` |

```mermaid
stateDiagram-v2
    [*] --> D_IDLE
    D_IDLE --> D_ACK : ack_i (late ack, ack_type ignored)
    D_IDLE --> D_REQ : issue = ~ack_i & en & want & ~blocked / latch r_req_type
    D_REQ --> D_ACK : ack_i (ack_seen → done/deny)
    D_REQ --> D_ACK : clr & ~ack_i (SW withdraws the request)
    D_ACK --> D_IDLE : ~ack_i
```

Priority: in `D_IDLE`, `ack_i` wins over `issue`; in `D_REQ`, `ack_i` wins over `clr` (same cycle → the handshake
completes normally and `ack_type` is processed). `clr` in `D_IDLE`/`D_ACK` has no effect.
The IP does **not** withdraw a request by itself (EN = 0, flush, SWRST and an end event do not affect `r_state`);
only `clr` and `PRESETn` take the channel out of `D_REQ` before an `ack`.

### 9.4 Selection of the request type (`p_want`, combinational)

| Priority | Condition | `want_type` |
|---|---|---|
| 1 | `pfc & lpos != 0` | `lpos==1` → LAST_SINGLE; `blk_en & lpos==blk` → LAST_BLOCK; `blk_en & lpos>blk` → BLOCK; else SINGLE |
| 2 | `blk_en & avail >= blk` | BLOCK |
| 3 | `avail != 0 & ~(pfc & blk_en)` | SINGLE |
| 4 | `pfc & blk_en & sel_trx & avail != 0 & (tgt_hold \| avail == TFIFO_DEPTH − 1)` | SINGLE |
| — | other | no request |

**Why row 4 is needed.** With `pfc = 1`, a remainder smaller than one block is transferred only when there is a mark, that is, when the frame ends. If the target holds SCL during that time, the frame never ends. There are two cases:

| Case | Why it blocks | Term that solves it |
|---|---|---|
| Write-then-read: `S A+W index Sr A+R` | TRX has 3 entries, `blk = 4`. The target holds SCL and waits for TTX. Software needs `index` to load TTX, but `index` is still in TRX | `tgt_hold` |
| `blk = TFIFO_DEPTH` | TRX holds at most `TFIFO_DEPTH − 1` entries before there is a mark, so a block is never available | `avail == TFIFO_DEPTH − 1` |

- Term `tgt_hold`: whenever the target holds SCL, the channel transfers all remaining entries one by one. The target receives no more bytes while it holds, so the number of entries only decreases.
- `tgt_hold` is a synchronized level. Arriving a few cycles late only delays the transfer of the remainder; staying high for a few cycles after the target has released SCL only makes a few entries go as SINGLE instead of within a block. Neither loses data.
- The DMAC must accept SINGLE at any time when `PFC = 1`. If it answers DENY, `blocked` stops the channel until `avail` changes, and the target holds SCL until a timeout.

TRX always reserves one place for the end entry, so before there is a mark it holds at most `TFIFO_DEPTH − 1` entries. The term `avail == TFIFO_DEPTH − 1` is kept separately although the target also holds SCL when TRX is full: it does not depend on the synchronization delay of `tgt_hold`, and it also issues a request before the target holds SCL. With `blk ≤ TFIFO_DEPTH − 1`, row 2 is always true before this term.

With `pfc = 0`, row 3 already issues SINGLE. If the DMAC answers DENY to every SINGLE, `blk` must be ≤ `TFIFO_DEPTH − 1`; this is a software rule.

### 9.5 End handshake

```
end_ack_o = r_end_ack            // r_end_ack <= end_req_i  (reset by PRESETn only, not by SWRST)
end_ev    = end_req_i & ~r_end_ack
```

- The IP always acknowledges at once (1 cycle of delay), independent of `en`, `SEL`, the FIFO and the state of the request handshake
  → the DMAC never hangs waiting for `end_ack`.
- Each sample of `end_req_i = 1` while `end_ack_o = 0` is **one** event. With a pulse source, each pulse is
  one event (two pulses must be separated by ≥ 1 cycle of `end_req_i = 0`).
- `end_ev` always sets `DMA_STAT.END`; only with `end_en & en` does it create `done` (it completes the channel like `LAST_OKAY`).
- The end event does **not** affect the request FSM: a pending request stays (SW handles it with DENY/`CLR`).

### 9.6 Flops

| Flop | W | Reset | Logic |
|---|---|---|---|
| `r_state` | 2 | `D_IDLE` | FSM 9.3 |
| `r_req_type` | 2 | SINGLE | `want_type` on `issue` |
| `r_deny_avail` | 6 | 0 | `ack_seen`: DENY ? `avail` : 0; in IDLE & (`!en` \| `!blocked`) → 0 |
| `r_end_ack` | 1 | 0 | `end_req_i` |

```
blocked  = (avail == r_deny_avail)            // after DENY: no new request until avail changes
issue    = (r_state == D_IDLE) & ~ack_i & en & want & ~blocked
ack_seen = (r_state == D_REQ) & ack_i
ack_done = ack_seen & ack_type_i != DENY & (r_req_type[0] | ack_type_i == LAST_OKAY)
deny     = ack_seen & ack_type_i == DENY
done     = ack_done | (end_ev & end_en & en)
```
`done` → `i2c_regs` clears `DMA_CTRL.EN`, sets `DMA_STAT.DONE` and `INTR_STAT.DMA_DONE` (channel 1: `DMA1_CTRL.EN`, `DMA1_STAT.DONE`, the same `DMA_DONE` bit).
`deny` → `DMA_STAT.DENY`. `end_ev` → `DMA_STAT.END`.

---

## 10. `i2c_regs` — APB slave + CSR + interrupt

<p align="center"><img src="figures/fig_apb_uarch_r3.svg" alt="Figure 10-1 APB block and CSRs"></p>
<p align="center"><em>Figure 10-1 APB block and CSRs</em></p>

### 10.1 APB decode

```
word_addr    = PADDR[11:2]
apb_access   = PSEL & PENABLE & PREADY     // side effects occur exactly once, in the last cycle of the access phase
apb_write    = apb_access &  PWRITE & ~cdc_err     // cdc_err: below; a rejected write has no effect at all
apb_read     = apb_access & ~PWRITE
wdata_masked = PWDATA & byte-mask(PSTRB)
wr_hit[63:0] = one-hot(word_addr[5:0]) when apb_write & word_addr[9:6]==0
PRDATA       = MUX(word_addr) when PSEL & ~PWRITE, otherwise 0   (combinational)
PSLVERR      = apb_access & (~addr_mapped | fifo_err | cdc_err)      // cdc_err: below; constant 0 when ASYNC_CLK = 0
fifo_err     = (wr CMD & cmd_full) | (wr TTXDATA & ttx_full) | (rd CRXDATA & crx_empty) | (rd TRXDATA & trx_empty)
```

With `SAFETY_LVL ≥ 1`, the four equations `apb_write`, `apb_read`, `PSLVERR` and `PRDATA` have the additional terms in 20.2 and 20.3, and `wr_hit` is 128 bits wide.

**Waiting (`apb_wait`)**, only when `ASYNC_CLK = 1`; constant 0 when `ASYNC_CLK = 0`:

```
wr_ponly  = address in {INTR_STAT, INTR_EN, INTR_TEST, FIFO_CTRL, CSTAT, ARP_STAT, SMB_APIN, DMA_*, DMA1_*, SF_KEY, SF_FSTAT, SF_IEN, SF_CECNT}
wr_need_i = PWRITE & ~sel_clkmon & (srst_busy | ((cfg_busy | x_stall) & ~wr_ponly))     // the write must wait for the I2C part
apb_wait  = wr_need_i & ~x_stall                                            // a read never waits
cdc_err   = wr_need_i & x_stall                                             // x_stall: 14.6, read in CLKMON.STALL
```

- `cdc_err = 1`: the write is dropped completely. The term `~cdc_err` is part of `apb_write`, so `wr_hit`, `cmd_push`, `ttx_push`, every CSR enable and `cfg_acc` are 0; the read-back copy in `clk_p` does not change. The term creates no combinational loop: `cdc_err` depends only on `PWRITE`, the address and the flops behind `cfg_busy`, `srst_busy` and `x_stall`. A read never waits for `cfg_busy`, so software can always read `CLKMON` and `STATUS` when `I2C_CLK` is dead.
- The term `x_stall` in `wr_need_i` is needed when the background check reports a lost clock while no handshake is running (`cfg_busy = 0`). Without it, the next write would still be accepted although `CLKMON.STALL = 1`, and would then hang at the boundary.
- **Reading a FIFO while it is draining or during a soft reset.** `crx_empty` and `trx_empty` on the APB side already include `r_drain` and `srst_busy`. A read during that time returns `PSLVERR = 1`, `PRDATA = 0`, sets `FIFO_ERR`, and does not pop. When `srst_busy = 1`, the `FIFO_ERR` just set is cleared by the soft reset itself.
- `r_drain` of CRX and TRX lasts at most `DEPTH` of that FIFO, in `clk_p` cycles. `PREADY` is not held during that time: every read has a fixed duration and no read path can hang the bus.

Write lock: a static register accepts a write only when the read-back copy of `CTRL.EN` is 0. Because every write after the write to `CTRL` waits for `cfg_busy = 0`, the I2C part has already seen `EN = 0` when a static register changes.

FIFO access: `cmd_push = wr_cmd & ~cmd_full` (`wr_cmd` needs at least 1 PSTRB); `ttx_push` is similar;
`crx_pop = rd_crx & ~crx_empty`; `trx_pop` is similar. `fifo_err` also sets `INTR_STAT.FIFO_ERR`.

### 10.2 Register map

This table gives the offset, access type, fields, reset value and class of every CSR. Rules:

- An RW field has one flop `r_<register>_<field>`; it is written by the byte lanes of `PSTRB`.
- Column **Class**: X1–X7 are the crossing types given at the start of chapter 14; `P` is a register that belongs only to `clk_p`. With `ASYNC_CLK = 0`, the class is meaningful only for the write lock.
- Reset lists the fields that are not 0.

| Offset | Name | Access | Field | Reset ≠ 0 | Class |
|---|---|---|---|---|---|
| 0x000 | `CTRL` | RW/W1SC | `[0]EN` `[1]CTRL_EN` `[2]TGT_EN` `[3]HS_EN` `[4]STARTBYTE_EN` `[8]CMD_FLUSH` `[9]CRX_FLUSH` `[10]TTX_FLUSH` `[11]TRX_FLUSH` `[16]ABORT` `[17]BUSCLR` `[18]SMBRST` `[31]SWRST` | 0 | X2 |
| 0x004 | `STATUS` | RO | `[0]BUS_BUSY` `[1]CTRL_ACTIVE` `[2]CTRL_HOLD` `[3]TGT_ACTIVE` `[4]TGT_RW` `[5]TGT_HOLD` `[6]HS_ACTIVE` `[7]BUSCLR_ACTIVE` `[8]CMD_FULL` `[9]CMD_EMPTY` `[10]CRX_FULL` `[11]CRX_EMPTY` `[12]TTX_FULL` `[13]TTX_EMPTY` `[14]TRX_FULL` `[15]TRX_EMPTY` `[17]SMBRST_ACTIVE` `[18]CFG_BUSY` `[19]CMD_LOCKED` `[20]CTRL_WAIT` | — | level, X4; bit 18 P |
| 0x008 | `INTR_STAT` | RO/W1C | 32 bits, see 10.4 | 0 | P; set through X3 |
| 0x00C | `INTR_EN` | RW | 32 bits, see 10.4 | 0 | P |
| 0x010 | `INTR_TEST` | WO | 32 bits, see 10.4 | — | P |
| 0x014 | `FIFO_CTRL` | RW | `[5:0]CMD_THR` `[13:8]CRX_THR` `[21:16]TTX_THR` `[29:24]TRX_THR` | 0 | P |
| 0x018 | `FIFO_STAT` | RO | `[5:0]CMD_LVL` `[13:8]CRX_LVL` `[21:16]TTX_LVL` `[29:24]TRX_LVL` | 0 | P |
| 0x01C | `CMD` | WO | `[7:0]DATA` `[8]START` `[9]STOP` `[10]READ` `[11]NACK` `[12]NAKOK` `[13]PEC` `[14]CNT` `[15]BLK` `[16]QUICK` | — | FIFO |
| 0x020 | `CRXDATA` | RO | `[7:0]DATA` `[8]LAST` `[9]PEC` | — | FIFO |
| 0x024 | `TTXDATA` | WO | `[7:0]DATA` `[8]LAST` `[9]PEC` | — | FIFO |
| 0x028 | `TRXDATA` | RO | `[7:0]DATA` `[9:8]TAG` `[10]PEC` | — | FIFO |
| 0x02C | `TADDR` | RW | `[6:0]ADDR0` `[7]ADDR0_EN` `[14:8]ADDR1` `[15]ADDR1_EN` | 0 | X2 |
| 0x030 | `TCFG` | RW | `[0]GC_EN` `[1]NOSTRETCH` `[2]TNACK` `[3]DEVID_EN` `[4]AACK` `[5]ACKCTL` `[6]QUICK_RD` `[7]TTX_ACLR` `[15:8]ACKCNT` | 0 | X2 |
| 0x034 | `HSCFG` | RW | `[2:0]MCODE` | MCODE=0b001 | X2 |
| 0x038 | `CSTAT` | W1C | `[0]NACK_ADDR` `[1]NACK_DATA` `[2]ARB_LOST` `[3]USER_ABORT` `[4]CMD_ERR` `[5]SCL_TOUT` `[6]BUS_ERR` `[7]PEC_ERR` `[8]BLK_ERR` `[9]TEXT_TOUT` `[10]CEXT_TOUT` `[11]QUICK_ERR` `[12]BC_FAIL` `[13]BUS_TOUT` | 0 | P; set through X3 |
| 0x03C | `TSTAT` | RO | `[6:0]MATCH_ADDR` `[7]RW` `[8]GC` `[9]ADDR1_HIT` `[10]DEVID_ACTIVE` `[11]A10` `[13:12]SLOT` | 0 | X3; bit 10 X4 |
| 0x040 | `TIM_SCL` | RW | `[15:0]SCL_LOW` `[31:16]SCL_HIGH` | SCL_LOW=500, SCL_HIGH=490 | X1, locked by EN |
| 0x044 | `TIM_STA` | RW | `[15:0]THD_STA` `[31:16]TSU_STA` | THD_STA=400, TSU_STA=470 | X1, locked by EN |
| 0x048 | `TIM_STO` | RW | `[15:0]TSU_STO` `[31:16]TBUF` | TSU_STO=400, TBUF=470 | X1, locked by EN |
| 0x04C | `TIM_DAT` | RW | `[15:0]THD_DAT` `[31:16]TSU_DAT` | THD_DAT=30, TSU_DAT=125 | X1, locked by EN |
| 0x050 | `HS_TIM_SCL` | RW | `[15:0]SCL_LOW` `[31:16]SCL_HIGH` | SCL_LOW=17, SCL_HIGH=5 | X1, locked by EN |
| 0x054 | `HS_TIM_STA` | RW | `[15:0]THD_STA` `[31:16]TSU_STA` | THD_STA=16, TSU_STA=16 | X1, locked by EN |
| 0x058 | `HS_TIM_STO` | RW | `[15:0]TSU_STO` | TSU_STO=16 | X1, locked by EN |
| 0x05C | `HS_TIM_DAT` | RW | `[15:0]THD_DAT` `[31:16]TSU_DAT` | THD_DAT=1, TSU_DAT=9 | X1, locked by EN |
| 0x060 | `FILTER` | RW | `[7:0]SPKLEN_FS` `[15:8]SPKLEN_HS` | SPKLEN_FS=5, SPKLEN_HS=1 | X2 |
| 0x064 | `TIMEOUT` | RW | `[23:0]TOUT_VAL` `[31]TOUT_EN` | TOUT_VAL=0x3567E0 | X2 |
| 0x068 | `BUSIDLE` | RW | `[15:0]IDLE_VAL` | IDLE_VAL=5500 | X1, locked by EN |
| 0x06C | `DEVID` | RW | `[2:0]REV` `[11:3]PART` `[23:12]MANUF` | REV=`DEVID_RST[2:0]`, PART=`DEVID_RST[11:3]`, MANUF=`DEVID_RST[23:12]` | X2 |
| 0x070 | `BUSMON` | RO/RW | `[0]SCL_F` `[1]SDA_F` `[2]SCL_OE` `[3]SDA_OE` `[8]OVRD_EN` `[9]SCL_OVRD` `[10]SDA_OVRD` | SCL_F=1, SDA_F=1, SCL_OVRD=1, SDA_OVRD=1 | [3:0] level X4; [10:8] X4 |
| 0x074 | `DMA_CTRL` | RW/WO | `[0]EN` `[1]PFC` `[2]END_EN` `[3]CLR` `[5:4]SEL` | 0 | P |
| 0x078 | `DMA_BLK` | RW | `[5:0]BLK` | 0 | P |
| 0x07C | `DMA_STAT` | RO/W1C | `[0]REQ` `[1]BUSY` `[8]DONE` `[16]DENY` `[24]END` | 0 | P |
| 0x080 | `TADDR2` | RW | `[6:0]ADDR2` `[7]ADDR2_EN` `[14:8]ADDR3` `[15]ADDR3_EN` | 0 | X1, locked by EN |
| 0x084 | `TMASK` | RW | `[6:0]MASK0` `[14:8]MASK1` `[22:16]MASK2` `[30:24]MASK3` | 0 | X1, locked by EN |
| 0x088 | `TADDR10` | RW | `[9:0]ADDR` `[15]EN` | 0 | X1, locked by EN |
| 0x08C | `TACK` | WO/RO | `[0]NACK` `[1]PEC` `[2]LAST` `[15:8]CNT` `[23:16]DATA` `[31]HOLD` | 0 | X2 |
| 0x090 | `SMB_CTRL` | RW | `[0]SMBUS` `[1]TEXT_EN` `[2]CEXT_EN` `[4]ARA_EN` `[5]ARA_PEC` `[6]ZONE_PEC` `[7]ALERT_OE` `[23:16]BLK_MAX` | BLK_MAX=0xFF | X1, locked by EN |
| 0x094 | `SMB_ALERT` | RW | `[0]REQ` | 0 | X2 |
| 0x098 | `SMB_TLOW` | RW | `[15:0]TEXT` `[31:16]CEXT` | TEXT=0x249F, CEXT=0x0DBB | X1, locked by EN |
| 0x09C | `RECOV` | RW | `[0]TOUT_STOP` `[1]BC_EARLY` `[2]BC_RST` `[3]CMD_LOCK` `[4]SDA_TOUT_EN` `[6:5]BFT` `[31:16]RSTLOW` | RSTLOW=0x36EF | X1, locked by EN |
| 0x0A0 | `PEC_STAT` | RO | `[7:0]CALC` `[15:8]RECV` `[16]SRC` | 0 | X3 |
| 0x0A4 | `ARP_CTRL` | RW | `[1:0]MODE` `[2]PTA` `[3]DEF_EN` `[14:8]DEF_ADDR` | 0 | X1, locked by EN |
| 0x0A8 | `ARP_STAT` | RO/W1C | `[0]AV` `[1]AR` `[8]PREP` `[9]RST` `[10]UDID` `[11]ASSIGN` `[12]REJ` `[22:16]ADDR` | 0 | P; set through X3 |
| 0x0AC | `CXFER` | RO | `[15:0]BYTES` `[23:16]BLKLEN` | 0 | X3 |
| 0x0B0 | `UDID0` | RW | `[31:0]UDID` | UDID=`UDID_RST[31:0]` | X1, locked by EN |
| 0x0B4 | `UDID1` | RW | `[31:0]UDID` | UDID=`UDID_RST[63:32]` | X1, locked by EN |
| 0x0B8 | `UDID2` | RW | `[31:0]UDID` | UDID=`UDID_RST[95:64]` | X1, locked by EN |
| 0x0BC | `UDID3` | RW | `[31:0]UDID` | UDID=`UDID_RST[127:96]` | X1, locked by EN |
| 0x0C0 | `DMA1_CTRL` | RW/WO | `[0]EN` `[1]PFC` `[2]END_EN` `[3]CLR` `[5:4]SEL` | 0 | P |
| 0x0C4 | `DMA1_BLK` | RW | `[5:0]BLK` | 0 | P |
| 0x0C8 | `DMA1_STAT` | RO/W1C | `[0]REQ` `[1]BUSY` `[8]DONE` `[16]DENY` `[24]END` | 0 | P |
| 0x0CC | `WAKE_CTRL` | RW | `[0]ADDR` `[1]GC` `[2]START` `[3]SMB` `[4]ALERT` | 0 | X2 |
| 0x0D0 | `WAKE_STAT` | W1C | `[0]ADDR` `[1]GC` `[2]START` `[3]SMB` `[4]ALERT` | 0 | X2 |
| 0x0D4 | `CLKGATE` | RW | `[0]CG_DIS` | 0 | X2 |
| 0x0D8 | `CLKMON` | RW/W1C/RO | `[15:0]LIM` `[16]BG_EN` `[24]LOST` `[25]STALL` | LIM=0x0100, BG_EN=1 | P |
| 0x0DC | `TXFER` | RO | `[15:0]BYTES` | 0 | X3 |
| 0x0E0 | `UFMCFG` | RW | `[0]UFM_EN` | 0 | X1, locked by EN |
| 0x0E4 | `SMB_APIN` | RW/W1C/RO | `[0]ALERT` `[1]LINE` `[8]IE` | 0 | P; `LINE`: level, X4 |
| 0x0F8 | `PARAM` | RO | `[7:0]FIFO_DEPTH` `[8]HS_SUP` `[9]DEVID_SUP` `[10]DMA_SUP` `[11]DMA_END_SUP` `[12]UFM_SUP` `[13]SMBUS_SUP` `[14]ARP_SUP` `[15]ASYNC_SUP` `[16]DMA2_SUP` `[18:17]SAFETY_LVL` `[19]SYNC3` `[21:20]CG_MODE` `[31:24]TFIFO_DEPTH` | FIFO_DEPTH=`FIFO_DEPTH`, HS_SUP=1, DEVID_SUP=1, DMA_SUP=1, DMA_END_SUP=1, UFM_SUP=1, SMBUS_SUP=1, ARP_SUP=1, ASYNC_SUP=1, DMA2_SUP=1, CG_MODE=1, TFIFO_DEPTH=`TFIFO_DEPTH` | constant |
| 0x0FC | `VERSION` | RO | `[7:0]PATCH` `[15:8]MINOR` `[31:16]MAJOR` | PATCH=0x00, MINOR=0x06, MAJOR=0x0003 | constant |
| 0x100 | `SF_CAP` | RO | `[1:0]LVL` `[4]LS` `[11:8]LS_DLY` | LVL=`SAFETY_LVL`; level 2: LS=1, LS_DLY=2 | constant |
| 0x104 | `SF_KEY` | WO/RO | `[0]OPEN` `[31:1]KEY` | 0 | P |
| 0x108 | `SF_CTRL` | RW | `[0]APBCHK_EN` `[1]DMACHK_EN` `[2]BUS_EN` `[3]PAD_EN` `[4]WDG_EN` `[5]CLK_EN` `[8]CFG_LOCK` | 0 | X2 |
| 0x10C | `SF_FSTAT` | W1C | `[0]APB_PE` `[1]CFG_PE` `[2]CFGI_PE` `[3]FIFO_UE` `[4]CDC_ERR` `[5]FSM_PE` `[6]BUS_DAT` `[7]BUS_DRV` `[8]PAD_SCL` `[9]PAD_SDA` `[10]WDG_TO` `[11]CLK_LOST` `[12]CLK_RATIO` `[13]DMA_PE` `[14]LS_P` `[15]LS_I` `[16]LS_CMP` `[17]RST_ERR` `[18]LOCK_ERR` `[24]FIFO_CE` `[25]CE_THR` | 0 | P; set through X3 |
| 0x110 | `SF_FFI` | RO | `[4:0]ID` `[7]VALID` `[15:8]INFO` | 0 | P |
| 0x114 | `SF_FEN` | RW | bits 0–17 as in `SF_FSTAT` | `0x0003_FFFF` | X1, locked by EN |
| 0x118 | `SF_SEN` | RW | bits 0–17 as in `SF_FSTAT` | `0x0003_D0BE` | X1, locked by EN |
| 0x11C | `SF_IEN` | RW | bits as in `SF_FSTAT` | 0 | P |
| 0x120 | `SF_CECNT` | RO/RW/WO | `[7:0]CNT` `[15:8]THR` `[16]CLR` | THR=8 | P |
| 0x124 | `SF_WDG` | RW | `[15:0]VAL` | VAL=0x3568 | X1, locked by EN |
| 0x128 | `SF_PAD` | RW | `[7:0]LIM_FS` `[15:8]LIM_HS` | LIM_FS=0x40, LIM_HS=0x0C | X1, locked by EN |
| 0x12C | `SF_CLK` | RW | `[15:0]WIN` | WIN=0x0400 | P, locked by EN |
| 0x130 | `SF_CLKLIM` | RW | `[15:0]MIN` `[31:16]MAX` | MIN=0x03C0, MAX=0x0440 | X1, locked by EN |
| 0x134 | `SF_INJ` | RW/W1SC | `[4:0]ID` `[15:8]ARG` `[31]GO` | 0 | X2 |
| 0x138 | `SF_TEST` | RO/RW/W1SC/W1C | `[0]CMP_GO` `[1]LPBK` `[8]CMP_BUSY` `[9]CMP_DONE` `[10]CMP_OK` | 0 | X2 |
| 0x13C | `SF_STAT` | RO/W1C | `[0]SAFE` `[1]FLT_P` `[2]FLT_I` `[3]RSTF` | RSTF=1 | X2; read: level, X4 |

`CTRL.EN = 1` locks every X1 register, `FILTER` and `SF_CLK`. Lock by `SF_KEY`: 20.3. `DMA_CTRL.PFC/END_EN/SEL` and `DMA_BLK` are locked while the channel is enabled or the handshake is not in IDLE (`dma_cfg_wr_en = ~r_dma_en & ~dma_busy`), separately for each channel; `EN` and `CLR` in the same write are still effective. `DMA_CTRL` is written only through byte lane 0; `dma_clr` is a 1-cycle pulse and is not stored.

### 10.3 Special control logic in the CSRs

| Flop | Set | Clear (priority) |
|---|---|---|
| `r_ctrl[2:0]` (EN, CTRL_EN, TGT_EN) | write `CTRL` (PSTRB[0]) | `swrst` (has priority over the write) |
| `r_ctrl[4:3]` (HS_EN, SB_EN) | write `CTRL` | not cleared by SWRST |
| `r_abort` | write 1 to `CTRL[16]` (PSTRB[2]) | `swrst` > set > `abort_clr` (from `u_ctrl`) |
| `r_smbrst_req` | write 1 to `CTRL[18]` | `swrst` > set > `smbrst_clr` |
| `r_alert_req` | write `SMB_ALERT[0]` | `swrst` > `alert_req_clr` (from `u_smb`) > write 0 |
| `r_alert` (`SMB_APIN.ALERT`) | rising edge of `LINE`: `line_s & ~r_line_d` (13.7) | `swrst`; W1C (set wins) |
| `r_alert_ie` (`SMB_APIN.IE`) | write `SMB_APIN` (PSTRB[1]) | not cleared by SWRST |
| `r_taddr[7:0]` | write `TADDR` (ignored when `adr0_lock`) | `arp_addr_we` loads the new value. In the same cycle as an update of `TADDR`: `r_taddr[7:0]` takes the ARP address, `r_taddr[15:8]` takes the written value |
| `r_arp_stat[12:8]` | ARP event | `swrst`; W1C (set wins) |
| `r_pec_stat` | loaded on `PEC_ERR` | `swrst` |
| `r_busclr` | write 1 to `CTRL[17]` | `swrst` > set > `busclr_clr` |
| `r_intr_stat` | `intr_set = hw_ev \| {clk_lost, dma_done, fifo_err} \| INTR_TEST` | `swrst`; W1C (set wins over W1C); mask `IR_EVENT_MASK = 0xFFFF_FCFC` |
| `r_cstat` | `cstat_set` | `swrst`; W1C (set wins) |
| `r_dma_en` | write `DMA_CTRL[0]`; writing 1 is ignored while `sel_nxt` equals `SEL` of the other channel and that channel is enabled or still busy (`EN \| dma_busy`) | `swrst \| dma_done \| (cmd_dma_clr & SEL==CMD)` (HW clear wins over SW) |
| `r_dma_pfc`/`r_dma_end_en`/`r_dma_sel` | write `DMA_CTRL` when `dma_cfg_wr_en` | — |
| `r_dma_done`/`r_dma_deny`/`r_dma_end` | `dma_done` / `dma_deny` / `dma_end` (`end_ev`) | `swrst`; W1C bits 8 / 16 / 24 (set wins over W1C) |

- `adr0_lock = EN & SMBUS & ~UFM_EN & (MODE == 3)`, the same condition as `arp_on` (13.1); 0 with `ARP_EN = 0`. When ARP is not active, hardware assigns no address, so software must be able to write `ADDR0`.
- Term `dma_busy` of `r_dma_en`: after an abort, `EN` of a channel is already 0 but its request still waits for `ack`. With `EN` alone, the other channel could be enabled with the same `SEL`, and both channels would serve one FIFO.
- `sel_nxt = dma_cfg_wr_en ? PWDATA[5:4] : r_dma_sel`: the comparison uses the value of `SEL` that the channel has after this very write, not the old value. Example: channel 0 is enabled with `SEL` = CMD, and channel 1 still has `SEL` = CMD from reset; writing `0x13` to `DMA1_CTRL` (`SEL` = CRX, `EN` = 1) does enable channel 1. When the condition is true, only bit `EN` is ignored; `SEL`, `PFC`, `END_EN` and `CLR` of the write still take effect according to their own rules.

`r_abort`, `r_busclr`, `r_smbrst_req` are **levels**: they stay 1 until `u_ctrl` has finished processing and issues `*_clr`. When `ASYNC_CLK = 1` there are two copies: the read-back copy in `clk_p` as in the table above, and the effective copy in `clk_i` that `u_ctrl` uses (14.2). A command that arrives in the same cycle as `SCL_TOUT`, `BUS_ERR` or a loss of arbitration is therefore not lost: it is processed in the next cycle, and the bit always returns to 0.

**Effect of `SWRST`** (pulse `swrst`): clears EN/CTRL_EN/TGT_EN, ABORT, BUSCLR, SMBRST, `SMB_ALERT.REQ`, `SMB_APIN.ALERT`, INTR_STAT, CSTAT, ARP_STAT (`AR` and the events), PEC_STAT, CXFER, TXFER, `r_cmd_lock`, WAKE_STAT,
DMA EN/DONE/DENY/END; flushes all 4 FIFOs; `core_en = 0` in that cycle (ctrl/tgt FSMs go to IDLE, bus_mon is reset);
`u_tgt` clears TSTAT; `TACK.HOLD` returns to 0 because the target leaves `T_ACKW`. Not cleared: timing, TADDR/TCFG, INTR_EN, thresholds, DEVID, BUSMON, HS_EN/SB_EN,
the locked DMA configuration (PFC/END_EN/SEL/BLK), and every X1 register, `WAKE_CTRL`, `SMB_APIN.IE`, `CLKGATE`, `CLKMON`, `TADDR` (including an address assigned by ARP). **No effect** on `u_dma_ch`: a pending request stays
(`dma_req_o`), and `dma_end_ack_o` keeps following `dma_end_req_i` (only `PRESETn` resets the two DMA handshakes).

### 10.4 Interrupts

<p align="center"><img src="figures/fig_interrupts.svg" alt="Figure 10-2 Interrupt logic"></p>
<p align="center"><em>Figure 10-2 Interrupt logic</em></p>

(a) one event bit of `INTR_STAT`; (b) the four level bits, compared with the clamped threshold (chapter 3); (c) mask, OR per group, output flop; the flag `SMB_APIN.ALERT` enters directly at the OR.

| Bit | Name | Type | Source | IRQ group |
|---|---|---|---|---|
| 0 | `CMD_THR` | level | `cmd_lvl <= THR_CMD` | ctrl |
| 1 | `CRX_THR` | level | `crx_lvl > THR_CRX` | ctrl |
| 2 | `CMPL` | event | `u_ctrl.pw_cmpl \| w_tout` | ctrl |
| 3 | `NACK` | event | `u_ctrl.bd_nack` | ctrl |
| 4 | `ARB_LOST` | event | `u_ctrl.do_arb` | ctrl |
| 5 | `CMD_ERR` | event | `u_ctrl.i_err \| f_err` | ctrl |
| 6 | `CMD_STALL` | event | `u_ctrl.f_stall` | ctrl |
| 7 | `BUSCLR_DONE` | event | `u_ctrl` | ctrl |
| 8 | `TRX_THR` | level | `trx_lvl > THR_TRX` | tgt |
| 9 | `TTX_THR` | level | `ttx_lvl <= THR_TTX` | tgt |
| 10 | `TX_REQ` | event | `u_tgt` | tgt |
| 11 | `TADDR` | event | `u_tgt.ad_ack` | tgt |
| 12 | `TSTOP` | event | `u_tgt.stop_entry \| idle_entry` | tgt |
| 13 | `TTX_DONE` | event | `u_tgt` | tgt |
| 14 | `GC_SWRST` | event | `u_tgt` | tgt |
| 15 | `HS_DET` | event | `u_bus_mon.hs_det` | tgt |
| 16 | `TRX_OVF` | event | `u_tgt` | err |
| 17 | `TTX_UNF` | event | `u_tgt` | err |
| 18 | `SCL_TOUT` | event | `u_bus_mon.scl_tout` | err |
| 19 | `BUS_ERR` | event | `u_bus_mon.bus_err` | err |
| 20 | `FIFO_ERR` | event | `i2c_regs.fifo_err` | err |
| 21 | `DMA_DONE` | event | `done` of channel 0 or 1 | ctrl or tgt according to `SEL` of the channel |
| 22 | `TACK_REQ` | event | `u_tgt.r_ackw` | tgt |
| 23 | `TARB_LOST` | event | `u_tgt.ev_tarb` | tgt |
| 24 | `PEC_ERR` | event | `u_ctrl.pec_bad \| u_tgt.r_pbad` | err |
| 25 | `CLK_LOST` | event | `u_clkmon.lost_set` (constant 0 when `ASYNC_CLK = 0`) | err |
| 26 | `ARA_DONE` | event | `u_smb.ev_ara_done` | tgt |
| 27 | `ARP` | event | `u_smb.ev_arp` | tgt |
| 28 | `TEXT_TOUT` | event | `u_smb.text_tout` | err |
| 29 | `CEXT_TOUT` | event | `u_smb.cext_tout` | err |
| 30 | `SDA_TOUT` | event | `u_bus_mon.sda_tout` | err |
| 31 | `QUICK` | event | `u_tgt.ev_quick` | tgt |

```
intr_stat  = r_intr_stat | {22'b0, lvl_irq[3:2], 6'b0, lvl_irq[1:0]}
intr_pend  = intr_stat & r_intr_en
dma_ctrl   = |(r_dma_done[1:0] & ~sel_hi[1:0])       // sel_hi[n] = DMAn_CTRL.SEL[1]: 0 = CMD, CRX; 1 = TTX, TRX
dma_tgt    = |(r_dma_done[1:0] &  sel_hi[1:0])
irq_al     = r_alert & r_alert_ie                     // SMB_APIN; 0 when SMBUS_EN = 0
irq_o      <= |intr_pend | irq_al                        // flop
irq_ctrl_o <= |(intr_pend & 32'h0000_00FF) | (intr_pend[21] & dma_ctrl) | irq_al
irq_tgt_o  <= |(intr_pend & 32'h8CC0_FF00) | (intr_pend[21] & dma_tgt)
irq_err_o  <= |(intr_pend & 32'h731F_0000)
```

- `dma_ctrl` and `dma_tgt` come from `DMAn_STAT.DONE`, not from the `done` pulse, so both lines stay stable until software clears `DONE` or `INTR_STAT.DMA_DONE`.
- If `INTR_TEST` sets bit 21 while no channel has `DONE = 1`, only `irq_o` goes high.
- `CLKMON.LOST` and `INTR_STAT.CLK_LOST` are set in the same cycle by `lost_set` (14.6) but are cleared separately.
- `INTR_STAT` has no free bit, so `SMB_APIN` has its own flag and mask. `irq_al` belongs to the controller group, because only a controller serves the request; `INTR_EN` and `INTR_TEST` do not act on it.

### 10.5 When a block is removed by a parameter

The flops and logic of the block are removed with `generate`. The offsets are still decoded: a read returns 0, a write is dropped, `PSLVERR = 0`.

| Parameter | Read 0, writes ignored | Tied to constants | Still present |
|---|---|---|---|
| `SMBUS_EN = 0` | `SMB_CTRL`, `SMB_ALERT`, `SMB_APIN`, `SMB_TLOW`, `PEC_STAT`, `ARP_CTRL`, `ARP_STAT`, `UDID0–3` | `smbus_on = 0`, `text_tout = cext_tout = 0`, `crc_zero = crc_nxt_zero = 0`, `ara_on = arp_on = 0`, `alert_f = 1`, `smbalert_oe_o = 0`; `cstat_set[10:7]` = 0 | `RECOV` (all fields, including `SDA_TOUT_EN`, `BFT`), event `SDA_TOUT`, `CTRL.SMBRST`, `CMD.CNT`, `CMD.QUICK`, `TACK`, `ACKCTL`, `CXFER`, `TXFER`, `QUICK_ERR`, `BC_FAIL`, `BUS_TOUT` |
| `ARP_EN = 0` | `ARP_CTRL`, `ARP_STAT`, `UDID0–3` | `arp_on = 0`, `ev_arp = 0` | everything else of SMBus |
| `DMA_CH = 1` | `DMA1_CTRL`, `DMA1_BLK`, `DMA1_STAT` | `dma1_*_o = 0`; inputs ignored | channel 0 |
| `DMA_CH = 0` | as above, and `DMA_CTRL`, `DMA_BLK`, `DMA_STAT` | all DMA outputs are 0; `dma_done = 0`; bit 21 of `INTR_STAT` is always 0 | everything else |
| `ASYNC_CLK = 0` | `CLKMON` | `CFG_BUSY = 0`, `SWRST` reads 0, `lost_set = 0` | `I2C_CLK`, `I2C_RSTn` not used |
| `SAFETY_LVL = 0` | `SF_*` | `r_safe = 0`; `sf_*_o`, `irq_chk_o`, `dma_chk_o`, `dma1_chk_o`, `PRDATACHK`, `PREADYCHK`, `PSLVERRCHK` tied to 0; the check inputs are ignored | everything else |

- With `SAFETY_LVL = 0`, the constant 0 on the safety outputs is **not** the "normal" code: `2'b00` on `sf_fault_p_o`, `sf_fault_i_o` is the code of a broken reporting path, and 0 on the check outputs is wrong parity. The SoC therefore leaves these outputs unconnected.
- Mask of the event bits that are present: `IR_EVENT_MASK = 0xFFFF_FCFC`; with `SMBUS_EN = 0`, `0x3D00_0000` (bits 24, 26–29) is also removed, leaving `0xC2FF_FCFC`; bit 27 is also removed with `ARP_EN = 0`, bit 25 with `ASYNC_CLK = 0`, bit 21 with `DMA_CH = 0`. A removed bit is a constant 0 in `r_intr_stat`, also for `INTR_TEST`. `INTR_EN` still stores all 32 bits.
- With `smbus_on = 0`: `CMD.PEC` or `CMD.BLK` is error E9 (7.7); `TTXDATA.PEC` and `TACK.PEC` are ignored because they are ANDed with `smbus_on` (8.12, 8.14).

---

## 11. Output stage and status

<p align="center"><img src="figures/fig_out_uarch.svg" alt="Figure 11-1 Output stage"></p>
<p align="center"><em>Figure 11-1 Output stage</em></p>

### 11.1 Output stage (`p_out_nxt` + `p_out`)

Next values (`*_nxt`) of the five output flops:

| Output flop | `cfg_en = 0` | `cfg_en = 1` |
|---|---|---|
| `scl_oe_o` | `ovrd_en & ~scl_ovrd` | `ctrl_scl_oe \| (tgt_scl_oe & ~ctrl_owner)` |
| `sda_oe_o` | `ovrd_en & ~sda_ovrd` | `ctrl_sda_oe \| (tgt_sda_oe & ~ctrl_owner)` |
| `scl_cs_en_o` | 0 | `ctrl_cs_en & ~scl_oe_nxt` |
| `hs_mode_o` | 0 | `hs_active` |
| `ufm_pp_en_o` | 0 | `ufm & (ctrl_en \| ctrl_owner)` |

`out_chg` is 1 when at least one of the five `*_nxt` values differs from its flop. This signal is both the leaf enable of the output stage and a term of `cg_bus` (15.2): a free bus still needs a clock to bring a START, an SMBus reset or a `BUSMON` override to the pins.

`ufm_pp_en_o` is not in the SCL and SDA paths: the pad uses it to change the meaning of `oe = 0` from "release" to "drive high". The term `ctrl_owner` keeps the push-pull mode until the STOP has finished when `CTRL_EN` is cleared in the middle of a transfer; without it, the last STOP would rise only through the weak pull-up. The flop goes to 1 at least tBUF before the first pull of a line, because the bus monitor treats the bus as busy right after the IP is enabled.

After the flops, `scl_oe_o`, `sda_oe_o`, `scl_cs_en_o`, `ufm_pp_en_o` and `smbalert_oe_o` (flop `r_alert_oe` of 13.7) directly drive the ports of the IP; with `SAFETY_LVL ≥ 1` each of them passes through one AND gate with the safe-state and loopback terms (20.11, 20.12). When `ASYNC_CLK = 1`, the output stage belongs to `clk_i`.

Every pad output comes from a flop, so there are no glitches. `oe = 1` means that the line is pulled to 0 (open-drain). While `ufm_pp_en_o = 1`, `oe = 0` means that the line is driven high.

### 11.2 Status outputs (`status_*`)

All are flops delayed by 1 PCLK from the internal value (reset 0), block `p_status`:

| Port | Source |
|---|---|
| `status_bus_busy_o` | `bus_busy` |
| `status_ctrl_active_o` | `ctrl_owner \| ctrl_busclr` (including the SMBus reset); with `ASYNC_CLK = 1` it is `r_ctrl_act` (14.7) |
| `status_ctrl_wait_o` | `ctrl_wait`; with `ASYNC_CLK = 1` it is `r_ctrl_wait` (14.7) |
| `status_ctrl_hold_o` | `ctrl_hold`; with `ASYNC_CLK = 1` it is `r_ctrl_hold` (14.7) |
| `status_tgt_active_o`, `status_tgt_hold_o` | `tgt_active` (or `r_tgt_act`), `tgt_hold` (or `r_tgt_hold`) |
| `status_dma_sel_o[1:0]`, `status_dma1_sel_o[1:0]` | `dma_sel`, `dma1_sel` |
| `status_intr_stat_o[31:0]` | `intr_stat` |

When `ASYNC_CLK = 1`, the levels above are synchronized to `clk_p` before the output flops.

The FSM states, FIFO levels, filtered SCL/SDA, START/STOP and the bit counter are not brought to ports; `u_ctrl` and `u_tgt`
have no `state` port, `u_bus_mon` has no `bit_cnt` port, and the filters have no `dout_d` port.

---

## 12. `i2c_pec` — CRC-8 block

<p align="center"><img src="figures/fig_pec_uarch.svg" alt="Figure 12-1 PEC block"></p>
<p align="center"><em>Figure 12-1 PEC block</em></p>

### 12.1 Ports

| Port | Direction | W | Description |
|---|---|---|---|
| `en` | in | 1 | `core_en & smbus_on` |
| `start_det`, `scl_rise`, `scl_fall`, `sda_f` | in | 1 | |
| `bit_cnt` | in | 4 | From `u_bus_mon`: number of `scl_rise` seen in the byte |
| `rx_byte` | in | 8 | `u_tgt.r_byte`; at the edge that ends an address byte it holds all 8 bits |
| `addr_seen` | in | 1 | `u_tgt.r_addr_seen`: there has been a real address byte in the transaction |
| `zone_pec` | in | 1 | `SMB_CTRL.ZONE_PEC` |
| `pec_exp` | in | 1 | The byte in progress is a PEC to be checked (`ctrl.r_is_pec \| tgt.pec_now`) |
| `pec_byte` | out | 8 | `= r_crc` |
| `crc_zero` | out | 1 | `r_crc == 0` |
| `crc_nxt_zero` | out | 1 | `crc_nxt == 0`; used at `byte_end`, when `r_crc` has not taken the last bit yet |
| `crc_pre` | out | 8 | Correct PEC of the PEC byte just received |

### 12.2 Equations

```
crc8_bit(c, b) = {c[6:0], 1'b0} ^ ((c[7] ^ b) ? 8'h07 : 8'h00)

r_smp      <= sda_f                     on en & scl_rise
crc_en      = en & scl_fall & ~((bit_cnt == 0) | (bit_cnt == 9))
addr_end    = en & scl_fall & (bit_cnt == 8) & r_addr_ph
restart     = ~addr_seen | ~rx_byte[0] | (zone_pec & (rx_byte == 8'h51))
crc_nxt     = crc8_bit((addr_end & restart) ? r_crc_new : r_crc, r_smp)
```

| Flop | W | Reset | Update |
|---|---|---|---|
| `r_smp` | 1 | 1 | above |
| `r_addr_ph` | 1 | 0 | 1 on `start_det`; 0 on `addr_end` or `~en` |
| `r_crc` | 8 | 0 | `crc_nxt` on `crc_en` |
| `r_crc_new` | 8 | 0 | 0 on `start_det`; `crc8_bit(r_crc_new, r_smp)` on `crc_en & r_addr_ph` |
| `r_crc_pre` | 8 | 0 | `r_crc` on `crc_en & (bit_cnt == 1) & pec_exp` |

**Why it updates at `scl_fall`**: before an Sr and before a STOP there is a rising edge of SCL that belongs to no byte. With an update at `scl_rise`, this edge would put one more bit into `r_crc`, and the PEC of every protocol that has an Sr followed by a read would be wrong. With `scl_fall`, `start_det` has already returned `bit_cnt` to 0 before SCL falls, so there is no extra update.

Minimum verification:

| Byte string | PEC |
|---|---|
| `"123456789"` (without S/Sr) | `0xF4` |
| `B4 8D Sr B5 3C` | `0xE0` |
| `B4 01 80 [DD] Sr B6 01 80` | `0x0B` |
| `50 40 [79] Sr 51 12 34`, `zone_pec = 1` | `0xBE` |
| `01 Sr B4 21 34` (START byte) | `0x76` |

### 12.3 Users

| User | When | Uses |
|---|---|---|
| Controller transmit | `f_byte` with PEC (7.12) | `r_byte ← pec_byte` |
| Controller receive | `byte_done` of the PEC byte | error if `~crc_zero` |
| Target transmit | when the TX byte is loaded | `r_byte ← pec_byte` |
| Target receive | `byte_end` of the PEC byte | ACK if `crc_nxt_zero` |
| Target, end entry and entry `TAG = 11` | `pkt_end`: Sr or STOP right after the packet sent to the IP | `r_pec_res ← crc_zero & ~r_frm_ovf` (8.9) |
| ARP | `byte_end` in `A_PEC` | ACK if `crc_nxt_zero` |

---

## 13. `i2c_smb` and `i2c_wake`

`i2c_smb` has three independent parts: timers, ARA response, ARP. None of them drives SDA or SCL: they only tell `u_tgt` whether to ACK and which byte to send.

### 13.1 Interface with `u_tgt`

| Signal | Direction (from `i2c_smb`) | Meaning |
|---|---|---|
| `ara_on` | out | `en & ara_en`: `0x0C` belongs to the ARA |
| `ara_rdy` | out | `ara_on & alert_req & taddr0_en`: `0x19` may be ACKed |
| `arp_on` | out | `en & arp_mode != 0` (0 when `ARP_EN = 0`) |
| `arp_rd_rdy` | out | `r_arp_st == A_SEL` |
| `sp_ara`, `sp_arpw`, `sp_arpr` | in | Pulse: `u_tgt` has just ACKed `0x19`, `0xC2`, `0xC3` |
| `sp_addr` | in | Pulse `a_end`: an address byte has just ended |
| `sp_rx` | in | Pulse `r_end & M_SPRX`: an ARP byte has been received, on `rx_byte` |
| `sp_rx_ack` | out | Combinational: ACK that byte |
| `sp_tx_load` | in | Pulse `l_sp`: `u_tgt` loads `sp_tx_byte` |
| `sp_tx_byte[7:0]` | out | Combinational from `r_idx` |
| `sp_nack` | in | Pulse: the controller NACKs the byte just sent |
| `sp_lost` | in | Pulse: arbitration lost |
| `g_start`, `g_stop`, `g_idle`, `g_rel` | in | As in `u_tgt` (8.5) |

The other ports:

| Signal | Direction | Connected to |
|---|---|---|
| `en`, `soft_rst` | in | `core_en & smbus_on`; `swrst_i` |
| `scl_f`, `scl_fall`, `start_det`, `stop_det`, `bus_busy`, `idle_end`, `bit_cnt[3:0]` | in | Filter, `u_bus_mon` |
| `ctrl_own`, `ctrl_scl_oe`, `ctrl_hold`, `tgt_scl_oe` | in | `u_ctrl.owner`, `scl_oe`, `hold`; `u_tgt.scl_oe` |
| `text_en`, `cext_en`, `lim_text[15:0]`, `lim_cext[15:0]`, `ara_en`, `ara_pec` | in | `SMB_CTRL`, `SMB_TLOW` |
| `arp_mode[1:0]`, `pta`, `def_en`, `def_addr[6:0]`, `udid[127:0]` | in | `ARP_CTRL`, `UDID0–3` |
| `taddr0[6:0]`, `taddr0_en`, `alert_req` | in | Effective copy in `clk_i` |
| `rx_byte[7:0]`, `pec_byte[7:0]`, `crc_nxt_zero` | in | `u_tgt`, `u_pec` |
| `text_tout`, `cext_tout` | out | `u_ctrl`, `u_tgt`, `INTR_STAT` |
| `ev_ara_done`, `alert_req_clr` | out | `INTR_STAT`, effective copy of `SMB_ALERT.REQ` |
| `ev_arp[4:0]`, `ar`, `arp_addr_we`, `arp_addr[6:0]`, `arp_addr_en` | out | `ARP_STAT`, effective copy of `TADDR` |

### 13.2 Timers

<p align="center"><img src="figures/fig_smb_timers.svg" alt="Figure 13-1 TEXT and CEXT timers"></p>
<p align="center"><em>Figure 13-1 TEXT and CEXT timers</em></p>

```
text_run  = en & text_en & ((ctrl_own & ~ctrl_scl_oe & ~scl_f) | (tgt_scl_oe & ~ctrl_own))
text_clr  = ~en | stop_det | idle_end | (start_det & ~bus_busy)
cext_run  = en & cext_en & ctrl_hold
cext_clr  = ~en | stop_det | idle_end | start_det | (scl_fall & (bit_cnt == 9))
r_xx_cnt <= xx_clr ? 0 : (xx_run & ~r_xx_hit) ? r_xx_cnt + 1 : r_xx_cnt      // 24 bits
xx_tout   = xx_run & ~r_xx_hit & (r_xx_cnt[23:8] == min1(limit))
r_xx_hit <= xx_clr ? 0 : xx_tout ? 1 : r_xx_hit
```

`==` is sufficient here: `limit` (`SMB_TLOW`) is locked while `EN = 1`, the counter goes from 0 in steps of 1, so the part `[23:8]` takes every value in order, and `r_xx_hit` stops the counter right after the limit is reached for the first time.

### 13.3 `alert_req`

`alert_req` is the effective copy of `SMB_ALERT.REQ` in `clk_i`:

```
r_alert_req <= (swrst_i | alert_req_clr) ? 0
             : (write SMB_ALERT & strb[0]) ? wdata[0]      // ASYNC_CLK = 1: cfg_apply & (idx == 8)
             : r_alert_req
```

When `ASYNC_CLK = 0`, this is the flop `r_alert_req` in `i2c_regs`. When `ASYNC_CLK = 1`, `i2c_regs` also has a read-back copy in `clk_p`, cleared through the `clr` bit of 14.3. The effective copy must clear itself directly in `clk_i`: if it waited for `clk_p`, the target could answer the next ARA read although the request has already been served.

This signal goes to two places: `ara_rdy` and the logic that drives the SMBALERT# pin (13.7). The term `taddr0_en` is needed because the response is `ADDR0`: when `ADDR0_EN = 0`, that address does not reach the IP, so the IP NACKs `0x19` and keeps the request. The target answers the ARA only while `EN = TGT_EN = 1` (`a_blocked`, 8.5); until then `REQ` is only stored.

### 13.4 ARA

| Flop | W | Update |
|---|---|---|
| `r_ara` | 1 | 1 on `sp_ara`; 0 on `sp_lost \| sp_nack \| g_start \| g_stop \| g_idle \| g_rel` |

- `r_idx` (shared with ARP) becomes 0 on `sp_ara`.
- `sp_tx_byte`: `r_idx = 0` → `{taddr0, 1'b0}`; `r_idx = 1` → `ara_pec ? pec_byte : 8'hFF`; greater → `8'hFF`.
- `ev_ara_done = r_ara & sp_nack`; at the same time `alert_req_clr = 1`.

`sp_lost` and `sp_nack` cannot occur in the same cycle: `sp_lost` occurs in `T_TX`, `sp_nack` in `T_TXACK`.

### 13.5 ARP

<p align="center"><img src="figures/fig_arp_fsm.svg" alt="Figure 13-2 ARP FSM"></p>
<p align="center"><em>Figure 13-2 ARP FSM</em></p>

| Flop | W | Reset | Meaning |
|---|---|---|---|
| `r_arp_st` | 4 | `A_IDLE` | FSM |
| `r_arp_cmd` | 2 | 0 | 0 Prepare, 1 Reset, 2 Assign |
| `r_idx` | 5 | 0 | Index of the UDID byte (receive) or of the response byte (transmit) |
| `r_new_addr` | 7 | 0 | Address in the Assign command |
| `r_ar` | 1 | 0 | AR flag; cleared by SWRST |

```
av        = taddr0_en
is_me     = av & (rx_byte[7:1] == taddr0)
udid_b(i) = udid[127-8*i -: 8]                            // i = 0: UDID3[31:24]
rsvd(a)   = (a[6:3] == 4'h0) | (a[6:3] == 4'hF) | (a == 7'h0C) | (a == 7'h61)     // 00–07, 78–7F, ARA, ARP
arp_r     = sp_rx                                          // a byte has just been received
```

State transitions (`g_rel`, `g_stop`, `g_idle` and `sp_lost` always go to `A_IDLE`; `g_start` goes to `A_IDLE` except in `A_SEL`; a `g_stop` or `g_start` that arrives in `A_CNT`, `A_CMP`, `A_ADR` or `A_PEC` also sets `REJ`, because the command is incomplete):

| From | Condition | `sp_rx_ack` | To | Action |
|---|---|---|---|---|
| `A_IDLE` | `sp_arpw` | — | `A_CMD` | |
| `A_CMD` | `arp_r`, byte = `01`, `mode ≥ 2` | 1 | `A_PEC` | `r_arp_cmd ← 0` |
| `A_CMD` | byte = `02`, `mode ≥ 2` | 1 | `A_PEC` | `r_arp_cmd ← 1` |
| `A_CMD` | byte = `03`, `mode ≥ 2`, `~r_ar` | 1 | `A_SEL` | |
| `A_CMD` | byte = `04`, `mode ≥ 2` | 1 | `A_CNT` | `r_arp_cmd ← 2` |
| `A_CMD` | byte ≥ `10`, `is_me`, `byte[0] = 1` | 1 | `A_SEL` | |
| `A_CMD` | byte ≥ `10`, `is_me`, `byte[0] = 0`, `mode ≥ 2` | 1 | `A_PEC` | `r_arp_cmd ← 1` |
| `A_CMD` | other | 0 | `A_IDLE` | `REJ` is not set: the command is not for this device |
| `A_CNT` | byte = `11` | 1 | `A_CMP` | `r_idx ← 0` |
| `A_CMP` | byte = `udid_b(r_idx)` | 1 | `r_idx = 15` ? `A_ADR` : `A_CMP` | `r_idx + 1` |
| `A_CMP` | other byte | 0 | `A_IDLE` | nothing is set: the command is for another device |
| `A_ADR` | `~rsvd(byte[7:1])` | 1 | `A_PEC` | `r_new_addr ← byte[7:1]` |
| `A_PEC` | `crc_nxt_zero` | 1 | `A_EXEC` | |
| `A_CNT`, `A_ADR`, `A_PEC` | other | 0 | `A_IDLE` | set `REJ` |
| `A_EXEC` | `arp_r` (extra byte) | 0 | `A_IDLE` | set `REJ`, do not execute |
| `A_EXEC` | `g_stop` | — | `A_IDLE` | execute the command, table below |
| `A_SEL` | `sp_arpr` | — | `A_TX` | `r_idx ← 0` |
| `A_SEL` | `arp_r`, or `sp_addr & ~sp_arpr` | 0 | `A_IDLE` | |
| `A_TX` | `sp_nack` | — | `A_IDLE` | set `UDID` if `r_idx = 19` |

`sp_tx_byte` in `A_TX`: `r_idx` = 0 → `0x11`; 1–16 → `udid_b(r_idx - 1)`; 17 → `av ? {taddr0, 1} : 0xFF`; 18 → `pec_byte`; greater → `0xFF`. `r_idx` increments at `sp_tx_load` and saturates at 19.

Every Assign command on the bus reaches every ARP device, and only one device has the matching UDID. A UDID byte that does not match therefore only causes a NACK: if it set `REJ`, every address assignment would create an interrupt in all the other devices.

| Command, at `g_stop` | `r_ar` | Address | Event |
|---|---|---|---|
| Prepare | 0 | kept | `PREP` |
| Reset, `mode = 3 & ~pta & def_en` | 0 | `ADDR0 ← def_addr`, `ADDR0_EN ← 1` | `RST` |
| Reset, `mode = 3 & ~pta & ~def_en` | 0 | `ADDR0_EN ← 0` | `RST` |
| Reset, other | 0 | kept | `RST` |
| Assign, `mode = 3` | 1 | `ADDR0 ← r_new_addr`, `ADDR0_EN ← 1` | `ASSIGN` |
| Assign, `mode = 2` | 1 | kept | `ASSIGN` |

The address is written by the pulse `arp_addr_we` with `arp_addr[6:0]` and `arp_addr_en`. The effective copy in `clk_i` changes at once; the read-back copy in `clk_p` changes through `i2c_evt_sync`. `ev_arp` = OR of the five events.

### 13.6 `i2c_wake`

```
wk_ev[0] = ev_addr_own                               // u_tgt: ad_ack & ~(hit_gc & ~mode_a10): slot 0–3, 10 bit
wk_ev[1] = ev_addr_gc                                // u_tgt: ad_ack & hit_gc & ~mode_a10
wk_ev[2] = start_det & ~bus_busy                     // START on a free bus; an Sr does not count
wk_ev[3] = sp_ara | sp_arpw | sp_arpr                // SMB: ARA and ARP address 0x61; 0 when SMBUS_EN = 0
wk_ev[4] = alert_low_nxt & ~r_alert_low              // ALERT: another device has just pulled SMBALERT# low (13.7)
r_wake  <= swrst_i ? 5'b0 : (r_wake & ~w1c) | (wk_ev & wake_ctrl)     // set wins over W1C
r_wakeup <= |r_wake                                  // → wakeup_o
```

### 13.7 SMBALERT# pin

<p align="center"><img src="figures/fig_uw_alert.svg" alt="Figure 13-3 SMBALERT# circuit"></p>
<p align="center"><em>Figure 13-3 SMBALERT# circuit</em></p>

Two flops in `clk_i`, placed in `i2c_wake` because this block is not under any ICG: the pin must work while the bus is free and `PCLK` is stopped. They exist only with `SMBUS_EN = 1`.

```
// clk_i, i2c_wake
alert_oe_nxt  = core_en & tgt_en & smbus_on & alert_oe_cfg & alert_req      // alert_req: 13.3
alert_low_nxt = core_en & smbus_on & ~alert_f & ~r_alert_oe                 // without the part pulled by the IP itself
r_alert_oe   <= alert_oe_nxt                                                // → smbalert_oe_o through the AND gate of 11.1
r_alert_low  <= alert_low_nxt
// clk_p, i2c_regs
line_s        = ASYNC_CLK ? sync(r_alert_low) : r_alert_low                 // SMB_APIN.LINE (X4)
r_line_d     <= line_s
r_alert      <= swrst ? 0 : (r_alert & ~w1c) | (line_s & ~r_line_d)         // SMB_APIN.ALERT
```

- `alert_req` clears itself in `clk_i` when the ARA ends (13.4), so `r_alert_oe` returns to 0 one cycle after `ev_ara_done`, without `clk_p`. When the IP loses arbitration in the ARA, `alert_req` does not change and the line stays pulled.
- `core_en` is a term of both flops: `EN = 0`, `SWRST` and the safe state all release the line. The safe state also has the AND gate of 11.1, which does not wait for this flop.
- `r_alert_low` uses `r_alert_oe` (the flop value), so right after the IP has released the line, `alert_f` stays low for another t_r / T + LAT cycles and `r_alert_low` can become 1. This interval is not removed with a counter: software must repeat the ARA read in any case, and one extra report only leads to one ARA that is NACKed.
- `r_line_d` resets to 0. A line that is already low before `EN` goes to 1 creates a rising edge of `LINE` right after the enable, so an earlier request is not missed.
- When `r_alert_low` changes 1 → 0 → 1 faster than one `clk_p` cycle, `line_s` may not see the 0 and `ALERT` is not set again. `LINE` is still 1, and software uses `LINE` to decide when to stop. `wk_ev[4]` is computed in `clk_i`, so it has no such limit.
- Loopback (20.12) does not affect `smbalert_i`; `smbalert_oe_o` is forced to 0 like the other two lines.
- UFm: `alert_req` is never cleared by an ARA, because `ara_on = 0`. Software clears `REQ`.

---

## 14. Blocks across the clock boundary

<p align="center"><img src="figures/fig_cdc.svg" alt="Figure 14-1 Paths across the clock boundary"></p>
<p align="center"><em>Figure 14-1 Paths across the clock boundary</em></p>

This chapter applies when `ASYNC_CLK = 1` (default). When `ASYNC_CLK = 0`, each block is a direct connection: `cfg_we`/`cfg_wdata` reach the effective copy in the write cycle itself, events reach `INTR_STAT` with no added delay, `CFG_BUSY = 0`, `i2c_clkmon` does not exist, and there is only **one** copy of each register.

**Choice of the clock domain.** Each block is placed by the first criterion that it meets:

| Criterion | Domain |
|---|---|
| Counts time on the I2C bus, or samples or drives SCL, SDA | `clk_i` |
| Must work while `PCLK` is stopped | `clk_i` |
| Talks to the APB, the DMAC, the interrupt controller or the logic of the SoC | `clk_p` |
| Must work while `I2C_CLK` is stopped or dead | `clk_p` |
| None of these | The domain with the fewest signals across the boundary. Example: `u_pec` is in `clk_i`, because the CRC decides ACK or NACK within one bit |

**Seven types of paths across the boundary.** This document calls them X1 to X7:

| # | Type | Direction | Crossing method | Section |
|---|---|---|---|---|
| X1 | Static configuration | P → I | Direct connection, no synchronization. Correct because these registers can be written only while `CTRL.EN = 0`, and the engines use them only while `EN = 1` | 3 |
| X2 | Dynamic configuration | P → I | Two-phase handshake that carries one register write: index, strobes, data | 14.2 |
| X3 | Event | I → P | Accumulation register, then a two-phase handshake with payload | 14.3 |
| X4 | Level status | both | Each independent bit through one `i2c_sync2` | 14.7 |
| X5 | FIFO pointer | both | Gray code through `i2c_sync2` | 14.4 |
| X6 | Data held stable | I → P | Direct connection, read only when the accompanying level bit has been synchronized: `TACK.DATA` with `TACK.HOLD` | 14.7 |
| X7 | Soft reset | both | Four-phase handshake | 14.5 |

Three rules for every path across the boundary:

1. A path across the boundary must start **directly from a flop**, with no combinational logic on the source side.
2. A multi-bit value is never synchronized bit by bit independently. It crosses in one of three ways: Gray code, held stable with a handshake, or held stable with one synchronized level bit.
3. A signal is synchronized in only **one** place, and the synchronized copy is then shared.

### 14.1 `i2c_sync2`

`SYNC_STAGES` flops in series, parameters `RST_VAL` and `EXTRA` (number of additional stages, default 0), attributes `ASYNC_REG`/`dont_touch`. Every 1-bit level synchronizer in the IP uses this module, except the synchronizer flops built into `i2c_in_filter`.
The stages are one vector `r_s[SYNC_STAGES+EXTRA-1:0]`, `r_s[0]` being the first stage. In `i2c_async_fifo`, the synchronizer of `r_wgray` is the instance `u_wsync` and that of `r_rgray` is `u_rsync`. The constraints in 14.11 search for exactly these names (`u_*_fifo/*u_wsync/r_s_reg*`), so they must not be changed in the RTL.

Select `SYNC_STAGES` from the MTBF of one synchronizer:

> MTBF = e^(t_r / τ) / (T_w · f_clk · f_data)

`t_r` is the time left for the first stage to settle, approximately (`SYNC_STAGES` − 1) cycles minus the setup time and the wire delay; `τ` and `T_w` come from the library of the flop; `f_data` is the toggle rate of the source signal. The IP has about 70 synchronizers (`FIFO_DEPTH = TFIFO_DEPTH = 16`); the MTBF of the whole IP is approximately the MTBF of one synchronizer divided by that number. Use 3 stages when this value does not meet the target of the product, or when the receiving clock is above 200 MHz at low voltage.

### 14.2 `i2c_cfg_sync` — configuration writes P → I

40-bit payload: `r_cfg_pay = {idx[3:0], strb[3:0], wdata[31:0]}`, reset 0.

| `idx` | Register | Notes for the I2C part |
|---|---|---|
| 0 | `CTRL` | `ABORT`, `BUSCLR`, `SMBRST` set three **level** flops in `clk_i`: `swrst_i` → 0; `cfg_apply` with a written 1 → 1; `abort_clr`, `busclr_clr`, `smbrst_clr` → 0. `CMD_FLUSH`, `TTX_FLUSH` become pulses when applied. `CRX_FLUSH`, `TRX_FLUSH` and `SWRST` do not use this path |
| 1 | `TADDR` | `ADDR0`, `ADDR0_EN` are ignored when `adr0_lock = 1` (10.3) |
| 2 | `TCFG` | |
| 3 | `HSCFG` | |
| 4 | `FILTER` | The filter also runs while `EN = 0`, so this value cannot be treated as static |
| 5 | `TIMEOUT` | |
| 6 | `DEVID` | |
| 7 | `TACK` | Pulse `tack_wr`; effective only if the target holds a byte without a decision when it is applied, otherwise dropped (8.13) |
| 8 | `SMB_ALERT` | Only bit `REQ` |
| 9 | `WAKE_CTRL` | |
| 10 | `WAKE_STAT` | W1C |
| 11 | `CLKGATE` | Copy in the I2C part for the ICGs of `clk_i`; the `clk_p` side uses the read-back copy |
| 12 | `SF_CTRL` | `idx` 12–15 only when `SAFETY_LVL ≥ 1`. `CFG_LOCK` is used only in `clk_p` |
| 13 | `SF_INJ` | 20.12 |
| 14 | `SF_STAT` | W1C `SAFE`, `FLT_I`; `RSTF` is cleared in `clk_p` |
| 15 | `SF_TEST` | `CMP_GO` and W1C `CMP_DONE` go to both comparators; `LPBK` is ignored when `cfg_en = 1` |

```
clk_p:  cfg_acc      = apb_wr & hit(X2) & ~cdc_err               // only when PREADY = 1
        r_cfg_pay   <= {idx, PSTRB, PWDATA}        on cfg_acc
        r_cfg_req_t <= ~r_cfg_req_t                on cfg_acc
        cfg_busy     = r_cfg_req_t ^ ack_s                       // ack_s = sync(r_cfg_ack_t)
clk_i:  cfg_apply    = (req_s ^ r_cfg_done) & ~drain_busy & ~swrst_i   // req_s = sync(r_cfg_req_t)
        effective copy <= r_cfg_pay by idx, strb   on cfg_apply
        r_cfg_done  <= req_s                       on cfg_apply
        r_cfg_ack_t <= r_cfg_done                  on ~drain_busy
```

- `drain_busy = cmd_drain | ttx_drain | u_tgt.r_rq_fly`: the CMD or TTX FIFO is draining because of a flush command (14.4), or the `TX_REQ` mark is on its way back (8.16). The ack waits until the drain has finished, so when `CFG_BUSY = 0` the FIFO is already empty. `r_rq_fly` always returns to 0 after one event handshake, and that handshake does not depend on the configuration handshake, so the two cannot block each other.
- The ack comes 1 `clk_i` cycle after the value is applied. Software that reads `TACK` **after** it has seen `CFG_BUSY = 0` always sees `HOLD` as it is after the write: `r_tack_hold` changes at the same `clk_i` edge as `r_cfg_ack_t`, so `HOLD` reaches `clk_p` at most 1 cycle after `CFG_BUSY = 0`, while the next APB access phase is at least 2 cycles away (14.7).
- `r_cfg_pay` is stable from the change of `req_t` until the ack returns, that is, for at least `SYNC_STAGES` edges of `clk_i`. The payload therefore needs no synchronizer, only a limited delay (14.8).

<p align="center"><img src="figures/fig_uw_cdc_cfg.svg" alt="Figure 14-2 Configuration write"></p>
<p align="center"><em>Figure 14-2 Configuration write</em></p>

### 14.3 `i2c_evt_sync` — events I → P

Payload (struct `evt_pay_t`, 128 bits, reset 0):

| Field | W | Type | Source |
|---|---|---|---|
| `hw_ev` | 25 | accumulated | Event bits of `INTR_STAT` except `FIFO_ERR`, `DMA_DONE`, `CLK_LOST` (these three are created in `clk_p`) |
| `cstat_set` | 14 | accumulated | `u_ctrl` |
| `arp_ev` | 5 | accumulated | `u_smb` |
| `clr` | 4 | accumulated | `abort_clr`, `busclr_clr`, `smbrst_clr`, `alert_req_clr` |
| `cmd_dma_clr` | 1 | accumulated | `ctrl_cmd_flush` |
| `tstat` | 13 | latest value | `TSTAT` except bit 10 |
| `cxfer` | 24 | latest value | `u_ctrl` |
| `txfer` | 16 | latest value | `u_tgt.r_txfer` (8.16) |
| `pec_stat` | 17 | latest value | |
| `arp_state` | 9 | latest value | `{AR, AV, ADDR0}` |

```
clk_i:  r_ev_acc <= launch ? ev_now : (r_ev_acc | ev_now)        // accumulated part
        r_ev_any <= |ev_now | tx_ph_end | (r_ev_any & ~launch)    // tx_ph_end: 8.16
        idle_hs   = (r_ev_req_t == ack_s)
        launch    = r_ev_any & idle_hs
        r_ev_pay <= {r_ev_acc, latest values}      on launch
        r_ev_req_t <= ~r_ev_req_t                  on launch
clk_p:  req_n     = sync(r_ev_req_t), SYNC_STAGES stages ;  req_s <= req_n        // one more stage: EXTRA = 1
        ev_take   = (req_s ^ r_ev_ack_t) & ~srst_busy
        r_ev_ack_t <= req_s                        on ev_take
        r_ttx_snap <= TTX.wbin_nxt                 when ev_take             // 8.16
        INTR_STAT, CSTAT, … take r_ev_pay in the ev_take cycle
```

**Why software sees a FIFO entry no later than its event**: the Gray write pointer changes right at the edge of the push cycle. `launch` goes through `r_ev_any`, so `r_ev_req_t` changes at least one `clk_i` cycle later. The wire delay of the pointer is at most one `clk_i` cycle (14.8), so it reaches the destination no later than the request. When both change close to the same `clk_p` edge, the first stage of each synchronizer can settle to the old or the new value independently, and the pointer can be exactly one cycle later; the additional stage of `r_ev_req_t` compensates for this cycle. Without this stage, software could see `TSTOP` while the TRX FIFO still reports empty when `I2C_CLK` is faster than `PCLK`.

- `CTRL.ABORT`, `BUSCLR`, `SMBRST` and `SMB_ALERT.REQ` have a read-back copy in `clk_p`: set when software writes, cleared when the corresponding `clr` bit arrives. The effective copy in `clk_i` is cleared in place by the same `*_clr` pulse. If software writes again in exactly the cycle in which `clr` arrives, the write wins, because the I2C part has not processed the new command yet.
- A pending event does not prevent the SoC from stopping `PCLK`: `r_ev_acc` and `r_ev_pay` keep their values, and the handshake completes when `PCLK` runs again.

<p align="center"><img src="figures/fig_uw_cdc_event.svg" alt="Figure 14-3 Event transfer"></p>
<p align="center"><em>Figure 14-3 Event transfer</em></p>

The two intervals at the bottom of Figure 14-3 are the times from the point where the write pointer of TRX is visible in `clk_p` to the point where the corresponding event is in `INTR_STAT`: the pointer always arrives first.

### 14.4 `i2c_async_fifo`

<p align="center"><img src="figures/fig_async_fifo.svg" alt="Figure 14-4 Asynchronous FIFO"></p>
<p align="center"><em>Figure 14-4 Asynchronous FIFO</em></p>

| Flop | Domain | W | Update |
|---|---|---|---|
| `r_wbin`, `r_wgray` | write | AW+1 | `+1`, `b2g(r_wbin + 1)` on `push & ~full` (same edge) |
| `r_rbin`, `r_rgray` | read | AW+1 | `+1`, `b2g(r_rbin + 1)` on `(pop & ~empty) \| drain_step \| disc_step` |
| `sync(r_wgray)`, `sync(r_rgray)` | read, write | (AW+1) × `SYNC_STAGES` | |
| `r_mark` | write | DEPTH | Only when `MARK = 1`; read into the read domain like the data of `mem` |
| `r_drain`, `r_drain_to` | read | 1 + (AW+1) | Flush command |

```
full     = (r_wgray == {~rg_s[AW:AW-1], rg_s[AW-2:0]})
empty    = (r_rgray == wg_s) | r_drain | discard
level_w  = r_wbin - g2b(rg_s)          // write side: never below the actual level
level_r  = g2b(wg_s) - r_rbin          // read side: never above the actual level
flush    : r_drain <= 1, r_drain_to <= g2b(wg_s)
flush_to : r_drain <= 1, r_drain_to <= r_ttx_snap          // TTX only: rq_done of 8.16
drain_step = r_drain & (r_rbin != r_drain_to)
r_drain  <= 0  when r_rbin == r_drain_to
disc_step  = discard & ~r_drain & (r_rgray != wg_s)      // locked: drop each new entry
```

- `FIFO_STAT.CMD_LVL`, `TTX_LVL`, `STATUS.CMD_FULL` and `TTX_FULL` come from the write side. `CMD_EMPTY`, `TTX_EMPTY` = `level_w == 0`. For CRX and TRX they come from the read side.
- `mem` is written in the write domain and read asynchronously in the read domain. This path is legal because an entry is read only after `wg_s` shows that it has been written, that is, at least `SYNC_STAGES` read clock edges after the write.
- **`discard` is not part of `drain_busy`.** `drain_busy` blocks `cfg_apply` (14.2). If `discard` blocked it too, `CTRL.CMD_FLUSH`, the only command that unlocks, would never be applied while a DMAC keeps writing `CMD`.
- While locked, the write side sees an almost empty FIFO: each entry takes up space only until the read pointer passes it. Fast continuous writes can still meet `full` and get `PSLVERR` as usual when `PCLK` is faster than `I2C_CLK`.
- The flush of CMD and TTX (by software and by the engines) takes place on the read side in `clk_i`; the flush of CRX and TRX on the read side in `clk_p`.
- This works only if `DEPTH` is a power of 2, which is true for every legal value of `FIFO_DEPTH` and `TFIFO_DEPTH`. `AW` can differ between the two pairs of FIFOs.
- Soft reset: 14.5 returns both pointers to 0 while both domains are in the reset state.

### 14.5 `i2c_srst_sync`

<p align="center"><img src="figures/fig_uw_cdc_srst.svg" alt="Figure 14-5 Soft reset across two domains"></p>
<p align="center"><em>Figure 14-5 Soft reset across two domains</em></p>

```
clk_p:  r_srst_req <= 1 when CTRL.SWRST is written; <= 0 on ack_s
        srst_busy   = r_srst_req | ack_s             // CTRL.SWRST reads srst_busy
        swrst_p     = ack_s                         // the PCLK side resets only when the I2C part is already in reset
clk_i:  r_srst_ack <= req_s
        swrst_i     = req_s | r_srst_ack
```

Four phases: `req` ↑ → `ack` ↑ → `req` ↓ → `ack` ↓.

- **Mandatory order**: the I2C part enters reset first, the `PCLK` side follows. If the `PCLK` side were reset at the time of the write, the write pointer of the CMD FIFO would return to 0 while the engine is still running: the engine would see a FIFO "with data" and send old commands to the bus.
- **Masking while `srst_busy`**: `ev_take = 0`; CRX and TRX are treated as empty (a read returns `PSLVERR`); the two DMA channels issue no new request. Without this masking, the reset of `r_ev_req_t` from 1 to 0 would look like a new event and create a false interrupt.
- `swrst_p` and `swrst_i` are terms of every ICG that has flops cleared by the soft reset (15.2). The write pointers of CRX and TRX are under `cg_rxm`: if this clock were closed during the reset, only the read pointer would return to 0 and the FIFO would report old data.
- The FIFO pointers on both sides, `r_cfg_req_t`/`r_cfg_ack_t`/`r_cfg_done`, `r_ev_req_t`/`r_ev_ack_t` and `r_ev_any` all return to 0 in the interval in which both domains are in reset.
- The I2C part leaves reset before the `PCLK` side. At that time `EN = 0`, so it creates no event and no push.
- When `ASYNC_CLK = 0`: `swrst_p = swrst_i` = a 1-cycle pulse.

### 14.6 `i2c_clkmon` — wait time limit and background check

Every handshake in 14.2 and 14.5 needs a running `I2C_CLK`. If this clock dies, the next write would hold `PREADY = 0` forever and hang the whole APB bus. `i2c_clkmon` runs on `clk_p`, counts the duration of a handshake and cuts the wait when it exceeds the limit. It also checks `I2C_CLK` periodically by itself, so that a lost clock is detected even when software writes nothing.

<p align="center"><img src="figures/fig_cdc_lost.svg" alt="Figure 14-6 Loss of I2C_CLK"></p>
<p align="center"><em>Figure 14-6 Loss of I2C_CLK</em></p>

```
x_busy  = cfg_busy | srst_busy
x_start = x_busy & ~r_x_busy_d
w_now   = x_start ? {min1(LIM), 4'h0} : r_w_cnt          // 20 bits, counts down
w_hit   = x_busy & ~r_x_stall & (w_now == 20'd1)
x_stall = r_x_stall | r_bg_dead                          // CLKMON.STALL; r_bg_dead: background check, below
```

| Flop | W | Reset | Logic |
|---|---|---|---|
| `r_x_busy_d` | 1 | 0 | `x_busy` |
| `r_w_cnt` | 20 | 0 | `w_now − 1` when `x_busy & ~r_x_stall & ~w_hit`; otherwise unchanged |
| `r_x_stall` | 1 | 0 | `~x_busy` → 0; `w_hit` → 1; otherwise unchanged. One term of `x_stall` |
| `r_lost` | 1 | 0 | `lost_set` → 1; W1C → 0 (set wins). Read in `CLKMON.LOST` |
| `r_lim`, `r_bg_en` | 16, 1 | `0x0100`, 1 | write `CLKMON` |

- When `x_stall = 1`, the waiting write ends at once with `PSLVERR = 1`, and every following write that needs the I2C part also returns `PSLVERR` without waiting. Reads, and writes to registers of type `P`, still work normally.
- If `I2C_CLK` runs again, the pending handshake completes by itself, the pending background check is answered, `x_busy` and `bg_busy` return to 0 and `x_stall` clears itself. `LOST` stays until software clears it. A write that was accepted before the clock died is still applied, in the correct order; writes that got `PSLVERR` are not.
- The limit applies to the duration of one handshake, not of one APB access. While both clocks run, `x_busy` is 1 for at most (`FIFO_DEPTH` + `TFIFO_DEPTH` + 2 × `SYNC_STAGES` + 7) cycles of `I2C_CLK` plus (2 × `SYNC_STAGES` + 3) cycles of `PCLK`; the two-wire handshakes (20.5) add at most 2 cycles on each side. `16 × LIM` must be greater than this, otherwise `CLK_LOST` is reported although the clock is running (A70). Software sets `LIM = ceil((FIFO_DEPTH + TFIFO_DEPTH + 24) × f_PCLK / f_I2C_CLK / 16) + 1`, where f_PCLK is the highest frequency at which `PCLK` can run. This formula allows `FIFO_DEPTH` + `TFIFO_DEPTH` + 24 cycles of `I2C_CLK` and 16 cycles of `PCLK`, which is enough for every clock ratio.
- Longest case: the write arrives while the CMD FIFO is being drained after an abort; as soon as that drain ends, the `TX_REQ` mark is on its way (`r_rq_fly`) and TTX is drained (8.16); only then is the write applied, and its own flush command runs. Each FIFO is drained at most once completely, because `CMD` and `TTXDATA` cannot be written while `CFG_BUSY = 1`. A two-clock model (ratios 1:20 to 20:1, depths 4–32, `SYNC_STAGES` 2 and 3, random times, 0.78 million runs) does not exceed the formula above. With `PCLK` = 200 MHz, `I2C_CLK` = 50 MHz and `SYNC_STAGES` = 2, the longest run takes 302 cycles of `PCLK` with two FIFOs of depth 32 and 174 with depth 16.
- `SWRST` does not affect `CLKMON`. When `ASYNC_CLK = 0`, the register reads 0 and writes are ignored.

**Background check**. A separate pair of 1-bit toggles that carries no data:

```
clk_p:  bg_run  = r_bg_en & cfg_en                        // cfg_en: read-back copy of CTRL.EN
        bg_busy = r_bg_req_t ^ bg_ack_s                   // bg_ack_s = sync(r_bg_ack_t)
        b_now   = (bg_run & ~r_bg_run_d) ? {min1(LIM), 4'h0} : r_b_cnt     // 20 bits, counts down
        b_tick  = bg_run & (b_now == 20'd1)
        bg_lost = b_tick & bg_busy & ~r_bg_dead
        lost_set = w_hit | bg_lost                        // → r_lost, INTR_STAT.CLK_LOST
clk_i:  r_bg_ack_t <= sync(r_bg_req_t)
```

| Flop | Domain | W | Reset | Logic |
|---|---|---|---|---|
| `r_bg_run_d` | P | 1 | 0 | `bg_run` |
| `r_b_cnt` | P | 20 | 0 | `b_tick` → `{min1(LIM), 4'h0}`; `bg_run` → `b_now − 1`; otherwise unchanged |
| `r_bg_req_t` | P | 1 | 0 | toggles on `b_tick & ~bg_busy` |
| `r_bg_dead` | P | 1 | 0 | `~bg_busy` → 0; `bg_lost` → 1; otherwise unchanged. One term of `x_stall` |
| `r_bg_ack_t` | I | 1 | 0 | above; not under any ICG |

- There is one tick every `16 × LIM` cycles. At a tick at which the previous query has been answered, a new query starts; at a tick at which the previous query has not been answered, the clock is regarded as lost. In the worst case, when the clock dies right after an answer, one tick is needed to ask and one to detect, that is, `32 × LIM` cycles.
- `r_bg_dead` ensures that each loss of the clock creates only one `CLK_LOST` through this path. The handshake of a write that had started before can still set `lost_set` once more when it exceeds the limit.
- `bg_lost` sets `x_stall` through `r_bg_dead`: `LOST`, `STALL` and `CLK_LOST` rise together, as when a handshake exceeds the limit. From then on every write that needs the I2C part gets `PSLVERR` at once; no write has to wait for `16 × LIM` cycles. It does not affect `CFG_BUSY`.
- `r_bg_dead` returns to 0 only when the I2C part answers (`~bg_busy`), not when `bg_run` returns to 0. Clearing `BG_EN` while the clock is lost therefore does not clear `STALL`, and `STALL = 0` always means that the clock runs again.
- These two toggles are not cleared by `SWRST`. `EN = 0` stops the ticks; a query in progress is answered as usual.
- When the SoC stops `PCLK` to sleep (14.7), the counter stops too and continues when `PCLK` runs again, so there is no false alarm. `CTRL.EN` must be 0 before the SoC stops `I2C_CLK`.

### 14.7 Level status

Synchronized I → P with `i2c_sync2`, each bit independently: `STATUS[7:0]`, `SMBRST_ACTIVE`, `BUSMON[3:0]`, `TSTAT.DEVID_ACTIVE`, `TACK.HOLD`, `WAKE_STAT[4:0]`, `SMB_APIN.LINE`, `CMD_LOCKED`, `CTRL_WAIT` (23 bits in total), and the sources of `status_*`. P → I: `BUSMON[10:8]`.

- No logic may infer a relation between two level bits within one `clk_p` cycle: two bits that change together at the source can arrive 1 cycle apart. If several signals have to be combined, combine them on the source side, pass the result through a flop, and synchronize one bit.
- `BUSMON[10:8]` has no handshake: two consecutive writes can make `clk_i` miss the first value, and two bits that change in the same write can arrive one cycle apart. Software changes one line at a time and waits `SYNC_STAGES + 2` cycles of `I2C_CLK` between two writes.
- **`CFG_BUSY = 0` and the level bits.** A level bit that changes because of the write itself (`TACK.HOLD`, `CTRL_WAIT` after `CMD_FLUSH`, `WAKE_STAT` after a W1C) changes at the source no later than `r_cfg_ack_t`, so it reaches `clk_p` at most 1 cycle after `CFG_BUSY` returns to 0. In the very read of `STATUS` that shows `CFG_BUSY = 0`, the other bits can still have the old value; every later APB read sees the new value. Software therefore waits for `CFG_BUSY = 0` and then reads `STATUS` again.

**Three levels must not arrive before the event**. A level bit goes straight through a synchronizer, while an event has to wait for a handshake, possibly after another one that is still running. If `CTRL_ACTIVE` came directly from `owner`, software could see an idle controller while `INTR_STAT` and `CSTAT` are still empty, and wrongly conclude that the transfer was successful. The same applies to `CTRL_WAIT` when the wait for the bus ends with `BUS_TOUT` or `ABORT`. Three flops in `clk_i` hold the levels; the four flops after them only cut combinational logic:

```
ev_pend     = (|ev_now) | r_ev_any | ~idle_hs             // events not yet in clk_p; 14.3
r_ctrl_act <= ctrl_owner | ctrl_busclr | (r_ctrl_act & ev_pend)
r_tgt_act  <= tgt_active | (r_tgt_act & ev_pend)
r_ctrl_wait  <= ~wait_drop & (wait_set | (r_ctrl_wait & ev_pend & ~ctrl_owner))     // 7.10
r_ctrl_hold  <= ctrl_hold                                 // STATUS.CTRL_HOLD
r_tgt_hold   <= tgt_hold                                  // STATUS.TGT_HOLD, tgt_hold of the DMA channel
r_tack_hold  <= u_tgt.ackw                                // TACK.HOLD
r_busclr_act <= busclr & ~r_smbrst                        // STATUS.BUSCLR_ACTIVE
```

- `ctrl_hold`, `tgt_hold`, `ackw` and `busclr & ~r_smbrst` are combinational decodes of an FSM. Connecting them directly to a synchronizer breaks rule 1 of this chapter: a glitch while the FSM changes its code could be sampled as a real level. The other bits of the list above are already flops at the source: `r_busy`, `r_rw`, `r_hs_active`, `r_smbrst`, `r_devid_armed`, `r_wake`, `r_alert_low`, `r_cmd_lock`, `scl_f`, `sda_f`, and `r_scl_oe`, `r_sda_oe_out` for `BUSMON[3:2]`.
- `STATUS.CTRL_ACTIVE`, `STATUS.TGT_ACTIVE`, `status_ctrl_active_o` and `status_tgt_active_o` come from `r_ctrl_act`, `r_tgt_act`; `STATUS.CTRL_WAIT` comes from `r_ctrl_wait`. `idle_hs` goes high again only after `clk_p` has taken the payload, and the level that returns to 0 still has to pass the synchronizer, so the event is always visible first.
- **`r_ctrl_wait`.** Four terms, each for one way in which the wait begins or ends:
  - `i_go` in `wait_set`: the bit rises on the very edge at which the read pointer of CMD advances. With `ctrl_wait` alone the bit rises one `clk_i` cycle later, and software could see `CMD_EMPTY = 1` while `CTRL_WAIT` and `CTRL_ACTIVE` are both 0.
  - `wait_drop`: `CMD_FLUSH` drops the command without any event, so there is nothing to wait for. The bit returns to 0 no later than `r_cfg_ack_t`, and the read of `STATUS` after `CFG_BUSY = 0` has been seen shows 0.
  - `~ctrl_owner`: once the START is on the bus, `CTRL_ACTIVE` takes over from `CTRL_WAIT`. An event of the target or of the bus monitor that arrives then does not hold the bit at 1.
  - `ev_pend`: when the wait ends with `BUS_TOUT` or `ABORT`, the bit stays 1 until the event and `CSTAT` can be read.
- In `STATUS`, `BUSCLR_ACTIVE` and `SMBRST_ACTIVE` need no such hold: software waits for `CTRL.BUSCLR = 0`, and that bit is cleared by the very handshake that carries the event.
- An event of another block that arrives during the wait only adds one more handshake.
- With `ASYNC_CLK = 0`, an event enters `INTR_STAT` at exactly the edge at which the FSM becomes idle, so these seven flops are not needed: the levels are connected directly to the CSRs.

`TACK.DATA` is connected directly from `u_tgt.r_byte`, ANDed with the synchronized `HOLD`. `r_byte` is stable while `HOLD = 1`, and changes again only at the rising edge of SCL of the next byte, that is, after at least one SCL cycle. `HOLD` in `clk_p` returns to 0 (`SYNC_STAGES` + 1) `PCLK` cycles after `r_tack_hold`. `r_tack_hold` itself returns to 0 no later than SCL is released, because the target still waits for `TSU_DAT` after the ACK decision; after a NACK, `r_byte` does not change until the next START. The following is therefore required:

> (`SYNC_STAGES` + 1) · T_PCLK ≤ T_SCL, that is, f_PCLK ≥ (`SYNC_STAGES` + 1) · f_SCL

With 2 stages: `PCLK` from 3 MHz in Fm+, 1.2 MHz in Fm. `ACKCTL` is not used in Hs-mode. `PCLK` has a second constraint, which comes from the sleep sequence below: the SCL period is at least 8 `PCLK` cycles long. Apart from these two, the I2C bus puts no requirement on the frequency of `PCLK`.

**Sleep sequence.** `PCLK` can stop while the target still waits to be addressed; `wakeup_o` (13.6) makes the clock run again. The hardware relies on this order in software:

1. The controller is completely idle: `CTRL_ACTIVE = 0`, `CTRL_WAIT = 0` and `CMD_EMPTY = 1`. The TRX FIFO is empty, both DMA channels are disabled and not busy. With `SAFETY_LVL ≥ 1`: `SF_CTRL.CLK_EN = 0` (20.8).
2. Set `WAKE_CTRL.ADDR = 1` and `INTR_EN.TADDR = 1`, then clear `WAKE_STAT` with a W1C.
3. Wait for `STATUS.CFG_BUSY = 0`. The W1C is now effective in `clk_i`, so from here on every new address match raises `wakeup_o`.
4. Read `STATUS` twice. If the second read shows `TGT_ACTIVE = 1`, `CTRL_ACTIVE = 1`, `CTRL_WAIT = 1` or `CMD_EMPTY = 0`, do not sleep: a match just before step 3 may have been cleared by that same W1C.
5. Read `INTR_STAT & INTR_EN` without the level bits. If the result is not 0, serve the interrupt and start again from step 1.
6. The SoC stops `PCLK` only while `wakeup_o = 0`. `wakeup_o` is a level, so a match while the clock is being stopped is not missed.

**Why `CTRL_WAIT` and `CMD_EMPTY` matter too.** The `clk_i` side keeps running while `PCLK` is stopped. A START command that waits for the bus, or that is still in the FIFO, is sent as soon as the bus is free. The controller sends all commands it has and then holds SCL low to wait for the next one, which nobody can write any more; events of the controller do not raise `wakeup_o` either. The bus is stuck until another cause wakes the system. The three bits go through three separate synchronizers, so in one read they can be one `clk_p` cycle apart exactly when a command moves from the FIFO to waiting, or from waiting to running. The second read removes that case.

### 14.8 Complete table of the paths

T_P and T_I are the periods of `PCLK` and `I2C_CLK`; T_M = min(T_P, T_I). The last column is the maximum delay of the data from the source flop to the destination flop, without clock skew (14.11).

| # | Source | Direction | Bit | Crossing method (types X1–X7) | Maximum delay |
|---|---|---|---|---|---|
| C1 | `r_cfg_req_t` | P → I | 1 | `i2c_sync2` (X2) | T_I |
| C2 | `r_cfg_pay` | P → I | 40 | held stable, loaded on `cfg_apply` (X2) | T_I |
| C3 | `r_cfg_ack_t` | I → P | 1 | `i2c_sync2` (X2) | T_P |
| C4 | `r_ev_req_t` | I → P | 1 | `i2c_sync2`, `EXTRA = 1` (X3) | T_P |
| C5 | `r_ev_pay` | I → P | 128 | held stable, loaded on `ev_take` (X3) | T_P |
| C6 | `r_ev_ack_t` | P → I | 1 | `i2c_sync2` (X3) | T_I |
| C7 | `r_wgray` of CMD, TTX | P → I | 2 × (AW+1) | Gray (X5) | T_M |
| C8 | `r_rgray` of CMD, TTX | I → P | 2 × (AW+1) | Gray (X5) | T_M |
| C9 | `r_wgray` of CRX, TRX | I → P | 2 × (AW+1) | Gray (X5); T_M is also the condition for an entry to arrive no later than its event (14.3) | T_M |
| C10 | `r_rgray` of CRX, TRX | P → I | 2 × (AW+1) | Gray (X5) | T_M |
| C11 | `mem` of CMD, TTX | P → I | 17 × `FIFO_DEPTH` + 10 × `TFIFO_DEPTH` | held stable, selected by the read pointer (X5) | T_I |
| C12 | `mem`, `r_mark` of CRX, TRX | I → P | 11 × `FIFO_DEPTH` + 12 × `TFIFO_DEPTH` | held stable (X5); the destination includes the port `PRDATA` | T_P |
| C13 | `r_srst_req` | P → I | 1 | `i2c_sync2` (X7) | T_I |
| C14 | `r_srst_ack` | I → P | 1 | `i2c_sync2` (X7) | T_P |
| C15 | level status | I → P | 23 | `i2c_sync2` bit by bit (X4) | T_P |
| C16 | `BUSMON[10:8]` | P → I | 3 | `i2c_sync2` bit by bit (X4) | T_I |
| C17 | `u_tgt.r_byte` | I → P | 8 | held stable while `HOLD = 1` (X6); the destination is the port `PRDATA` | T_P |
| C18 | static configuration registers | P → I | ≈ 520 | held stable while `EN = 1`, ANDed with `core_en` (X1) | T_I |
| C19 | `r_bg_req_t` | P → I | 1 | `i2c_sync2` (14.6) | T_I |
| C20 | `r_bg_ack_t` | I → P | 1 | `i2c_sync2` (14.6) | T_P |
| C31 | `r_ttx_snap`, and `r_ttx_snap_p` with `SAFETY_LVL ≥ 1` (20.4) | P → I | AW+1, or AW+2 | held stable like C2, loaded on `rq_done` (8.16). The numbers 21–30 are for `SAFETY_LVL ≥ 1` | T_I |

Only when `SAFETY_LVL ≥ 1` (chapter 20):

| # | Source | Direction | Bit | Crossing method | Maximum delay |
|---|---|---|---|---|---|
| C21 | Second wire of `r_cfg_req_t`, `r_ev_ack_t`, `r_srst_req`, `r_bg_req_t` | P → I | 4 | `i2c_sync2` (20.5) | 0.5 T_I, also for the first wire |
| C22 | Second wire of `r_cfg_ack_t`, `r_ev_req_t`, `r_srst_ack`, `r_bg_ack_t` | I → P | 4 | `i2c_sync2` | 0.5 T_P, also for the first wire |
| C23 | parity of `r_cfg_pay` | P → I | 5 | as C2 | T_I |
| C24 | additional part of `r_ev_pay`: faults, `INFO`, parity | I → P | 41 | as C5 | T_P |
| C25 | ECC check bits in `mem` | both directions | 6 × number of entries | as C11, C12 | as C11, C12 |
| C26 | `r_win_t` | P → I | 1 | `i2c_sync2` (20.8) | T_I |
| C27 | `r_sreq`, `r_sreq_n`; `r_key_open` | P → I | 3 | `i2c_sync2` (20.11, 20.12) | 0.5 T_I |
| C28 | levels of `SF_STAT`, `SF_TEST`, `SF_INJ` | I → P | 6 | `i2c_sync2` bit by bit (20.11) | T_P |
| C29 | `r_alive`, `r_seen` of `clk_p` | P → I | 2 | `i2c_sync2` (20.8) | T_I |
| C30 | `r_alive`, `r_seen` of `clk_i` | I → P | 2 | `i2c_sync2` | T_P |

C18 additionally has about 100 bits of `SF_FEN`, `SF_SEN`, `SF_WDG`, `SF_PAD`, `SF_CLKLIM`. With `SAFETY_LVL = 2`, the destinations of C2, C5 and C18 also include the second copy; the synchronizers are not duplicated (20.9).

- **Why the Gray pointers need T_M and not the period of the receiving clock**: Gray code is safe only if at most one bit is in transit at any time. Two consecutive changes are one cycle of the **source** clock apart, so the skew between the bits must be smaller than that cycle. If the source clock is faster than the receiving clock, a limit of "one cycle of the receiving clock" is too loose.
- The paths that are held stable have at least `SYNC_STAGES` edges of the receiving clock to settle; the limit of one cycle is tighter than necessary and keeps the constraints simple.
- Every other path between `clk_p` and `clk_i` is a design error. The CDC tool must report exactly the 21 groups C1–C20 and C31, and also C21–C30 when `SAFETY_LVL ≥ 1`.

### 14.9 Reset of the two domains

| Situation | Legal | Reason |
|---|---|---|
| Assert both, with any skew | Yes | The payload resets to 0: a handshake caused by reset skew carries `idx = 0`, `strb = 0` or no event, so it has no effect |
| Release in any order | Yes | The domain that is released first sees only toggles of 0 and empty FIFOs. `EN = 0`, so the I2C part sends nothing by itself; the first write waits until the I2C part has left reset |
| Reset only one domain | **No** | The FIFO pointers of the two sides differ, and the CMD FIFO reports commands while `mem` holds old data; `EN` differs between the two sides |
| `I2C_CLK` is dead, hardware reset of both | Yes | The asynchronous reset releases SCL and SDA without a clock. When `I2C_CLK` is lost, this is the only way to release the bus |

- Each reset is released synchronously to its own clock, by a reset synchronizer at SoC level.
- Within the IP, no flop of one domain uses the reset of the other domain, and no asynchronous reset is generated from logic.

### 14.10 Verification of the clock boundary

| Group | Contents |
|---|---|
| Clock ratio | f_PCLK : f_I2C_CLK = 1:1 with sliding phase, 3:1, 1:3, 20:1, 1:20, and a non-integer ratio |
| DVFS | Change the `PCLK` frequency during a transfer; the SCL waveform must not change |
| Clock stop | Stop `PCLK` while idle, while the target is addressed, and while a handshake is running; the sleep sequence in 14.7 with the address match at every possible time. Stop `I2C_CLK` while `EN = 0`, then restart it before and after `PCLK` |
| Clock loss | Cut `I2C_CLK` without notice, while idle, during a handshake and during a transfer, with `BG_EN` = 0 and 1; check A18, A28 and `CLKMON`, then recover by restarting the clock and by a reset |
| Metastability | When `CDC_JITTER` is defined, the first stage of `i2c_sync2` randomly takes the old value when the input has just changed. Run the complete regression again with this macro |
| Soft reset | `SWRST` at random times: no false interrupt, no false START on the bus |
| Structure | CDC/RDC tool: exactly the groups of 14.8 for the given `SAFETY_LVL`, no other path |

The cycle model of this chapter (two clocks with random ratio and phase, a separate wire delay for each bit within the limits of 14.8, random loss of a clock) has been run 1161 times with 236 thousand writes, 4756 soft resets, 113 thousand event transfers and 223 thousand FIFO entries, without any error. When a measure is removed, errors appear:

| Measure removed | Error observed in the model |
|---|---|
| Additional stage of `r_ev_req_t` | The event arrives before the entry |
| Limit T_M for the Gray pointers (period of the receiving clock used instead) | The event arrives before the entry |
| The I2C part enters reset first | Garbage commands from the CMD FIFO |
| Masking while `srst_busy` | False interrupts, garbage TRX data |

The following two mechanisms have been run on separate models, with `SYNC_STAGES` 2 and 3 and ratios T_I : T_P from 1:20 to 20:1:

| Mechanism | Result |
|---|---|
| Background check | 600 runs without clock loss: no false alarm. 600 runs with clock loss at a random time: all detected, at the latest after exactly `32 × LIM` cycles, with exactly one `CLK_LOST` in each run. 700 more runs with writes in between: `STALL = 1` from the report until the clock runs again, no write is accepted in that interval, and `STALL` returns to 0 after the clock is back |
| `r_ctrl_act` holds the level | 5000 transfers: `CTRL_ACTIVE = 0` never comes before the event. Without the term `ev_pend`: 194 errors |
| `r_ctrl_wait` together with `CTRL_ACTIVE`, `CMD_EMPTY` | 64 000 random runs, about 8 million reads of `STATUS`, with target events in between: two consecutive reads never both report idle while a START command is unfinished. A single read is wrong in about 0.2 % of the cases. Without `i_go`, `wait_drop` and `~ctrl_owner`, two reads are still wrong, and the bit remains 1 after `CMD_FLUSH` |

### 14.11 Timing constraints (SDC)

The two clocks are declared separately, without any relation. Every path between the two domains is limited with `set_max_delay`, calculated from the **highest** frequency of each clock; when a clock runs slower, these limits are still correct. They correspond to the last column of the table in 14.8.

```tcl
create_clock -name PCLK    -period $TP [get_ports PCLK]
create_clock -name I2C_CLK -period $TI [get_ports I2C_CLK]
set TM [expr {min($TP, $TI)}]

# 1. All paths across the boundary: data delay <= 1 cycle of the receiving clock, no hold check
set_max_delay  $TI -ignore_clock_latency -from [get_clocks PCLK]    -to [get_clocks I2C_CLK]
set_max_delay  $TP -ignore_clock_latency -from [get_clocks I2C_CLK] -to [get_clocks PCLK]
set_false_path -hold -from [get_clocks PCLK]    -to [get_clocks I2C_CLK]
set_false_path -hold -from [get_clocks I2C_CLK] -to [get_clocks PCLK]

# 2. Gray pointers: <= period of the faster clock
set_max_delay  $TM -ignore_clock_latency -from [get_pins u_*_fifo/*r_wgray_reg*/CK] -to [get_pins u_*_fifo/*u_wsync/r_s_reg*/D]
set_max_delay  $TM -ignore_clock_latency -from [get_pins u_*_fifo/*r_rgray_reg*/CK] -to [get_pins u_*_fifo/*u_rsync/r_s_reg*/D]

# 3. Only with SAFETY_LVL >= 1: the two complementary wires of each handshake pair must arrive within
#    half a cycle of the receiving clock. -from a pin wins over -from a clock.
foreach r {r_cfg_req_t r_cfg_req_n r_ev_ack_t r_ev_ack_n r_srst_req r_srst_req_n \
           r_bg_req_t r_bg_req_n r_sreq r_sreq_n r_key_open} {
  set_max_delay [expr {0.5*$TI}] -ignore_clock_latency \
    -from [get_pins -hierarchical *${r}_reg*/CK] -to [get_clocks I2C_CLK] }
foreach r {r_cfg_ack_t r_cfg_ack_n r_ev_req_t r_ev_req_n r_srst_ack r_srst_ack_n \
           r_bg_ack_t r_bg_ack_n} {
  set_max_delay [expr {0.5*$TP}] -ignore_clock_latency \
    -from [get_pins -hierarchical *${r}_reg*/CK] -to [get_clocks PCLK] }

# 4. Truly asynchronous signals: pads
set_false_path -from [get_ports {scl_i sda_i smbalert_i}]

# 5. Functional mode
set_case_analysis 0 dft_test_en_i ; set_case_analysis 0 dft_scan_en_i
```

In Vivado, replace `-ignore_clock_latency` with `-datapath_only`.
Group 3 is a condition for SM4 not to raise false alarms: a handshake pair is considered faulty when its two wires are not complementary for two cycles in a row. The general limit of one cycle in group 1 allows the two wires to be up to one cycle apart, which is already enough for a false alarm. All other paths across the boundary, including the `TX_REQ` mark of TTX, belong to group 1.

> **Do not use `set_clock_groups -asynchronous` or `set_false_path` between `PCLK` and `I2C_CLK`.** These two commands have a higher priority than `set_max_delay`, so they remove all the limits above without an error message. The bits of a Gray pointer could then be skewed by more than one cycle, and the FIFO would fail in silicon although the STA is clean.

- After the STA, check the exception report: every path in groups 1 to 3 must have a `max_delay`, and no path may be reported as "false path" or "async group".
- The first stage of each synchronizer and the next stage are placed close together (`ASYNC_REG` on an FPGA; an adjacent placement group on an ASIC), so that the rest of the cycle is available for settling.
- Reset: `PRESETn` and `I2C_RSTn` are checked for recovery/removal against their own clocks.
- `SAFETY_LVL ≥ 1`: the synthesis tool must not merge or optimize away the redundant logic (parity, the two wires of the handshake, the two branches of the comparator, the lockstep copy). `SAFETY_LVL = 2`: the two lockstep copies are placed in two separate layout regions (20.14).

Paths `scl_oe_o`, `sda_oe_o` to the pads: no setup requirement relative to the clock; limit the skew between the two paths to ≤ 1 `I2C_CLK` cycle, to preserve tHD;DAT and tSU;DAT as calculated.

---

## 15. Clock gating

The IP stops its clocks at three levels: L1, which stops one functional group at a time with an explicit `i2c_icg` cell or with an ICG inferred by the synthesis tool; L2, leaf ICGs that the synthesis tool infers from the load enables, or that an explicit tree provides; L3, ordinary logic that keeps data and combinational logic from switching when the result is not used. Above them, the SoC can stop a whole clock domain (L0). This chapter gives the exact expressions.

<p align="center"><img src="figures/fig_cg_tree.svg" alt="Figure 15-1 Clock gating tree"></p>
<p align="center"><em>Figure 15-1 Clock gating tree</em></p>

### 15.1 `i2c_icg`

<p align="center"><img src="figures/fig_icg_cell.svg" alt="Figure 15-2 ICG cell"></p>
<p align="center"><em>Figure 15-2 ICG cell</em></p>

```systemverilog
module i2c_icg (input logic clk_i, en_i, cg_dis_i, output logic clk_o);
  logic r_lat;
  always_latch if (!clk_i) r_lat = en_i | cg_dis_i;
  assign clk_o = clk_i & r_lat;
endmodule
```

- This is a behavioral model. For ASIC synthesis, replace it with the ICG cell of the library. The TE pin of the cell is tied to 0 in the RTL; DFT insertion reconnects it (chapter 16). On an FPGA use `CG_MODE = 0`.
- `cg_dis_i = CLKGATE.CG_DIS` of the corresponding domain.
- `CG_MODE = 0`: `u_icg_*` is a direct clock connection. The enable expressions of 15.2 are still computed, and enter the enable of each flop with the template of 15.4 so that the tool infers both L1 and L2. `CG_DIS` then has no effect, because there is no explicit ICG.

### 15.2 L1 enables

| ICG | Domain | Expression of `en_i` |
|---|---|---|
| `cg_cfg` | P | `PSEL & PWRITE` |
| `cg_sw` | P | `PSEL \| sts_chg \| r_sw_d` with `r_sw_d <= PSEL \| sts_chg` (flop outside the ICG); `sts_chg` is below the table |
| `cg_mem` | P | `cmd_push \| ttx_push` |
| `cg_dma` | P | `dma_act \| r_dma_d` with `dma_act = dma0_en \| dma1_en \| ~dma0_idle \| ~dma1_idle \| (PSEL & PWRITE) \| swrst_p` and `r_dma_d <= dma_act` (flop outside the ICG) |
| `cg_bus` | I | `core_en & (r_busy \| ~r_tbuf_done \| ~scl_f \| ~sda_f \| SCL/SDA edge \| st_rst) \| (core_en ^ r_core_en_d) \| out_chg \| swrst_i` |
| `cg_ctrl` | I | `~st_idle \| (core_en ^ r_core_en_d) \| (ctrl_en & ~cmd_empty) \| abort_req \| busclr_req \| smbrst_req \| swrst_i \| sw_flush_cmd \| cmd_drain \| r_cmd_lock & (disc_step \| core_en & ~cfg_cmd_lock)` |
| `cg_tgt` | I | `start_det \| stop_det \| idle_end \| t_act \| scl_tout \| rstlow_done \| ~core_en & r_core_en_d \| soft_rst \| sw_flush_ttx \| ttx_drain` |
| `cg_smb` | I | `smbus_on & (r_busy \| start_det) \| swrst_i` |
| `cg_rxm` | I | `crx_push \| trx_push \| swrst_i`; when `ASYNC_CLK = 0` also `sw_flush_crx \| sw_flush_trx` |
| `cg_cfi` | I | `cfg_apply \| arp_addr_we \| alert_req_clr \| abort_clr \| busclr_clr \| smbrst_clr \| swrst_i`; only when `ASYNC_CLK = 1` |

**Terms that are easy to miss**. Each term below belongs to a flop that has to change while all "busy" conditions are false. Without the term, the function in the last column fails:

| ICG | Term | Without this term |
|---|---|---|
| `cg_bus` | `out_chg` | Free bus: a START and an SMBus reset do not reach the pins; the `BUSMON` override with `EN = 0` has no effect |
| | `st_rst` | SMBus reset on a free bus: the `RSTLOW` counter does not run in the cycles before `scl_f` falls |
| | `core_en ^ r_core_en_d` | `EN` disabled and enabled again while the bus is free: the bus monitor does not see the `EN = 0` interval |
| | `swrst_i` | A soft reset with `EN = 0` does not clear `PEC_STAT` |
| `cg_rxm` | `swrst_i`, flush | CRX and TRX report old entries after `SWRST` |
| `cg_sw` | `dma_done`, `lost_set` | The interrupts `DMA_DONE` and `CLK_LOST` are lost when there is no APB access |
| | `swrst_p` | A soft reset that completes when `I2C_CLK` runs again, without an APB access: `INTR_STAT` and `CSTAT` are not cleared |
| | `crx_drain \| trx_drain` | The commands `CRX_FLUSH` and `TRX_FLUSH` stop after one or two entries |
| | `line_s ^ r_line_d` | SMBALERT# changes without an APB access: `SMB_APIN.ALERT` and its interrupt do not go to 1 |
| `cg_dma` | `r_dma_d` | `r_deny_avail` is not cleared after the channel is disabled: when the channel is enabled again, it may issue no request |
| | `swrst_p` | `DMA_STAT.DONE`, `DENY`, `END` remain set after `SWRST` |
| `cg_ctrl` | `core_en ^ r_core_en_d` | The STOP watchdog keeps the value of the old timing |
| `cg_tgt` | `r_sda_oe` in `t_act` | The target pulls SDA low forever after the ACK bit of the address byte in a Device ID read |
| `cg_smb` | `swrst_i` | `ARP_STAT.AR` remains set after `SWRST` while the bus is free |

`idle_end` is part of the enable of `cg_tgt` because the target can be in `T_WAIT` (it has NACKed) with `r_addressed = 1`, and entry `0x02` is written in exactly that cycle.

The read pointer of CMD is under `cg_ctrl`, that of TTX under `cg_tgt`. These two clocks must therefore run while the FIFO is draining, even when the engine is idle; without the term `cmd_drain` or `ttx_drain`, `CFG_BUSY` is stuck at 1. The write pointers of CRX and TRX are under `cg_rxm`. `r_drain`, `r_drain_to` and the read pointers of CRX and TRX are under `cg_sw`.

`sts_chg` is the OR of the signals "status on the software side changes" that each block reports, with at most 8 terms per block: events of the controller, the target, the bus monitor and SMBus, a change of a FIFO pointer on the engine side, a level `owner`/`hold`/`active`/`bus_busy` that differs from its flop. It always includes the common terms in the first line:

```
sts_com = dma0_done | dma1_done | lost_set | swrst_p | (line_s ^ r_line_d)
ASYNC_CLK = 1 :  sts_chg = sts_com | ev_take | (synchronized level differs from its flop) | (synchronized pointer differs from the last one)
                         | crx_drain | trx_drain | (x_busy ^ r_x_busy_d) | (x_busy & ~r_x_stall)
ASYNC_CLK = 0 :  sts_chg = sts_com | (events, pointers and levels reported by each block) | ctrl_cmd_flush | tgt_ttx_flush
```

- `dma_done` depends on `dma_ack_i`, `dma_ack_type_i` and `dma_end_req_i`, which are inputs of the IP, so these paths to the ICG have only half a cycle. If this is not met, replace `dma_done` with `~dma0_idle | ~dma1_idle`: this opens earlier than necessary, never too late.
- `ctrl_cmd_flush` and `tgt_ttx_flush` are needed when `ASYNC_CLK = 0` because the write pointers of CMD and TTX are under `cg_sw`.
- `DONE`, `DENY`, `END` and `EN` of each DMA channel are under `cg_dma`, together with the other flops of the channel. Only the bit `DMA_DONE` of `INTR_STAT` is under `cg_sw`.

**If `out_chg` does not meet timing to `cg_bus`**, use a shallower expression that comes only from flops:

```
out_act = owner | ctrl_busclr | tgt_sda_oe | tgt_scl_oe | hs_active | ovrd_en | scl_oe_o | sda_oe_o | scl_cs_en_o | hs_mode_o | ufm_pp_en_o | (ufm & ctrl_en)
```

`out_act` covers `out_chg`: an output differs from its `*_nxt` only when a source is 1 or the output itself is 1. The cost is that `cg_bus` stays open the whole time the IP drives the bus, when it is already open because of `r_busy`.

`dma_idle` of each channel is `(r_state == D_IDLE) & ~end_req_i & ~r_end_ack`.

**If `sts_chg` does not meet timing with `ASYNC_CLK = 0`** (the path to the ICG has only half a cycle), use a shallower expression:

```
sw_act = PSEL | swrst_p | r_busy | ~scl_f | ~sda_f | ctrl_owner | tgt_active | (EN & CTRL_EN & ~cmd_empty) | (line_s ^ r_line_d)
       | ABORT | BUSCLR | SMBRST | ~dma0_idle | ~dma1_idle
r_sw_act_d <= {r_sw_act_d[0], sw_act}                // two flops outside the ICG
cg_sw.en_i = sw_act | r_sw_act_d[0] | r_sw_act_d[1]
```

This expression is correct because an event occurs at the latest in the first cycle with `sw_act = 0`, reaches `INTR_STAT` at the next edge and `irq_*` at the edge after that; the two delay flops keep the clock open for exactly these two edges. The cost is that `cg_sw` stays open the whole time the bus is busy. With `ASYNC_CLK = 1` this solution is not needed, because every term of `sts_chg` comes directly from a `clk_p` flop.

Flops that are **not** under an L1 ICG: all synchronizer flops, `i2c_in_filter`, `r_wake`, `r_wakeup`, `r_alert_oe`, `r_alert_low`, `r_sw_d`, `r_dma_d`, `r_core_en_d`, the handshake flops of chapter 14, the seven level flops of 14.7 (`r_ctrl_act` … `r_busclr_act`), and all flops of `u_clkmon`: the background counter must run even when there is no APB access.

**Verification done**. The cycle models of `u_bus_mon`, `u_pec`, the output stage, the DMA channel and the target timer run with the clock blocked according to the expressions above, with random stimulus, 250–400 thousand cycles per model. The condition checked is A1: in every cycle in which the clock is blocked, the next value of every flop below it must equal the current value. There was no violation. Removing each of the terms `out_chg`, `st_rst`, `core_en ^ r_core_en_d`, `swrst_i`, `r_dma_d`, `swrst_p`, `dma_done`, `r_sda_oe` in turn causes a violation every time. This is a model of the equations and does not replace assertion A1 on the RTL.

### 15.3 Leaf units (L2)

Each row is one or more units, and each unit has one enable. The names of the enables are signals from the previous chapters.

| Parent | Unit | W | Enable |
|---|---|---|---|
| `cg_cfg` | Each CSR configuration register, by word (`TIM_*`, `HS_TIM_*`, `FILTER`, `TIMEOUT`, `BUSIDLE`, `DEVID`, `TADDR2`, `TMASK`, `TADDR10`, `SMB_CTRL`, `SMB_TLOW`, `RECOV`, `UDID0–3`, `ARP_CTRL`, `INTR_EN`, `FIFO_CTRL`, `UFMCFG`) | ≤ 32 | `wr_hit[x]` and the lock condition |
| `cg_sw` | `CTRL` + command bits; `TADDR`; `TCFG` + `HSCFG`; `SMB_ALERT` + `WAKE_CTRL` + `CLKGATE` + `SMB_APIN` + `r_line_d` | ≤ 16 | write, or HW clear/write |
| | `r_intr_stat` | 28 | `swrst \| \|intr_set \| wr_intr_stat` |
| | `r_cstat` | 14 | `swrst \| \|cstat_set \| wr_cstat` |
| | `ARP_STAT[12:8]` | 5 | ARP event, W1C, `swrst` |
| | Software-side copies of `TSTAT`, `CXFER`, `TXFER`, `PEC_STAT`, `{AR, AV, ADDR0}`; only when `ASYNC_CLK = 1` | 13; 24; 16; 17; 9 | `ev_take` |
| | `irq_*`; `status_intr_stat_o`; other `status_*` | 4; 32; 10 | `nxt != q` |
| | FIFO pointers on the software side | 4 × 5 | push / pop / flush |
| none (root `clk_p`) | `CLKMON`: `LIM` + `BG_EN`; `r_w_cnt`; `r_b_cnt` | 17; 20; 20 | write; `x_busy & ~r_x_stall`; `bg_run` |
| `cg_mem` | CMD, TTX: each row | 17; 10 | `push & wptr == i` |
| `cg_dma` | Each channel: FSM + `r_req_type`; `r_deny_avail`; `EN`, `DONE`, `DENY`, `END`; configuration | 5; 6; 4; 11 | state change; `ack_seen`, or clear when not 0; HW set/clear, write, `swrst_p`; write |
| `cg_bus` | `r_idle_cnt` | 16 | `(scl_f & sda_f) ? (~bus_free \| stop_det) : (r_idle_cnt != 0)`, or `~en & (r_idle_cnt != 0)` |
| | `r_low_cnt` + `r_hit_n` | 26 | `cnt_run & (hit_now != n_max) \| ~cnt_run & (r_hit_n != 0)` |
| | `r_bit_cnt` and flags | 9 | SCL edge, `start_det`, `stop_det`, `~en` |
| | PEC: `r_crc` + `r_smp`; `r_crc_new`; `r_crc_pre`; `r_pec_stat` | 9; 8; 8; 17 | 12.2; `r_pec_stat`: `PEC_ERR \| swrst_i` |
| | Output stage | 5 | `out_chg` (11.1) |
| `cg_ctrl` | `r_state` + `r_action` + flags | ≤ 20 | a transition strobe |
| | `r_cnt` | 18 | `cnt_ld \| (cnt_run & ~cnt_hit)`: does not change after the limit has been reached |
| | `r_byte` | 8 | load or `rx_shift` |
| | Command attributes, `r_xcnt`, `r_xseq` | ≤ 20 | `cmd_pop \| byte_done \| go_idle` |
| | `r_bytes`; `r_blklen`; `r_cxfer` | 16; 8; 24 | `byte_done \| begin_addr \| i_go`; `blk_dec`; `cx_upd \| swrst` |
| | `r_wd_fs`, `r_wd_hs` | 36 | `core_en & ~r_core_en_d`: loaded once when `EN` goes to 1 |
| | `r_bft_cnt` + `r_bft_n` | 28 | `bft_on & (i_go \| go_wait \| st_wait) \| w_go \| srh_end \| sta_run` |
| `cg_tgt` | `r_state` + `r_mode` + flags | ≤ 28 | a strobe |
| | `r_cnt` | 16 | `t_act & (scl_fall \| tsu_start \| ~scl_f & ~(su_run ? su_hit : hd_ok))` |
| | `r_hd_ok`, `r_tsel`, `r_sda_oe`, `r_want` | 4 | `t_act \| g_start` |
| | `r_byte` + `r_bit_cnt` | 12 | `shift_en` or load |
| | Latched configuration; TSTAT; `r_ackcnt` + flags | 28; 13; 11 | `g_start`; `ad_ack \| soft_rst`; `ad_ack \| r_end \| tk_ack \| release_bus` |
| | `r_tx_bytes`; `r_txfer` | 16; 16 | `tx_ph_set \| tx_cnt_inc \| soft_rst`; `tx_ph_end \| soft_rst` |
| `cg_smb` | `r_text_cnt`; `r_cext_cnt` | 25; 25 | counting, or clear when not 0 |
| | ARP: FSM + `r_idx`; `r_new_addr` | 12; 7 | a strobe; `A_ADR` |
| `cg_rxm` | CRX, TRX: each row | 10; 11 | `push & wptr == i` |
| `cg_cfi` | Effective copy of each X2 register | ≤ 32 | `cfg_apply & idx == x` |
| | The three levels `ABORT`, `BUSCLR`, `SMBRST`; `REQ`; `{ADDR0_EN, ADDR0}` | 3; 1; 8 | as above, or cleared/written by hardware (14.2, 13.3, 13.5), `swrst_i` |

### 15.4 Coding template of a unit

```systemverilog
// Once per L1 group, next to its enable expression of 15.2
assign l1_ctrl = (CG_MODE == 0) ? cg_ctrl_en : 1'b1;

// Once per unit. LEAF_ICG = (CG_MODE == 2)
assign cxf_en  = cx_upd | swrst_i;                      // exact enable, written in full
assign cxf_nxt = swrst_i ? '0 : {r_blklen, r_bytes};
always_ff @(posedge clk_cxf or negedge rst_n)
  if (!rst_n)                    r_cxfer <= '0;
  else if (l1_ctrl)                                     // stage 1: common factor of the whole group
    if (LEAF_ICG | cxf_en)       r_cxfer <= cxf_nxt;    // stage 2: enable of the unit
`ifdef CG_CHECK
a_cg_cxf:   assert property (@(posedge clk) disable iff (!rst_n) !cxf_en |-> cxf_nxt == r_cxfer);
a_cg_cxf_p: assert property (@(posedge clk) disable iff (!rst_n)  cxf_en |-> cg_ctrl_en);
`endif
```

The same code is used for all three values of `CG_MODE`:

| `CG_MODE` | `clk_cxf` | `l1_ctrl` | Stage 1 ICG | Stage 2 ICG |
|---|---|---|---|---|
| 0 | root clock of the domain | `cg_ctrl_en` | inferred by the tool, from the common factor `l1_ctrl` | inferred by the tool, from `cxf_en` |
| 1 | output clock of `u_icg_ctrl` | 1 | `u_icg_ctrl` | inferred by the tool, from `cxf_en` |
| 2 | output clock of `u_cg_tree`, from the clock of the parent and `cxf_en` | 1 | `u_icg_ctrl` | `u_cg_tree` |

**`CG_MODE = 0`: why this template gives two stages.** Design Compiler creates one ICG for each group of flops with the same load enable. Here that enable is `l1_ctrl & cxf_en`. When two stages are allowed, the tool looks for the AND factor common to several leaf ICGs and moves it into a parent ICG. It can only extract a factor that **is already** in the enables; it does not create one. Each unit must therefore carry the factor of its group:

| Coding rule | Reason |
|---|---|
| Each group of 15.2 has exactly one net `l1_*`, computed in one place and passed to the submodules through ports | The common factor must be the same net. If the expression is written again in each unit, the tool may not recognize it |
| `if (l1_*)` outside, the `if` of the unit inside, with no `else` branch between the two levels | The enable of the flop is the product of the two terms; an `else` branch destroys the AND form |
| A flop of the group without a leaf enable is written `else if (l1_*) r <= nxt;` | This flop is stopped by the stage 1 ICG |
| The enable of the unit is written in full; no term is left out because "the parent has it" | The function does not depend on stage 1, and the code is correct for all three values of `CG_MODE` |
| A unit narrower than 3 flops is merged with another unit that has the same event | Below the minimum bit width the tool creates no ICG |
| A flop that belongs to no L1 group (15.2) has no `l1_*` term | It must have a continuous clock |

Because `cxf_en |-> cg_ctrl_en`, the product `l1_ctrl & cxf_en` always equals `cxf_en`: the added term `l1_ctrl` does not change the function in any cycle.

Setup for Design Compiler (Power Compiler):

```tcl
set compile_clock_gating_through_hierarchy true         ;# a group can span several modules, e.g. cg_bus
set_clock_gating_style -sequential_cell latch -positive_edge_logic {integrated} \
    -control_point before -control_signal scan_enable \
    -minimum_bitwidth 3 -max_fanout 32 -num_stages 2    ;# 2: parent ICG + leaf ICG
compile_ultra -gate_clock
report_clock_gating -multi_stage
report_clock_gating -ungated -enable_conditions
```

- The default of `-num_stages` is 1: without this option there are only leaf ICGs. `-control_point before` selects an ICG cell with a TE pin, so that DFT insertion has a pin to connect. Check the command and option names against the manual of the tool version in use.
- Sharing an enable across module boundaries needs boundary optimization to be enabled for the submodules of the group. With `SAFETY_LVL = 2`, each lockstep copy is a separate block with its own ICGs (20.14).
- **Read the report; do not assume**: each group of 15.2 needs one parent ICG in `report_clock_gating -multi_stage`. In `cg_mem`, `cg_rxm` and `cg_cfi`, the stage 1 expression is the direct OR of the leaf enables, so the simplification `(a | b) & a = a` can remove the common factor before the tool extracts it. If a group needs a parent ICG and the report does not show one, use `CG_MODE = 1`: the parent ICG is then an explicit cell.
- The enable of a parent ICG created by the tool also has only half a cycle, like that of an explicit ICG. The two shallower alternatives of 15.2 apply in the same way.

Because `CG_MODE = 2` loads at every clock edge, `CLKGATE.CG_DIS = 1` is safe only if `!en |-> nxt == q` is strictly true. This is why the first assertion is mandatory. With `CG_MODE = 0` and 1 the second assertion is mandatory for the same reason: if a leaf enable does not imply the parent enable, that load is lost.

### 15.5 Data (L3)

| Signal | Isolation |
|---|---|
| `pwdata_q`, `paddr_q` to the CSRs | `& PSEL` |
| `PRDATA` mux | 0 when `~(PSEL & ~PWRITE)` |
| `mpos` search of CRX, TRX | Evaluated only when a DMA channel is enabled with the corresponding `sel` and `pfc = 1`; otherwise its inputs are forced to 0 |
| Address comparison, `hit_*` | `rx_addr` is forced to 0 outside `byte_end` |
| `udid_b(r_idx)` | Multiplexer stable outside `A_CMP`, `A_TX` |
| Comparators of the controller | Terms not used in the current state are forced to 0 |

---

## 16. DFT

**The RTL has no DFT logic.** The IP declares four DFT ports, and in the RTL they are connected to no logic. The clock multiplexers, the reset multiplexers, the scan chains, the wiring to the TE pins of the ICGs and the gates that force the pad outputs are all inserted into the netlist by the DFT tool after synthesis. RTL simulation gives the same result for any value on these four ports.

| Port | Dir | W | Connected in the netlist after DFT insertion to |
|---|---|---|---|
| `dft_clk` | in | 1 | Clock multiplexer at the root of each domain |
| `dft_rst_n` | in | 1 | Reset multiplexer of each domain |
| `dft_scan_en_i` | in | 1 | SE pin of every scan flop, TE pin of every ICG |
| `dft_test_en_i` | in | 1 | Select pin of the multiplexers, gates that force the five pad control signals to 0 |

The RTL only has to follow these rules so that the insertion is possible:

| Item | Rule for the RTL |
|---|---|
| DFT ports | Declared in the top module and kept in the netlist after synthesis. Not read anywhere in the RTL (A14); the lint warning "unused input port" is waived for these four ports |
| Clock | Every flop uses the rising edge. Each domain has a single root point for its clock, before every ICG, where one multiplexer can be placed. A clock is not used as data |
| Reset | `PRESETn` to every `clk_p` flop, `I2C_RSTn` to every `clk_i` flop, in each domain from a single root point. When `ASYNC_CLK = 0`, `PRESETn` to all |
| Soft reset | Synchronous, through the D path. No asynchronous reset may be created from `swrst` or `core_en` |
| Latches | Only in `i2c_icg` |
| Synchronizers | `i2c_sync2`, `r_sync*` of the filters: `dont_touch`, no retiming, no merging |
| FIFO memory | `i2c_fifo_mem`: flops without reset; their initial value is never used |

The selection `clk_i = ASYNC_CLK ? I2C_CLK : PCLK` is made at elaboration (`generate`); it is not a hardware multiplexer.

---

## 17. Latency

| Path | Cycles |
|---|---|
| Pad `scl_i`/`sda_i`/`smbalert_i` → filtered level | LAT = `spklen + SYNC_STAGES + 1` `clk_i` maximum; up to 1 cycle less, depending on the position of the pad edge relative to the clock |
| Filtered level → edge, `start_det`, `stop_det` | 0 |
| Controller decision at phase count N → pad | N + 1 |
| Internal OE → pad | 1 |
| Event → `INTR_STAT` → `irq_*` | 1 → 1 (`ASYNC_CLK = 0`) |
| Event → `INTR_STAT` (`ASYNC_CLK = 1`) | 2 `clk_i` + (`SYNC_STAGES` + 2) `clk_p`; plus one handshake if the previous one has not finished |
| APB write → configuration effective | 1 (`ASYNC_CLK = 0`); (`SYNC_STAGES` + 1) `clk_i` (`ASYNC_CLK = 1`, X2) |
| FIFO read | in the access cycle, never waits |
| Loss of `I2C_CLK` without any write → `CLK_LOST` | at most 32 × `LIM` `clk_p` (`BG_EN = 1`, `EN = 1`) |
| Last event → `CTRL_ACTIVE`, `TGT_ACTIVE` read 0 (`ASYNC_CLK = 1`) | after the event has reached `INTR_STAT`: `SYNC_STAGES` + 2 `clk_i` + (`SYNC_STAGES` + 1) `clk_p` |
| Level bits of `STATUS` and `TACK.HOLD` (`ASYNC_CLK = 1`) | 1 `clk_i` + (`SYNC_STAGES` + 1) `clk_p` for the bits with their own flop in 14.7; the other bits: (`SYNC_STAGES` + 1) `clk_p` |
| Transfer abort → `r_cmd_lock` | 1 `clk_i`; `STATUS.CMD_LOCKED` another (`SYNC_STAGES` + 1) `clk_p` |
| `TTX_ACLR`: `tx_ph_end` → TTX empty on the read side | 1 `clk_i`; the pointer catches up after at most `TFIFO_DEPTH` `clk_i` |
| `TTX_ACLR`: `ev_tx_req` → a byte written after `TX_REQ` can be used | 2 `clk_i` + (`SYNC_STAGES` + 2) `clk_p` + (`SYNC_STAGES` + 1) `clk_i`, plus the number of old bytes to drop; 1 with `ASYNC_CLK = 0` |
| `SWRST` → both sides done (`ASYNC_CLK = 1`) | at most 2 × (`SYNC_STAGES` + 1) `clk_i` + 2 × (`SYNC_STAGES` + 1) `clk_p` |
| Waiting write → `PSLVERR` when `I2C_CLK` is dead | at most 16 × `LIM` + 1 `clk_p` from the start of the handshake |
| Push → the other side sees the entry | 1 (`ASYNC_CLK = 0`); 1 + `SYNC_STAGES` of the read clock (`ASYNC_CLK = 1`) |
| Write to `TACK` (ACK) → SCL released | 1 + `TSU_DAT` (plus the X2 delay when `ASYNC_CLK = 1`) |
| `scl_fall` of bit 8 → SCL held (`T_ACKW`) | 1 + 1 (output stage) |
| Multi-byte command: `f_pop` of `CNT` → first byte | +1 compared with a single command; lies within the SCL-low phase, does not lengthen the bit |
| DMA: `want` → `req`; `ack` → `req = 0`; `end_req` → `end_ack` | 1; 1; 1 |
| Address match → `wakeup_o` | 2 |
| Write to `SMB_ALERT.REQ` → `smbalert_oe_o` | 1 after `REQ` is effective in `clk_i` |
| SMBALERT# goes low → `wakeup_o` | LAT + 2 `clk_i` |
| SMBALERT# goes low → `SMB_APIN.LINE`; `ALERT`; `irq_*` | LAT + 1 `clk_i` + `SYNC_STAGES` `clk_p`; another 1; another 1 (`ASYNC_CLK = 0`: LAT + 1; + 1; + 1) |
| `EN = CTRL_EN = 1` effective in `clk_i` → `ufm_pp_en_o` | 1 |

Meaning of the timing values (0 is used as 1):

| Phase | Actual time on the bus |
|---|---|
| SCL low (controller) | `max(SCL_LOW, THD_DAT + 2)` from the time SCL is observed low; if SDA changes late because of a wait, exactly `max(SCL_LOW − THD_DAT − 1, 1)` remains after the change of SDA |
| SCL high (controller) | `SCL_HIGH` from the time SCL is **observed** high |
| Data hold | `THD_DAT` after SCL is observed low |
| Data setup after a stretch (target) | `TSU_DAT` from the time the bit is on SDA to the release of SCL |
| START, Sr, STOP | `THD_STA`, `TSU_STA`, `TSU_STO` |
| Bus free | `TBUF` after a STOP; `IDLE_VAL` without a STOP |

---

## 18. Flop inventory

Estimated from the register tables above, `FIFO_DEPTH = TFIFO_DEPTH = 16`, default parameters. This is not a synthesis result.

| Block | Flop | Includes |
|---|---|---|
| Filter | 39 | three filters, 13 flops each |
| `u_bus_mon` | 54 | including `r_core_en_d` (chapter 3) |
| `u_ctrl` | 184 | FSM and flags ≈ 30; `r_cnt` 18; `r_wd_*` 36; `r_bft_*` 28; `r_byte` 8; byte sequencer 15; `r_bytes`, `r_blklen`, `r_cxfer` 48 |
| `u_tgt` | 150 | FSM and flags ≈ 44; `r_cnt` 16; `r_byte`, `r_bit_cnt` 12; latched configuration 28; TSTAT 13; 8.16: 37 |
| `u_pec` | 43 | `r_smp`, `r_addr_ph`, three CRCs 24, `r_pec_stat` 17 |
| `u_smb` | 70 | timers 50, ARP 19, `r_ara` |
| `u_wake` | 8 | `r_wake` 5, `r_wakeup`, `r_alert_oe`, `r_alert_low` |
| `u_dma_ch*` | 23 | two channels × 11; `r_dma_d` |
| FIFO pointers, marks | 72 | |
| FIFO memory | 768 | `FIFO_DEPTH` × 27 + `TFIFO_DEPTH` × 21 |
| `u_regs` | ≈ 893 | configuration ≈ 754 (of which `UDID` 128); `INTR_STAT`, `INTR_EN`, `CSTAT`, `SMB_APIN` and the other flags |
| Output stage, status | 48 | `status_intr_stat_o` 32 |
| **Total** (`ASYNC_CLK = 0`) | **≈ 2350** | |
| Additional with `ASYNC_CLK = 1` (default) | ≈ +685 | `i2c_clkmon` 68, event payload 128 + accumulation 50, the seven level flops of 14.7 7, software-side copy of `TXFER` 16, configuration payload 40, `r_ttx_snap` 5, effective copies ≈ 155, Gray pointers and synchronizers ≈ 120, `r_drain`, `r_drain_to` 24, handshake toggles and their synchronizers ≈ 20, level synchronizers ≈ 52 |

For other depths, each entry of CMD and CRX adds or removes 27 flops, and each entry of TTX and TRX 21 flops, not counting pointers and marks. A SoC that uses only one role can set the depth of the other role to 4: 324 flops fewer without the controller role, 252 flops fewer without the target role.

With `SMBUS_EN = 0`, `u_pec`, `u_smb`, `u_alert_filt` and the SMBus CSRs are removed, about 43 + 70 + 13 + 200 flops.

This table is for `SAFETY_LVL = 0`. Additions of level 1 (≈ 1100 flops) and level 2 (≈ 4200 flops): 20.13.

---

## 19. RTL rules, assertions and implementation order

### 19.1 RTL coding rules

1. Synthesizable SystemVerilog; one module per file with the same name; file list in dependency order.
2. FSM: enum in the package; `unique case`; the `default` branch goes to the idle state.
3. Separate `*_nxt` (combinational) and flops. One `always_ff` per unit (15.4).
4. Decisions are written as flat strobes that exclude each other, as in the tables of chapters 7 and 8; no nested conditions in the flop block.
5. Asynchronous, active-low reset for every flop except `i2c_fifo_mem`.
6. **Time counters are compared only with `==`**. Do not use `>=`, `>`, `<=`, `<` with any counter in the table of 19.4. The result of the comparison is named `*_hit`; apart from these signals, the counter appears in no other comparison, except `cnt_is0`. There is no addition on the path from the counter to the comparison: every `+1` is on the static configuration path or precomputed into a flop (such as `r_wd_*`). For `==` to be always correct, each counter starts at a value that does not exceed the limit, changes by exactly 1 each time, has a limit that is stable during the whole count or is read only at the load, and stops at the limit until the corresponding action is performed.
7. A function disabled by a parameter is removed with `generate`, and its outputs are tied to constants.
8. Do not use `#delay`, `initial` or `casex`.

### 19.2 Mandatory assertions

| # | Assertion | Where |
|---|---|---|
| A1 | `!en \|-> nxt == q` for every unit; `en_leaf \|-> en_parent` | all modules, `CG_CHECK` |
| A2 | `!(scl_oe_o & scl_cs_en_o)` | top |
| A3 | `ctrl_owner \|-> !(tgt_scl_oe \| tgt_sda_oe)` up to the pad | top |
| A4 | After `tarb`: `!tgt_sda_oe & !tgt_scl_oe` until `start_det`/`stop_det` | `i2c_tgt` |
| A5 | `st_ackw \|-> r_mode == M_RX & ~hs_active & ~nostretch`, unless `nostretch` has just changed | `i2c_tgt` |
| A6 | `r_xseq != SQ_SGL \|-> own_bus`; `SQ_DATA \|-> r_xcnt != 0` | `i2c_ctrl` |
| A7 | Each `owner` 1 → 0 that is not caused by `go_idle`: exactly one `ev_cmpl` | `i2c_ctrl` |
| A8 | `crc_en \|-> !(bit_cnt inside {0, 9})`; the residue is 0 after a PEC sent by the IP | `i2c_pec` |
| A9 | Gray vectors: at most 1 bit changes per cycle | `i2c_async_fifo` |
| A10 | `r_cfg_pay` stable while `cfg_busy`; `r_ev_pay` stable while `~idle_hs` | chapter 14 |
| A11 | No event is lost: every `ev_now[i]` leads to `INTR_STAT[i]` | `i2c_evt_sync` |
| A12 | `(dma0_en \| dma0_busy) & (dma1_en \| dma1_busy) \|-> sel0 != sel1` | `i2c_regs` |
| A13 | After `alert_req_clr`: `ara_rdy = 0` in the next cycle | `i2c_smb` |
| A15 | `cnt_hit` holds until the phase is left: `cnt_run & cnt_hit & ~cnt_ld \|=> $stable(r_cnt)` | `i2c_ctrl`, `i2c_tgt` |
| A16 | The limit is stable during a count: `cnt_run & ~cnt_ld \|=> $stable(cnt_lim)` | all counters of type A (19.4) |
| A17 | An SCL-low phase that does not wait for a command lasts exactly `max(SCL_LOW, min1(THD_DAT) + 2)` cycles from the fall of `scl_f`, for every register value | `i2c_ctrl`, simulation only |
| A18 | The APB never hangs: `PSEL & PENABLE` leads to `PREADY` within `16 × LIM + 2` cycles | top, `ASYNC_CLK = 1` |
| A19 | The entry arrives before the event: on `ev_take`, the synchronized write pointer of CRX/TRX is not older than the pointer at the time of the event | `i2c_evt_sync` |
| A20 | `srst_busy \|-> !ev_take`; `r_cfg_req_t`, `r_ev_ack_t` are 0 when `swrst_p` | chapter 14 |
| A21 | `r_cmd_lock \|-> cmd_empty`; `sw_flush_cmd & r_cmd_lock & ~cmd_flush \|=> cmd_empty` | `i2c_ctrl`, FIFO |
| A22 | The first address entry of a frame has `TAG = 2'b01`, or `2'b11` if the same transaction addressed another device first. It is followed by exactly one `TAG_STOP` entry before the first address entry of the next frame, unless there is a `~en` (including the safe state), `soft_rst` or TRX flush in between | `i2c_tgt` |
| A23 | `end_entry \|-> trx_free1` | `i2c_tgt` |
| A24 | Transmit data is fresh: with `ttx_aclr & ~nostretch`, except for Quick (`quick_rd` with a 7-bit address after a START): every TTX byte popped in a read was pushed after the `clk_p` edge that set `INTR_STAT.TX_REQ` of that same read | top, simulation only |
| A25 | The DMA does not block: `en & sel_trx & (avail != 0) & (tgt_hold \| avail == DEPTH-1) & ~blocked & (r_state == D_IDLE) & ~ack_i \|=> req_o` | `i2c_dma_ch` |
| A26 | `PSEL & PENABLE & ~PWRITE \|-> PREADY` | top |
| A27 | The status does not arrive before the event: the falling edge of `STATUS.CTRL_ACTIVE` or `TGT_ACTIVE` occurs only when every `ev_now` of that transfer is already in `INTR_STAT`, `CSTAT` | top, `ASYNC_CLK = 1` |
| A28 | `bg_run` stays 1 while `clk_i` stands still leads to `lost_set` and `x_stall = 1` within `32 × LIM` cycles of `clk_p`; `clk_i` runs \|-> `!bg_lost` | `i2c_clkmon` |
| A29 | `st_wait & bft_on` lasts no longer than `TOUT_VAL × {1, 4, 16}` cycles; `w_tout \|-> ~w_go` | `i2c_ctrl` |
| A30 | `idle_end & r_addressed \|-> trx_push & (end_wdata[1:0] == 2'b10)`, and `\|=> ~active` | `i2c_tgt` |
| A31 | `u_ctrl` uses Hs timing (`r_tsel_hs`) only when `hs_active = 1`; after a `K_MC` sent by the IP, `hs_active = 1` | top |
| A32 | `bus_free \|-> ~r_bit_valid & ~hs_active` | `i2c_bus_mon` |
| A33 | After `stop_det` with `r_busy = 0`: `bus_free` goes high after exactly `tbuf_lim + 1` cycles of SCL = SDA = 1, independent of `idle_val` | `i2c_bus_mon` |
| A34 | `w_bc_go \| w_rst_go` leads to exactly one of: `go_wait` followed by `w_go` or `w_tout`; `bc_abort`; `sw_flush_cmd`; `~en`. No START command disappears without a START, `CMPL`, `USER_ABORT` or a write of `CMD_FLUSH` | `i2c_ctrl` |
| A35 | `abort_req`, `busclr_req`, `smbrst_req` do not stay 1 forever: after going to 1 there is always a `*_clr`, as long as `core_en` and the clock are active and SCL is not held | `i2c_ctrl` |
| A36 | `bd_tx \|-> $onehot({bd_nack, bd_tx_end, bd_to_wait})`; MC and SB bytes: `bd_to_sr` | `i2c_ctrl` |
| A37 | The target releases SDA within the SCL-low phase: `(st_idle \| st_wait) & r_sda_oe \|-> ~scl_f`, when `THD_DAT` is shorter than the SCL-low phase on the bus | `i2c_tgt` |
| A38 | After `SWRST` all four FIFOs are empty: `r_wbin == r_rbin` in the first cycle with `~srst_busy` | FIFO |
| A39 | `mode_a10 & ad_ack \|=> ~r_gc & ~r_addr1_hit & (r_slot == 0) & ~r_rw` | `i2c_tgt` |
| A14 | No signal in the RTL reads `dft_clk`, `dft_rst_n`, `dft_scan_en_i` or `dft_test_en_i` (chapter 16) | structural check |
| A40 | Safe state: `flt & SF_SEN` in `clk_i` leads to `~scl_oe_o & ~sda_oe_o & ~scl_cs_en_o & ~ufm_pp_en_o & ~smbalert_oe_o` within 3 cycles, and holds until `safe_clr` | `i2c_sf_fcu` |
| A41 | `sf_fault_p_o`, `sf_fault_i_o` ∈ {`2'b01`, `2'b10`}; `r_safe != r_safe_n` | `i2c_sf_fcu` |
| A42 | No fault injection and no forced value: every `flt_*` is 0, except `flt_lock`, `flt_wdg`, `flt_pad`, `flt_bus_dat` when the testbench causes them on purpose | top |
| A43 | `^{flops of the group, r_sp} == 0` and `^{lane, r_xp} == 1` in every cycle | all modules with parity |
| A44 | `i2c_sf_edc`: decode(encode(d, p), p) = `{d, ok}`; flip 1 bit → `ce` and correct `d`; flip 2 bits → `ue` | `i2c_sf_edc`, formal proof |
| A45 | `ue \|-> ~cmd_pop & ~ttx_pop`: a damaged entry never reaches an engine | CMD and TTX FIFOs |
| A46 | An invalid two-wire pair lasts at most 1 consecutive cycle | chapter 14 |
| A47 | `core_en & (r_scl_oe \| r_sda_oe_out) \|-> right \| r_rt[0] \| r_rt[1]` | `i2c_sf_buschk` |
| A48 | `~apb_ok \|->` no CSR flop is changed by the APB, no FIFO push or pop from the APB | `i2c_regs` |
| A49 | Comparators: `r_dt == ~r_dc`; `r_dt == 0` without fault injection | `i2c_sf_cmp` |
| A50 | The second copy loads the payload before the sender changes it: `r_cfg_pay`, `r_ev_pay` are stable from `req` until the second copy applies them | `i2c_sf_lsp` |
| A51 | `~r_key_open \|-> ~inj_x` for every `x`, after `SYNC_STAGES` + 1 cycles in `clk_i` | `i2c_sf_inj` |
| A52 | There is no path from the second copy and the checkers to the engines other than `r_safe`, `ue` and `dma_pe` | structural check |
| A53 | `cdc_err \|-> ~cmd_push & ~ttx_push & (wr_hit == 0)`, and no CSR flop changes | `i2c_regs`, every `SAFETY_LVL` |
| A54 | `~core_en & ~swrst_i \|=> $stable(r_cxfer)` | `i2c_ctrl` |
| A55 | `bc_miss \|-> ~sda_f`, and SDA at the pad has been low for at least `r_wd_fs` − LAT − 1 cycles after its release | top, simulation only |
| A56 | `r_ttx_hide \|-> ~ttx_pop`; `r_rq_fly \|-> ~cfg_apply`; `r_rq_fly` returns to 0 while both clocks run | `i2c_tgt` |
| A57 | Without fault injection: `r_c2_v \|-> (u_pec.r_crc == r_c2)` | `i2c_sf_buschk` |
| A58 | Without fault injection: `flt_scl_ph = 0` for all values of `TIM_*`, `HS_TIM_*`, also with stretching, clock synchronization and several controllers | `i2c_sf_buschk` |
| A59 | `ASYNC_CLK = 0`: the bits `CDC_ERR`, `CLK_RATIO`, `CLK_LOST`, `RST_ERR`, `LS_I` of `r_fstat` are always 0; `sf_fault_i_o == sf_fault_p_o` | `i2c_sf_fcu` |
| A60 | `r_inj_pend` with an `ID` that does not exist in the configuration returns to 0 in the next cycle | `i2c_sf_inj` |
| A61 | Every valid pair (`ID`, `ARG`) of 20.12 makes exactly one check report a fault, with the right `INFO` | `i2c_sf_inj`, simulation only |
| A62 | `^{bits of the byte lane, r_xp} == 1` in every cycle, also for the status registers | `i2c_regs` |
| A63 | Time at which the target pulls SCL: `$rose(u_tgt.scl_oe)` occurs only exactly 1 cycle after an `scl_fall`; `r_scl_oe` of the output stage rises exactly 1 cycle later | top |
| A64 | After it has released SCL, the controller does not pull it again before `scl_f = 1` | `i2c_ctrl` |
| A65 | DMA handshake: `req_o & ~ack_i & ~clr \|=> req_o & $stable(req_type_o)`; `$rose(req_o) \|-> $past(~ack_i)` | `i2c_dma_ch` |
| A66 | Each time `TACK.HOLD` becomes 1 it ends with exactly one of: a write to `TACK`, a timeout, `~core_en`, `soft_rst` | `i2c_tgt` |
| A67 | Right after the IP is enabled, the bus counts as busy: `$rose(core_en) \|=> r_busy`, and `r_busy` stays 1 until `stop_det` or `idle_end` | `i2c_bus_mon` |
| A68 | `r_c2_ok \|-> r_c2_seen & u_tgt.r_addr_seen`: both sides agree that the transaction already has a real address wherever the comparison is active (20.7) | `i2c_sf_buschk` |
| A69 | Every flop of the blocks in 20.6 belongs to exactly one parity group, or is listed in the table of flops that are in no group | structural check on the netlist |
| A70 | `clk_i` runs and `LIM` follows the formula in 14.6 `\|->` `!w_hit`, for every FIFO depth and clock ratio, with the write arriving at any point of `cmd_drain`, `ttx_drain`, `r_rq_fly` | `i2c_clkmon` |
| A71 | `BC_FAIL` is set only together with `BUSCLR_DONE`: `cstat_set[CS_BC_FAIL] \|-> ev_bcdone`; no result yet when the SMBus reset follows: `bc_to_rst & ~bc_abort \|-> ~ev_bcdone & ~busclr_clr` | `i2c_ctrl` |
| A72 | UFm, target: `ufm \|-> ~tgt_scl_oe & ~tgt_sda_oe & !(r_state inside {T_HOLD, T_ACKW, T_TX, T_TXACK})` | `i2c_tgt` |
| A73 | `ufm_pp_en_o \|-> $past(cfg_ufm_en) & ~scl_cs_en_o & ~hs_mode_o`; target role: `ufm & ~ctrl_en & ~ctrl_owner \|=> ~ufm_pp_en_o & ~scl_oe_o & ~sda_oe_o` | top |
| A74 | UFm, controller: `ufm & own_bus & ack_bit & st_high \|-> ~sda_oe`; `ufm \|-> ~ev_nack & ~r_dir_rd & ~busclr & ~ev_bcdone` | `i2c_ctrl` |
| A75 | `smbalert_oe_o \|-> $past(core_en & tgt_en & smbus_on & alert_oe_cfg & alert_req)`; `alert_req_clr \|=> ##1 ~smbalert_oe_o` without a new write of `REQ = 1` | `i2c_wake` |
| A76 | `$rose(line_s) \|=> r_alert`, also together with a W1C; `r_alert & r_alert_ie \|=> irq_o & irq_ctrl_o` | `i2c_regs` |
| A77 | `w_go \|-> scl_f & sda_f & ~r_busy`; `core_en & ~scl_f \|=> r_busy`, except together with `idle_hit` | `i2c_ctrl`, `i2c_bus_mon` |
| A78 | `sw_flush_cmd & (st_idle \| st_wait) & ~soft_rst \|=> ~st_wait & ~st_sta`; after `sw_flush_cmd`, the next START of the IP belongs to a command written after the flush | `i2c_ctrl` |
| A79 | `C_STA` and `C_SR_B` have no more than `r_wd_*` cycles with SCL = SDA = 1; `C_P_W` with SCL high lasts no longer than `r_wd_*` cycles | `i2c_ctrl` |
| A80 | A transaction with only a read address followed by a STOP or Sr: no `ev_tarb`; `ev_quick \|-> ~r_gc & ~r_a10` | `i2c_tgt` |
| A81 | The D input of the first stage of each `i2c_sync2` is connected directly to the Q output of a flop of the source domain | structural check |
| A82 | `w_go \|=> r_bft_cnt == {6'd0, r_wd_fs}`, also when `bft_hit` is true in the same cycle. Cover: `w_go & bft_hit` with `r_bft_n` = 0 and not 0 | `i2c_ctrl` |
| A83 | `wait_drop \|=> ~r_ctrl_wait`; `i_go \|=> r_ctrl_wait`; `ctrl_owner & ~st_sta \|=> ~r_ctrl_wait`. No two consecutive reads of `STATUS` both show `CMD_EMPTY = 1`, `CTRL_WAIT = 0`, `CTRL_ACTIVE = 0` while a START command has been written and has neither ended nor been dropped, with an SCL period ≥ 8 `clk_p` cycles | `i2c_evt_sync`; top, `ASYNC_CLK = 1` |
| A84 | `tgt_scl_tout \| tg_tout \|=> ~r_expt_v`. Without fault injection: `flt_bus_dat = 0` when an external controller continues the byte after `SCL_TOUT` or `TEXT_TOUT` | `i2c_sf_buschk` |
| A85 | `st_addr \|-> r_mode == M_RX`, therefore `a_end \|-> ~mode_a10`. Cover, with `TADDR10.EN = 1`: a matching 10-bit header, then (a) a second byte that does not match, (b) a STOP, (c) an Sr, followed by a 7-bit read, a 7-bit write and a general call; each frame after a START and after an Sr | `i2c_tgt` |
| A86 | `bc_early \|-> ~r_bc_round`; in round 2, a STOP is tried only after `byte_done`. With a transmitting target that is not broken, a bus clear with `BC_EARLY = 1` ends without `BC_FAIL`, from every bit and for every data value | `i2c_ctrl` |
| A87 | `tx_cnt_inc \|->` the byte just completed was loaded by `h_load \| l_ttx` and is not the PEC. At `tx_ph_end`, `tx_bytes_n` equals the number of data bytes taken from TTX that have passed the ninth pulse. Cover: `l_unf` with `NOSTRETCH = 1`, `l_ff`, `h_ff`, PEC | `i2c_tgt` |
| A88 | `CLKMON.STALL == (r_x_stall \| r_bg_dead)`; `lost_set \|=> x_stall`, unless the I2C part answers in that very cycle; `x_stall \|-> !(cmd_push \| ttx_push \| cfg_acc)`; `clk_i` running again leads to `!x_stall` | `i2c_clkmon`, `i2c_regs` |
| A89 | `trx_push & (trx_wdata[9:8] == TAG_STOP) \|->` `trx_wdata[7]` is 1 if and only if `trx_lost` occurred between `new_txn` and this very cycle; `trx_wdata[7] \|-> ~trx_wdata[10]`; `trx_lost & ~txn_clr \|=> r_frm_ovf`; `new_txn \|=> ~r_frm_ovf`. Cover: `0x80`, `0x81`, `0x82`; two consecutive frames in TRX, one with and one without bit 7 | `i2c_tgt` |
| A90 | `tack_wr & ~(run & st_ackw & ~r_ack_go) \|-> ~tk_ack & ~tk_nak`. Cover: `tack_wr` in the same cycle as `tg_tout`, `scl_tout`, `r_ackw`; in `T_WAIT`; during the hold of the next frame | `i2c_tgt` |

### 19.3 Proposed implementation order

Each step must keep the regression of the previous steps passing. Steps 1–8 run with `ASYNC_CLK = 0`, `CG_MODE = 0`, so that functional errors are not mixed with errors of the clock boundary or of the clock gating.

| Step | Contents | Depends on |
|---|---|---|
| 1 | Package, synchronous FIFO with two depths, CSRs (storage and read-back), 32-bit `INTR`, output stage | — |
| 1a | Filters, bus monitor, FSM and phase counter of the controller, FSM of the target; single-byte commands, Hs-mode, bus clear | 1 |
| 2 | Target: 4 slots + masks, arbitration, `T_ACKW`, `TACK`, AACK, Quick, end entries, free bus without a STOP (`idle_end`), `TTX_ACLR`, `TXFER` | 1a |
| 3 | `i2c_pec`; PEC in the target (including `r_pec_res`) and in single commands of the controller | 1a, 2 |
| 4 | Controller: `r_xseq`, `CNT`, `BLK`, `QUICK`, `CXFER`; UFm: masks of chapter 3, E10, `no_arb`, `r_pp_en` | 3 |
| 5 | Timers, STOP after a timeout, early end of the bus clear, `C_RST`, canceling a bus clear, CMD FIFO lock, limit of the wait for a free bus (7.19), limit of the START phase (7.20) | 1a |
| 6 | `i2c_smb`: ARA, ARP; SMBALERT# pin (13.7) | 2, 3 |
| 7 | 10-bit address | 2 |
| 8 | Two DMA channels, `i2c_wake` | 1, 2 |
| 9 | `ASYNC_CLK = 1`: chapter 14 (including `i2c_clkmon`); run the complete regression again with several clock ratios (14.10) | 1–8 |
| 10 | Clock gating L1, L2 and the A1 assertions | 1–9 |
| 11 | Check the RTL rules of chapter 16 and the four unconnected DFT ports | 10 |
| 12 | Functional safety, chapter 20. Level 1: CSRs and lock, `i2c_sf_fcu`, then each checker together with its fault injection. Level 2: lockstep last. Run the complete regression again with `SAFETY_LVL` = 0, 1, 2 | 1–11 |

### 19.4 Time counters and the `==` comparison

Complete list. Type **A** counts up and stops at the limit; it is used when the limit is locked during operation. Type **B** counts down from the limit to a constant; it is used when the limit can change during operation: the limit is read only in the load cycle.

| Counter | Block | W | Type | Runs from → to | Comparison |
|---|---|---|---|---|---|
| `r_cnt` | `i2c_in_filter` | 8 | B | `spklen` → 0 | `cnt_now == 0` |
| `r_idle_cnt` | `i2c_bus_mon` | 16 | A | 0 → `min1(IDLE_VAL)` or `tbuf_lim` (5.3) | `idle_hit`, `tbuf_hit` |
| `r_low_cnt` | `i2c_bus_mon` | 24 | B | `lim` → 1 | `cnt_now == 1` |
| `r_cnt` | `i2c_ctrl` | 18 | A | 2 or 3 → `cnt_lim` | `cnt_hit`; in `C_LOW` also `r_cnt == SCL_LOW` (`r_low_seen`, 7.6) |
| `r_bft_cnt`, `r_bft_n` | `i2c_ctrl` | 24 + 4 | B | `min1(TOUT_VAL)` → 1, repeated 1, 4 or 16 times; in `C_STA`, `C_SR_B`: `r_wd_*` → 1 | `r_bft_cnt == 1`, `r_bft_n == 0` |
| `r_cnt` | `i2c_tgt` | 16 | A | 1 or 2 → `min1(THD_DAT)`; 1 → `min1(TSU_DAT)` | `hd_hit`, `su_hit` |
| `r_text_cnt`, `r_cext_cnt` | `i2c_smb` | 24 | A | 0 → `min1(limit) × 256` | `[23:8] == min1(limit)` |
| `r_w_cnt`, `r_b_cnt` | `i2c_clkmon` | 20, 20 | B | `min1(LIM) × 16` → 1 | `w_now == 1`, `b_now == 1` |
| `r_wdg_cnt` | `i2c_sf_buschk` | 24 | B | `min1(VAL) × 256` → 1 | `r_wdg_cnt == 1` |
| `r_ph_cnt` | `i2c_sf_buschk` | 16 | B | `min1(SCL_LOW)`, `min1(SCL_HIGH)` or `min1(THD_STA)` → 1 | `ph_now == 1` |
| `r_p_cnt` (two instances) | `i2c_sf_buschk` | 8 | B | `min1(LIM_FS)` or `min1(LIM_HS)` → 1 | `p_now == 1` |
| `r_win_cnt` | `i2c_sf_clkchk` | 16 | B | `min1(WIN)` → 1 | `r_win_cnt == 1` |
| `r_ck_cnt` | `i2c_sf_clkchk` | 16 | A | 0 → `MAX` | `== MIN` (sets flag `r_ck_min`), `== MAX` |

**Not covered by this rule**, because these are not times: FIFO level against threshold, `avail` against `BLK`, block byte count against `BLK_MAX`, `clamp()`. A level can jump by several units in one cycle, or can already be above the threshold when the threshold is written, so `==` would be wrong there.

**Trade-offs of `==`**

| | `==`, stops at the limit | `>=` |
|---|---|---|
| Area, logic depth | XNOR + AND tree, no carry chain | Carry chain or prefix tree |
| Number of comparators in the controller | 2 | 9 |
| Switching while a phase is extended | The counter stands still | The counter runs until it saturates |
| A bit flip moves the counter past the limit (SEU) | The phase lasts until the counter wraps around: 2^18 cycles in the controller, 2^24 in the long timers | The phase ends at once, too early |
| The limit changes during a count | Must be prevented by design (latched `r_tsel*`, or type B) | Correct by itself |
| `SCL_LOW < THD_DAT + 2` | The phase lasts `THD_DAT + 2`, thanks to `r_low_seen` | The phase lasts `THD_DAT + 2` |

Row about bit flips: the IP always leaves the phase because the counter wraps around; tTIMEOUT (`TIMEOUT`) is the second layer of protection for the bus. With `SAFETY_LVL ≥ 1`, the watchdog and the bus checker (20.7) see the extended phase or the wrong number of pulses; with `SAFETY_LVL = 2`, lockstep sees the flip within a few cycles after it has changed an output.

**Verification done**: the cycle model of this solution runs in parallel with a model that uses `>=` comparisons, with random stimulus; all outputs are identical in every cycle.

| Counter | Number of cycles compared | Differences |
|---|---|---|
| Controller (all kinds of phase end) | 7.0 million | 0 |
| Filter, limit changes at any time | 25.7 million | 0 |
| Bus idle, tBUF | 6.4 million | 0 |
| SCL timeout, SDA timeout, SMBus reset | 12.6 million | 0 |
| Target, tHD;DAT and tSU;DAT | 3.6 million | 0 |
| TEXT, CEXT | 32.9 million | 0 |

`r_low_seen` has been checked separately with a full sweep of `THD_DAT` = 0–39, `SCL_LOW` = 0–59, both ways of entering the phase and three command waiting times: the length of the low phase is always `max(SCL_LOW, min1(THD_DAT) + 2)`. The counter `r_bft_cnt` has been checked with `TOUT_VAL` = 0–39, three `BFT` values, and `bus_free` rising before, at and after the limit. `tbuf_lim` has been swept with `TBUF` = 0–59, `0xFFFE`, `0xFFFF` and `IDLE_VAL` = 0–79: after a STOP, the waiting time depends only on `TBUF`.

The rules for generating a START (`r_busy` on SCL low, `w_go`, `w_flush`, 7.13, 7.19, 7.20) have been checked with a cycle model of `u_bus_mon` and the START–STOP path of `u_ctrl`: 6000 runs, 4.2 million cycles, 13 716 STARTs, with line levels, `CMD_FLUSH`, `ABORT` and SMBus reset at random times, and SDA stuck high in 5 % of the runs. No START was generated while a line was low or from a command that had been flushed, no wait exceeded `BFT`, and the controller always returned to `C_IDLE`. Without the new terms, the same stimulus gives 5465 STARTs with a line low, 4458 commands that survive a `CMD_FLUSH` and 71 runs that hang in `C_STA`. `tarb` in the first bit has been checked with 40 000 byte pairs of two targets: the loser never pulls SDA after the loss.

Counter-check: if only the `>=` signs are replaced by `==` while the counter still runs to saturation as in the reference model, 201 of 203 controller runs give wrong results. This is a verification on models and does not replace RTL simulation.

---

## 20. Functional safety mechanisms

This chapter describes the functional safety mechanisms. They exist only when `SAFETY_LVL ≥ 1`; 20.9 only when `SAFETY_LVL = 2`. With `SAFETY_LVL = 0`, everything here is removed with `generate`, the outputs are tied to 0 (10.5), and the netlist is identical to an IP without this chapter.

### 20.1 Organization

<p align="center"><img src="figures/fig_uw_sf_blocks.svg" alt="Figure 20-1 Safety mechanisms in the two clock domains"></p>
<p align="center"><em>Figure 20-1 Safety mechanisms in the two clock domains</em></p>

```
apb_i2c
├── u_sf_apb     : i2c_sf_apbchk    clk_p  checks APB requests, creates PRDATACHK, PREADYCHK, PSLVERRCHK      (20.2)
├── in u_regs                       clk_p  parity flops of the CSRs, continuous checker                       (20.3)
├── u_*_enc, u_*_dec : i2c_sf_edc   combinational: ECC encoder and decoder, one pair per FIFO                 (20.4)
├── in u_cfg_sync, u_evt_sync, u_srst, u_clkmon      two-wire handshakes, payload parity                      (20.5)
├── in every block with an FSM or byte counter       parity of the state flops, 21 groups                     (20.6)
├── u_sf_bus     : i2c_sf_buschk    clk_i  bus checker, second PEC, SCL phases, watchdog, pin monitor         (20.7)
├── u_sf_clk     : i2c_sf_clkchk    clk_p and clk_i  clock measurement window, reset monitor                  (20.8)
├── u_sf_ls_p, u_sf_ls_i : i2c_sf_lsp   second copy, delay lines, comparator i2c_sf_cmp (SAFETY_LVL = 2)      (20.9)
├── u_sf_fcu     : i2c_sf_fcu       clk_p and clk_i  fault collection, safe state, fault outputs              (20.11)
└── u_sf_inj     : i2c_sf_inj       clk_p and clk_i  fault injection                                          (20.12)
```

**List of mechanisms**

| # | Mechanism | Level | Section |
|---|---|---|---|
| SM1 | Parity on the APB | 1, 2 | 20.2 |
| SM2 | Parity of the configuration and status registers | 1, 2 | 20.3 |
| SM3 | ECC and pointer parity of the FIFOs | 1, 2 | 20.4 |
| SM4 | Two-wire handshakes and payload parity at the clock boundary | 1, 2 | 20.5 |
| SM5 | Parity of the control flops | 1, 2 | 20.6 |
| SM6 | Bus checker: read-back of each byte, right to drive the bus | 1, 2 | 20.7 |
| SM7 | Monitoring of the SCL and SDA pins | 1, 2 | 20.7 |
| SM8 | Progress watchdog | 1, 2 | 20.7 |
| SM9 | Clock monitoring: loss of the clock, frequency ratio | 1, 2 | 14.6, 20.8 |
| SM10 | Reset monitoring | 1, 2 | 20.8 |
| SM11 | Check signals of the interrupts and the DMA | 1, 2 | 20.10 |
| SM12 | Lockstep with a delay of 2 cycles | 2 | 20.9 |
| SM13 | Configuration lock | 1, 2 | 20.3 |
| SM14 | Second PEC computation | 1, 2 | 20.7 |
| SM15 | SCL phase check | 1, 2 | 20.7 |

This chapter also names three measures outside the IP: **SW1**, software reads the configuration registers back periodically and compares them with the written values; **E2E**, a CRC, a counter and a timeout in the application data, checked at both ends; **LBIST**, the logic self-test of the SoC at start-up.

Conventions: `odd(x) = ~^x` is the odd parity bit of `x`; `pchk(x, c) = ~^{x, c}` is 1 when the parity is wrong. Each checker creates a 1-cycle pulse `flt_<name>`, unless stated otherwise.

**Rules for the RTL**

1. A checker shares no intermediate signal with the block it checks. It uses the inputs of the block and the final outputs of the block.
2. All redundant flops and the XOR trees of the comparators have `dont_touch` (or equivalent), so that synthesis does not merge them with the main copy.
3. A checker is not under the ICG of the block it checks (20.13).
4. New time counters follow 19.1 rule 6 and are listed in the table of 19.4.

### 20.2 `i2c_sf_apbchk` — APB bus check

```
e_sel  = ~(PSEL ^ PSELCHK)
e_en   = PSEL & ~(PENABLE ^ PENABLECHK)
e_ctl  = PSEL & pchk({PPROT, PWRITE}, PCTRLCHK)
e_adr  = PSEL & (pchk(PADDR[7:0], PADDRCHK[0]) | pchk({4'h0, PADDR[11:8]}, PADDRCHK[1]))
e_wd   = PSEL & PWRITE & OR_n pchk(PWDATA[8n+7:8n], PWDATACHK[n])
e_st   = PSEL & PWRITE & pchk(PSTRB, PSTRBCHK)
apb_pe = r_apbchk_en & ((e_sel | e_en | e_ctl | e_adr | e_wd | e_st) ^ inj_apb)
```

The equations in 10.1 become:

```
apb_ok    = apb_access & ~apb_pe & ~key_err & ~cdc_err     // key_err: 20.3; cdc_err: 10.1
apb_write = apb_ok &  PWRITE
apb_read  = apb_ok & ~PWRITE
PSLVERR   = apb_access & (~addr_mapped | fifo_err | cdc_err | apb_pe | key_err | rd_ue)     // rd_ue: 20.4
PRDATA    = (apb_pe | rd_ue) ? 0 : MUX(word_addr)
wr_hit[127:0] = one-hot(word_addr[6:0]) when apb_write & word_addr[9:7] == 0
PRDATACHK[n] = odd(PRDATA[8n+7:8n]) ;  PREADYCHK = ~PREADY ;  PSLVERRCHK = ~PSLVERR
flt_apb   = apb_pe                                    // every cycle, including the setup phase
```

- `PREADY` does not depend on `apb_pe`: the path from the parity tree to `PREADY` would be the longest combinational path of the APB port. The error is evaluated only in the completing cycle, where it blocks every side effect.
- `apb_pe` is an AND term of every write enable. With `CG_MODE = 2`, the leaf ICG uses the enable **without** this term (it opens too often, never too rarely), while the multiplexer that holds the flop value has it. The parity tree is therefore not on the half-cycle path to the ICG.
- The three reasons for rejection (`apb_pe`, `key_err`, `cdc_err`) go through the same signal `apb_ok`. No enable uses `apb_access` directly: this is the only way to guarantee "no side effect when there is a `PSLVERR`" (A48, A53). `fifo_err` is a deliberate exception: the access is accepted, sets `FIFO_ERR`, and the FIFO itself blocks the push or pop. `cdc_err` exists only for writes, so the term does not affect `apb_read`.

### 20.3 CSR parity and lock

Each byte lane of each RW register has a parity flop with the same enable and the same ICG as that lane:

```
r_x[lane]   <= nxt[lane]              on a write to lane
r_xp[lane]  <= odd(nxt[lane])         on a write to lane        // reset: odd(reset value)
cfg_pe      = OR of all (pchk(r_x[lane], r_xp[lane])) ^ inj_cfg // every cycle
r_flt_cfg   <= cfg_pe ;  r_cfg_ix <= offset/4 of the first wrong register
```

- `nxt[lane]` is exactly the value loaded into the flops, after the mask of the reserved bits. When hardware changes a field (`EN` cleared by `SWRST`, `ADDR0` written by ARP), the parity is computed from the same `nxt`.
- The value comes from `PWDATA` in the very cycle in which 20.2 checks `PWDATACHK`, so no part of the write path is uncovered.
- The effective copies of the X2 registers in `clk_i` have their own parity flops, loaded from the parity in the payload (20.5) when the full lane is written, and checked in the same way: `flt_cfgi`, `INFO = idx`.
- **Status registers** that change with events (`INTR_STAT`, `CSTAT`, `TSTAT`, `CXFER`, `TXFER`, `ARP_STAT`, `PEC_STAT`, `SMB_APIN[7:0]`: 19 byte lanes; `DMA_STAT`, `DMA1_STAT`: one parity flop for the three flags `DONE`, `DENY`, `END` of each register) are protected in the same way: `r_xp[lane] <= odd(nxt[lane])` is loaded with the same enable as the lane, whether the next value comes from an event, a W1C write or both. A flipped bit in them sets `CFG_PE` with the offset of that register.
- Parity does not see a fault in the logic that creates `nxt` and the enables: the data is then wrong and its parity still matches. This part is covered by SW1 and E2E (level 1) or lockstep (level 2); 20.15 counts it separately.
- `SMB_APIN` lane 0: the parity covers only `{r_alert, r_line_d}`. `LINE` is read directly from the synchronizer and has no flop of its own in the CSRs.

**Lock.** `r_key_open` (1 bit, reset 0): a write to `SF_KEY` with `PWDATA = 0x5AFE_12C0` and `PSTRB = 4'hF` → 1; every other write to `SF_KEY` → 0.

```
key_sf   = address in {SF_CTRL, SF_FEN, SF_SEN, SF_CECNT, SF_WDG, SF_PAD, SF_CLK, SF_CLKLIM, SF_INJ, SF_TEST}
key_cfg  = r_cfg_lock & ( address in {all other X1 registers, TADDR, TCFG, HSCFG, FILTER, TIMEOUT, DEVID, BUSMON, CLKGATE}
                          | sel_clkmon & |PSTRB[2:0] )
key_err  = PWRITE & (key_sf | key_cfg) & ~r_key_open
flt_lock = apb_access & key_err
```

- `WAKE_CTRL` and `SMB_APIN` are not locked: software changes them at every sleep and wake-up (14.7) or in the interrupt handler, and they affect neither data nor the driving of the bus.
- `CLKMON`: the lock covers only `LIM` and `BG_EN` (bytes 0–2). Byte 3 holds `LOST` (W1C), so a byte write to offset `0x0DB`, or a word write with `PSTRB = 4'b1000`, is always accepted. `cdc_err` does not apply to `CLKMON` (10.1), so `LOST` can be cleared even while `I2C_CLK` is not running.

### 20.4 `i2c_sf_edc` — ECC of the FIFOs

`i2c_fifo_mem` is 6 bits wider. The code is a Hsiao SEC-DED code computed over the data and the write pointer, but the pointer is **not** stored:

```
write: c[5:0] = K ^ XOR(D[i], for all i with data[i] = 1) ^ XOR(P[j], for all j with ptr_w[j] = 1)     // ptr_w = r_wbin, zero-extended to 6 bits
read:  syn    = c_read ^ K ^ XOR(D[i] from the data read) ^ XOR(P[j] from ptr_r)                     // ptr_r = r_rbin
```

| Constant | Value (hex, bit 0 is check bit 0) |
|---|---|
| `D[0]`…`D[16]` | `0B 1C 25 15 0D 16 32 2A 23 38 13 29 2C 34 1A 07 0E` |
| `P[0]`…`P[5]` | `37 1F 3D 2F 3B 26` |
| `K` | `02` |

A FIFO with data width `W` uses `D[0]` to `D[W−1]`: CMD 17, CRX and TTX 10, TRX 11.

| `syn` | Conclusion | Action |
|---|---|---|
| 0 | correct | |
| equal to `D[i]`, `i < W` | one data bit is wrong | invert bit `i`; `ce = 1` |
| exactly one bit is 1 | one check bit is wrong | data unchanged; `ce = 1` |
| other | two bits are wrong, or wrong row | `ue = 1` |

**Properties**, checked by exhaustive enumeration for all three widths:

| Check | Result |
|---|---|
| All 1-bit errors (480, 510 and 690 cases) | 100 % corrected |
| All 2-bit errors (3600, 4080 and 7590 cases) | `ue = 1` 100 % |
| Read pointer different from the write pointer, all pairs | `syn` is never 0. A difference of 1 or 2 bits: always `ue`. More bits: 25–36 % are mistaken for a 1-bit error, but still set `ce` |
| Old entry in the correct row (different wrap bit) | always `ue`, because only 1 pointer bit differs |
| All-0 or all-1 word | never valid with depth 4, 8, 16; depth 32 has 2 exceptions |

**Use of the result**

```
CMD, TTX (read in clk_i):  x_empty_e = x_empty | ue      // to the engine; cmd_rdata, ttx_rdata are the corrected data
                          flt_fifo_ue = ~x_empty & ue & ~r_ue_seen
CRX, TRX (read in clk_p):  rd_ue = rd_x & ~x_empty & ue        // PRDATA = 0, PSLVERR = 1, the entry is still popped
                          flt_fifo_ue = apb_access & rd_ue
                          mk_err = pop & (r_mark[ptr] != mark of the corrected data)  → flt_fifo_ue
all FIFOs:                 flt_fifo_ce = pop & ce
```

- An engine does not see a `ue` entry: for the engine the FIFO is empty, so it holds SCL as if it were waiting for software. With the reset value of `SF_SEN`, the IP enters the safe state 2 cycles later. If software has disabled this bit, `SCL_TOUT` or the watchdog ends the wait.
- `r_ue_seen` (1 flop per FIFO) only ensures that each damaged entry creates one pulse; it is cleared when the read pointer changes.
- A CRX or TRX read with `rd_ue` returns `PSLVERR = 1` but does not set `INTR_STAT.FIFO_ERR`: that bit is only for a read of an empty FIFO and a write to a full FIFO. This fault is in `SF_FSTAT.FIFO_UE`.
- `SF_CECNT.CNT` increments by 1 for each `flt_fifo_ce` in `clk_p`, and by 1 for each event transfer with bit `CE` from `clk_i`. It stops at `8'hFF`. `flt_ce_thr` when the next value equals `THR` (`==` comparison) and `THR ≠ 0`.
- The read path `mem` → ECC decode → command decode of the controller becomes about 6 gate levels longer. If this does not meet the wanted `I2C_CLK` frequency, insert a data flop at the read port of the CMD FIFO. Each pop then takes one more cycle, and `low_wait` absorbs this delay.

**Pointers.** ECC alone is not enough: when one bit of the read pointer flips, the FIFO usually skips or repeats entries that are still correct for that wrong pointer. The model shows that 40–45 % of the pointer flips would escape with ECC only. The pointers therefore have their own parity:

```
r_wbin_p  <= ^wbin_nxt ;  wbin_err = ^{r_wbin, r_wbin_p}
r_rbin_p  <= ^{rbin_nxt, drain_nxt, drain_to_nxt} ;  rbin_err = ^{r_rbin, r_drain, r_drain_to, r_rbin_p}     // i2c_sync_fifo: only r_rbin
wgray_err  = (^r_wgray) ^ r_wbin[0]                              // the XOR of all bits of a Gray code equals bit 0 of the binary code; same for r_rgray
r_ttx_snap_p <= ^TTX.wbin_nxt when ev_take ;  snap_err = rq_done & ^{r_ttx_snap, r_ttx_snap_p}                // only with ASYNC_CLK = 1; checked in clk_i
```

These checks detect 100 % of the single-bit flips of `r_wbin`, `r_rbin`, `r_wgray`, `r_rgray`, `r_drain`, `r_drain_to`, `r_ttx_snap`, and report `flt_fifo_ue` with `INFO[2] = 1`. The flush command must be covered because the ECC does not see a fault in it: when `r_drain_to` or `r_ttx_snap` is wrong, the FIFO keeps an old entry that is still valid, and the engine would use it. The synchronized copy of the Gray pointer in the other domain needs no parity: if it is wrong, the FIFO is read too early or too late, and a read that is too early always meets an old entry, that is, `ue`.

### 20.5 Two-wire handshakes and payload parity

The four handshake pairs (`r_cfg_req_t/ack_t`, `r_ev_req_t/ack_t`, `r_srst_req/ack`, `r_bg_req_t/ack_t`) have an additional wire with the inverted level, reset 1, which changes at the same edge: `r_cfg_req_n`, `r_cfg_ack_n`, `r_ev_req_n`, `r_ev_ack_n`, `r_srst_req_n`, `r_srst_ack_n`, `r_bg_req_n`, `r_bg_ack_n` (called `*_n` below; the constraints in 14.11 find them by these names). The receiving side synchronizes both wires:

```
v       = s_t ^ s_n                          // valid pair
x_s     = v ? s_t : r_x_l                    // used by the logic: changes only on a valid pair
r_x_l  <= x_s ;  r_nv <= ~v
flt_rail = ~v & r_nv                         // invalid for 2 consecutive cycles
```

- The two wires can be sampled one cycle apart when they change close to a clock edge, so one invalid cycle is normal. This holds as long as the delay of each wire is at most half a cycle of the receiving clock (14.8, C21, C22). Model with 20 000 runs: with a skew of up to 0.9 cycle, the longest invalid sequence is 1; with a skew of 1.0 cycle, there are 29 cases of length 2.
- `x_s` replaces `req_s`, `ack_s` in all equations of chapter 14.

**Payload**

| Payload | Parity | Checked at | On an error |
|---|---|---|---|
| `r_cfg_pay` 40 bits | 5 bits: `{idx, strb}` and 4 data bytes; created from `PWDATA` in the same cycle as 20.2 | `cfg_apply` | The effective copy is not written; `ack` is still returned so that the APB does not hang; `flt_cdc`, `INFO = 0` |
| `r_ev_pay` 128 + 22 bits | 19 bits | `ev_take` | The wrong bytes are dropped; `ack` is still returned; `flt_cdc`, `INFO = 1` |

The 22 bits added to the event payload are 14 fault bits of `clk_i` and the 8-bit `INFO` of the fault with the lowest number (20.11).

This section does not apply when `ASYNC_CLK = 0`.

### 20.6 Parity of the control flops

Each group has one flop `r_sp`: `r_sp <= ^{nxt of all flops of the group}`, loaded in every cycle in which at least one flop of the group is loaded. For a flop that is not loaded in that cycle, `nxt` is the held value. Error when `^{flops, r_sp} = 1`. Checked in every cycle.

**Every** flop of the blocks below belongs to exactly one group, or is listed in the second table (A69).

| `INFO`, `ARG` | Block | Group | Flops |
|---|---|---|---|
| 0 | `i2c_ctrl` | `{r_state, r_kind}` | 7 |
| 1 | `i2c_ctrl` | `{r_action, r_sda_set, r_abort_pend, r_tout_pend, r_dummy, r_stall, r_tsel_hs, r_low_seen}` | 9 |
| 2 | `i2c_ctrl` | `{r_xseq, r_x_nack, r_x_stop, r_x_pec, r_is_pec, r_quick}` | 8 |
| 3 | `i2c_ctrl` | `{r_bc_round, r_smbrst, r_bc_ret, r_cmd_lock, r_cmd_stop, r_cmd_nakok, r_rd_nack, r_dir_rd}` | 8 |
| 4 | `i2c_ctrl` | `r_bit_idx` | 4 |
| 5 | `i2c_tgt` | `{r_state, r_mode, r_hd_ok, r_tsel, r_devid_idx}` | 11 |
| 6 | `i2c_tgt` | `{r_addressed, r_active, r_is_sr, r_addr_seen, r_first_data, r_pec_res, r_frm_ovf, r_hold_pec, r_a10_sel, r_hold_a10, r_gc, r_rw, r_slot, r_addr1_hit}` | 15 |
| 7 | `i2c_tgt` | `{r_want, r_drop, r_tx_loaded, r_tx_req_sent, r_tx_last, r_last, r_qk_first, r_qk_cand, r_ff, r_hold_valid, r_pec_exp, r_nak_rest, r_ack_go}` | 13 |
| 8 | `i2c_tgt` | `{r_bit_cnt, r_ackcnt}` | 12 |
| 9 | `i2c_bus_mon` | `{r_busy, r_tbuf_done, r_bit_valid, r_bit_cnt}` | 7 |
| 10 | `i2c_bus_mon` | `{r_hs_active, r_hs_code, r_hit_n, r_rst_d, r_run_d, r_core_en_d}`; `r_core_en_d` is a flop of chapter 3 | 7 |
| 11 | `i2c_smb` | `{r_arp_st, r_arp_cmd, r_idx, r_new_addr, r_ar, r_ara}` | 20 |
| 12, 13 | `i2c_dma_ch` 0 | `{r_state, r_req_type}`; `{r_end_ack, r_deny_avail, r_dma_d}`; `r_dma_d` is a flop of 15.2 | 4; 8 |
| 14, 15 | `i2c_dma_ch` 1 | `{r_state, r_req_type}`; `{r_end_ack, r_deny_avail}` | 4; 7 |
| 16 | `i2c_wake` | `{r_wake, r_wakeup, r_alert_oe, r_alert_low}` | 8 |
| 17 | `i2c_ctrl` | `{r_xcnt, r_bytes, r_blklen, r_cxfer}` | 56 |
| 18 | `i2c_tgt` | `{r_cfg_*, r_match_addr, r_a10, r_devid_armed, r_tx_ph, r_tx_dat, r_tx_bytes, r_txfer, r_ttx_hide, r_rq_wait, r_rq_fly}` | 74 |
| 19 | `i2c_pec` | `{r_pec_stat, r_crc_pre}` | 25 |
| 20 | `i2c_evt_sync` | `{r_ev_acc, r_ev_any, r_ctrl_act, r_tgt_act, r_ctrl_wait, r_ctrl_hold, r_tgt_hold, r_tack_hold, r_busclr_act}` | 57 |
| 31 | `i2c_sf_fcu` | `{r_safe, r_safe_n}`: not parity but a complementary pair (20.11) | 2 |

Not in any parity group:

| Block | Flops | Number | Covered by |
|---|---|---|---|
| `i2c_ctrl` | `r_cnt`, `r_wd_fs`, `r_wd_hs` | 54 | SM15, SM8 |
| `i2c_ctrl` | `r_bft_cnt`, `r_bft_n` | 28 | SM8 |
| `i2c_ctrl` | `r_byte`, `r_sda_oe`, `r_sda_smp` | 10 | SM6 |
| `i2c_tgt` | `r_cnt` | 16 | SM6, SM8, by consequence |
| `i2c_tgt` | `r_byte`, `r_sda_oe` | 9 | SM6 |
| `i2c_bus_mon` | `r_idle_cnt`, `r_low_cnt` | 40 | SM8 |
| `i2c_pec` | `r_crc`, `r_crc_new`, `r_smp`, `r_addr_ph` | 18 | SM14 |
| `i2c_smb` | `r_text_cnt`, `r_text_hit`, `r_cext_cnt`, `r_cext_hit` | 50 | SM8 |

- The two tables add up exactly to chapter 18: controller 92 + 92 = 184, target 125 + 25 = 150, bus monitor 14 + 40 = 54, PEC 25 + 18 = 43, SMBus 20 + 50 = 70, wake-up 8, DMA 23. The flops of `i2c_regs` are in 20.3, those of the FIFOs in 20.4, those of the handshakes in 20.5. `r_pp_en` belongs to the output stage (11.1) and is covered by SM6, like the two OE flops.
- 21 parity groups. `INFO` names exactly the wrong group, and `ARG` of `SF_INJ` selects exactly that group, so the self-test can exercise **every** parity tree and not only every block. The flop names are those of the tables in chapters 3, 5, 7, 8, 9, 12, 13, 14, 15; every flop added later must go into one of the two tables.
- Most groups contain flops with different enables, so the enable of `r_sp` is the OR of the enables of the group. `r_sp` is under the same ICG as the group; loading it in every cycle in which the ICG is open is also correct. `r_core_en_d` and `r_dma_d` are not under any ICG, but they change only in cycles in which `cg_bus` and `cg_dma` are open (15.2).
- If a DMA channel or the SMBus block is removed by a parameter, its groups do not exist; the other numbers do not change.
- The error is detected in the cycle right after the flip. A wrong `r_state` may already have changed `*_nxt` in that cycle, but the output stage has one more flop (11.1), and `r_safe` blocks right after this flop: a line can be pulled wrongly for at most 2 cycles.
- The time counters and the datapath are not part of these groups. At level 1, `r_cnt` of the controller is covered by SM15, the other counters by the watchdog, `r_byte` by the byte comparison, and `r_crc` by SM14 (20.7).

### 20.7 `i2c_sf_buschk` — bus checker, watchdog, pin monitor

Runs on `clk_i`. The only inputs from the bus are `scl_f` and `sda_f`; the edges, START and STOP are recomputed from two flops of its own.

| Flop | W | Reset | Update |
|---|---|---|---|
| `r_scl_d`, `r_sda_d` | 1, 1 | 1, 1 | `scl_f`, `sda_f`. From these: `rise`, `fall`, `start`, `stop` |
| `r_act` | 1 | 0 | `stop \| idle_end \| ctrl_busclr \| ~core_en` → 0; otherwise `start` → 1 |
| `r_cb` | 4 | 0 | `start \| ~r_act` → 0; `rise` → `r_cb == 9 ? 1 : r_cb + 1` |
| `r_rx` | 8 | 0 | `rise & (r_cb != 8)` → `{r_rx[6:0], sda_f}` |
| `r_expc`, `r_expc_v` | 8, 1 | 0 | byte of the controller, see below |
| `r_expt`, `r_expt_v` | 8, 1 | 0 | byte of the target |
| `r_rw_v`, `r_rw_d` | 1, 8 | 0 | `crx_push`, or `trx_push` of a data entry or a 7-bit address entry; corresponding byte of `*_wdata` |
| `r_ctl_own` | 1 | 0 | `cmd_pop & START` → 1; `u_ctrl.st_idle & ~cmd_pop` → 0 |
| `r_tgt_win` | 1 | 0 | `fall & (r_cb == 8) & r_act` → 1; `start \| stop \| idle_end \| ~core_en` → 0 |
| `r_rt` | 2 | 0 | `{r_rt[0], right}` |
| `r_c2`, `r_c2_ap`, `r_c2_seen`, `r_c2_ok`, `r_c2_v` | 8, 1, 1, 1, 1 | 0 | second PEC computation, below |
| `r_ph_cnt`, `r_ph_ok`, `r_ph_skip` | 16, 1, 1 | 0, 1, 0 | SCL phase, below |
| `r_oe_d`, `r_own_d`, `r_hs_d` | 1, 1, 1 | 0 | `u_ctrl.scl_oe`, `ctrl_owner & ~ctrl_busclr`, `hs_active` |

**Transmitted bytes**

```
load r_expc: cmd_pop & ~READ   → PEC ? pec_byte : cmd_rdata[7:0]        // after the ECC decoder
             f_pec             → pec_byte
r_expc_v:    1 on begin_addr, or on a load by a command without START ;  0 when an MC or SB byte starts, when compared,
             or when the controller no longer owns the bus (~owner)
load r_expt: ttx_pop → tx_val ;  l_ff | h_ff → 8'hFF                     // r_expt_v ← 1
r_expt_v:    0 when compared, on start, stop, tarb, idle_end, tgt_scl_tout, tg_tout, ~core_en   // clear wins over load
flt_tx     = fall & (r_cb == 8) & r_act & ( r_expc_v & (r_rx != r_expc) | r_expt_v & (r_rx != r_expt) )
```

- Each role has its own compare register, because a START command of the controller can be waiting for the bus while the target of the same IP is sending data to another controller.
- When the target releases the bus because of a timeout (`tgt_scl_tout`, `tg_tout`), the IP no longer sends the rest of the byte. An external controller can still generate the remaining SCL pulses of that byte, and the checker then captures bits that are 1. `r_expt_v` must therefore return to 0 at the same time; otherwise the falling edge of pulse 8 reports `BUS_DAT` although the hardware is not broken. The byte of the controller does not need this term: `r_expc_v` is already cleared by `~owner`.
- The comparison is at the **falling** edge of pulse 8: if the last bit causes a loss of arbitration, `do_arb` or `tarb` has already cleared `*_v` before that. A bus bit of 1 while the IP sends 0 is not arbitration, so it is always an error.
- `r_byte` of the two engines, the bit select multiplexer and `r_sda_oe` all lie between the point where `r_expc` and `r_expt` are copied and the point where `r_rx` is captured: this is the covered part.
- UFm has no arbitration (`no_arb`, 7.5), so `do_arb` does not clear `r_expc_v` in the middle of a byte and every transmitted byte is compared. The controller also drives the high level, so a difference means a shorted line, a broken pad or a wrong `ufm_pp_en_o`. In the target role, the checker reports every pull of a line as `BUS_DRV`, because `right` has the term `~ufm` for the target (below).

**Received bytes and pulse count**

```
flt_rx  = r_rw_v & (r_rw_d != r_rx)              // r_rx is stable from the rising edge of pulse 8 to the next pulse 1
flt_cnt = fall & (r_cb == 9) & r_act & (u_bus_mon.r_bit_cnt != 9)
flt_bus_dat = r_bus_en & (flt_tx | flt_rx | flt_cnt) | flt_pec2               // INFO: [0] tx, [1] rx, [2] pulse count, [3] PEC; [4] role
```

End entries (`TAG = 10`) and 10-bit address entries do not go into `r_rw_v`.

**Second PEC computation (SM14).** `u_pec` computes serially, one bit at a time, using `bit_cnt` of `u_bus_mon`. The checker recomputes the CRC-8 in parallel, one byte at a time, from its own shift register and bit counter, and compares at the end of **every** byte, not only at the PEC byte:

```
b_end   = smbus_on & r_act & fall & (r_cb == 8)
c2_adr  = (r_rx != 8'h01) & (r_rx[7:3] != 5'b00001)             // a real address: same condition as r_addr_seen (8.6)
c2_rst  = r_c2_ap & (~r_c2_seen | ~r_rx[0] | (zone_pec & (r_rx == 8'h51)))        // same rule as 12.2, separate logic
c2_sync = b_end & c2_rst & c2_adr                                      // from this byte on both sides certainly match
c2_end  = stop | idle_end | scl_tout | ~core_en                                   // same as txn_clr (8.6)
r_c2      <= crc8_byte(c2_rst ? 8'h00 : r_c2, r_rx)            when b_end
                                                                                  // next three flops: the term written first wins
r_c2_ap   <= c2_end | ctrl_busclr | b_end → 0;  start → 1
r_c2_seen <= c2_end | (start & ~bus_busy) → 0;  ctrl_busclr → 1;  b_end & r_c2_ap & c2_adr → 1
r_c2_ok   <= c2_end | ctrl_busclr | (start & (r_cb[3:1] != 0)) → 0;  c2_sync → 1
r_c2_v    <= (b_end & r_c2_ok) | c2_sync
flt_pec2   = r_bus_en & r_c2_v & (r_c2 != u_pec.r_crc)
```

- `r_c2` and `r_crc` both receive the last bit at the edge after `b_end`, so the comparison in the next cycle, with `r_c2_v`, always compares two values of the same byte.
- `r_c2_ok` allows the comparison only when both sides certainly have the same starting point, that is, from a real address byte at which both restart from 0. It returns to 0 wherever the two sides can differ: a START at a wrong position (`u_pec` has taken a few odd bits, while the checker works per byte), `SCL_TOUT`, STOP, bus idle, bus clear. The byte `0x01` and the Hs controller code do not open the comparison, because the PEC always restarts after them.
- `r_c2_seen` must equal `u_tgt.r_addr_seen`: a read after Sr continues the CRC when there has been a real address, and restarts from 0 when there has not. The general call (`0x00`) is a real address; the Hs code `0000_1xxx` is not. After a bus clear the checker does not know what the target has seen, so it sets `r_c2_seen = 1`, and only a write address opens the comparison again.
- Because every byte is compared, a fault of `u_pec` is reported before the PEC byte is sent, or before the result of the PEC check is used.
- Cycle model with `u_bus_mon`, the address phase of `u_tgt`, `u_pec` and the checker; the random stimulus contains Sr, STOP, `0x00`, `0x01`, Hs codes, `ZONE_PEC`, misplaced STARTs and STOPs, `SCL_TOUT` at any time, bus clear with and without STOP, and `EN` switched off and on. 11.4 million sequences, 30 million comparisons: no false alarm. Flipping any bit of `r_crc`, `r_crc_new` or `r_addr_ph`: with only well-formed transactions on the bus, all 165 276 flips that corrupt the CRC are detected; with misplaced STARTs added, 98.1 % of 170 311 flips. The rest fall into a part with `r_c2_ok = 0`.

**Right to drive the bus**

```
right   = r_ctl_own | busclr_req | smbrst_req | r_tgt_win & ~ufm | (ovrd_en & ~cfg_en)
flt_drv = r_bus_en & (r_scl_oe | r_sda_oe_out) & ~(right | r_rt[0] | r_rt[1])     // r_*: flops of the output stage, before every AND gate
                                                                                 // BUS_DRV; INFO: [0] SCL, [1] SDA, [2] SCL phase (below)
```

`busclr_req` and `smbrst_req` are the effective copies of the command bits; they stay 1 until the bus clear sequence has finished (7.15). The two `r_rt` flops compensate for the two cycles from the time the engine leaves the state to the change of the output flop.

**SCL phase (SM15).** The phase counter of the controller is the most important counter that parity does not cover: if it jumps close to its limit, the IP creates an SCL pulse shorter than the standard allows, and a target can lose a bit without anyone noticing. A second counter, type B, measures the low phase, the high phase and tHD;STA again:

```
oe = u_ctrl.scl_oe ;  own = ctrl_owner & ~ctrl_busclr ;  {lo, hi, sta} = {SCL_LOW, SCL_HIGH, THD_STA} selected by hs_active
rel    = r_oe_d & ~oe ;  pull = ~r_oe_d & oe
ph_ld  = fall | rise | start
ph_now = fall ? min1(lo) : rise ? min1(hi) : start ? min1(sta) : r_ph_cnt
ph_hit = (ph_now == 1)
ph_good = ph_hit | (r_ph_ok & ~ph_ld)                              // the phase is long enough
r_ph_ok  <= ph_good ;  r_ph_cnt <= ph_good ? r_ph_cnt : ph_now − 1
r_ph_skip <= (hs_active != r_hs_d) → 1;  ph_ld → 0                 // set wins over clear
flt_scl_ph = r_bus_en & core_en & own & r_own_d & ~r_ph_skip & ~ph_good
           & ( rel & ~scl_f & ~fall & (lo[15:2] != 0) | pull & scl_f & ~rise )
```

- The controller releases SCL at the earliest in cycle t0 + `SCL_LOW` − 1 and pulls SCL at the earliest in cycle t1 + `SCL_HIGH` − 1, where t0 and t1 are the first cycles with `scl_f` low and high. This is exactly the cycle of `ph_hit`, so the checker needs no tolerance: a phase that is one cycle too short is already reported. For tHD;STA there is one cycle of margin.
- A phase **longer** than configured is legal (stretching, waiting for a command, another controller): the watchdog covers a phase that never ends.
- `own & r_own_d` skips the moment when the controller leaves the bus (arbitration loss, `SCL_TOUT`, `BUS_ERR`, `EN` going to 0): releasing SCL in the middle of a phase is correct there.
- Values of `SCL_LOW` below 4 are not checked, because the low phase is then determined by `THD_DAT` (7.6). SM15 gives no coverage with such a configuration.
- Cycle model (LAT 3–9, random stretching and clock synchronization) of the low and high phases: 30 632 runs without a fault, no false alarm. Flipping any bit of `r_cnt` at a random time, 52 235 runs: in 4986 runs a phase is shorter than configured, and all 4986 are reported in that very cycle; in 19 476 runs the counter runs far past its limit, which the watchdog covers; in the remaining runs no phase becomes shorter.

**Watchdog** (type B, 19.4)

```
wdg_run  = r_wdg_en & core_en & ((r_ctl_own & ~ctrl_busclr) | tgt_active)
wdg_ld   = ~wdg_run | rise | fall | start | stop
r_wdg_cnt[23:0] <= wdg_ld ? {min1(VAL), 8'h00} : (r_wdg_cnt == 1) ? r_wdg_cnt : r_wdg_cnt − 1
r_wdg_to  <= ~wdg_ld & (r_wdg_cnt == 1)      ;  flt_wdg = rising edge of r_wdg_to
```

**Pin monitor** (one for SCL, one for SDA; type B)

```
p_run  = r_pad_en & r_oe & line_f                          // r_oe: flop of the output stage; line_f: scl_f or sda_f
p_now  = r_p_run ? r_p_cnt : min1(hs_active ? LIM_HS : LIM_FS)
p_hit  = p_run & ~r_p_done & (p_now == 1)
r_p_run <= p_run ;  r_p_cnt <= p_now − 1 when p_run & ~p_hit & ~r_p_done ;  r_p_done <= p_run & (r_p_done | p_hit)
flt_pad = p_hit
```

- The limit is read only in the first cycle, so a change of `hs_active` during the count has no effect.
- `r_oe` is taken directly from the output flop, **before** the AND gate of 20.11.
- If the line is released before the limit, `p_run = 0` and there is no conclusion.
- UFm uses `LIM_FS`, because `hs_active = 0`. `SMBALERT#` is not monitored: it is not part of the data path, and losing it only delays a request.

### 20.8 `i2c_sf_clkchk` — clocks and resets

**Ratio measurement window**, only when `ASYNC_CLK = 1`:

```
clk_p:  r_win_cnt (type B): loads min1(WIN) when ~(CLK_EN & EN) or when equal to 1; otherwise −1
        r_win_t <= ~r_win_t when r_win_cnt == 1 & CLK_EN & EN
clk_i:  w_edge  = win_s ^ r_win_d                          // win_s = sync(r_win_t)
        ck_run  = CLK_EN & cfg_en
        r_ck_cnt (type A): ~ck_run | w_edge → 0;  ck_run & r_ck_arm & (r_ck_cnt != MAX) → +1
        r_ck_min: ~ck_run | w_edge → 0;  next value of r_ck_cnt == MIN → 1
        r_ck_arm: ~ck_run → 0;  w_edge → 1
        flt_ratio = r_ck_arm & ( (w_edge & ~r_ck_min) | (next value of r_ck_cnt == MAX, first time) )
```

- The comparison uses only `==`: "has passed `MIN`" is remembered by a flag, not by a magnitude comparison.
- `PCLK` stopped: there is no more `w_edge`, and the counter reaches `MAX`. Model with 1500 runs and frequency ratios from 0.25 to 8: no false alarm when the two clocks deviate by ± 1.5 % and the limits are set to ± 2 %; no deviation outside the limits is missed; a stopped `PCLK` is detected at the latest after `MAX` + 1.9 cycles of `I2C_CLK`.
- `SF_CLKLIM` is calculated for one frequency of `PCLK`. While `CLK_EN = 1`, `PCLK` must therefore have a constant frequency and must not stop. Software clears `CLK_EN` before the SoC changes the frequency of `PCLK` or stops it, and sets it again when the frequency is back at its old value.
- `flt_clklost` = `lost_set` of `u_clkmon`, in `clk_p`.

**Reset monitor.** Each domain has `r_alive` (reset 0) and `r_seen` (reset 0):

```
r_alive <= r_alive | ~seen_s              // seen_s = sync(r_seen of the other domain), these synchronizer flops have reset value 1
r_seen  <= r_seen  |  alive_s             // alive_s = sync(r_alive of the other domain), reset 0
rst_err  = r_seen & ~alive_s              // level
```

- After a domain has been reset alone, it returns to `r_alive = 1` only when the other domain has forgotten it, and this happens only when the other domain is reset too. A reset pulse of any length is therefore seen, even if it is shorter than one cycle of the other domain. Model with 4000 runs and period ratios from 1:20 to 20:1: no false alarm when the two domains leave reset in any order, no single-domain reset is missed, the delay is at most `SYNC_STAGES` + 1.1 cycles of the detecting domain.
- `rst_err` is a level, so a W1C cannot clear `RST_ERR` while the cause remains: both domains must be reset.
- When the SoC asserts the two resets with a skew, `sf_fault_*_o` of the domain that is not yet in reset can report a fault during that skew. The SoC ignores these two ports while it is itself resetting the IP.
- `SF_STAT.RSTF`: one flop in `clk_p`, reset 1, W1C.

### 20.9 Lockstep

<p align="center"><img src="figures/fig_sf_lockstep.svg" alt="Figure 20-2 Lockstep pair"></p>
<p align="center"><em>Figure 20-2 Lockstep pair</em></p>

**Scope.** Two independent pairs, one per clock. The second copy is a second instance of exactly the following modules, with the same parameters:

| Pair | In the second copy | Not duplicated |
|---|---|---|
| `u_sf_ls_p` (`clk_p`) | `i2c_regs`, `i2c_dma_ch`, the `clk_p` parts of the four FIFOs (pointers, `level`, `mark`), of `i2c_cfg_sync`, `i2c_evt_sync`, `i2c_srst_sync`, `i2c_clkmon`; the ECC decoders of CRX, TRX; the encoders of CMD, TTX | Synchronizer flops; `i2c_fifo_mem`; all `i2c_sf_*` blocks |
| `u_sf_ls_i` (`clk_i`) | The part of `i2c_in_filter` after the synchronizer flops; `i2c_bus_mon`, `i2c_ctrl`, `i2c_tgt`, `i2c_pec`, `i2c_smb`, `i2c_wake`, the output stage; the `clk_i` parts of the FIFOs and of the boundary blocks; the effective copies of the configuration | as above |

**Delay lines** (`DLY = 2`)

- Inputs of the second copy: all inputs of the main copy, delayed by 2 flops. For asynchronous signals the tap is **after** the synchronizer, so both copies see the same value. The data read from `i2c_fifo_mem` (with the check bits) also goes through the delay line, because the second copy pops 2 cycles later.
- Outputs of the main copy: delayed by 2 flops and then into the comparator. This path carries the **inverted** value, so that a common disturbance does not create the same wrong value in both branches.
- There is no delay line for data that is held stable: `r_cfg_pay`, `r_ev_pay` and the static configuration are compared directly, only while both copies are holding them. This saves about 700 flops.
- `r_cfg_ack_t` and `r_ev_ack_t` go out with 2 more flops of delay, so that the second copy can load the payload before the sender changes it. Without these two flops, a model with 28 800 events gives 9522 wrong loads of the second copy; with them: 0.
- `u_sf_ls_i` takes the static configuration from `u_sf_ls_p`, not from `u_regs`: a bit flip in either copy makes the two engines differ.

**`i2c_sf_cmp`.** Eight groups, each at most 32 bits wide:

```
diff_t[g] =  |(a[g] ^ b[g])            // true branch
diff_c[g] =  &(a[g] ~^ b[g])           // complement branch, separate gate tree
r_dt <= diff_t ;  r_dc <= diff_c
flt_ls[g] = r_dt[g] | ~r_dc[g]         ;  flt_lscmp = |(r_dt ~^ r_dc)
```

| `INFO` | Group of `LS_P` | Group of `LS_I` |
|---|---|---|
| 0 | `PREADY`, `PSLVERR`, `irq_*`, DMA outputs, handshake toggles, check bits of TTX | `scl_oe`, `sda_oe`, `scl_cs_en`, `hs_mode`, `ufm_pp_en`, `smbalert_oe`, `wakeup`; the three level bits `WAKE_STAT.ALERT`, `SMB_APIN.LINE`, `CTRL_WAIT` |
| 1 | `PRDATA` | Gray read pointers of CMD, TTX; the other 20 level bits (14.7) |
| 2 | `idx`, `strb` of `r_cfg_pay`; write strobes and write pointers of CMD, TTX; check bits of CMD | Write strobe, write pointer, data, check bits of CRX; handshake toggles |
| 3 | `wdata` of `r_cfg_pay` | Write strobe, write pointer, data, check bits, `mark` of TRX |
| 4 | Write data of CMD, TTX | `r_ev_pay[31:0]` |
| 5 | Read pointers of CRX, TRX; `BUSMON[10:8]`; `r_ttx_snap`; the other `status_*` | `r_ev_pay[63:32]` |
| 6 | `status_intr_stat_o` | `r_ev_pay[95:64]` |
| 7 | One "different" bit per static configuration register, masked for 2 cycles after each write | `r_ev_pay[127:96]` |

**`ASYNC_CLK = 0`: a single pair.** There is then no clock boundary, and the whole IP is one synchronous block. Two pairs in series would have to compare every signal between `u_regs` and the engines without any benefit. `generate` therefore creates only `u_sf_ls_p`, which contains **all** modules of both rows of the scope table (except the boundary blocks, which do not exist):

| `INFO` of `LS_P` | Group with `ASYNC_CLK = 0` | Bits |
|---|---|---|
| 0 | `scl_oe`, `sda_oe`, `scl_cs_en`, `hs_mode`, `ufm_pp_en`, `smbalert_oe`, `wakeup`, `PSLVERR`, `irq_*`, DMA outputs | 21 |
| 1 | `PRDATA` | 32 |
| 2 | Write strobes, write pointers, check bits of CMD, TTX; `status_ctrl_wait_o` | 27 |
| 3 | Write data of CMD, TTX | 27 |
| 4 | Write strobe, write pointer, data, check bits of CRX; `status_*` except `status_intr_stat_o` and `status_ctrl_wait_o` | 32 |
| 5 | Write strobe, write pointer, data, check bits, `mark` of TRX | 25 |
| 6 | `status_intr_stat_o` | 32 |
| 7 | Read pointers of the four FIFOs; 8 "different" bits, each the OR over one eighth of the static configuration registers | 32 |

- The bit counts are for the largest FIFO depth (32), so no group exceeds 32 bits with any parameter values.
- `LS_I` (`ID` 15) does not exist: its bit in `SF_FSTAT`, `SF_FEN`, `SF_SEN` always reads 0. There is only one self-test; `SF_TEST.CMP_OK` is its result alone.
- The fast reaction path uses group 0 of `LS_P`, enabled by `SF_SEN[LS_P]` (20.11). The reaction time is still 4 cycles.
- The two delay flops of `r_cfg_ack_t` and `r_ev_ack_t` are not needed, because there is no handshake.

**Timing.** If `r_scl_oe` of the main copy is wrong in cycle 0: the delay line delivers it in cycle 2, `r_dt` in cycle 3, `r_safe` in cycle 4. Group 0 of `LS_I` goes directly to `r_safe`, without `r_flt_i` (20.11).

**Startup and soft reset.** Both copies leave reset together; the delay lines have the reset values of the signals they carry, so no masking is needed at startup. A soft reset goes through the delay line like every other input. Only bits without a reset (`i2c_fifo_mem`) are not part of the comparison, because data is compared only when `we` is active.

**Comparator self-test** (`SF_TEST.CMP_GO`). The pattern counter `r_tp` runs from 0 to 32, 3 cycles per pattern, one counter in each domain:

| Pattern | Input `a` | Expected |
|---|---|---|
| 0–31 | invert bit `r_tp` of **all** groups | every group that has this bit reports a difference; `r_dt`, `r_dc` are complementary |
| 32 | no inversion | no group reports a difference |

99 cycles in total. Patterns 0–31 exercise **every** input of both branches (mismatch test); pattern 32 is the match test. During this time `flt_ls` is masked; a real difference is still visible in pattern 32 and right after the end of the test, so the test can also run while the IP operates. Wrong result: `CMP_OK = 0` and `flt_lscmp` with `INFO = 1`.

### 20.10 Interrupts and DMA

- `irq_chk_o` is five separate flops that load the inverted `*_nxt` of the five interrupt lines.
- `dma_chk_o <= odd({req_nxt, req_type_nxt, end_ack_nxt})`, one flop per channel.
- `dma_pe = r_dmachk_en & (pchk({ack_i, ack_type_i, end_req_i}, dma_chk_i) ^ inj_dma)`. The inputs of `i2c_dma_ch` are `ack_i & ~dma_pe` and `end_req_i & ~dma_pe`. `flt_dma = dma_pe`.

### 20.11 `i2c_sf_fcu` — fault collection and safe state

| Flop | Domain | W | Reset | Logic |
|---|---|---|---|---|
| `r_flt_i` | I | 14 | 0 | The `flt_*` of `clk_i`: `CFGI_PE`, `FIFO_UE`, `CDC_ERR`, `FSM_PE`, `BUS_DAT`, `BUS_DRV`, `PAD_SCL`, `PAD_SDA`, `WDG_TO`, `CLK_RATIO`, `LS_I`, `LS_CMP`, `RST_ERR`, `FIFO_CE` |
| `r_safe`, `r_safe_n` | I | 1, 1 | 0, 1 | `safe_set` → `1, 0`; `safe_clr` → `0, 1` |
| `r_fo_i` | I | 2 | `2'b01` | `\|(r_flt_i & SF_FEN)` → `2'b10`; W1C `FLT_I` → `2'b01`. Set wins over clear |
| `r_fstat` | P | 21 | 0 | `flt_*` of `clk_p`, or a fault bit in the payload on `ev_take` → 1; W1C → 0 |
| `r_ffi` | P | 14 | 0 | loaded when `r_fstat == 0` and there is a new fault; cleared when `r_fstat` returns to 0 |
| `r_fo_p` | P | 2 | `2'b01` | `\|(r_fstat & SF_FEN) ? 2'b10 : 2'b01` |
| `r_sreq`, `r_sreq_n` | P | 1, 1 | 0, 1 | `\|(r_fstat & SF_SEN)`, and its inverse; synchronized to `clk_i` as in 20.5 |

```
safe_set = |(r_flt_i & SF_SEN) | flt_ls_oe & SF_SEN[LS_x] | sreq_s          // flt_ls_oe: group 0 of LS_I, or of LS_P with ASYNC_CLK = 0
safe_clr = cfg_apply & (idx == 14) & wdata[0] & ~cfg_en & ~sreq_s & ~safe_set
core_en  = cfg_en & ~swrst_i & ~r_safe
x_oe_o   = r_x_oe & ~r_safe & r_safe_n & ~lpbk           // SAFETY_LVL = 2: also & ~r_safe of the second copy
```

`x_oe_o` stands for the five outputs `scl_oe_o`, `sda_oe_o`, `scl_cs_en_o`, `ufm_pp_en_o`, `smbalert_oe_o`. In UFm, the safe state also ends the push-pull mode: both lines are released and the weak pull-up keeps them high.

- The two gates for `r_safe` and `r_safe_n` are independent: if one flop is stuck at the "not safe" value, the other flop still blocks the output. If the two flops are not complementary for more than 1 cycle: `flt_fsm`, `INFO = 31`.
- `core_en = 0` returns both engines to idle in the next cycle, as with `EN = 0`; the only difference is that `r_expc_v`, the watchdog and the clock measurement window also stop or run according to their own conditions.
- A fault in `clk_i` reaches `SF_FSTAT` through the event handshake (14.3). `sf_fault_i_o` needs neither this handshake nor `clk_p`.
- `SF_FEN` and `SF_SEN` are of type X1 but are also used while `EN = 0`. They are always ANDed with `r_flt_i`: without a fault, a changing value cannot reach any flop.
- Timing: the check finds the fault in cycle n of `clk_i`, `r_flt_i` is 1 in n + 1, `r_safe` in n + 2, and the outputs are 0 right after that. The requirement is at most 3 cycles, counted from the cycle in which the check finds the fault. A fault found in `clk_p` needs 2 cycles of `clk_p` (`r_fstat`, `r_sreq`) and then at most `SYNC_STAGES` + 1 cycles of `clk_i`.
- The other ports: `sf_safe_o = r_safe` (`clk_i`); `sf_ce_o` is the bit `CE_THR` of `r_fstat` (`clk_p`); `sf_irq_o` is a flop in `clk_p` that loads `|(fstat_nxt & SF_IEN)`, in the same way as the four interrupt lines of 10.4. All three reset to 0.
- `SWRST` clears no flop in this table.

`SF_STAT` is read from 6 synchronized `clk_i` levels (`r_safe`, `r_fo_i[1]`, `CMP_BUSY`, `CMP_DONE`, `CMP_OK` of `clk_i`, and the pending injection) together with the `clk_p` flops. `CMP_OK` reads 1 when both domains have passed.

**`ASYNC_CLK = 0`.** There is only one domain, so the bridging between the domains is removed:

| Part | With `ASYNC_CLK = 0` |
|---|---|
| `r_flt_i` | Still exists, because it is the fault collection flop of the engines; `r_fstat` takes it directly in the next cycle, not through `r_ev_pay` |
| `sreq_s` | Is `r_sreq`, without a synchronizer; `r_sreq_n` is still used as well |
| `sf_fault_i_o` | Has the same source as `sf_fault_p_o` (`r_fo_p`); there is no `r_fo_i` |
| `SF_STAT.FLT_I` | Reads the same as `FLT_P`; W1C has no effect |
| Timing | Unchanged: `r_safe` in n + 2 |

### 20.12 Fault injection and loopback

**`i2c_sf_inj`.** `SF_INJ` crosses the boundary like an X2 register, so each domain has its own copy of `{ID, ARG}` and a flag `r_inj_pend`. The domain that owns the `ID` uses the injection; the other domain ignores it.

```
r_inj_pend: write GO = 1 → 1;  inj_used | ~key_open | ~id_exist → 0   // id_exist: constant, depends on the parameters
inj_x     = r_inj_pend & (ID == x) & (mechanism x is active in this cycle)
```

Each `inj_x` is an XOR gate at the input of the check, not in the functional path, except for ECC and CDC: these two mechanisms invert a bit that is **written** (data in `i2c_fifo_mem`, parity of the payload), so the test covers both the storage path and the decoder. `r_inj_pend = 0` and `ID = 0` after reset; `key_open` reaches `clk_i` through a level bit.
| `ID` | `ARG` | Place of the XOR gate |
|---|---|---|
| `APB_PE` | — | `apb_pe`, in the next access that is not to `SF_INJ` |
| `CFG_PE` | offset / 4 | Stored parity of byte lane 0 of that register, at the input of the check |
| `CFGI_PE` | `idx` | as above, in the effective copy |
| `FIFO_UE` | [7] = 0: [1:0] FIFO, [6:2] bit | That bit and the next one of the next entry written |
| | [7] = 1: [1:0] FIFO, [2] 0 write pointer, 1 read pointer | `r_wbin_p` or `r_rbin_p` at the input of the check |
| `FIFO_CE` | [1:0] FIFO, [6:2] bit | One bit of the next entry written |
| `CDC_ERR` | 0, 1 | One parity bit of `r_cfg_pay` or `r_ev_pay` in the next transfer |
| | 2–5 | The `*_n` wire of the corresponding handshake pair, after the synchronizer, for 2 cycles |
| `FSM_PE` | 0–20, 31 | `r_sp` of that group at the input of the check (20.6); 31: `r_safe_n` |
| `BUS_DAT` | [4:3] = 0: [2:0] bit | `r_expc` or `r_expt` when loaded |
| | [4:3] = 1: [2:0] bit | `r_rw_d` when loaded |
| | [4:3] = 2 | `u_bus_mon.r_bit_cnt` at the comparison `flt_cnt` |
| | [4:3] = 3: [2:0] bit | `r_c2` at the comparison `flt_pec2` |
| `BUS_DRV` | 0 | `right` and `r_rt` are 0 when a line is pulled next |
| | 1 | `ph_good = 0` at the next change of `u_ctrl.scl_oe` |
| `PAD_SCL`, `PAD_SDA` | — | `line_f = 1` during the next pull |
| `WDG_TO` | — | `rise`, `fall`, `start`, `stop` are 0 at the input of `wdg_ld` until the watchdog expires |
| `CLK_LOST` | — | One change of `r_bg_ack_t` seen in `clk_p` is dropped until `lost_set` rises. The real value is then used again, and `bg_busy` and `STALL` return to 0 |
| `CLK_RATIO` | 0 | One `w_edge` is dropped: the counter reaches `MAX` |
| | 1 | One more `w_edge` right after a real `w_edge`: `MIN` is not reached |
| `DMA_PE` | [0] channel | `dma_pe` |
| `LS_P`, `LS_I` | [4:0] bit, [7:5] group | Input `a` of the comparator |
| `LS_CMP` | [0] 0: `LS_P`, 1: `LS_I` | `r_dc` of group 0 |
| `RST_ERR` | 0: seen in `clk_p`, 1: seen in `clk_i` | `alive_s = 0` for one cycle |

- An `ID` or `ARG` of a part that has been removed by a parameter (`ASYNC_CLK = 0`, `SMBUS_EN = 0`, `DMA_CH`, `SAFETY_LVL = 1`) and values that are not in the table: `id_exist = 0`, `GO` reads 0 again at once and no bit of `SF_FSTAT` is set. Software can therefore run the same test table on every configuration and skip the rows that do not exist according to `PARAM`.
- A pending injection is cancelled when the lock closes, so no injection can take effect after the self-test has finished.

**Loopback** (`SF_TEST.LPBK = 1`, changes only while `EN = 0`):

```
input of the filter synchronizers:  scl_x = lpbk ? ~r_scl_oe : scl_i ;   sda_x is similar
ctrl_owner to u_tgt and to the output stage: ctrl_owner & ~lpbk
```

- `r_scl_oe` is the OR of the controller and the target (11.1), so the internal bus has the wired-AND behavior of the real bus.
- The multiplexers are in front of the synchronizer flops and are controlled by a static signal.
- `u_pec` computes on the bus, so it is correct for both roles; but because it is one shared block, a fault in it is the same in both roles.

### 20.13 Flop inventory, ICG, DFT

| Part | Flop | Includes |
|---|---|---|
| CSR parity | 128 | one bit per byte lane, both domains; 21 for the status registers |
| Safety CSRs | 242 | 16 registers, including the effective copies in `clk_i` |
| ECC, pointer parity | 393 | 6 × (2 × `FIFO_DEPTH` + 2 × `TFIFO_DEPTH`) + 8, and `r_ttx_snap_p` |
| State parity | 21 | 20.6 |
| CDC protection | 92 | second wires and their synchronizers 40; parity and fault bits in the payload 52 |
| Bus checker | 80 | 20.7: basic part 47, second PEC 12, SCL phase 21 |
| Watchdog, pin monitor | 45 | 25 and 20 |
| Clock, reset | 50 | 38 and 12 |
| Fault collection, check signals, fault injection | 52 | |
| **Additions of level 1** | **≈ 1100** | × 1.36 relative to the total in chapter 18 |
| Second copy | ≈ 2145 | two pairs |
| Delay lines, comparators | ≈ 990 | `clk_p` 616, `clk_i` 312, comparators and self-test ≈ 60 |
| **Additions of level 2** (including level 1) | **≈ 4200** | × 2.4 |

These numbers are the input for the estimate of the hardware metrics SPFM, LFM and PMHF.

**ICG.** A parity flop is under the same ICG as the flops it protects. The second copy has its own set of ICGs, with enables computed in the second copy itself. The blocks `i2c_sf_buschk`, `i2c_sf_clkchk`, `i2c_sf_fcu` and the delay lines are not under any ICG. The same applies to the continuous check flops (`r_flt_*`): if they were gated, a fault that occurs while the IP is idle would not be reported.

**DFT.** The blocks of this chapter follow the same rules of chapter 16. The RTL does not force `sf_*_o` with any DFT port. So that ATPG can activate each branch of the comparators, `a` and `b` must be independently controllable through scan after the insertion.

### 20.14 Physical independence (`SAFETY_LVL = 2`)

| Requirement | How to check |
|---|---|
| The main copy and the second copy are two separate hierarchical blocks, without `flatten` and without gates shared across the boundary | Netlist: no cell has an input or output that belongs to both blocks, except the delay lines and the comparators |
| The two blocks are placed in two regions, separated by at least a distance that the integrator selects according to the technology | Layout |
| The branches of the clock tree and of the reset tree split at the entry point of the IP | CTS report |
| The comparators are placed next to the second copy, `r_safe` next to the output stage | Layout |
| The input delay lines are placed in the region of the second copy, the output delay lines in the region of the main copy | Layout |
| Scan insertion or an ECO must not remove `dont_touch` | Equivalence check after each step |

### 20.15 Flop groups and the mechanisms that cover them

This table answers the question "who sees a fault in this flop" for **every** flop of chapter 18, and it is the input for the estimate mentioned in 20.13. The column "Group" gives the parity group number of 20.6, the section, or the flop names.

- The DC is given separately for the flops and for the combinational logic around them. Parity has a high DC for flops but 0 for the logic that computes the next value, because wrong logic produces wrong data and the parity matches that wrong data.
- For an element covered by several mechanisms, the DC of the best one is used; they are not added up.
- The GE numbers are assumptions; the flop numbers are the estimates of chapter 18. After synthesis, replace both with netlist numbers.

| Block | Element | Group | Flops | Combinational GE | Level 1 mechanism | DC flops | DC logic | DC level 2 |
|---|---|---|---|---|---|---|---|---|
| APB, decoding | Address decoder, read multiplexer, PSLVERR | – | 0 | 900 | – | – | 0 % | 99 % |
| CSR | Configuration registers | 20.3 | 754 | 700 | SM2 | 99 % | 0 % | 99 % |
| CSR | Write enables, W1C, interrupt logic | `r_sw_d` | 1 | 1500 | – | 0 % | 0 % | 99 % |
| CSR | Status registers, flags | 20.3 | 138 | 300 | SM2 | 99 % | 0 % | 99 % |
| FIFO | Memory, read multiplexer | 20.4 | 768 | 1450 | SM3 | 99 % | 99 % | 99 % |
| FIFO | Pointers, marks | 20.4 | 72 | 600 | SM3 | 99 % | 60 % | 99 % |
| Controller | FSM, flags, byte sequencer | 0–4 | 36 | 1000 | SM5, SM6, SM8 | 99 % | 60 % | 99 % |
| Controller | Phase counter, STOP watchdog | `r_cnt`, `r_wd_*` | 54 | 650 | SM15, SM8 | 90 % | 90 % | 99 % |
| Controller | Bus-free wait counter | `r_bft_*` | 28 | 150 | SM8 | 90 % | 90 % | 99 % |
| Controller | Byte path and SDA | `r_byte`, `r_sda_oe`, `r_sda_smp` | 10 | 250 | SM6 | 90 % | 90 % | 99 % |
| Controller | Byte counters, CXFER | 17 | 56 | 150 | SM5 | 99 % | 0 % | 99 % |
| Target | FSM, flags, bit counter | 5–8 | 51 | 950 | SM5, SM6, SM8 | 99 % | 60 % | 99 % |
| Target | Hold and setup counter | – | 16 | 200 | SM6, SM8 (by consequence) | 60 % | 60 % | 99 % |
| Target | Byte path and SDA | `r_byte`, `r_sda_oe` | 9 | 200 | SM6 | 90 % | 90 % | 99 % |
| Target | Latched configuration, address match | 18 | 28 | 350 | SM5 | 99 % | 0 % | 99 % |
| Target | TSTAT, transmit byte counters | 18 | 46 | 200 | SM5 | 99 % | 0 % | 99 % |
| Bus monitor, filters | SCL, SDA, SMBALERT# filters | – | 39 | 300 | – | 0 % | 0 % | 99 % |
| Bus monitor, filters | State, bit counter | 9, 10 | 14 | 300 | SM5, SM6 | 99 % | 60 % | 99 % |
| Bus monitor, filters | Bus idle and timeout counters | – | 40 | 300 | SM8 | 60 % | 60 % | 99 % |
| PEC, SMBus, wake-up | CRC-8 | `r_crc`, `r_crc_new`, `r_smp`, `r_addr_ph` | 18 | 250 | SM14 | 90 % | 90 % | 99 % |
| PEC, SMBus, wake-up | PEC diagnostic register | 19 | 25 | 30 | SM5 | 99 % | 0 % | 99 % |
| PEC, SMBus, wake-up | TEXT, CEXT timers | – | 50 | 300 | SM8 | 60 % | 60 % | 99 % |
| PEC, SMBus, wake-up | ARP, ARA | 11 | 20 | 280 | SM5 | 99 % | 0 % | 99 % |
| PEC, SMBus, wake-up | Wake-up, SMBALERT# pin | 16 | 8 | 60 | SM5 | 99 % | 0 % | 99 % |
| DMA channels | FSM, handshake | 12–15 | 23 | 400 | SM5, SM11 | 99 % | 60 % | 99 % |
| Output stage, interrupts | SCL, SDA, interrupts | – | 15 | 130 | SM6, SM7, SM11 | 90 % | 90 % | 99 % |
| Clock boundary | Payloads and effective configuration | 20.3, 20.5 | 339 | 200 | SM4, SM2 | 99 % | 0 % | 99 % |
| Clock boundary | Event accumulation | 20 | 57 | 60 | SM5 | 99 % | 0 % | 99 % |
| Clock boundary | Gray pointers, handshakes, synchronizers | 20.4, 20.5 | 140 | 80 | SM3, SM4 | 90 % | 90 % | 90 % |
| Clock boundary | FIFO flush command, `TX_REQ` mark | `r_drain`, `r_drain_to`, `r_ttx_snap` | 29 | 60 | SM3 | 99 % | 0 % | 99 % |
| Clock boundary | Level status synchronizers | 14.7 | 52 | 0 | – | 0 % | – | 0 % |
| Clock boundary | CLKMON | – | 68 | 160 | SM9 (ratio measurement) | 60 % | 60 % | 99 % |
| Clock, reset | Clock and reset trees, ICGs | – | 0 | 300 | SM9, SM10 | – | 90 % | 90 % |

**Reading the table**

- **Three places have no hardware mechanism at level 1**: APB decoding, the enables and W1C logic of the CSRs, and the SCL, SDA and SMBALERT# filters. The first two are covered by the configuration read-back (SW1); the filters are shared by the engines and the bus checker, so only E2E sees a fault in them. Level 2 covers all three.
- **The level status synchronizers have no mechanism at either level.** They carry the bits of `STATUS`, `BUSMON` and the wake-up levels. The synchronizers are not duplicated, because two synchronizers of the same signal can give results that differ by one cycle; and these bits carry no parity. A flipped bit disappears after at most `SYNC_STAGES` cycles, but it is still counted as dangerous. This is the largest part that still escapes at level 2, about 40 %; the software timeout covers it.
- **Gray pointers and the handshake synchronizers have a DC of only 90 % even at level 2**, also because they are not duplicated: about one seventh of the part that still escapes.
- `status_intr_stat_o` (32 flops) is not in the table: it is a copy for observation and is not used for a safety function.

**Latent faults of the mechanisms themselves.** The DC is the part of the permanent faults in a mechanism that the self-test after reset finds (fault injection and loopback of 20.12, self-test of the comparators in 20.9); the last column adds LBIST with stuck-at ≥ 90 %.

| Mechanism | Flops | Combinational GE | Self-test of the IP | With LBIST |
|---|---|---|---|---|
| SM1, SM11 check signals | 8 | 300 | 60 % | 90 % |
| SM2 register parity, lock | 128 | 1100 | 60 % | 90 % |
| SM3 ECC, pointer parity | 393 | 900 | 90 % | 96 % |
| SM4 two-wire handshakes, payload parity | 92 | 300 | 60 % | 90 % |
| SM5 state parity | 21 | 450 | 60 % | 90 % |
| SM6, SM14 bus checker, PEC | 59 | 420 | 90 % | 96 % |
| SM7, SM8 pins, watchdog | 45 | 200 | 90 % | 96 % |
| SM15 SCL phase | 21 | 170 | 60 % | 90 % |
| SM9, SM10 clock, reset | 50 | 200 | 60 % | 90 % |
| Safety CSRs | 242 | 250 | 90 % | 96 % |
| Fault collection, injection | 44 | 210 | 90 % | 96 % |
| SM12 second copy | 2145 | 9650 | 99 % | 99 % |
| SM12 delay lines, comparators | 990 | 2900 | 90 % | 99 % |

The rows with 60 % are mechanisms with many similar parity trees: the self-test can exercise every tree with `ARG`, but each run inverts only **one** input of the tree. The rows with 90 % have patterns that go through every bit (ECC, comparators, bus checker in loopback).
