# 1 Programmers Model — I2C Controller/Target (apb_i2c)

## 1.1 About the programmers model

The following information applies to the apb_i2c registers:

- The IP occupies a 4 KB region. The registers are at offsets `0x000` – `0x0E4`, `0x0F8` – `0x0FC` and `0x100` – `0x13C`. An access to any other offset returns `PSLVERR`: a write is ignored and a read returns 0.
- All registers are 32 bits wide and word-aligned; `PADDR[1:0]` is ignored.
- Bits marked RES0 read as 0, and writes to them are ignored.
- A write to an RO field has no effect. A read of a WO field returns 0. Neither case returns an error.
- W1C: writing 1 clears the bit, writing 0 has no effect. If hardware sets the bit in the same cycle, the bit stays 1. W1SC: writing 1 issues a command, and hardware clears the bit.
- Byte strobes: in RW, W1C and W1SC fields, only the byte lanes with `PSTRB` = 1 are affected. `CMD` and `TTXDATA` accept a write when `PSTRB` is not 0 and take a byte lane without a strobe as 0. `DMA_CTRL`, `DMA_BLK`, `DMA1_CTRL` and `DMA1_BLK` are updated only when `PSTRB[0]` = 1. A register with a different rule, such as `TACK` and `SF_KEY`, states it in its description.

## 1.2 Register summary

Table 1-1 shows the registers in offset order from the base address.

*Table 1-1 apb_i2c register summary*

| Offset | Name | Type | Reset | Width | Description |
| --- | --- | --- | --- | --- | --- |
| 0x000 | [CTRL](#reg-ctrl) | RW | `0x00000000` | 32 | Control Register |
| 0x004 | [STATUS](#reg-status) | RO | `0x0000AA00` | 32 | Status Register |
| 0x008 | [INTR_STAT](#reg-intr-stat) | RW | `0x00000201` | 32 | Interrupt Status Register |
| 0x00C | [INTR_EN](#reg-intr-en) | RW | `0x00000000` | 32 | Interrupt Enable Register |
| 0x010 | [INTR_TEST](#reg-intr-test) | WO | — | 32 | Interrupt Test Register |
| 0x014 | [FIFO_CTRL](#reg-fifo-ctrl) | RW | `0x00000000` | 32 | FIFO Threshold Register |
| 0x018 | [FIFO_STAT](#reg-fifo-stat) | RO | `0x00000000` | 32 | FIFO Level Register |
| 0x01C | [CMD](#reg-cmd) | WO | — | 32 | Controller Command Register |
| 0x020 | [CRXDATA](#reg-crxdata) | RO | `0x00000000` | 32 | Controller Receive Data Register |
| 0x024 | [TTXDATA](#reg-ttxdata) | WO | — | 32 | Target Transmit Data Register |
| 0x028 | [TRXDATA](#reg-trxdata) | RO | `0x00000000` | 32 | Target Receive Data Register |
| 0x02C | [TADDR](#reg-taddr) | RW | `0x00000000` | 32 | Target Address Register |
| 0x030 | [TCFG](#reg-tcfg) | RW | `0x00000000` | 32 | Target Configuration Register |
| 0x034 | [HSCFG](#reg-hscfg) | RW | `0x00000001` | 32 | Hs-mode Configuration Register |
| 0x038 | [CSTAT](#reg-cstat) | W1C | `0x00000000` | 32 | Controller Abort Status Register |
| 0x03C | [TSTAT](#reg-tstat) | RO | `0x00000000` | 32 | Target Status Register |
| 0x040 | [TIM_SCL](#reg-tim-scl) | RW | `0x01EA01F4` | 32 | F/S SCL Timing Register |
| 0x044 | [TIM_STA](#reg-tim-sta) | RW | `0x01D60190` | 32 | F/S START Timing Register |
| 0x048 | [TIM_STO](#reg-tim-sto) | RW | `0x01D60190` | 32 | F/S STOP Timing Register |
| 0x04C | [TIM_DAT](#reg-tim-dat) | RW | `0x007D001E` | 32 | F/S Data Timing Register |
| 0x050 | [HS_TIM_SCL](#reg-hs-tim-scl) | RW | `0x00050011` | 32 | Hs SCL Timing Register |
| 0x054 | [HS_TIM_STA](#reg-hs-tim-sta) | RW | `0x00100010` | 32 | Hs START Timing Register |
| 0x058 | [HS_TIM_STO](#reg-hs-tim-sto) | RW | `0x00000010` | 32 | Hs STOP Timing Register |
| 0x05C | [HS_TIM_DAT](#reg-hs-tim-dat) | RW | `0x00090001` | 32 | Hs Data Timing Register |
| 0x060 | [FILTER](#reg-filter) | RW | `0x00000105` | 32 | Spike Filter Register |
| 0x064 | [TIMEOUT](#reg-timeout) | RW | `0x003567E0` | 32 | SCL Low Timeout Register |
| 0x068 | [BUSIDLE](#reg-busidle) | RW | `0x0000157C` | 32 | Bus Idle Threshold Register |
| 0x06C | [DEVID](#reg-devid) | RW | `DEVID_RST` | 32 | Device ID Register |
| 0x070 | [BUSMON](#reg-busmon) | RW | `0x00000603` | 32 | Bus Monitor and Override Register |
| 0x074 | [DMA_CTRL](#reg-dma-ctrl) | RW | `0x00000000` | 32 | DMA Control Register |
| 0x078 | [DMA_BLK](#reg-dma-blk) | RW | `0x00000000` | 32 | DMA Block Size Register |
| 0x07C | [DMA_STAT](#reg-dma-stat) | RW | `0x00000000` | 32 | DMA Status Register |
| 0x080 | [TADDR2](#reg-taddr2) | RW | `0x00000000` | 32 | Target Address Register 2 |
| 0x084 | [TMASK](#reg-tmask) | RW | `0x00000000` | 32 | Target Address Mask Register |
| 0x088 | [TADDR10](#reg-taddr10) | RW | `0x00000000` | 32 | Target 10-bit Address Register |
| 0x08C | [TACK](#reg-tack) | RW | `0x00000000` | 32 | Target Acknowledge Control Register |
| 0x090 | [SMB_CTRL](#reg-smb-ctrl) | RW | `0x00FF0000` | 32 | SMBus Control Register |
| 0x094 | [SMB_ALERT](#reg-smb-alert) | RW | `0x00000000` | 32 | SMBus Alert Register |
| 0x098 | [SMB_TLOW](#reg-smb-tlow) | RW | `0x0DBB249F` | 32 | SMBus Clock Low Extend Register |
| 0x09C | [RECOV](#reg-recov) | RW | `0x36EF0000` | 32 | Bus Recovery Configuration Register |
| 0x0A0 | [PEC_STAT](#reg-pec-stat) | RO | `0x00000000` | 32 | PEC Status Register |
| 0x0A4 | [ARP_CTRL](#reg-arp-ctrl) | RW | `0x00000000` | 32 | ARP Control Register |
| 0x0A8 | [ARP_STAT](#reg-arp-stat) | RW | `0x00000000` | 32 | ARP Status Register |
| 0x0AC | [CXFER](#reg-cxfer) | RO | `0x00000000` | 32 | Controller Transfer Count Register |
| 0x0B0 | [UDID0](#reg-udid0) | RW | `UDID_RST[31:0]` | 32 | ARP UDID Register 0 |
| 0x0B4 | [UDID1](#reg-udid1) | RW | `UDID_RST[63:32]` | 32 | ARP UDID Register 1 |
| 0x0B8 | [UDID2](#reg-udid2) | RW | `UDID_RST[95:64]` | 32 | ARP UDID Register 2 |
| 0x0BC | [UDID3](#reg-udid3) | RW | `UDID_RST[127:96]` | 32 | ARP UDID Register 3 |
| 0x0C0 | [DMA1_CTRL](#reg-dma1-ctrl) | RW | `0x00000000` | 32 | DMA Channel 1 Control Register |
| 0x0C4 | [DMA1_BLK](#reg-dma1-blk) | RW | `0x00000000` | 32 | DMA Channel 1 Block Size Register |
| 0x0C8 | [DMA1_STAT](#reg-dma1-stat) | RW | `0x00000000` | 32 | DMA Channel 1 Status Register |
| 0x0CC | [WAKE_CTRL](#reg-wake-ctrl) | RW | `0x00000000` | 32 | Wake-up Control Register |
| 0x0D0 | [WAKE_STAT](#reg-wake-stat) | W1C | `0x00000000` | 32 | Wake-up Status Register |
| 0x0D4 | [CLKGATE](#reg-clkgate) | RW | `0x00000000` | 32 | Clock Gating Control Register |
| 0x0D8 | [CLKMON](#reg-clkmon) | RW | `0x00010100` | 32 | I2C Clock Monitor Register |
| 0x0DC | [TXFER](#reg-txfer) | RO | `0x00000000` | 32 | Target Transmit Byte Count Register |
| 0x0E0 | [UFMCFG](#reg-ufmcfg) | RW | `0x00000000` | 32 | Ultra Fast-mode Configuration Register |
| 0x0E4 | [SMB_APIN](#reg-smb-apin) | RW | `0x00000000` | 32 | SMBus Alert Pin Register |
| 0x0F8 | [PARAM](#reg-param) | RO | `0x0011FF00` + `FIFO_DEPTH` + (`TFIFO_DEPTH` << 24) + (`SAFETY_LVL` << 17) | 32 | Parameter Register |
| 0x0FC | [VERSION](#reg-version) | RO | `0x00030600` | 32 | Version Register |
| 0x100 | [SF_CAP](#reg-sf-cap) | RO | `0x0000_0001` / `0x0000_0212` | 32 | Safety Capability Register |
| 0x104 | [SF_KEY](#reg-sf-key) | WO/RO | `0x00000000` | 32 | Safety Lock Register |
| 0x108 | [SF_CTRL](#reg-sf-ctrl) | RW | `0x00000000` | 32 | Safety Control Register |
| 0x10C | [SF_FSTAT](#reg-sf-fstat) | W1C | `0x00000000` | 32 | Safety Fault Status Register |
| 0x110 | [SF_FFI](#reg-sf-ffi) | RO | `0x00000000` | 32 | Safety First Fault Information Register |
| 0x114 | [SF_FEN](#reg-sf-fen) | RW | `0x0003FFFF` | 32 | Safety Fault Output Enable Register |
| 0x118 | [SF_SEN](#reg-sf-sen) | RW | `0x0003D0BE` | 32 | Safety Safe State Enable Register |
| 0x11C | [SF_IEN](#reg-sf-ien) | RW | `0x00000000` | 32 | Safety Interrupt Enable Register |
| 0x120 | [SF_CECNT](#reg-sf-cecnt) | RW | `0x00000800` | 32 | Safety Corrected Error Counter Register |
| 0x124 | [SF_WDG](#reg-sf-wdg) | RW | `0x00003568` | 32 | Safety Progress Watchdog Register |
| 0x128 | [SF_PAD](#reg-sf-pad) | RW | `0x00000C40` | 32 | Safety Pad Monitor Register |
| 0x12C | [SF_CLK](#reg-sf-clk) | RW | `0x00000400` | 32 | Safety Clock Window Register |
| 0x130 | [SF_CLKLIM](#reg-sf-clklim) | RW | `0x044003C0` | 32 | Safety Clock Limit Register |
| 0x134 | [SF_INJ](#reg-sf-inj) | RW | `0x00000000` | 32 | Safety Fault Injection Register |
| 0x138 | [SF_TEST](#reg-sf-test) | RW | `0x00000000` | 32 | Safety Self-test Register |
| 0x13C | [SF_STAT](#reg-sf-stat) | RW | `0x00000008` | 32 | Safety Status Register |

## 1.3 Register descriptions

This section describes the apb_i2c registers. Table 1-1 provides cross-references to individual registers.

<a id="reg-ctrl"></a>
### 1.3.1 Control Register, CTRL

The CTRL characteristics are:

- **Purpose**

  Enables and disables the IP, selects the controller and target roles, selects how the controller opens a transaction, and accepts one-shot commands: FIFO flush, transfer abort, bus clear and soft reset.

- **Usage constraints**

  The register holds both configuration bits (bits [4:0]) and W1SC command bits. To issue a command, write the current configuration value together with the command bit. Do not use read-modify-write.

  Each bit group is updated only when its byte lane has `PSTRB` = 1: bits [4:0] need `PSTRB[0]`, bits [11:8] need `PSTRB[1]`, bits [18:16] need `PSTRB[2]` and bit [31] needs `PSTRB[3]`.

  Clearing `EN` while the controller owns the bus releases the bus immediately without a STOP. Use this only for error recovery. To stop a transfer cleanly, use `ABORT`.

  With `ASYNC_CLK` = 1, `CTRL` crosses the clock boundary: a further write while `STATUS.CFG_BUSY` = 1 is stalled with `PREADY` = 0.

- **Attributes**

  CTRL is a 32-bit read/write register at offset 0x000 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-1 shows the CTRL bit assignments.

![Figure 1-1 CTRL bit assignments](figures/CTRL.svg)

*Figure 1-1 CTRL bit assignments*

Table 1-2 shows the CTRL bit assignments.

*Table 1-2 CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | SWRST | W1SC | `0b0` | Soft reset. Writing 1 resets both clock domains, the `I2C_CLK` side first: SCL and SDA are released, the FSMs return to their reset state, the four FIFOs are emptied, all event bits of `INTR_STAT`, `CSTAT`, `TSTAT`, `CXFER`, `TXFER`, `PEC_STAT`, `WAKE_STAT`, `STATUS.CMD_LOCKED`, `ARP_STAT.AR` and the events of `ARP_STAT`, `SMB_ALERT.REQ`, `SMB_APIN.ALERT`, the hold state of `TACK`, and `EN`, `DONE`, `DENY`, `END` of both DMA channels are cleared, and `CTRL.EN`, `CTRL_EN`, `TGT_EN`, `ABORT`, `BUSCLR`, `SMBRST` return to 0. Configuration is retained.<br><br>The bit reads as 1 until the reset is complete, after a few cycles of each clock; software waits until it reads as 0. Until then every write is stalled with `PREADY` = 0, except writes to `CLKMON`. `HS_EN` and `STARTBYTE_EN` take the values written in the same access.<br><br>With `ASYNC_CLK` = 0, the reset completes in one `PCLK` cycle and the bit always reads as 0. |
| [30:19] | - | RES0 | - | Reserved, RES0. |
| [18] | SMBRST | W1SC | `0b0` | SMBus reset. Write 1 to hold SCL low for `RECOV.RSTLOW` × 256 cycles, long enough for every SMBus device on the bus to reset its interface, and then send a STOP. The bit reads as 1 while the operation runs and clears itself when it completes; `INTR_STAT.BUSCLR_DONE` is then set.<br><br>The command is accepted only when `EN` = `CTRL_EN` = 1 and the controller does not own the bus. Otherwise the bit clears immediately. A START command that waits for a free bus is kept, as with `BUSCLR`.<br><br>`ABORT` stops an SMBus reset that is running. Do not write `ABORT` and `SMBRST` in the same access. |
| [17] | BUSCLR | W1SC | `0b0` | Bus clear. Write 1 to free the bus when a target holds SDA low: the controller sends nine SCL pulses followed by a STOP. Use it only when the bus is known to be stuck: on a working bus, these pulses destroy the transaction of another controller. The bit reads as 1 while the bus clear runs, including the SMBus reset that hardware adds when `RECOV.BC_RST` = 1 and SDA is still low, and clears itself when everything has completed; `INTR_STAT.BUSCLR_DONE` is then set.<br><br>The command is accepted only when `EN` = `CTRL_EN` = 1 and the controller does not own the bus. Otherwise the bit clears immediately and nothing happens on the bus. A START command that waits for a free bus does not prevent the bus clear: it is kept and sent afterwards.<br><br>`ABORT` stops a bus clear that is running. Do not write `ABORT` and `BUSCLR` in the same access. |
| [16] | ABORT | W1SC | `0b0` | Controller transfer abort. Write 1 to request an abort. The CMD FIFO is flushed, `CSTAT.USER_ABORT` is set, and `EN` of the DMA channel with `SEL` = CMD is cleared. With `RECOV.CMD_LOCK` = 1, the CMD FIFO is locked.<br><br>If the controller owns the bus, it completes the current byte, sends a STOP and then sets `INTR_STAT.CMPL`; the bit reads as 1 until then. If the controller does not own the bus, the bit clears immediately and no event occurs.<br><br>If a bus clear or an SMBus reset is running, SCL and SDA are released at once; `INTR_STAT.BUSCLR_DONE` and `CSTAT.BC_FAIL` are set. |
| [15:12] | - | RES0 | - | Reserved, RES0. |
| [11] | TRX_FLUSH | W1SC | `0b0` | TRX FIFO flush. Writing 1 empties the TRX FIFO. Reads as 0. |
| [10] | TTX_FLUSH | W1SC | `0b0` | TTX FIFO flush. Writing 1 empties the TTX FIFO. Use only when the target is not acting as target-transmitter. Reads as 0. |
| [9] | CRX_FLUSH | W1SC | `0b0` | CRX FIFO flush. Writing 1 empties the CRX FIFO. Reads as 0. |
| [8] | CMD_FLUSH | W1SC | `0b0` | CMD FIFO flush. Writing 1 empties the CMD FIFO, and unlocks it if `STATUS.CMD_LOCKED` = 1. A START command that waits for the bus (`STATUS.CTRL_WAIT` = 1) is cancelled as well, without any event. Stop the writer of the commands first (CPU, and the DMA channel with `SEL` = CMD): this bit does not disable the DMA channel. Use only when `STATUS.CTRL_ACTIVE` = 0; to stop a transfer that is running on the bus, use `ABORT`. Reads as 0. |
| [7:5] | - | RES0 | - | Reserved, RES0. |
| [4] | STARTBYTE_EN | RW | `0b0` | START byte. Ignored when `HS_EN` = 1.<br><br>`0b0` The controller opens a transaction with a normal START.<br>`0b1` On every new START, the controller sends `S 0000_0001 Ā Sr` before the address byte. |
| [3] | HS_EN | RW | `0b0` | Controller Hs-mode.<br><br>`0b0` The controller uses F/S-mode.<br>`0b1` On every new START, the controller sends the controller code `0000_1` + `HSCFG.MCODE` in F/S-mode, then a Repeated START, and runs in Hs-mode until the STOP. |
| [2] | TGT_EN | RW | `0b0` | Target enable. Sampled at every START (S or Sr). If the bit is cleared during a transaction, the target completes that transaction before it stops responding. This is the safe way to disable the target on a running bus.<br><br>`0b0` The target does not respond to any address.<br>`0b1` The target responds to the addresses configured in `TADDR` and `TCFG`. |
| [1] | CTRL_EN | RW | `0b0` | Controller enable. Clearing the bit while the controller owns the bus, or while a START command waits for a free bus, acts as `ABORT`. Clearing it while the controller is idle keeps the commands in the CMD FIFO.<br><br>`0b0` Controller disabled.<br>`0b1` The controller fetches and executes commands from the CMD FIFO. |
| [0] | EN | RW | `0b0` | IP enable.<br><br>`0b0` IP disabled. The FSMs are held in reset, SCL and SDA are released, the bus monitor stops and the bus state returns to F/S-mode. FIFO contents and registers are retained. Locked registers are writable.<br>`0b1` IP enabled. The bus monitor starts observing the bus; `STATUS.BUS_BUSY` = 1 until the IP detects a STOP, or detects SCL = SDA = 1 continuously for `BUSIDLE.IDLE_VAL` cycles. |

<a id="reg-status"></a>
### 1.3.2 Status Register, STATUS

The STATUS characteristics are:

- **Purpose**

  Reports the current state of the bus, the controller, the target and the four FIFOs.

- **Usage constraints**

  The value changes continuously with bus activity; each read is a snapshot. Writes are ignored.

- **Attributes**

  STATUS is a 32-bit read-only register at offset 0x004 from the apb_i2c base address. The reset value is `0x0000AA00`.

  The reset value corresponds to four empty FIFOs.

Figure 1-2 shows the STATUS bit assignments.

![Figure 1-2 STATUS bit assignments](figures/STATUS.svg)

*Figure 1-2 STATUS bit assignments*

Table 1-3 shows the STATUS bit assignments.

*Table 1-3 STATUS bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:21] | - | RES0 | - | Reserved, RES0. |
| [20] | CTRL_WAIT | RO | `0b0` | A START command has left the CMD FIFO and waits for the bus. 1 from the moment the controller accepts the command until the START appears on the bus, also while a bus clear or an SMBus reset comes in between. Drop this command with `CTRL.CMD_FLUSH` or `CTRL.ABORT`. When the wait ends because of `RECOV.BFT` or `ABORT`, the bit returns to 0 only after the cause can be read in `CSTAT`. To conclude that the controller is idle, also check `CTRL_ACTIVE` = 0 and `CMD_EMPTY` = 1, and read `STATUS` twice. |
| [19] | CMD_LOCKED | RO | `0b0` | The CMD FIFO is locked after an abort. Can be 1 only when `RECOV.CMD_LOCK` = 1. While locked, every entry written to `CMD` is accepted without an error and discarded, and causes no bus activity. Unlock with `CTRL.CMD_FLUSH` = 1; a soft reset also unlocks it. |
| [18] | CFG_BUSY | RO | `0b0` | A register write is being transferred to the `I2C_CLK` domain. Always 0 when `ASYNC_CLK` = 0. While this bit is 1, every write is stalled with `PREADY` = 0, except writes to registers that belong to the `PCLK` domain only. The wait is bounded by `CLKMON.LIM`. The background check of `CLKMON.BG_EN` does not set this bit. |
| [17] | SMBRST_ACTIVE | RO | `0b0` | SMBus reset in progress (SCL held low, then a STOP), started by `CTRL.SMBRST`, or by hardware after a failed bus clear when `RECOV.BC_RST` = 1. |
| [16] | - | RES0 | - | Reserved, RES0. |
| [15] | TRX_EMPTY | RO | `0b1` | TRX FIFO empty. 1 when the TRX FIFO holds no entry. |
| [14] | TRX_FULL | RO | `0b0` | TRX FIFO full. 1 when the TRX FIFO holds `TFIFO_DEPTH` entries. |
| [13] | TTX_EMPTY | RO | `0b1` | TTX FIFO empty. |
| [12] | TTX_FULL | RO | `0b0` | TTX FIFO full. |
| [11] | CRX_EMPTY | RO | `0b1` | CRX FIFO empty. |
| [10] | CRX_FULL | RO | `0b0` | CRX FIFO full. |
| [9] | CMD_EMPTY | RO | `0b1` | CMD FIFO empty. |
| [8] | CMD_FULL | RO | `0b0` | CMD FIFO full. |
| [7] | BUSCLR_ACTIVE | RO | `0b0` | Bus clear in progress. 1 from acceptance of the `CTRL.BUSCLR` command until its SCL pulses and its STOP have ended. If an SMBus reset follows (`RECOV.BC_RST` = 1), this bit returns to 0 and `SMBRST_ACTIVE` becomes 1, while `CTRL.BUSCLR` stays 1. |
| [6] | HS_ACTIVE | RO | `0b0` | Bus in Hs-mode. 1 from the moment the bus monitor detects an Hs controller code, sent by the IP or by another controller, until the next STOP, until the bus becomes free without a STOP (`BUSIDLE.IDLE_VAL`), or until `CTRL.EN` = 0. Same value as the `hs_mode_o` output. |
| [5] | TGT_HOLD | RO | `0b0` | Target clock stretching. 1 while the target holds SCL low waiting for software: no room in the TRX FIFO while receiving, TTX FIFO empty while transmitting, or waiting for `TACK` (`TACK.HOLD` = 1 in that case). |
| [4] | TGT_RW | RO | `0b0` | Target direction in the current transaction.<br><br>`0b0` Target receives (the external controller writes).<br>`0b1` Target transmits (the external controller reads). |
| [3] | TGT_ACTIVE | RO | `0b0` | Target addressed. 1 from the moment the target ACKs one of its addresses until the STOP, until a Repeated START with a non-matching address or with one that starts a Device ID, ARA or ARP access, until `SCL_TOUT`, or until the bus becomes free without a STOP. When the bit returns to 0, every event of that transaction is already in `INTR_STAT`. |
| [2] | CTRL_HOLD | RO | `0b0` | The controller holds SCL low because the CMD FIFO is empty (waiting for the next command) or the CRX FIFO is full (waiting for software to read). |
| [1] | CTRL_ACTIVE | RO | `0b0` | Controller active. 1 while the controller owns the bus, from the START it sends until the STOP or a lost arbitration, and while a bus clear or an SMBus reset is running. A START command that still waits for the bus does not set this bit: see `CTRL_WAIT`. When the bit returns to 0, all events and all `CSTAT` bits of that transfer can already be read. |
| [0] | BUS_BUSY | RO | `0b0` | Bus busy.<br><br>`0b0` Bus free: the IP has detected a STOP, or SCL = SDA = 1 continuously for `BUSIDLE.IDLE_VAL` cycles.<br>`0b1` Bus busy: the IP has detected a START or SCL low but no STOP yet, or the IP has just been enabled and has not yet established that the bus is free. |

<a id="reg-intr-stat"></a>
### 1.3.3 Interrupt Status Register, INTR_STAT

The INTR_STAT characteristics are:

- **Purpose**

  Reports the raw status, that is before masking, of the 32 interrupt sources.

- **Usage constraints**

  An event bit (W1C) is set by hardware when the event occurs and stays set until software writes 1 to it. Writing 0 has no effect. If hardware sets and software clears the bit in the same cycle, the bit stays 1. Writing `0xFFFF_FCFC` clears all event bits.

  A level bit (RO) reflects a FIFO threshold condition directly. Software cannot clear it; it returns to 0 when the condition ends.

  Bits are set even when the corresponding `INTR_EN` bit is 0, so software can poll this register without enabling interrupts.

- **Configurations**

  When `SMBUS_EN` = 0, bits `PEC_ERR`, `ARA_DONE`, `ARP`, `TEXT_TOUT` and `CEXT_TOUT` always read as 0; `SDA_TOUT` still works. When `ARP_EN` = 0, bit `ARP` always reads as 0. When `ASYNC_CLK` = 0, bit `CLK_LOST` always reads as 0. When `DMA_CH` = 0, bit `DMA_DONE` always reads as 0.

- **Attributes**

  INTR_STAT is a 32-bit read/write register at offset 0x008 from the apb_i2c base address. The reset value is `0x00000201`.

  After reset, `CMD_THR` and `TTX_THR` read as 1 because the CMD and TTX FIFOs are empty and the thresholds are 0. They do not cause an interrupt because `INTR_EN` = 0.

Figure 1-3 shows the INTR_STAT bit assignments.

![Figure 1-3 INTR_STAT bit assignments](figures/INTR_STAT.svg)

*Figure 1-3 INTR_STAT bit assignments*

Table 1-4 shows the INTR_STAT bit assignments.

*Table 1-4 INTR_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | QUICK | W1C | `0b0` | The target received a Quick Command: a STOP (or Sr) right after the address ACK. Direction in `TSTAT.RW`. Does not apply to the general call and 10-bit addresses. Group `irq_tgt_o`. |
| [30] | SDA_TOUT | W1C | `0b0` | SDA stuck. Set when `RECOV.SDA_TOUT_EN` = 1 and SDA stays low while SCL is high for `TIMEOUT.TOUT_VAL` `I2C_CLK` cycles. Reported only; the IP takes no action. Group `irq_err_o`. |
| [29] | CEXT_TOUT | W1C | `0b0` | The cumulative time by which the controller of the IP stretched SCL within one byte exceeded `SMB_TLOW.CEXT`. Group `irq_err_o`. |
| [28] | TEXT_TOUT | W1C | `0b0` | The cumulative time by which a target stretched SCL in the transaction exceeded `SMB_TLOW.TEXT`. If the IP target was stretching, it has released SCL and SDA; the TTX FIFO is flushed if the target was answering a read with data from TTX. Group `irq_err_o`. |
| [27] | ARP | W1C | `0b0` | An ARP event occurred. The event type is in `ARP_STAT`. Group `irq_tgt_o`. |
| [26] | ARA_DONE | W1C | `0b0` | The IP has answered the Alert Response Address, and hardware has cleared `SMB_ALERT.REQ`. Group `irq_tgt_o`. |
| [25] | CLK_LOST | W1C | `0b0` | `I2C_CLK` lost. Set together with `CLKMON.LOST`, when the `I2C_CLK` domain does not answer a handshake or a background check within the limit. Group `irq_err_o`. |
| [24] | PEC_ERR | W1C | `0b0` | A received PEC byte was wrong, in the controller or the target role. Details in `PEC_STAT`. Group `irq_err_o`. |
| [23] | TARB_LOST | W1C | `0b0` | The target lost arbitration while transmitting: it released SDA (bit 1) but the bus was 0. The TTX FIFO is flushed if the target was sending data from TTX; the Device ID sets this bit but does not flush TTX. ARA and ARP do not set this bit. Group `irq_tgt_o`. |
| [22] | TACK_REQ | W1C | `0b0` | The target has received the 8 bits of a byte and holds SCL, waiting for the ACK/NACK decision through `TACK`. Group `irq_tgt_o`. |
| [21] | DMA_DONE | W1C | `0b0` | DMA channel done. Set together with `DMA_STAT.DONE` or `DMA1_STAT.DONE`. Drives `irq_ctrl_o` when the channel with `DONE` = 1 serves CMD or CRX, `irq_tgt_o` when it serves TTX or TRX, and always `irq_o`. |
| [20] | FIFO_ERR | W1C | `0b0` | FIFO access error. Set when a write to `CMD` or `TTXDATA` finds the FIFO full, or a read of `CRXDATA` or `TRXDATA` finds the FIFO empty. That access also returns `PSLVERR`. Group `irq_err_o`. |
| [19] | BUS_ERR | W1C | `0b0` | Bus error. Set when the bus monitor detects a START or STOP at an illegal position within a byte. If the controller owns the bus, the transfer is aborted without a STOP. If it is waiting for the bus, its command is not affected. Group `irq_err_o`. |
| [18] | SCL_TOUT | W1C | `0b0` | SCL timeout. Set when `TIMEOUT.TOUT_EN` = 1 and SCL stays low for `TIMEOUT.TOUT_VAL` `I2C_CLK` cycles; set once per SCL-low interval. The target releases the bus. With `RECOV.TOUT_STOP` = 0, the controller releases the bus. With `TOUT_STOP` = 1, the controller ends the byte and sends a STOP; if SCL stays low for another `TOUT_VAL` cycles, the bit is set a second time and the controller releases the bus. Group `irq_err_o`. |
| [17] | TTX_UNF | W1C | `0b0` | Target transmit underflow. The target had to send a byte with an empty TTX FIFO while not allowed to hold SCL, and sent `0xFF` instead. Occurs when `TCFG.NOSTRETCH` = 1, or when `TCFG.QUICK_RD` = 1 and the controller reads the whole first byte. Group `irq_err_o`. |
| [16] | TRX_OVF | W1C | `0b0` | Target receive overflow. Set when `TCFG.NOSTRETCH` = 1 and the TRX FIFO lacks space; the target NACKs and discards the byte. Also set when an ACKed byte that waits for space in the TRX FIFO is dropped because of `SCL_TOUT` or `TEXT_TOUT`. This flag does not tell which frame lost a byte: see bit 7 of `TRXDATA.DATA` in the end entry. Group `irq_err_o`. |
| [15] | HS_DET | W1C | `0b0` | Hs-mode detected. Set when the bus monitor receives an Hs controller code (`0000_1xxx`) followed by a NACK, whether sent by the IP or by another controller. For a code sent by the IP itself, the bit is set regardless of the ACK bit level. Group `irq_tgt_o`. |
| [14] | GC_SWRST | W1C | `0b0` | General call reset. Set when the target receives a general call whose second byte is `0x06`. The byte is still written to the TRX FIFO. The IP does not reset itself; software decides how to respond. Group `irq_tgt_o`. |
| [13] | TTX_DONE | W1C | `0b0` | Target transmit done. Set when the external controller NACKs a byte sent by the target, which ends the read. Data left in the TTX FIFO is kept when `TCFG.TTX_ACLR` = 0 and flushed when `TTX_ACLR` = 1. Group `irq_tgt_o`. |
| [12] | TSTOP | W1C | `0b0` | Target transaction end. Set at the STOP of a transaction in which the target was addressed, and when the bus becomes free by `BUSIDLE.IDLE_VAL` without a STOP while the target is addressed. The end entry is written to the TRX FIFO at the same time. Group `irq_tgt_o`. |
| [11] | TADDR | W1C | `0b0` | Target addressed. Set when the target ACKs one of its addresses or the general call address; `TSTAT` gives the address and direction. The Device ID sequence does not set this bit. Group `irq_tgt_o`. |
| [10] | TX_REQ | W1C | `0b0` | Target data request. Set when the target must send the next byte but the TTX FIFO is empty, and starts holding SCL low until software writes `TTXDATA`. Group `irq_tgt_o`. |
| [9] | TTX_THR | RO | `0b1` | TTX FIFO threshold (level bit). 1 when the TTX FIFO level ≤ `FIFO_CTRL.TTX_THR`. Group `irq_tgt_o`. |
| [8] | TRX_THR | RO | `0b0` | TRX FIFO threshold (level bit). 1 when the TRX FIFO level > `FIFO_CTRL.TRX_THR`. Group `irq_tgt_o`. |
| [7] | BUSCLR_DONE | W1C | `0b0` | Bus clear or SMBus reset ended, including when it was stopped by `CTRL.ABORT`. When an SMBus reset follows the bus clear (`RECOV.BC_RST` = 1), the bit is set only after that reset. The result is in `CSTAT.BC_FAIL`, which is set at the same time. Group `irq_ctrl_o`. |
| [6] | CMD_STALL | W1C | `0b0` | Controller waiting for a command. Set when the controller owns the bus, the previous command had no `STOP`, the CMD FIFO is empty and the controller starts holding SCL low. Group `irq_ctrl_o`. |
| [5] | CMD_ERR | W1C | `0b0` | Command sequence error. Set when the controller fetches an illegal command (see the rules at `CMD`); the CMD FIFO is flushed and `CSTAT.CMD_ERR` is set. Group `irq_ctrl_o`. |
| [4] | ARB_LOST | W1C | `0b0` | Arbitration lost. The controller releases the bus, the CMD FIFO is flushed and `CSTAT.ARB_LOST` is set. Group `irq_ctrl_o`. |
| [3] | NACK | W1C | `0b0` | Unexpected NACK. Set when a byte sent by the controller is NACKed and the command has no `NAKOK`; the controller aborts the transfer with a STOP. `CSTAT.NACK_ADDR` or `CSTAT.NACK_DATA` tells which byte was NACKed. Group `irq_ctrl_o`. |
| [2] | CMPL | W1C | `0b0` | Controller transfer complete. Set when the controller has sent a STOP and returned to idle, including the STOP of an abort; and when the controller stops waiting for a free bus because of `RECOV.BFT` (`CSTAT.BUS_TOUT`). Not set when a transfer ends without a STOP (`SCL_TOUT`, `BUS_ERR`, lost arbitration). Group `irq_ctrl_o`. |
| [1] | CRX_THR | RO | `0b0` | CRX FIFO threshold (level bit). 1 when the CRX FIFO level > `FIFO_CTRL.CRX_THR`. Group `irq_ctrl_o`. |
| [0] | CMD_THR | RO | `0b1` | CMD FIFO threshold (level bit). 1 when the CMD FIFO level ≤ `FIFO_CTRL.CMD_THR`. Group `irq_ctrl_o`. |

<a id="reg-intr-en"></a>
### 1.3.4 Interrupt Enable Register, INTR_EN

The INTR_EN characteristics are:

- **Purpose**

  Selects which interrupt sources drive the `irq_*` lines.

- **Usage constraints**

  Bits have the same positions and names as in `INTR_STAT`. Each interrupt line is the OR of `INTR_STAT & INTR_EN` over one bit group: `irq_ctrl_o` for bits [7:0]; `irq_tgt_o` for bits [15:8], 22, 23, 26, 27 and 31; `irq_err_o` for bits [20:16], 24, 25, 28, 29 and 30; `irq_o` for bits [31:0]. Bit 21 (`DMA_DONE`) also drives `irq_ctrl_o` or `irq_tgt_o`, depending on the FIFO that the channel serves.

  The interrupt lines are driven from flops and lag `INTR_STAT` by one `PCLK` cycle. Enabling a bit whose `INTR_STAT` bit is already 1 raises the line in the next cycle.

- **Configurations**

  The bit of an interrupt that is not present (see `INTR_STAT`) can still be written and read back, but has no effect.

- **Attributes**

  INTR_EN is a 32-bit read/write register at offset 0x00C from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-4 shows the INTR_EN bit assignments.

![Figure 1-4 INTR_EN bit assignments](figures/INTR_EN.svg)

*Figure 1-4 INTR_EN bit assignments*

Table 1-5 shows the INTR_EN bit assignments.

*Table 1-5 INTR_EN bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | QUICK | RW | `0b0` | Enables interrupt `INTR_STAT.QUICK`. |
| [30] | SDA_TOUT | RW | `0b0` | Enables interrupt `INTR_STAT.SDA_TOUT`. |
| [29] | CEXT_TOUT | RW | `0b0` | Enables interrupt `INTR_STAT.CEXT_TOUT`. |
| [28] | TEXT_TOUT | RW | `0b0` | Enables interrupt `INTR_STAT.TEXT_TOUT`. |
| [27] | ARP | RW | `0b0` | Enables interrupt `INTR_STAT.ARP`. |
| [26] | ARA_DONE | RW | `0b0` | Enables interrupt `INTR_STAT.ARA_DONE`. |
| [25] | CLK_LOST | RW | `0b0` | Enables interrupt `INTR_STAT.CLK_LOST`. |
| [24] | PEC_ERR | RW | `0b0` | Enables interrupt `INTR_STAT.PEC_ERR`. |
| [23] | TARB_LOST | RW | `0b0` | Enables interrupt `INTR_STAT.TARB_LOST`. |
| [22] | TACK_REQ | RW | `0b0` | Enables interrupt `INTR_STAT.TACK_REQ`. |
| [21] | DMA_DONE | RW | `0b0` | Enables interrupt `INTR_STAT.DMA_DONE`. |
| [20] | FIFO_ERR | RW | `0b0` | Enables interrupt `INTR_STAT.FIFO_ERR`. |
| [19] | BUS_ERR | RW | `0b0` | Enables interrupt `INTR_STAT.BUS_ERR`. |
| [18] | SCL_TOUT | RW | `0b0` | Enables interrupt `INTR_STAT.SCL_TOUT`. |
| [17] | TTX_UNF | RW | `0b0` | Enables interrupt `INTR_STAT.TTX_UNF`. |
| [16] | TRX_OVF | RW | `0b0` | Enables interrupt `INTR_STAT.TRX_OVF`. |
| [15] | HS_DET | RW | `0b0` | Enables interrupt `INTR_STAT.HS_DET`. |
| [14] | GC_SWRST | RW | `0b0` | Enables interrupt `INTR_STAT.GC_SWRST`. |
| [13] | TTX_DONE | RW | `0b0` | Enables interrupt `INTR_STAT.TTX_DONE`. |
| [12] | TSTOP | RW | `0b0` | Enables interrupt `INTR_STAT.TSTOP`. |
| [11] | TADDR | RW | `0b0` | Enables interrupt `INTR_STAT.TADDR`. |
| [10] | TX_REQ | RW | `0b0` | Enables interrupt `INTR_STAT.TX_REQ`. |
| [9] | TTX_THR | RW | `0b0` | Enables interrupt `INTR_STAT.TTX_THR`. |
| [8] | TRX_THR | RW | `0b0` | Enables interrupt `INTR_STAT.TRX_THR`. |
| [7] | BUSCLR_DONE | RW | `0b0` | Enables interrupt `INTR_STAT.BUSCLR_DONE`. |
| [6] | CMD_STALL | RW | `0b0` | Enables interrupt `INTR_STAT.CMD_STALL`. |
| [5] | CMD_ERR | RW | `0b0` | Enables interrupt `INTR_STAT.CMD_ERR`. |
| [4] | ARB_LOST | RW | `0b0` | Enables interrupt `INTR_STAT.ARB_LOST`. |
| [3] | NACK | RW | `0b0` | Enables interrupt `INTR_STAT.NACK`. |
| [2] | CMPL | RW | `0b0` | Enables interrupt `INTR_STAT.CMPL`. |
| [1] | CRX_THR | RW | `0b0` | Enables interrupt `INTR_STAT.CRX_THR`. |
| [0] | CMD_THR | RW | `0b0` | Enables interrupt `INTR_STAT.CMD_THR`. |

<a id="reg-intr-test"></a>
### 1.3.5 Interrupt Test Register, INTR_TEST

The INTR_TEST characteristics are:

- **Purpose**

  Lets software set the event bits of `INTR_STAT`, to test the interrupt handler without creating the real condition on the bus.

- **Usage constraints**

  Writing 1 to an event bit sets the corresponding `INTR_STAT` bit exactly as the real event would; the `irq_*` line rises if the bit is enabled in `INTR_EN`. Writing 0 has no effect.

  Level bits cannot be set through this register. Reads return 0.

- **Configurations**

  Writing 1 to the bit of an interrupt that is not present (see `INTR_STAT`) has no effect.

- **Attributes**

  INTR_TEST is a 32-bit write-only register at offset 0x010 from the apb_i2c base address. The reset value is —.

Figure 1-5 shows the INTR_TEST bit assignments.

![Figure 1-5 INTR_TEST bit assignments](figures/INTR_TEST.svg)

*Figure 1-5 INTR_TEST bit assignments*

Table 1-6 shows the INTR_TEST bit assignments.

*Table 1-6 INTR_TEST bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | QUICK | WO | - | Writing 1 sets `INTR_STAT.QUICK`. |
| [30] | SDA_TOUT | WO | - | Writing 1 sets `INTR_STAT.SDA_TOUT`. |
| [29] | CEXT_TOUT | WO | - | Writing 1 sets `INTR_STAT.CEXT_TOUT`. |
| [28] | TEXT_TOUT | WO | - | Writing 1 sets `INTR_STAT.TEXT_TOUT`. |
| [27] | ARP | WO | - | Writing 1 sets `INTR_STAT.ARP`. |
| [26] | ARA_DONE | WO | - | Writing 1 sets `INTR_STAT.ARA_DONE`. |
| [25] | CLK_LOST | WO | - | Writing 1 sets `INTR_STAT.CLK_LOST`. |
| [24] | PEC_ERR | WO | - | Writing 1 sets `INTR_STAT.PEC_ERR`. |
| [23] | TARB_LOST | WO | - | Writing 1 sets `INTR_STAT.TARB_LOST`. |
| [22] | TACK_REQ | WO | - | Writing 1 sets `INTR_STAT.TACK_REQ`. |
| [21] | DMA_DONE | WO | - | Writing 1 sets `INTR_STAT.DMA_DONE`. If no channel has `DONE` = 1, only `irq_o` is raised. |
| [20] | FIFO_ERR | WO | - | Writing 1 sets `INTR_STAT.FIFO_ERR`. |
| [19] | BUS_ERR | WO | - | Writing 1 sets `INTR_STAT.BUS_ERR`. |
| [18] | SCL_TOUT | WO | - | Writing 1 sets `INTR_STAT.SCL_TOUT`. |
| [17] | TTX_UNF | WO | - | Writing 1 sets `INTR_STAT.TTX_UNF`. |
| [16] | TRX_OVF | WO | - | Writing 1 sets `INTR_STAT.TRX_OVF`. |
| [15] | HS_DET | WO | - | Writing 1 sets `INTR_STAT.HS_DET`. |
| [14] | GC_SWRST | WO | - | Writing 1 sets `INTR_STAT.GC_SWRST`. |
| [13] | TTX_DONE | WO | - | Writing 1 sets `INTR_STAT.TTX_DONE`. |
| [12] | TSTOP | WO | - | Writing 1 sets `INTR_STAT.TSTOP`. |
| [11] | TADDR | WO | - | Writing 1 sets `INTR_STAT.TADDR`. |
| [10] | TX_REQ | WO | - | Writing 1 sets `INTR_STAT.TX_REQ`. |
| [9:8] | - | RAZ/WI | - | Positions of level bits `TTX_THR`, `TRX_THR`. Writes are ignored. |
| [7] | BUSCLR_DONE | WO | - | Writing 1 sets `INTR_STAT.BUSCLR_DONE`. |
| [6] | CMD_STALL | WO | - | Writing 1 sets `INTR_STAT.CMD_STALL`. |
| [5] | CMD_ERR | WO | - | Writing 1 sets `INTR_STAT.CMD_ERR`. |
| [4] | ARB_LOST | WO | - | Writing 1 sets `INTR_STAT.ARB_LOST`. |
| [3] | NACK | WO | - | Writing 1 sets `INTR_STAT.NACK`. |
| [2] | CMPL | WO | - | Writing 1 sets `INTR_STAT.CMPL`. |
| [1:0] | - | RAZ/WI | - | Positions of level bits `CRX_THR`, `CMD_THR`. Writes are ignored. |

<a id="reg-fifo-ctrl"></a>
### 1.3.6 FIFO Threshold Register, FIFO_CTRL

The FIFO_CTRL characteristics are:

- **Purpose**

  Sets the thresholds that generate the level interrupt bits `CMD_THR`, `CRX_THR`, `TTX_THR` and `TRX_THR` of the four FIFOs.

- **Usage constraints**

  Can be written at any time; a new threshold takes effect immediately.

  The largest effective value is `FIFO_DEPTH − 1` for `CMD_THR` and `CRX_THR`, `TFIFO_DEPTH − 1` for `TTX_THR`, and `TFIFO_DEPTH − 2` for `TRX_THR`. A larger value is used as this value. The TRX FIFO always reserves one place for the end entry, so it holds at most `TFIFO_DEPTH − 1` entries before the transaction ends. The register still reads back the value written.

- **Attributes**

  FIFO_CTRL is a 32-bit read/write register at offset 0x014 from the apb_i2c base address. The reset value is `0x00000000`.

- **Choosing a threshold**

  Receive FIFOs (CRX, TRX): a threshold of 0 signals as soon as one entry is present. A higher threshold reduces the interrupt rate but increases latency; leave enough free space so that the FIFO does not fill while the interrupt waits for service. With `FIFO_DEPTH` = 16, thresholds of 7 to 11 are reasonable.

  Transmit FIFOs (CMD, TTX): the threshold is the number of entries left when the IP asks for more. A higher threshold gives software more time to refill before the FIFO runs dry.

Figure 1-6 shows the FIFO_CTRL bit assignments.

![Figure 1-6 FIFO_CTRL bit assignments](figures/FIFO_CTRL.svg)

*Figure 1-6 FIFO_CTRL bit assignments*

Table 1-7 shows the FIFO_CTRL bit assignments.

*Table 1-7 FIFO_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:30] | - | RES0 | - | Reserved, RES0. |
| [29:24] | TRX_THR | RW | `0x00` | TRX FIFO threshold. `INTR_STAT.TRX_THR` = 1 when the TRX FIFO level > `TRX_THR`. |
| [23:22] | - | RES0 | - | Reserved, RES0. |
| [21:16] | TTX_THR | RW | `0x00` | TTX FIFO threshold. `INTR_STAT.TTX_THR` = 1 when the TTX FIFO level ≤ `TTX_THR`. |
| [15:14] | - | RES0 | - | Reserved, RES0. |
| [13:8] | CRX_THR | RW | `0x00` | CRX FIFO threshold. `INTR_STAT.CRX_THR` = 1 when the CRX FIFO level > `CRX_THR`. |
| [7:6] | - | RES0 | - | Reserved, RES0. |
| [5:0] | CMD_THR | RW | `0x00` | CMD FIFO threshold. `INTR_STAT.CMD_THR` = 1 when the CMD FIFO level ≤ `CMD_THR`. |

<a id="reg-fifo-stat"></a>
### 1.3.7 FIFO Level Register, FIFO_STAT

The FIFO_STAT characteristics are:

- **Purpose**

  Reports the number of entries in each FIFO.

- **Usage constraints**

  Writes are ignored.

  Use this register to know how many entries can be read or written back-to-back without checking the full or empty flags after each access. For example, with `CRX_LVL` = 5, software can read `CRXDATA` five times without causing `FIFO_ERR`; the CMD FIFO accepts `FIFO_DEPTH − CMD_LVL` more commands.

- **Attributes**

  FIFO_STAT is a 32-bit read-only register at offset 0x018 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-7 shows the FIFO_STAT bit assignments.

![Figure 1-7 FIFO_STAT bit assignments](figures/FIFO_STAT.svg)

*Figure 1-7 FIFO_STAT bit assignments*

Table 1-8 shows the FIFO_STAT bit assignments.

*Table 1-8 FIFO_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:30] | - | RES0 | - | Reserved, RES0. |
| [29:24] | TRX_LVL | RO | `0x00` | TRX FIFO level, 0 to `TFIFO_DEPTH`. |
| [23:22] | - | RES0 | - | Reserved, RES0. |
| [21:16] | TTX_LVL | RO | `0x00` | TTX FIFO level, 0 to `TFIFO_DEPTH`. |
| [15:14] | - | RES0 | - | Reserved, RES0. |
| [13:8] | CRX_LVL | RO | `0x00` | CRX FIFO level, 0 to `FIFO_DEPTH`. |
| [7:6] | - | RES0 | - | Reserved, RES0. |
| [5:0] | CMD_LVL | RO | `0x00` | CMD FIFO level, 0 to `FIFO_DEPTH`. |

<a id="reg-cmd"></a>
### 1.3.8 Controller Command Register, CMD

The CMD characteristics are:

- **Purpose**

  Pushes one command into the CMD FIFO. A single command produces exactly one byte on the bus. A command with `CNT` or `BLK` produces several bytes.

- **Usage constraints**

  The command is pushed when `PSTRB` is non-zero; byte lanes with a strobe of 0 are taken as 0.

  A write while the CMD FIFO is full returns `PSLVERR` and sets `INTR_STAT.FIFO_ERR`; the command is dropped.

  Rules of the command sequence: a transaction starts with `START` = 1; `READ` must match the direction set by the R/W bit of the address byte; a READ with ACK, or a read address that was ACKed, must be followed by another READ, and a READ with NACK by a command with `START` = 1 or by a STOP; `START` = 1 together with `READ` = 1 is illegal. If a rule is broken, the controller reports `CMD_ERR`.

  Reads return 0.

  After a write command with `CNT` or `BLK`, the next entries are **raw data bytes**: only bits [7:0] are used. Write bits [16:8] of these entries as 0; writing `CMD` with 8-bit accesses (only `PSTRB[0]` = 1) guarantees this. A command with a flag in bits [16:8] must be written in one access.

- **Attributes**

  CMD is a 32-bit write-only register at offset 0x01C from the apb_i2c base address. The reset value is —.

- **Common command values**

  With `a` the 7-bit target address and `d` a data byte:

  - `0x100 | (a << 1)`: START (or Sr) + address, write.
  - `0x101 | (a << 1)`: START (or Sr) + address, read. When the address is ACKed, the next command must have `READ` = 1.
  - `d`: send one data byte.
  - `0x200 | d`: send the last data byte, then STOP.
  - `0x400`: receive one byte and ACK it.
  - `0xC00`: receive the last byte and NACK it; the next command must be an Sr.
  - `0xE00`: receive the last byte, NACK it, then STOP.
  - `0x2000 | 0x200`: send the PEC, then STOP.
  - `0x2E00`: receive the PEC byte, check it, NACK, then STOP.
  - `0x4000 | N`: the next N entries are data to send.
  - `0x4E00 | N`: receive N bytes, NACK the last one, then STOP.
  - `0xA200 | N`: block write of N bytes, append the PEC, then STOP.
  - `0xAE00`: block read, check the PEC, NACK, then STOP.
  - `0x1_0301 | (a << 1)`: Quick Command read.

Figure 1-8 shows the CMD bit assignments.

![Figure 1-8 CMD bit assignments](figures/CMD.svg)

*Figure 1-8 CMD bit assignments*

Table 1-9 shows the CMD bit assignments.

*Table 1-9 CMD bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:17] | - | RES0 | - | Reserved, RES0. |
| [16] | QUICK | WO | - | Quick Command read: send a STOP right after the address ACK without reading any byte. Valid only with `START` = `STOP` = 1 and `DATA[0]` = 1; any other combination is error E7 (`CMD_ERR`). A Quick Command write does not use this bit: a `START` + `STOP` command with `DATA[0]` = 0 is enough.<br><br>`0b0` An address-read command with `STOP` = 1 reads one dummy byte, NACKs it and sends a STOP. The dummy byte is not written to the CRX FIFO and not counted in `CXFER`.<br>`0b1` SMBus-compliant Quick Command read, 9 SCL pulses. |
| [15] | BLK | WO | - | SMBus block transfer with a byte count. Not allowed together with `CNT`. Requires `SMB_CTRL.SMBUS` = 1.<br><br>`0b0` Not a block transfer.<br>`0b1` Write: send `DATA` = N as the byte count, then the next N entries. Read: receive the byte count N from the target, then N bytes. |
| [14] | CNT | WO | - | Multi-byte transfer with one command. `DATA` = N with N from 1 to 255; `DATA` = 0 means 256.<br><br>`0b0` One-byte command.<br>`0b1` Write: send the next N entries. Read: receive N bytes. |
| [13] | PEC | WO | - | Packet Error Code. Requires `SMB_CTRL.SMBUS` = 1. Not allowed together with `START`.<br><br>`0b0` No PEC.<br>`0b1` Single command: this byte is the PEC; on a write the hardware sends the computed CRC and ignores `DATA`; on a read it checks the byte. Command with `CNT`/`BLK`: one PEC byte is appended after the last data byte. |
| [12] | NAKOK | WO | - | NACK accepted. Applies only to bytes sent by the controller (address or data).<br><br>`0b0` A NACKed byte makes the controller abort the transfer and set `INTR_STAT.NACK`.<br>`0b1` A NACKed byte does not abort; the controller executes the next command. |
| [11] | NACK | WO | - | NACK the received byte. Applies only when `READ` = 1. When `READ` = 1 and `STOP` = 1, the controller always NACKs, whatever the value of this bit.<br><br>`0b0` The controller ACKs the received byte; the target continues sending.<br>`0b1` The controller NACKs the received byte; it is the last byte of the read. |
| [10] | READ | WO | - | Byte direction. Must not be combined with `START` = 1.<br><br>`0b0` The controller sends byte `DATA`.<br>`0b1` The controller receives one byte from the target; `DATA` is ignored. |
| [9] | STOP | WO | - | STOP after this byte.<br><br>`0b0` No STOP. The controller keeps the bus and waits for the next command.<br>`0b1` Send a STOP after the ACK/NACK bit of this byte. |
| [8] | START | WO | - | START before this byte.<br><br>`0b0` The byte is a data byte.<br>`0b1` Send a START, or a Repeated START if the controller already owns the bus, before this byte. The byte is an address byte. |
| [7:0] | DATA | WO | - | Byte to send. With `START` = 1, `DATA` = `{address[6:0], R/W}`. Ignored when `READ` = 1. |

<a id="reg-crxdata"></a>
### 1.3.9 Controller Receive Data Register, CRXDATA

The CRXDATA characteristics are:

- **Purpose**

  Pops the oldest byte received by the controller from the CRX FIFO.

- **Usage constraints**

  Each read pops one entry.

  A read while the CRX FIFO is empty returns `PSLVERR` and 0, and sets `INTR_STAT.FIFO_ERR`.

  A read is never stalled. While the FIFO is draining after a `CTRL.CRX_FLUSH` command (at most `FIFO_DEPTH` `PCLK` cycles), or while `CTRL.SWRST` reads as 1, the FIFO is treated as empty.

  Writes are ignored.

- **Attributes**

  CRXDATA is a 32-bit read-only register at offset 0x020 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-9 shows the CRXDATA bit assignments.

![Figure 1-9 CRXDATA bit assignments](figures/CRXDATA.svg)

*Figure 1-9 CRXDATA bit assignments*

Table 1-10 shows the CRXDATA bit assignments.

*Table 1-10 CRXDATA bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:10] | - | RES0 | - | Reserved, RES0. |
| [9] | PEC | RO | `0b0` | This byte is the PEC that the hardware has checked. The result is in `CSTAT.PEC_ERR`. |
| [8] | LAST | RO | `0b0` | Last byte of a read. The DMA uses this flag when the IP is the flow controller.<br><br>`0b0` The controller ACKed this byte; the read continues.<br>`0b1` Last byte of the read; the controller NACKed it. For a command with PEC, this is the PEC byte. |
| [7:0] | DATA | RO | `0x00` | Received byte. |

<a id="reg-ttxdata"></a>
### 1.3.10 Target Transmit Data Register, TTXDATA

The TTXDATA characteristics are:

- **Purpose**

  Pushes one byte into the TTX FIFO. The target sends this byte when an external controller reads from the IP.

- **Usage constraints**

  The byte is pushed when `PSTRB` is non-zero.

  A write while the TTX FIFO is full returns `PSLVERR` and sets `INTR_STAT.FIFO_ERR`; the byte is dropped.

  Keep the TTX FIFO empty outside read transactions and load it only after `TX_REQ`. Preloaded bytes can be sent to a different read transaction than intended; `TCFG.TTX_ACLR` = 1 removes this case.

  Reads return 0.

- **Attributes**

  TTXDATA is a 32-bit write-only register at offset 0x024 from the apb_i2c base address. The reset value is —.

Figure 1-10 shows the TTXDATA bit assignments.

![Figure 1-10 TTXDATA bit assignments](figures/TTXDATA.svg)

*Figure 1-10 TTXDATA bit assignments*

Table 1-11 shows the TTXDATA bit assignments.

*Table 1-11 TTXDATA bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:10] | - | RES0 | - | Reserved, RES0. |
| [9] | PEC | WO | - | Send the hardware-computed PEC instead of `DATA`. Also acts as `LAST` = 1. When `SMB_CTRL.SMBUS` = 0 or `SMBUS_EN` = 0, this bit is ignored: the target sends `DATA` and does not treat the byte as the last one. Same position as `CRXDATA.PEC`. |
| [8] | LAST | WO | - | Last byte of the response. If the controller keeps reading, the target sends `0xFF` without holding SCL and without setting `TX_REQ` or `TTX_UNF`. |
| [7:0] | DATA | WO | - | Byte for the target to send. |

<a id="reg-trxdata"></a>
### 1.3.11 Target Receive Data Register, TRXDATA

The TRXDATA characteristics are:

- **Purpose**

  Pops the oldest entry recorded by the target (address, data or STOP) from the TRX FIFO.

- **Usage constraints**

  Each read pops one entry.

  A read while the TRX FIFO is empty returns `PSLVERR` and 0, and sets `INTR_STAT.FIFO_ERR`.

  A read is never stalled. While the FIFO is draining after a `CTRL.TRX_FLUSH` command (at most `TFIFO_DEPTH` `PCLK` cycles), or while `CTRL.SWRST` reads as 1, the FIFO is treated as empty.

  An address entry is written even when the external controller reads (R/W = 1), so that software knows the requested address and direction. NACKed bytes are not written.

  Writes are ignored.

- **Attributes**

  TRXDATA is a 32-bit read-only register at offset 0x028 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-11 shows the TRXDATA bit assignments.

![Figure 1-11 TRXDATA bit assignments](figures/TRXDATA.svg)

*Figure 1-11 TRXDATA bit assignments*

Table 1-12 shows the TRXDATA bit assignments.

*Table 1-12 TRXDATA bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:11] | - | RES0 | - | Reserved, RES0. |
| [10] | PEC | RO | `0b0` | PEC result. Always 0 when `SMB_CTRL.SMBUS` = 0. Data entry: this byte is a PEC and it is correct. Entry with `TAG` = `0b11`: the previous packet to the target ended with a correct PEC; 0 when there was none or when the transaction has already lost a byte. End entry: the last packet to the target ended with a correct PEC; 0 when `DATA` is not `0x00`. Entry with `TAG` = `0b01`: always 0. |
| [9:8] | TAG | RO | `0b00` | Entry type.<br><br>`0b00` Data byte received by the target.<br>`0b01` START + address: the first address byte of a transaction ACKed by the target.<br>`0b10` End of a transaction in which the target was addressed. `DATA` tells how it ended.<br>`0b11` Repeated START + address: an address byte ACKed by the target after an Sr, when the same transaction already contained an address byte, also one for another device. |
| [7:0] | DATA | RO | `0x00` | `TAG` = `0b00`: data byte. `TAG` = `0b01` or `0b11`: address byte `{A[6:0], R/W}`. `TAG` = `0b10`: `0x00` is a STOP; `0x01` means the target released the bus because of `SCL_TOUT` or an SMBus reset sent by the IP; `0x02` means the bus became free by `BUSIDLE.IDLE_VAL` without a STOP. Bit 7 is set in addition when the target has lost at least one byte of the frame: `0x80`, `0x81`, `0x82`. |

<a id="reg-taddr"></a>
### 1.3.12 Target Address Register, TADDR

The TADDR characteristics are:

- **Purpose**

  Sets the first two 7-bit addresses the target answers. Two more are in `TADDR2`, the 10-bit address in `TADDR10`, the masks in `TMASK`.

- **Usage constraints**

  Sampled at every START (S or Sr). A change takes effect from the next START.

  Addresses `0x00`–`0x07` and `0x78`–`0x7F` are reserved by the I2C specification and never match, even when the corresponding enable bit is 1.

  While ARP is active (`CTRL.EN` = 1, `SMB_CTRL.SMBUS` = 1, `ARP_CTRL.MODE` = 3), `ADDR0` and `ADDR0_EN` are managed by the ARP block: writes to these two fields are ignored and reads return the assigned address.

  The hardware assigns an address at the STOP of the ARP command. A write to `TADDR` at that very moment does not lose the assigned address: `ADDR0` and `ADDR0_EN` of the write are ignored, `ADDR1` and `ADDR1_EN` are still updated.

- **Attributes**

  TADDR is a 32-bit read/write register at offset 0x02C from the apb_i2c base address. The reset value is `0x00000000`.

- **Example**

  For the target to respond to address `0x3A`, write `TADDR` = `0x0000_00BA` (`ADDR0_EN` = 1, `ADDR0` = `0x3A`).

Figure 1-12 shows the TADDR bit assignments.

![Figure 1-12 TADDR bit assignments](figures/TADDR.svg)

*Figure 1-12 TADDR bit assignments*

Table 1-13 shows the TADDR bit assignments.

*Table 1-13 TADDR bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15] | ADDR1_EN | RW | `0b0` | Second address enable.<br><br>`0b0` The target does not respond to `ADDR1`.<br>`0b1` The target responds to `ADDR1`. |
| [14:8] | ADDR1 | RW | `0x00` | Second 7-bit address. When this address is ACKed, `TSTAT.SLOT` = 1 and `TSTAT.ADDR1_HIT` = 1. |
| [7] | ADDR0_EN | RW | `0b0` | First address enable.<br><br>`0b0` The target does not respond to `ADDR0`.<br>`0b1` The target responds to `ADDR0`. |
| [6:0] | ADDR0 | RW | `0x00` | First 7-bit address. |

<a id="reg-tcfg"></a>
### 1.3.13 Target Configuration Register, TCFG

The TCFG characteristics are:

- **Purpose**

  Selects how the target responds: general call and Device ID support, NACK of data, and clock stretching.

- **Usage constraints**

  `GC_EN`, `DEVID_EN`, `ACKCTL` and `ACKCNT` are sampled at every START and take effect from the next START. `TNACK`, `NOSTRETCH`, `AACK`, `QUICK_RD` and `TTX_ACLR` take effect immediately.

  `TNACK`, `NOSTRETCH` and `ACKCTL` do not affect the Device ID, ARA and ARP sequences.

- **Attributes**

  TCFG is a 32-bit read/write register at offset 0x030 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-13 shows the TCFG bit assignments.

![Figure 1-13 TCFG bit assignments](figures/TCFG.svg)

*Figure 1-13 TCFG bit assignments*

Table 1-14 shows the TCFG bit assignments.

*Table 1-14 TCFG bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:8] | ACKCNT | RW | `0x00` | Used only when `ACKCTL` = 1: number of data bytes after each write address that are ACKed automatically before the first hold. 0: hold at the first data byte. Sampled at every START. |
| [7] | TTX_ACLR | RW | `0b0` | Clears the TTX FIFO automatically so that data left over from one read is not sent in the next read. Does not affect Device ID, ARA and ARP.<br><br>`0b0` TTX FIFO data is kept between reads, except when `TARB_LOST` or `TEXT_TOUT` cuts a transmission off: hardware then flushes the TTX FIFO. Software clears it with `CTRL.TTX_FLUSH`.<br>`0b1` The hardware flushes the TTX FIFO when a transmission ends. In each read, every byte written before `INTR_STAT.TX_REQ` rises to 1 is dropped. This drop does not happen when `NOSTRETCH` = 1, or when `QUICK_RD` = 1 and the address follows S. |
| [6] | QUICK_RD | RW | `0b0` | Answer a Quick Command read without holding SCL.<br><br>`0b0` After a read address, an empty TTX FIFO makes the target hold SCL and set `TX_REQ`.<br>`0b1` After a read address that follows S, if the TTX FIFO is empty, the target releases SDA (sends `0xFF`) for the first byte so that the controller can send a STOP. A read address that follows Sr is not affected. A byte loaded in advance with MSB = 0 makes a Quick Command read fail. |
| [5] | ACKCTL | RW | `0b0` | Software control of the ACK of each byte. Ignored when `NOSTRETCH` = 1 or the bus is in Hs-mode. Sampled at every START.<br><br>`0b0` The target ACKs or NACKs data bytes by itself, according to `TNACK` and the free space of the TRX FIFO.<br>`0b1` The target holds SCL before the ACK bit and waits for `TACK`, except for the bytes allowed by `ACKCNT` or `TACK.CNT`. |
| [4] | AACK | RW | `0b0` | Always ACK the own address (SMBus). Makes a difference only when `NOSTRETCH` = 1 and the TRX FIFO lacks space.<br><br>`0b0` The address is NACKed and `TRX_OVF` is set.<br>`0b1` The address is ACKed, the address entry is dropped and `TRX_OVF` is set; every data byte up to the next S/Sr/P is NACKed, or read as `0xFF`. |
| [3] | DEVID_EN | RW | `0b0` | Device ID enable.<br><br>`0b0` The target NACKs `0xF8` and `0xF9`.<br>`0b1` The target answers the Device ID sequence with the value of `DEVID`. |
| [2] | TNACK | RW | `0b0` | NACK data. Use when the application buffer is full.<br><br>`0b0` The target ACKs data bytes according to the TRX FIFO state.<br>`0b1` The target NACKs every data byte received. Address bytes are still ACKed. |
| [1] | NOSTRETCH | RW | `0b0` | Clock stretching disable.<br><br>`0b0` The target may hold SCL low after the ACK bit when the TRX FIFO lacks space or the TTX FIFO is empty.<br>`0b1` The target never holds SCL. Lack of space: NACK and set `TRX_OVF`; lack of data: send `0xFF` and set `TTX_UNF`. |
| [0] | GC_EN | RW | `0b0` | General call enable.<br><br>`0b0` The target NACKs the general call address.<br>`0b1` The target ACKs the general call address (`0x00` + W) and receives the following bytes as data. |

<a id="reg-hscfg"></a>
### 1.3.14 Hs-mode Configuration Register, HSCFG

The HSCFG characteristics are:

- **Purpose**

  Sets the three low bits of the controller code that the IP sends to enter Hs-mode.

- **Usage constraints**

  Change only while the controller does not own the bus (`STATUS.CTRL_ACTIVE` = 0).

- **Attributes**

  HSCFG is a 32-bit read/write register at offset 0x034 from the apb_i2c base address. The reset value is `0x00000001`.

Figure 1-14 shows the HSCFG bit assignments.

![Figure 1-14 HSCFG bit assignments](figures/HSCFG.svg)

*Figure 1-14 HSCFG bit assignments*

Table 1-15 shows the HSCFG bit assignments.

*Table 1-15 HSCFG bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:3] | - | RES0 | - | Reserved, RES0. |
| [2:0] | MCODE | RW | `0b001` | Hs controller code. The controller sends `0000_1` + `MCODE` to enter Hs-mode. Each Hs controller on a bus must use a unique code. The value `0b000` is reserved by the I2C specification for test and diagnostics. |

<a id="reg-cstat"></a>
### 1.3.15 Controller Abort Status Register, CSTAT

The CSTAT characteristics are:

- **Purpose**

  Reports why a controller transfer was aborted.

- **Usage constraints**

  Hardware sets a bit when it aborts a transfer, and at the same time flushes the CMD FIFO and clears `EN` of the DMA channel with `SEL` = CMD. `PEC_ERR`, `QUICK_ERR` and `BC_FAIL` only record an event and do not come with this flush.

  Software clears a bit by writing 1, usually by writing back the value just read. A hardware set wins over a software clear in the same cycle.

  `CSTAT` does not generate interrupts; the interrupt comes from the matching `INTR_STAT` bit. Clear `CSTAT` before each transfer so that the value read afterwards reflects only that transfer.

  Writing `0x3FFF` clears all bits.

- **Configurations**

  When `SMBUS_EN` = 0, bits `PEC_ERR`, `BLK_ERR`, `TEXT_TOUT` and `CEXT_TOUT` always read as 0.

- **Attributes**

  CSTAT is a 32-bit W1C register at offset 0x038 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-15 shows the CSTAT bit assignments.

![Figure 1-15 CSTAT bit assignments](figures/CSTAT.svg)

*Figure 1-15 CSTAT bit assignments*

Table 1-16 shows the CSTAT bit assignments.

*Table 1-16 CSTAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:14] | - | RES0 | - | Reserved, RES0. |
| [13] | BUS_TOUT | W1C | `0b0` | The controller stopped waiting for a free bus because the limit `RECOV.BFT` passed. Nothing was sent. `INTR_STAT.CMPL` is set at the same time. |
| [12] | BC_FAIL | W1C | `0b0` | Bus clear or SMBus reset did not free the bus: it ended with SDA still low, was ended by `SCL_TOUT`, or was stopped by `CTRL.ABORT`. Set only when the whole command has ended, together with `INTR_STAT.BUSCLR_DONE`. With `RECOV.BC_RST` = 1, nine pulses that fail do not set this bit: the result after the SMBus reset decides. Applies to both values of `RECOV.BC_EARLY`. Not a transfer-abort cause. |
| [11] | QUICK_ERR | W1C | `0b0` | A Quick Command read could not send its STOP immediately because the target pulled SDA in the first data bit. The controller read out that byte, NACKed it and sent a STOP. |
| [10] | CEXT_TOUT | W1C | `0b0` | Abort because the IP held SCL beyond `SMB_TLOW.CEXT`: software or the DMA supplied commands too slowly, or the CRX FIFO was full and not read. Set only when `RECOV.TOUT_STOP` = 1; with `TOUT_STOP` = 0 there is only the event `INTR_STAT.CEXT_TOUT` and the transfer continues. |
| [9] | TEXT_TOUT | W1C | `0b0` | Abort because a target stretched SCL beyond `SMB_TLOW.TEXT`. Set only when `RECOV.TOUT_STOP` = 1; with `TOUT_STOP` = 0 there is only the event `INTR_STAT.TEXT_TOUT` and the transfer continues. |
| [8] | BLK_ERR | W1C | `0b0` | The byte count received in a block read exceeded `SMB_CTRL.BLK_MAX`. The controller NACKed the count byte and sent a STOP. |
| [7] | PEC_ERR | W1C | `0b0` | The PEC byte received by the controller was wrong. Recorded only; the transfer ends normally. |
| [6] | BUS_ERR | W1C | `0b0` | Aborted by a bus error. The controller released the bus immediately, without a STOP. |
| [5] | SCL_TOUT | W1C | `0b0` | Abort due to SCL timeout. With `RECOV.TOUT_STOP` = 0 the controller releases the bus immediately without a STOP. With `TOUT_STOP` = 1 it ends the byte and sends a STOP; if SCL still does not go high, it releases the bus after another `TOUT_VAL`. |
| [4] | CMD_ERR | W1C | `0b0` | Aborted by a command sequence error. |
| [3] | USER_ABORT | W1C | `0b0` | Aborted by software: `CTRL.ABORT` = 1 was written, or `CTRL.CTRL_EN` was cleared while the controller owned the bus or waited for the bus to send a START. |
| [2] | ARB_LOST | W1C | `0b0` | Arbitration lost, or a START, Sr or STOP sent by the IP did not appear on the bus within the time limit. |
| [1] | NACK_DATA | W1C | `0b0` | A data byte was NACKed and the command had no `NAKOK`. |
| [0] | NACK_ADDR | W1C | `0b0` | An address byte was NACKed, usually because no target has that address. |

<a id="reg-tstat"></a>
### 1.3.16 Target Status Register, TSTAT

The TSTAT characteristics are:

- **Purpose**

  Reports which address the target ACKed last, in which direction, and whether a Device ID sequence is in progress.

- **Usage constraints**

  All fields except `DEVID_ACTIVE` are updated whenever the target ACKs one of its addresses or the general call. The Device ID, ARA and ARP sequences do not update them.

  Writes are ignored.

- **Attributes**

  TSTAT is a 32-bit read-only register at offset 0x03C from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-16 shows the TSTAT bit assignments.

![Figure 1-16 TSTAT bit assignments](figures/TSTAT.svg)

*Figure 1-16 TSTAT bit assignments*

Table 1-17 shows the TSTAT bit assignments.

*Table 1-17 TSTAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:14] | - | RES0 | - | Reserved, RES0. |
| [13:12] | SLOT | RO | `0b00` | Index of the 7-bit address that matched: 0 = `ADDR0`, 1 = `ADDR1`, 2 = `ADDR2`, 3 = `ADDR3`. 0 when `GC` = 1 or `A10` = 1. |
| [11] | A10 | RO | `0b0` | The last address was the 10-bit address `TADDR10.ADDR`. `MATCH_ADDR` is then `{0b11110, ADDR[9:8]}`. |
| [10] | DEVID_ACTIVE | RO | `0b0` | Device ID sequence in progress. 1 from the ACK of the address byte that follows `0xF8`. Returns to 0 at the STOP, or earlier: when `0xF8` appears again, or when a Repeated START is followed by an address other than `0xF9`. |
| [9] | ADDR1_HIT | RO | `0b0` | Whether the last address matched `TADDR.ADDR1`. This bit covers slot 1 only; use `SLOT`, `GC` and `A10` to tell exactly which address matched.<br><br>`0b0` Not `ADDR1`: it can be `ADDR0`, `ADDR2`, `ADDR3`, the 10-bit address or the general call.<br>`0b1` Matched `TADDR.ADDR1` (`SLOT` = 1). |
| [8] | GC | RO | `0b0` | General call. 1 when the last address was the general call address. |
| [7] | RW | RO | `0b0` | R/W bit of the last address.<br><br>`0b0` The external controller writes to the IP.<br>`0b1` The external controller reads from the IP. |
| [6:0] | MATCH_ADDR | RO | `0x00` | Last 7-bit address ACKed by the target. |

<a id="reg-tim-scl"></a>
### 1.3.17 F/S SCL Timing Register, TIM_SCL

The TIM_SCL characteristics are:

- **Purpose**

  Sets the SCL low and high times generated by the controller in F/S-mode, which set the bus speed.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0; while `CTRL.EN` = 1, writes are ignored without error.

  Unit: `I2C_CLK` cycles. `SCL_LOW` = 0 is used as 1; `SCL_HIGH` = 0 and 1 are used as 2. `SCL_LOW` should be ≥ `TIM_DAT.THD_DAT` + 2. If it is smaller, the hardware extends the SCL low phase to `THD_DAT` + 2 cycles, so the bus works but is slower than the programmed value.

- **Attributes**

  TIM_SCL is a 32-bit read/write register at offset 0x040 from the apb_i2c base address. The reset value is `0x01EA01F4`.

  Reset values in decimal: `SCL_HIGH` = 490, `SCL_LOW` = 500. These values suit Standard-mode with `I2C_CLK` = 100 MHz.

Figure 1-17 shows the TIM_SCL bit assignments.

![Figure 1-17 TIM_SCL bit assignments](figures/TIM_SCL.svg)

*Figure 1-17 TIM_SCL bit assignments*

Table 1-18 shows the TIM_SCL bit assignments.

*Table 1-18 TIM_SCL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | SCL_HIGH | RW | `0x01EA` | SCL high time: the number of cycles the controller leaves SCL high, counted from the observed rising edge. Actual tHIGH ≈ (`SCL_HIGH` + LAT) × T + t_f, with LAT = `FILTER.SPKLEN_FS` + `SYNC_STAGES` + 1. |
| [15:0] | SCL_LOW | RW | `0x01F4` | SCL low time: the number of cycles the controller holds SCL low, counted from the observed falling edge. Actual tLOW ≈ (`SCL_LOW` + LAT) × T + t_r. |

<a id="reg-tim-sta"></a>
### 1.3.18 F/S START Timing Register, TIM_STA

The TIM_STA characteristics are:

- **Purpose**

  Sets the START hold time and the Repeated START setup time in F/S-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  TIM_STA is a 32-bit read/write register at offset 0x044 from the apb_i2c base address. The reset value is `0x01D60190`.

  Reset values in decimal: `TSU_STA` = 470, `THD_STA` = 400. These values suit Standard-mode with `I2C_CLK` = 100 MHz.

Figure 1-18 shows the TIM_STA bit assignments.

![Figure 1-18 TIM_STA bit assignments](figures/TIM_STA.svg)

*Figure 1-18 TIM_STA bit assignments*

Table 1-19 shows the TIM_STA bit assignments.

*Table 1-19 TIM_STA bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | TSU_STA | RW | `0x01D6` | Repeated START setup time (tSU;STA): cycles from the SCL rising edge until the controller pulls SDA low to form an Sr. Recommended: `ceil(tSU;STA / T)`. |
| [15:0] | THD_STA | RW | `0x0190` | START hold time (tHD;STA): cycles from the SDA falling edge (START or Sr) until the controller pulls SCL low. Recommended: `ceil(tHD;STA / T)`. |

<a id="reg-tim-sto"></a>
### 1.3.19 F/S STOP Timing Register, TIM_STO

The TIM_STO characteristics are:

- **Purpose**

  Sets the STOP setup time and the minimum bus free time between a STOP and a START.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  TIM_STO is a 32-bit read/write register at offset 0x048 from the apb_i2c base address. The reset value is `0x01D60190`.

  Reset values in decimal: `TBUF` = 470, `TSU_STO` = 400. These values suit Standard-mode with `I2C_CLK` = 100 MHz.

Figure 1-19 shows the TIM_STO bit assignments.

![Figure 1-19 TIM_STO bit assignments](figures/TIM_STO.svg)

*Figure 1-19 TIM_STO bit assignments*

Table 1-20 shows the TIM_STO bit assignments.

*Table 1-20 TIM_STO bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | TBUF | RW | `0x01D6` | Bus free time (tBUF): minimum cycles from the detected STOP to the next START sent by the controller. Also used in Hs-mode, because the bus always returns to F/S-mode after a STOP. Recommended: `ceil(tBUF / T)`. |
| [15:0] | TSU_STO | RW | `0x0190` | STOP setup time (tSU;STO): cycles from the SCL rising edge until the controller releases SDA to form a STOP. Recommended: `ceil(tSU;STO / T)`. |

<a id="reg-tim-dat"></a>
### 1.3.20 F/S Data Timing Register, TIM_DAT

The TIM_DAT characteristics are:

- **Purpose**

  Sets the data hold time and the data setup time after clock stretching, in F/S-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  TIM_DAT is a 32-bit read/write register at offset 0x04C from the apb_i2c base address. The reset value is `0x007D001E`.

  Reset values in decimal: `TSU_DAT` = 125, `THD_DAT` = 30. These values suit Standard-mode with `I2C_CLK` = 100 MHz.

Figure 1-20 shows the TIM_DAT bit assignments.

![Figure 1-20 TIM_DAT bit assignments](figures/TIM_DAT.svg)

*Figure 1-20 TIM_DAT bit assignments*

Table 1-21 shows the TIM_DAT bit assignments.

*Table 1-21 TIM_DAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | TSU_DAT | RW | `0x007D` | Data setup time after stretching (tSU;DAT): when the IP target stretches the clock, the number of cycles data must be stable on SDA before the target releases SCL. Recommended: `ceil((tSU;DAT + t_r) / T)`. |
| [15:0] | THD_DAT | RW | `0x001E` | Data hold time (tHD;DAT): cycles from the observed SCL falling edge until the IP (controller or target) changes SDA. Actual tHD;DAT ≈ (LAT + `THD_DAT` + 1) × T, so the value to program is `ceil(tHD;DAT / T)` − LAT. |

<a id="reg-hs-tim-scl"></a>
### 1.3.21 Hs SCL Timing Register, HS_TIM_SCL

The HS_TIM_SCL characteristics are:

- **Purpose**

  Sets the SCL low and high times generated by the controller in Hs-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  The IP uses this register instead of `TIM_SCL` while the bus is in Hs-mode (`STATUS.HS_ACTIVE` = 1). Meaning and formulas as for `TIM_SCL`, with LAT = `FILTER.SPKLEN_HS` + `SYNC_STAGES` + 1.

  Unit: `I2C_CLK` cycles. `SCL_LOW` = 0 is used as 1; `SCL_HIGH` = 0 and 1 are used as 2. `SCL_LOW` should be ≥ `HS_TIM_DAT.THD_DAT` + 2; if it is smaller, the hardware uses `THD_DAT` + 2. The I2C specification recommends a high:low ratio of 1:2 in Hs-mode.

- **Attributes**

  HS_TIM_SCL is a 32-bit read/write register at offset 0x050 from the apb_i2c base address. The reset value is `0x00050011`.

  Reset values in decimal: `SCL_HIGH` = 5, `SCL_LOW` = 17. These values suit Hs-mode with `I2C_CLK` = 100 MHz: f_SCL is at most 3.33 MHz.

Figure 1-21 shows the HS_TIM_SCL bit assignments.

![Figure 1-21 HS_TIM_SCL bit assignments](figures/HS_TIM_SCL.svg)

*Figure 1-21 HS_TIM_SCL bit assignments*

Table 1-22 shows the HS_TIM_SCL bit assignments.

*Table 1-22 HS_TIM_SCL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | SCL_HIGH | RW | `0x0005` | SCL high time in Hs-mode. |
| [15:0] | SCL_LOW | RW | `0x0011` | SCL low time in Hs-mode. |

<a id="reg-hs-tim-sta"></a>
### 1.3.22 Hs START Timing Register, HS_TIM_STA

The HS_TIM_STA characteristics are:

- **Purpose**

  Sets the START hold time and the Repeated START setup time in Hs-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  Meaning as for `TIM_STA`. Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  HS_TIM_STA is a 32-bit read/write register at offset 0x054 from the apb_i2c base address. The reset value is `0x00100010`.

  Reset values in decimal: `TSU_STA` = 16, `THD_STA` = 16. These values suit Hs-mode with `I2C_CLK` = 100 MHz.

Figure 1-22 shows the HS_TIM_STA bit assignments.

![Figure 1-22 HS_TIM_STA bit assignments](figures/HS_TIM_STA.svg)

*Figure 1-22 HS_TIM_STA bit assignments*

Table 1-23 shows the HS_TIM_STA bit assignments.

*Table 1-23 HS_TIM_STA bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | TSU_STA | RW | `0x0010` | Repeated START setup time in Hs-mode. |
| [15:0] | THD_STA | RW | `0x0010` | Repeated START hold time in Hs-mode. |

<a id="reg-hs-tim-sto"></a>
### 1.3.23 Hs STOP Timing Register, HS_TIM_STO

The HS_TIM_STO characteristics are:

- **Purpose**

  Sets the STOP setup time in Hs-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  Meaning as for `TIM_STO.TSU_STO`. There is no tBUF field: the bus always returns to F/S-mode after a STOP, so tBUF always comes from `TIM_STO.TBUF`. Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  HS_TIM_STO is a 32-bit read/write register at offset 0x058 from the apb_i2c base address. The reset value is `0x00000010`.

  Reset value in decimal: `TSU_STO` = 16. This value suits Hs-mode with `I2C_CLK` = 100 MHz.

Figure 1-23 shows the HS_TIM_STO bit assignments.

![Figure 1-23 HS_TIM_STO bit assignments](figures/HS_TIM_STO.svg)

*Figure 1-23 HS_TIM_STO bit assignments*

Table 1-24 shows the HS_TIM_STO bit assignments.

*Table 1-24 HS_TIM_STO bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:0] | TSU_STO | RW | `0x0010` | STOP setup time in Hs-mode. |

<a id="reg-hs-tim-dat"></a>
### 1.3.24 Hs Data Timing Register, HS_TIM_DAT

The HS_TIM_DAT characteristics are:

- **Purpose**

  Sets the data hold time and the data setup time after clock stretching, in Hs-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  Meaning as for `TIM_DAT`. In Hs-mode, the actual tHD;DAT must be ≤ 70 ns with a bus load up to 100 pF (3.4 MHz) and ≤ 150 ns with 400 pF (1.7 MHz). Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  HS_TIM_DAT is a 32-bit read/write register at offset 0x05C from the apb_i2c base address. The reset value is `0x00090001`.

  Reset values in decimal: `TSU_DAT` = 9, `THD_DAT` = 1. These values suit Hs-mode with `I2C_CLK` = 100 MHz.

Figure 1-24 shows the HS_TIM_DAT bit assignments.

![Figure 1-24 HS_TIM_DAT bit assignments](figures/HS_TIM_DAT.svg)

*Figure 1-24 HS_TIM_DAT bit assignments*

Table 1-25 shows the HS_TIM_DAT bit assignments.

*Table 1-25 HS_TIM_DAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | TSU_DAT | RW | `0x0009` | Data setup time after stretching in Hs-mode. |
| [15:0] | THD_DAT | RW | `0x0001` | Data hold time in Hs-mode. |

<a id="reg-filter"></a>
### 1.3.25 Spike Filter Register, FILTER

The FILTER characteristics are:

- **Purpose**

  Sets the maximum width of the spikes removed by the input filter, separately for F/S-mode and Hs-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  The input path latency is LAT = `SPKLEN` + `SYNC_STAGES` + 1 `I2C_CLK` cycles, where `SPKLEN` is the field in use and `SYNC_STAGES` is 2, or 3 when `PARAM.SYNC3` = 1. All timing formulas depend on this value, so recompute the timing registers after changing `FILTER`.

  While `CTRL.EN` = 0, the filter still runs with `SPKLEN_FS` so that `BUSMON.SCL_F` and `BUSMON.SDA_F` always reflect the bus levels.

  A new value takes effect from the next level change of SCL or SDA; a count in progress uses the old value.

  Although locked while `CTRL.EN` = 1, this register still uses the `CFG_BUSY` handshake, because the filter also runs while `CTRL.EN` = 0.

- **Attributes**

  FILTER is a 32-bit read/write register at offset 0x060 from the apb_i2c base address. The reset value is `0x00000105`.

Figure 1-25 shows the FILTER bit assignments.

![Figure 1-25 FILTER bit assignments](figures/FILTER.svg)

*Figure 1-25 FILTER bit assignments*

Table 1-26 shows the FILTER bit assignments.

*Table 1-26 FILTER bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:8] | SPKLEN_HS | RW | `0x01` | Hs-mode spike width, in `I2C_CLK` cycles. Pulses of ≤ `SPKLEN_HS` cycles are removed. Recommended: `ceil(10 ns / T)`. A value of 0 disables the filter. |
| [7:0] | SPKLEN_FS | RW | `0x05` | F/S-mode spike width, in `I2C_CLK` cycles. Recommended: `ceil(50 ns / T)`. A value of 0 disables the filter. |

<a id="reg-timeout"></a>
### 1.3.26 SCL Low Timeout Register, TIMEOUT

The TIMEOUT characteristics are:

- **Purpose**

  Enables detection of SCL held low for too long, and sets its threshold.

- **Usage constraints**

  Can be written at any time; the register is not locked.

  `TOUT_VAL` must be longer than the longest legal SCL-low interval on the bus, including intervals in which the IP holds SCL while waiting for software.

  When the timeout occurs, the target returns to idle and releases SCL and SDA. A controller that owns the bus aborts the transfer: without a STOP when `RECOV.TOUT_STOP` = 0, with a STOP when `TOUT_STOP` = 1.

  The unit is one `I2C_CLK` cycle. In an IP with `ASYNC_CLK` = 0, `I2C_CLK` is `PCLK`. This rule applies to every timing register of the IP.

  The threshold is read only when a count starts. A write to `TOUT_VAL` while SCL is low takes effect from the next time SCL goes low.

- **Attributes**

  TIMEOUT is a 32-bit read/write register at offset 0x064 from the apb_i2c base address. The reset value is `0x003567E0`.

- **Recommendation**

  Enable the timeout in every application, with a threshold of 25 to 35 ms, so that the IP cannot hang forever when a faulty device holds SCL low.

Figure 1-26 shows the TIMEOUT bit assignments.

![Figure 1-26 TIMEOUT bit assignments](figures/TIMEOUT.svg)

*Figure 1-26 TIMEOUT bit assignments*

Table 1-27 shows the TIMEOUT bit assignments.

*Table 1-27 TIMEOUT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | TOUT_EN | RW | `0b0` | SCL timeout detection enable. Does not affect `RECOV.SDA_TOUT_EN` and `RECOV.BFT`.<br><br>`0b0` Disabled.<br>`0b1` Enabled. |
| [30:24] | - | RES0 | - | Reserved, RES0. |
| [23:0] | TOUT_VAL | RW | `0x3567E0` | Timeout threshold: number of consecutive SCL-low cycles that sets `INTR_STAT.SCL_TOUT`; also the threshold of `RECOV.SDA_TOUT_EN` and the unit of `RECOV.BFT`, even when `TOUT_EN` = 0. The reset value 3 500 000 corresponds to 35 ms at 100 MHz. For SMBus, 30 ms is recommended (`0x2DC6C0` at 100 MHz). |

<a id="reg-busidle"></a>
### 1.3.27 Bus Idle Threshold Register, BUSIDLE

The BUSIDLE characteristics are:

- **Purpose**

  Sets how long SCL = SDA = 1 must last for the IP to treat the bus as free when it has not seen a STOP, for example just after the IP is enabled.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  Must exceed the longest tHIGH on the bus, including that of other controllers, in `I2C_CLK` cycles, plus a margin. A smaller value can make the IP mistake an SCL high phase for a free bus and send a START into another controller's transaction.

  Has an effect only while `STATUS.BUS_BUSY` = 1. After a STOP, `TIM_STO.TBUF` alone sets the wait before the next START, even when `IDLE_VAL` is smaller.

  When the threshold is reached, the IP also returns the bus to F/S-mode and restarts the bit count, so the next START is handled as after a STOP.

- **Attributes**

  BUSIDLE is a 32-bit read/write register at offset 0x068 from the apb_i2c base address. The reset value is `0x0000157C`.

Figure 1-27 shows the BUSIDLE bit assignments.

![Figure 1-27 BUSIDLE bit assignments](figures/BUSIDLE.svg)

*Figure 1-27 BUSIDLE bit assignments*

Table 1-28 shows the BUSIDLE bit assignments.

*Table 1-28 BUSIDLE bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:0] | IDLE_VAL | RW | `0x157C` | Bus idle threshold, in `I2C_CLK` cycles. The reset value 5500 (`0x157C`) is 55 µs at `I2C_CLK` = 100 MHz: the SMBus tHIGH limit of 50 µs plus 10 %. It covers every speed from Standard-mode up. |

<a id="reg-devid"></a>
### 1.3.28 Device ID Register, DEVID

The DEVID characteristics are:

- **Purpose**

  Holds the 24-bit value that the target returns in the Device ID sequence.

- **Usage constraints**

  Do not write while `TSTAT.DEVID_ACTIVE` = 1. Each Device ID byte is taken from the register when the target loads that byte, so a write during the sequence can make the controller read three bytes from two different values.

- **Configurations**

  The reset value is set by parameter `DEVID_RST` at integration.

- **Attributes**

  DEVID is a 32-bit read/write register at offset 0x06C from the apb_i2c base address. The reset value is `DEVID_RST`.

Figure 1-28 shows the DEVID bit assignments.

![Figure 1-28 DEVID bit assignments](figures/DEVID.svg)

*Figure 1-28 DEVID bit assignments*

Table 1-29 shows the DEVID bit assignments.

*Table 1-29 DEVID bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:24] | - | RES0 | - | Reserved, RES0. |
| [23:12] | MANUF | RW | `DEVID_RST[23:12]` | Manufacturer ID, 12 bits. Sent in the first byte and the upper half of the second byte. |
| [11:3] | PART | RW | `DEVID_RST[11:3]` | Part ID, 9 bits. |
| [2:0] | REV | RW | `DEVID_RST[2:0]` | Die revision, 3 bits. |

<a id="reg-busmon"></a>
### 1.3.29 Bus Monitor and Override Register, BUSMON

The BUSMON characteristics are:

- **Purpose**

  Reports the actual SCL and SDA levels and the IP output state, and lets software drive the two lines directly while the IP is disabled.

- **Usage constraints**

  The override is active when `CTRL.EN` = 0 and `OVRD_EN` = 1: then `scl_oe_o` = NOT `SCL_OVRD` and `sda_oe_o` = NOT `SDA_OVRD`. While `CTRL.EN` = 1, the override is ignored.

  When disabling the override, keep `SCL_OVRD` = `SDA_OVRD` = 1 so that the next enable does not pull a line unintentionally.

  Change only one of the bits `SCL_OVRD` and `SDA_OVRD` per write. The two bits cross the clock boundary separately, without the `CFG_BUSY` handshake; if one write changes both, the order in which the two lines change is not guaranteed. Between two writes, wait at least (`SYNC_STAGES` + 2) `I2C_CLK` cycles.

- **Attributes**

  BUSMON is a 32-bit read/write register at offset 0x070 from the apb_i2c base address. The reset value is `0x00000603`.

  The reset value assumes both lines are high. `SCL_F` and `SDA_F` always reflect the actual bus levels.

Figure 1-29 shows the BUSMON bit assignments.

![Figure 1-29 BUSMON bit assignments](figures/BUSMON.svg)

*Figure 1-29 BUSMON bit assignments*

Table 1-30 shows the BUSMON bit assignments.

*Table 1-30 BUSMON bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:11] | - | RES0 | - | Reserved, RES0. |
| [10] | SDA_OVRD | RW | `0b1` | SDA level under override.<br><br>`0b0` Pull SDA low.<br>`0b1` Release SDA. |
| [9] | SCL_OVRD | RW | `0b1` | SCL level under override.<br><br>`0b0` Pull SCL low.<br>`0b1` Release SCL. |
| [8] | OVRD_EN | RW | `0b0` | Override enable. Effective only while `CTRL.EN` = 0.<br><br>`0b0` Override disabled.<br>`0b1` Override enabled. |
| [7:4] | - | RES0 | - | Reserved, RES0. |
| [3] | SDA_OE | RO | `0b0` | Current value of `sda_oe_o`. 1 while the IP pulls SDA low. |
| [2] | SCL_OE | RO | `0b0` | Current value of `scl_oe_o`. 1 while the IP pulls SCL low. |
| [1] | SDA_F | RO | `0b1` | SDA level after the synchronizer and filter. |
| [0] | SCL_F | RO | `0b1` | SCL level after the synchronizer and filter. |

<a id="reg-dma-ctrl"></a>
### 1.3.30 DMA Control Register, DMA_CTRL

The DMA_CTRL characteristics are:

- **Purpose**

  Enables the DMA channel, selects the FIFO it serves, the flow-control mode and the handling of DMAC end events, and withdraws a pending request.

- **Usage constraints**

  The register is updated only when `PSTRB[0]` = 1.

  `SEL`, `PFC` and `END_EN` are locked: they are updated only if, at the time of the write, `EN` = 0 and `DMA_STAT.BUSY` = 0. Otherwise the write to these three fields is ignored, while `EN` and `CLR` still take effect. With the channel disabled, `SEL`, `PFC`, `END_EN` and `EN` = 1 can be written in one access.

  To change the served FIFO, first write `EN` = 0 and stop the DMAC channel, then clear a pending request with `CLR`.

  The two channels must not serve the same FIFO: writing `EN` = 1 is ignored when `SEL` after this write equals `DMA1_CTRL.SEL`, and channel 1 is enabled or still busy (`DMA1_CTRL.EN` = 1 or `DMA1_STAT.BUSY` = 1). When the `SEL` values differ, the state of channel 1 has no influence.

- **Attributes**

  DMA_CTRL is a 32-bit read/write register at offset 0x074 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-30 shows the DMA_CTRL bit assignments.

![Figure 1-30 DMA_CTRL bit assignments](figures/DMA_CTRL.svg)

*Figure 1-30 DMA_CTRL bit assignments*

Table 1-31 shows the DMA_CTRL bit assignments.

*Table 1-31 DMA_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:6] | - | RES0 | - | Reserved, RES0. |
| [5:4] | SEL | RW | `0b00` | FIFO served by the DMA channel. Clear `DMA_STAT.DONE` before changing this field.<br><br>`0b00` CMD FIFO. The DMAC writes `CMD` (`0x01C`).<br>`0b01` CRX FIFO. The DMAC reads `CRXDATA` (`0x020`).<br>`0b10` TTX FIFO. The DMAC writes `TTXDATA` (`0x024`).<br>`0b11` TRX FIFO. The DMAC reads `TRXDATA` (`0x028`). |
| [3] | CLR | WO | `0b0` | Withdraw DMA request. Write 1 while a request awaits its ack: `dma_req_o` falls in the next cycle and the channel returns to idle without setting `DONE` or `DENY`. No effect when no request is pending, or when the DMAC acks in the same cycle. Reads as 0. |
| [2] | END_EN | RW | `0b0` | Handling of DMAC end events.<br><br>`0b0` An end event is only recorded in `DMA_STAT.END`.<br>`0b1` An end event completes the channel when `EN` = 1, like `LAST_OKAY`. |
| [1] | PFC | RW | `0b0` | Peripheral flow control. Effective only when `SEL` selects CRX or TRX; when `SEL` selects CMD or TTX, the channel works as with `PFC` = 0.<br><br>`0b0` The DMAC is the flow controller: it knows the total element count and signals the last transfer with `LAST_OKAY`.<br>`0b1` The IP is the flow controller: it signals the last element with `LAST_SINGLE` or `LAST_BLOCK`, at the byte with `CRXDATA.LAST` = 1 or at the TRX end entry. |
| [0] | EN | RW | `0b0` | DMA channel enable. Hardware clears this bit when the channel completes, on a soft reset, and when the controller aborts a transfer while `SEL` = CMD.<br><br>`0b0` The channel issues no new request. A pending request, if any, is kept until the DMAC acks it or software writes `CLR`.<br>`0b1` The channel issues requests according to the state of the selected FIFO. |

<a id="reg-dma-blk"></a>
### 1.3.31 DMA Block Size Register, DMA_BLK

The DMA_BLK characteristics are:

- **Purpose**

  Sets the number of elements in a `BLOCK` request.

- **Usage constraints**

  Same lock condition as `DMA_CTRL.SEL`: updated only while `DMA_CTRL.EN` = 0 and `DMA_STAT.BUSY` = 0. The register is updated only when `PSTRB[0]` = 1.

  Must equal the block size configured in the DMAC.

  When `DMA_CTRL.SEL` = TRX, the value must be ≤ `TFIFO_DEPTH − 1`, preferably ≤ `TFIFO_DEPTH` / 2. The TRX FIFO holds at most `TFIFO_DEPTH − 1` entries before the transaction ends, so a block of `TFIFO_DEPTH` elements never becomes available.

- **Attributes**

  DMA_BLK is a 32-bit read/write register at offset 0x078 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-31 shows the DMA_BLK bit assignments.

![Figure 1-31 DMA_BLK bit assignments](figures/DMA_BLK.svg)

*Figure 1-31 DMA_BLK bit assignments*

Table 1-32 shows the DMA_BLK bit assignments.

*Table 1-32 DMA_BLK bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:6] | - | RES0 | - | Reserved, RES0. |
| [5:0] | BLK | RW | `0x00` | Block size. 0: the channel uses only `SINGLE` and `LAST_SINGLE`. A value larger than the depth of the selected FIFO (`FIFO_DEPTH` for CMD and CRX, `TFIFO_DEPTH` for TTX and TRX) is used as that depth; the register still reads back the value written. |

<a id="reg-dma-stat"></a>
### 1.3.32 DMA Status Register, DMA_STAT

The DMA_STAT characteristics are:

- **Purpose**

  Reports the handshake state of the DMA channel and the events that have occurred.

- **Usage constraints**

  Clear `DONE`, `DENY` and `END` by writing 1. A hardware set wins over a software clear in the same cycle.

  A soft reset clears `DONE`, `DENY` and `END` but does not affect `BUSY` and `REQ`, because a handshake in progress continues.

- **Attributes**

  DMA_STAT is a 32-bit read/write register at offset 0x07C from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-32 shows the DMA_STAT bit assignments.

![Figure 1-32 DMA_STAT bit assignments](figures/DMA_STAT.svg)

*Figure 1-32 DMA_STAT bit assignments*

Table 1-33 shows the DMA_STAT bit assignments.

*Table 1-33 DMA_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:25] | - | RES0 | - | Reserved, RES0. |
| [24] | END | W1C | `0b0` | End event received. Set on every DMAC end event (`dma_end_req_i`), whatever the value of `DMA_CTRL.END_EN`. Informational; does not generate an interrupt. |
| [23:17] | - | RES0 | - | Reserved, RES0. |
| [16] | DENY | W1C | `0b0` | `DENY` received. Set when the DMAC returns `ack_type` = `DENY` for at least one request. Informational; does not generate an interrupt. |
| [15:9] | - | RES0 | - | Reserved, RES0. |
| [8] | DONE | W1C | `0b0` | Channel done. Set together with `INTR_STAT.DMA_DONE` when the DMA operation ends; `DMA_CTRL.EN` is cleared at the same time. `SEL` of the channel decides whether `DMA_DONE` drives `irq_ctrl_o` or `irq_tgt_o`, so clear this bit before changing `SEL`. |
| [7:2] | - | RES0 | - | Reserved, RES0. |
| [1] | BUSY | RO | `0b0` | Handshake in progress.<br><br>`0b0` Handshake idle. The channel configuration is writable while `DMA_CTRL.EN` = 0.<br>`0b1` The channel is waiting for the DMAC ack, or for the DMAC to drop the ack. |
| [0] | REQ | RO | `0b0` | Request awaiting ack. Current value of `dma_req_o`. |

<a id="reg-taddr2"></a>
### 1.3.33 Target Address Register 2, TADDR2

The TADDR2 characteristics are:

- **Purpose**

  Sets the third and fourth 7-bit addresses the target answers.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  Matching rules and reserved ranges as for `TADDR`.

- **Attributes**

  TADDR2 is a 32-bit read/write register at offset 0x080 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-33 shows the TADDR2 bit assignments.

![Figure 1-33 TADDR2 bit assignments](figures/TADDR2.svg)

*Figure 1-33 TADDR2 bit assignments*

Table 1-34 shows the TADDR2 bit assignments.

*Table 1-34 TADDR2 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15] | ADDR3_EN | RW | `0b0` | Enables `ADDR3`. |
| [14:8] | ADDR3 | RW | `0x00` | Fourth 7-bit address. |
| [7] | ADDR2_EN | RW | `0b0` | Enables `ADDR2`. |
| [6:0] | ADDR2 | RW | `0x00` | Third 7-bit address. |

<a id="reg-tmask"></a>
### 1.3.34 Target Address Mask Register, TMASK

The TMASK characteristics are:

- **Purpose**

  Sets the masks of the four 7-bit addresses, so that one address matches a set of related addresses.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  Mask bit 1: the corresponding address bit is not compared. Reserved addresses `0x00`–`0x07` and `0x78`–`0x7F` never match, not even through a mask.

  The address actually received is in `TSTAT.MATCH_ADDR` and in the TRX address entry.

- **Attributes**

  TMASK is a 32-bit read/write register at offset 0x084 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-34 shows the TMASK bit assignments.

![Figure 1-34 TMASK bit assignments](figures/TMASK.svg)

*Figure 1-34 TMASK bit assignments*

Table 1-35 shows the TMASK bit assignments.

*Table 1-35 TMASK bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | - | RES0 | - | Reserved, RES0. |
| [30:24] | MASK3 | RW | `0x00` | Mask of `ADDR3`. |
| [23] | - | RES0 | - | Reserved, RES0. |
| [22:16] | MASK2 | RW | `0x00` | Mask of `ADDR2`. |
| [15] | - | RES0 | - | Reserved, RES0. |
| [14:8] | MASK1 | RW | `0x00` | Mask of `ADDR1`. |
| [7] | - | RES0 | - | Reserved, RES0. |
| [6:0] | MASK0 | RW | `0x00` | Mask of `ADDR0`. Must be 0 when ARP or the ARA response is used. |

<a id="reg-taddr10"></a>
### 1.3.35 Target 10-bit Address Register, TADDR10

The TADDR10 characteristics are:

- **Purpose**

  Sets one 10-bit address the target answers.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

- **Attributes**

  TADDR10 is a 32-bit read/write register at offset 0x088 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-35 shows the TADDR10 bit assignments.

![Figure 1-35 TADDR10 bit assignments](figures/TADDR10.svg)

*Figure 1-35 TADDR10 bit assignments*

Table 1-36 shows the TADDR10 bit assignments.

*Table 1-36 TADDR10 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15] | EN | RW | `0b0` | Enables the 10-bit address.<br><br>`0b0` The target NACKs every `1111_0xx` byte.<br>`0b1` The target answers the 10-bit address `ADDR`. |
| [14:10] | - | RES0 | - | Reserved, RES0. |
| [9:0] | ADDR | RW | `0x000` | 10-bit address. |

<a id="reg-tack"></a>
### 1.3.36 Target Acknowledge Control Register, TACK

The TACK characteristics are:

- **Purpose**

  Lets software inspect the held byte and decide between ACK and NACK.

- **Usage constraints**

  A write takes effect only when `HOLD` = 1 and `PSTRB[0]` = 1. `HOLD` is examined when the write is applied in the `I2C_CLK` domain, not when software reads it. `HOLD` returns to 0 right after an accepted write. A byte lane whose strobe is 0 is taken as 0: a write with only `PSTRB[0]` = 1 gives `CNT` = 0. A write without `PSTRB[0]` is ignored. A soft reset releases SCL and returns `HOLD` to 0.

  A late write, when `HOLD` = 0 (for example after `TEXT_TOUT`), is dropped: no error, no event, no effect on later bytes. If the target holds another byte at that moment, even one of a new frame, the write decides for that byte.

  Bits `NACK`, `PEC`, `LAST` and field `CNT` are commands for the held byte and the bytes after it, up to the next S/Sr/P or the next hold. They read as 0.

- **Attributes**

  TACK is a 32-bit read/write register at offset 0x08C from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-36 shows the TACK bit assignments.

![Figure 1-36 TACK bit assignments](figures/TACK.svg)

*Figure 1-36 TACK bit assignments*

Table 1-37 shows the TACK bit assignments.

*Table 1-37 TACK bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | HOLD | RO | `0b0` | The target is holding SCL before the ACK bit and waits for a `TACK` write. |
| [30:24] | - | RES0 | - | Reserved, RES0. |
| [23:16] | DATA | RO | `0x00` | The byte being held. Valid only when `HOLD` = 1. |
| [15:8] | CNT | WO | `0x00` | Number of following data bytes that are ACKed automatically before the target holds again (or before the PEC byte, or before it starts to NACK, depending on `PEC` and `LAST`). |
| [7:3] | - | RES0 | - | Reserved, RES0. |
| [2] | LAST | WO | `0b0` | After `CNT` bytes, NACK every further byte instead of holding again. |
| [1] | PEC | WO | `0b0` | The byte right after the `CNT` bytes is the PEC: the hardware ACKs it if correct, or NACKs it and sets `PEC_ERR` if wrong; bytes after the PEC are NACKed. Ignored when `SMB_CTRL.SMBUS` = 0. |
| [0] | NACK | WO | `0b0` | Decision for the held byte.<br><br>`0b0` ACK the byte and push it into the TRX FIFO.<br>`0b1` NACK and discard the byte; the following bytes are also NACKed up to the next S/Sr/P. `CNT`, `PEC`, `LAST` are ignored. |

<a id="reg-smb-ctrl"></a>
### 1.3.37 SMBus Control Register, SMB_CTRL

The SMB_CTRL characteristics are:

- **Purpose**

  Enables the SMBus functions and selects their behaviour.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  When `SMBUS` = 0 the other bits have no effect.

- **Configurations**

  Present when parameter `SMBUS_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  SMB_CTRL is a 32-bit read/write register at offset 0x090 from the apb_i2c base address. The reset value is `0x00FF0000`.

Figure 1-37 shows the SMB_CTRL bit assignments.

![Figure 1-37 SMB_CTRL bit assignments](figures/SMB_CTRL.svg)

*Figure 1-37 SMB_CTRL bit assignments*

Table 1-38 shows the SMB_CTRL bit assignments.

*Table 1-38 SMB_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:24] | - | RES0 | - | Reserved, RES0. |
| [23:16] | BLK_MAX | RW | `0xFF` | Largest block length accepted in a block read. SMBus 2.0: 32; SMBus 3.x: 255. A value of 0 accepts only an empty block (byte count 0). |
| [15:8] | - | RES0 | - | Reserved, RES0. |
| [7] | ALERT_OE | RW | `0b0` | Allows the IP to pull the SMBALERT# pin low.<br><br>`0b0` `smbalert_oe_o` is always 0.<br>`0b1` `smbalert_oe_o` = 1 when `SMB_ALERT.REQ` = 1 and `CTRL.EN` = `TGT_EN` = 1. |
| [6] | ZONE_PEC | RW | `0b0` | PMBus Zone Read: restart the PEC at every address byte `{0x28, R}`. |
| [5] | ARA_PEC | RW | `0b0` | Append a PEC to the ARA response when the controller ACKs the address byte. |
| [4] | ARA_EN | RW | `0b0` | Hardware answers the Alert Response Address when `SMB_ALERT.REQ` = 1 and `TADDR.ADDR0_EN` = 1. |
| [3] | - | RES0 | - | Reserved, RES0. |
| [2] | CEXT_EN | RW | `0b0` | Enables the tLOW:CEXT counter (controller). |
| [1] | TEXT_EN | RW | `0b0` | Enables the tLOW:TEXT counter. It works in both roles: when the IP is the target, it measures the time the IP itself stretches; when the IP is the controller, it measures the time an external target stretches. |
| [0] | SMBUS | RW | `0b0` | Enables the SMBus functions.<br><br>`0b0` Off. The IP works as a plain I2C interface; a command with `CMD.PEC` or `CMD.BLK` causes `CMD_ERR`.<br>`0b1` On. PEC, block transfers, extended timeouts and ARA are available. |

<a id="reg-smb-alert"></a>
### 1.3.38 SMBus Alert Register, SMB_ALERT

The SMB_ALERT characteristics are:

- **Purpose**

  Marks the device as needing service, so that the target answers the Alert Response Address and pulls the SMBALERT# pin low.

- **Usage constraints**

  Hardware clears `REQ` when the IP has answered the ARA. Software can withdraw the request by writing 0. If both happen in the same cycle the result is 0.

- **Configurations**

  Present when parameter `SMBUS_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  SMB_ALERT is a 32-bit read/write register at offset 0x094 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-38 shows the SMB_ALERT bit assignments.

![Figure 1-38 SMB_ALERT bit assignments](figures/SMB_ALERT.svg)

*Figure 1-38 SMB_ALERT bit assignments*

Table 1-39 shows the SMB_ALERT bit assignments.

*Table 1-39 SMB_ALERT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:1] | - | RES0 | - | Reserved, RES0. |
| [0] | REQ | RW | `0b0` | Service request. Effective only when `CTRL.EN` = `TGT_EN` = 1. While this bit and `SMB_CTRL.ARA_EN` are 1, the target ACKs a read of the Alert Response Address and sends `TADDR.ADDR0`. When `ADDR0_EN` = 0, the target NACKs that read and the bit stays 1. When `SMB_CTRL.ALERT_OE` = 1, the SMBALERT# pin is pulled low as long as the bit is 1. |

<a id="reg-smb-tlow"></a>
### 1.3.39 SMBus Clock Low Extend Register, SMB_TLOW

The SMB_TLOW characteristics are:

- **Purpose**

  Sets the cumulative clock-low extension limits of SMBus.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  The unit is 256 `I2C_CLK` cycles. A value of 0 is used as 1.

- **Configurations**

  Present when parameter `SMBUS_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  SMB_TLOW is a 32-bit read/write register at offset 0x098 from the apb_i2c base address. The reset value is `0x0DBB249F`.

Figure 1-39 shows the SMB_TLOW bit assignments.

![Figure 1-39 SMB_TLOW bit assignments](figures/SMB_TLOW.svg)

*Figure 1-39 SMB_TLOW bit assignments*

Table 1-40 shows the SMB_TLOW bit assignments.

*Table 1-40 SMB_TLOW bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | CEXT | RW | `0x0DBB` | tLOW:CEXT limit, per byte. The reset value corresponds to 9 ms at 100 MHz; the standard allows at most 10 ms. |
| [15:0] | TEXT | RW | `0x249F` | tLOW:TEXT limit, from START to STOP. The reset value corresponds to 24 ms at 100 MHz; the standard allows at most 25 ms. This value is meant for the target role; the controller role may need a higher limit. |

<a id="reg-recov"></a>
### 1.3.40 Bus Recovery Configuration Register, RECOV

The RECOV characteristics are:

- **Purpose**

  Selects how the controller behaves after it aborts a transfer, how a stuck bus is detected and how it is recovered.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

- **Configurations**

  Present in every configuration, also when `SMBUS_EN` = 0. All fields then still work, but `TOUT_STOP` applies to `SCL_TOUT` only, because `TEXT_TOUT` and `CEXT_TOUT` do not exist.

- **Attributes**

  RECOV is a 32-bit read/write register at offset 0x09C from the apb_i2c base address. The reset value is `0x36EF0000`.

Figure 1-40 shows the RECOV bit assignments.

![Figure 1-40 RECOV bit assignments](figures/RECOV.svg)

*Figure 1-40 RECOV bit assignments*

Table 1-41 shows the RECOV bit assignments.

*Table 1-41 RECOV bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | RSTLOW | RW | `0x36EF` | SCL low time of an SMBus reset, in units of 256 cycles. The reset value corresponds to 36 ms at 100 MHz (standard: at least 35 ms). |
| [15:7] | - | RES0 | - | Reserved, RES0. |
| [6:5] | BFT | RW | `0b00` | Limit on how long the controller waits for a free bus before it sends a START, as a multiple of `TIMEOUT.TOUT_VAL`. When the limit passes, the CMD FIFO is flushed and `CSTAT.BUS_TOUT` and `INTR_STAT.CMPL` are set. Needs no SMBus function and does not depend on `TIMEOUT.TOUT_EN`.<br><br>`0b00` No limit.<br>`0b01` 1 × `TOUT_VAL`.<br>`0b10` 4 × `TOUT_VAL`.<br>`0b11` 16 × `TOUT_VAL`. |
| [4] | SDA_TOUT_EN | RW | `0b0` | Detects SDA low for too long while SCL is high, with threshold `TIMEOUT.TOUT_VAL`. When this happens, only `INTR_STAT.SDA_TOUT` is set. Needs no SMBus function and does not depend on `TIMEOUT.TOUT_EN`. |
| [3] | CMD_LOCK | RW | `0b0` | Locks the CMD FIFO after the hardware aborts a transfer. Set it to 1.<br><br>`0b0` The CMD FIFO is flushed once and accepts commands again at once. Commands of the old transfer that software or the DMA writes late can be executed.<br>`0b1` After the flush, the CMD FIFO discards every entry written until software writes `CTRL.CMD_FLUSH` = 1. The lock state is in `STATUS.CMD_LOCKED`. |
| [2] | BC_RST | RW | `0b0` | Automatically perform an SMBus reset when a bus clear fails to free SDA. `CSTAT.BC_FAIL` then gives the result after the SMBus reset. Applies to both values of `BC_EARLY`. |
| [1] | BC_EARLY | RW | `0b0` | Bus clear method.<br><br>`0b0` Always send nine SCL pulses and then a STOP, one round.<br>`0b1` Round one sends the STOP as soon as SDA goes high. If the bus is still not free, round two sends all nine pulses and then a STOP. |
| [0] | TOUT_STOP | RW | `0b0` | Controller reaction to `SCL_TOUT`, `TEXT_TOUT` or `CEXT_TOUT`.<br><br>`0b0` `SCL_TOUT`: release the bus immediately, no STOP. `TEXT_TOUT`, `CEXT_TOUT`: report the event only.<br>`0b1` End the current byte and send a STOP. |

<a id="reg-pec-stat"></a>
### 1.3.41 PEC Status Register, PEC_STAT

The PEC_STAT characteristics are:

- **Purpose**

  Reports the values of the last failed PEC check.

- **Usage constraints**

  Updated only when `INTR_STAT.PEC_ERR` is set. A soft reset clears it.

  Writes are ignored.

- **Configurations**

  Present when parameter `SMBUS_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  PEC_STAT is a 32-bit read-only register at offset 0x0A0 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-41 shows the PEC_STAT bit assignments.

![Figure 1-41 PEC_STAT bit assignments](figures/PEC_STAT.svg)

*Figure 1-41 PEC_STAT bit assignments*

Table 1-42 shows the PEC_STAT bit assignments.

*Table 1-42 PEC_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:17] | - | RES0 | - | Reserved, RES0. |
| [16] | SRC | RO | `0b0` | Role that received the wrong PEC.<br><br>`0b0` Controller.<br>`0b1` Target. |
| [15:8] | RECV | RO | `0x00` | PEC byte received. |
| [7:0] | CALC | RO | `0x00` | PEC computed by hardware. |

<a id="reg-arp-ctrl"></a>
### 1.3.42 ARP Control Register, ARP_CTRL

The ARP_CTRL characteristics are:

- **Purpose**

  Selects the ARP device type presented by the target.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  Requires `SMB_CTRL.SMBUS` = 1. Set `TADDR.ADDR0`, `ADDR0_EN` and `UDID0`–`UDID3` before setting `CTRL.EN`.

- **Configurations**

  Present when parameter `ARP_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  ARP_CTRL is a 32-bit read/write register at offset 0x0A4 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-42 shows the ARP_CTRL bit assignments.

![Figure 1-42 ARP_CTRL bit assignments](figures/ARP_CTRL.svg)

*Figure 1-42 ARP_CTRL bit assignments*

Table 1-43 shows the ARP_CTRL bit assignments.

*Table 1-43 ARP_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:15] | - | RES0 | - | Reserved, RES0. |
| [14:8] | DEF_ADDR | RW | `0x00` | Default address to which the device returns after a Reset device command when `DEF_EN` = 1. |
| [7:4] | - | RES0 | - | Reserved, RES0. |
| [3] | DEF_EN | RW | `0b0` | A default address exists.<br><br>`0b0` After Reset device, `ADDR0_EN` = 0 (the device has no address).<br>`0b1` After Reset device, `ADDR0` = `DEF_ADDR` and `ADDR0_EN` = 1. |
| [2] | PTA | RW | `0b0` | Persistent Target Address: the Reset device command does not remove the assigned address. |
| [1:0] | MODE | RW | `0b00` | ARP device type.<br><br>`0b00` Off. Address `0x61` is not answered.<br>`0b01` Answers only the directed Get UDID command; fixed address.<br>`0b10` Full ARP with a fixed, discoverable address. An Assign address command is ACKed and sets `AR`, but the address does not change.<br>`0b11` Full ARP with an assignable address. |

<a id="reg-arp-stat"></a>
### 1.3.43 ARP Status Register, ARP_STAT

The ARP_STAT characteristics are:

- **Purpose**

  Reports the ARP flags of the device and the ARP commands executed.

- **Usage constraints**

  Clear bits by writing 1. A hardware set wins over a software clear in the same cycle. A soft reset clears `AR` and bits [12:8]; `ADDR` and `AV` do not change, because they follow `TADDR`.

  `INTR_STAT.ARP` is set whenever one of bits [12:8] is set.

- **Configurations**

  Present when parameter `ARP_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  ARP_STAT is a 32-bit read/write register at offset 0x0A8 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-43 shows the ARP_STAT bit assignments.

![Figure 1-43 ARP_STAT bit assignments](figures/ARP_STAT.svg)

*Figure 1-43 ARP_STAT bit assignments*

Table 1-44 shows the ARP_STAT bit assignments.

*Table 1-44 ARP_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:23] | - | RES0 | - | Reserved, RES0. |
| [22:16] | ADDR | RO | `0x00` | Current address of the device. Equals `TADDR.ADDR0`. |
| [15:13] | - | RES0 | - | Reserved, RES0. |
| [12] | REJ | W1C | `0b0` | An ARP command was rejected: wrong or missing PEC, wrong byte count, or an address that must not be assigned. A UDID mismatch does not set this bit, because that command is meant for another device. |
| [11] | ASSIGN | W1C | `0b0` | An Assign address command was accepted. The address changes only when `ARP_CTRL.MODE` = 3. |
| [10] | UDID | W1C | `0b0` | The UDID was sent completely. |
| [9] | RST | W1C | `0b0` | A Reset device command was executed. |
| [8] | PREP | W1C | `0b0` | A Prepare to ARP command was executed. |
| [7:2] | - | RES0 | - | Reserved, RES0. |
| [1] | AR | RO | `0b0` | Address Resolved flag. |
| [0] | AV | RO | `0b0` | Address Valid flag. Equals `TADDR.ADDR0_EN`. |

<a id="reg-cxfer"></a>
### 1.3.44 Controller Transfer Count Register, CXFER

The CXFER characteristics are:

- **Purpose**

  Reports the number of bytes transferred in the last part of the transfer.

- **Usage constraints**

  Updated when the controller leaves the bus: together with `CMPL`, `ARB_LOST`, `SCL_TOUT` or `BUS_ERR`. The value is held until the next update. A transfer that ends before the controller owns the bus (`CSTAT.BUS_TOUT`, or an abort while waiting for the bus) does not change this value. A soft reset clears it.

  Writes are ignored.

- **Attributes**

  CXFER is a 32-bit read-only register at offset 0x0AC from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-44 shows the CXFER bit assignments.

![Figure 1-44 CXFER bit assignments](figures/CXFER.svg)

*Figure 1-44 CXFER bit assignments*

Table 1-45 shows the CXFER bit assignments.

*Table 1-45 CXFER bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:24] | - | RES0 | - | Reserved, RES0. |
| [23:16] | BLKLEN | RO | `0x00` | Byte count of the last block read. |
| [15:0] | BYTES | RO | `0x0000` | Number of data bytes ACKed (write) or received (read) since the last address byte. Includes the block count byte; excludes the address and the PEC. Saturates at `0xFFFF`. |

<a id="reg-udid0"></a>
### 1.3.45 ARP UDID Register 0, UDID0

The UDID0 characteristics are:

- **Purpose**

  Holds bits [31:0] of the 128-bit UDID returned in ARP.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

- **Configurations**

  Present when parameter `ARP_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`. The reset value comes from parameter `UDID_RST`.

- **Attributes**

  UDID0 is a 32-bit read/write register at offset 0x0B0 from the apb_i2c base address. The reset value is `UDID_RST[31:0]`.

Figure 1-45 shows the UDID0 bit assignments.

![Figure 1-45 UDID0 bit assignments](figures/UDID0.svg)

*Figure 1-45 UDID0 bit assignments*

Table 1-46 shows the UDID0 bit assignments.

*Table 1-46 UDID0 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:0] | UDID | RW | `UDID_RST[31:0]` | `UDID[31:0]`. |

<a id="reg-udid1"></a>
### 1.3.46 ARP UDID Register 1, UDID1

The UDID1 characteristics are:

- **Purpose**

  Holds bits [63:32] of the 128-bit UDID returned in ARP.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

- **Configurations**

  Present when parameter `ARP_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`. The reset value comes from parameter `UDID_RST`.

- **Attributes**

  UDID1 is a 32-bit read/write register at offset 0x0B4 from the apb_i2c base address. The reset value is `UDID_RST[63:32]`.

Figure 1-46 shows the UDID1 bit assignments.

![Figure 1-46 UDID1 bit assignments](figures/UDID1.svg)

*Figure 1-46 UDID1 bit assignments*

Table 1-47 shows the UDID1 bit assignments.

*Table 1-47 UDID1 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:0] | UDID | RW | `UDID_RST[63:32]` | `UDID[63:32]`. |

<a id="reg-udid2"></a>
### 1.3.47 ARP UDID Register 2, UDID2

The UDID2 characteristics are:

- **Purpose**

  Holds bits [95:64] of the 128-bit UDID returned in ARP.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

- **Configurations**

  Present when parameter `ARP_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`. The reset value comes from parameter `UDID_RST`.

- **Attributes**

  UDID2 is a 32-bit read/write register at offset 0x0B8 from the apb_i2c base address. The reset value is `UDID_RST[95:64]`.

Figure 1-47 shows the UDID2 bit assignments.

![Figure 1-47 UDID2 bit assignments](figures/UDID2.svg)

*Figure 1-47 UDID2 bit assignments*

Table 1-48 shows the UDID2 bit assignments.

*Table 1-48 UDID2 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:0] | UDID | RW | `UDID_RST[95:64]` | `UDID[95:64]`. |

<a id="reg-udid3"></a>
### 1.3.48 ARP UDID Register 3, UDID3

The UDID3 characteristics are:

- **Purpose**

  Holds bits [127:96] of the 128-bit UDID returned in ARP. The first byte sent is `UDID[127:120]`.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

- **Configurations**

  Present when parameter `ARP_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`. The reset value comes from parameter `UDID_RST`.

- **Attributes**

  UDID3 is a 32-bit read/write register at offset 0x0BC from the apb_i2c base address. The reset value is `UDID_RST[127:96]`.

Figure 1-48 shows the UDID3 bit assignments.

![Figure 1-48 UDID3 bit assignments](figures/UDID3.svg)

*Figure 1-48 UDID3 bit assignments*

Table 1-49 shows the UDID3 bit assignments.

*Table 1-49 UDID3 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:0] | UDID | RW | `UDID_RST[127:96]` | `UDID[127:96]`. |

<a id="reg-dma1-ctrl"></a>
### 1.3.49 DMA Channel 1 Control Register, DMA1_CTRL

The DMA1_CTRL characteristics are:

- **Purpose**

  Controls the second DMA channel. Same layout and meaning as `DMA_CTRL`.

- **Usage constraints**

  Same lock rules as `DMA_CTRL`, applied to channel 1.

  Writing `EN` = 1 is ignored when `SEL` after this write equals `DMA_CTRL.SEL`, and channel 0 is enabled or still busy (`DMA_CTRL.EN` = 1 or `DMA_STAT.BUSY` = 1). When the `SEL` values differ, the state of channel 0 has no influence.

- **Configurations**

  Present when parameter `DMA_CH` = 2. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  DMA1_CTRL is a 32-bit read/write register at offset 0x0C0 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-49 shows the DMA1_CTRL bit assignments.

![Figure 1-49 DMA1_CTRL bit assignments](figures/DMA1_CTRL.svg)

*Figure 1-49 DMA1_CTRL bit assignments*

Table 1-50 shows the DMA1_CTRL bit assignments.

*Table 1-50 DMA1_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:6] | - | RES0 | - | Reserved, RES0. |
| [5:4] | SEL | RW | `0b00` | FIFO served by channel 1. Encoded as `DMA_CTRL.SEL`. Clear `DMA1_STAT.DONE` before changing this field. |
| [3] | CLR | WO | `0b0` | Withdraws the pending request of channel 1. |
| [2] | END_EN | RW | `0b0` | As `DMA_CTRL.END_EN`. |
| [1] | PFC | RW | `0b0` | As `DMA_CTRL.PFC`. |
| [0] | EN | RW | `0b0` | Enables channel 1. Cleared by hardware as for `DMA_CTRL.EN`. |

<a id="reg-dma1-blk"></a>
### 1.3.50 DMA Channel 1 Block Size Register, DMA1_BLK

The DMA1_BLK characteristics are:

- **Purpose**

  Sets the number of elements of a `BLOCK` request on channel 1.

- **Usage constraints**

  Same lock condition as `DMA1_CTRL.SEL`.

  Same limit as `DMA_BLK` when `DMA1_CTRL.SEL` = TRX.

- **Configurations**

  Present when parameter `DMA_CH` = 2. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  DMA1_BLK is a 32-bit read/write register at offset 0x0C4 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-50 shows the DMA1_BLK bit assignments.

![Figure 1-50 DMA1_BLK bit assignments](figures/DMA1_BLK.svg)

*Figure 1-50 DMA1_BLK bit assignments*

Table 1-51 shows the DMA1_BLK bit assignments.

*Table 1-51 DMA1_BLK bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:6] | - | RES0 | - | Reserved, RES0. |
| [5:0] | BLK | RW | `0x00` | Block size, as `DMA_BLK.BLK`. |

<a id="reg-dma1-stat"></a>
### 1.3.51 DMA Channel 1 Status Register, DMA1_STAT

The DMA1_STAT characteristics are:

- **Purpose**

  Reports the state of the second DMA channel. Same meaning as `DMA_STAT`.

- **Usage constraints**

  Clear bits by writing 1. A hardware set wins over a software clear in the same cycle.

- **Configurations**

  Present when parameter `DMA_CH` = 2. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  DMA1_STAT is a 32-bit read/write register at offset 0x0C8 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-51 shows the DMA1_STAT bit assignments.

![Figure 1-51 DMA1_STAT bit assignments](figures/DMA1_STAT.svg)

*Figure 1-51 DMA1_STAT bit assignments*

Table 1-52 shows the DMA1_STAT bit assignments.

*Table 1-52 DMA1_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:25] | - | RES0 | - | Reserved, RES0. |
| [24] | END | W1C | `0b0` | End event `dma1_end_req_i` received. |
| [23:17] | - | RES0 | - | Reserved, RES0. |
| [16] | DENY | W1C | `0b0` | `DENY` received. |
| [15:9] | - | RES0 | - | Reserved, RES0. |
| [8] | DONE | W1C | `0b0` | Channel 1 done; `INTR_STAT.DMA_DONE` is also set. `SEL` of the channel decides whether `DMA_DONE` drives `irq_ctrl_o` or `irq_tgt_o`, so clear this bit before changing `SEL`. |
| [7:2] | - | RES0 | - | Reserved, RES0. |
| [1] | BUSY | RO | `0b0` | Handshake in progress. |
| [0] | REQ | RO | `0b0` | Current value of `dma1_req_o`. |

<a id="reg-wake-ctrl"></a>
### 1.3.52 Wake-up Control Register, WAKE_CTRL

The WAKE_CTRL characteristics are:

- **Purpose**

  Selects the events that raise `wakeup_o`.

- **Usage constraints**

  Writable at any time, also while the configuration lock is closed. Select the wake-up sources before the SoC stops the clocks.

- **Configurations**

  When `SMBUS_EN` = 0, bits `SMB` and `ALERT` have no effect.

- **Attributes**

  WAKE_CTRL is a 32-bit read/write register at offset 0x0CC from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-52 shows the WAKE_CTRL bit assignments.

![Figure 1-52 WAKE_CTRL bit assignments](figures/WAKE_CTRL.svg)

*Figure 1-52 WAKE_CTRL bit assignments*

Table 1-53 shows the WAKE_CTRL bit assignments.

*Table 1-53 WAKE_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:5] | - | RES0 | - | Reserved, RES0. |
| [4] | ALERT | RW | `0b0` | Wake up when: SMBALERT# goes low because another device pulls it. |
| [3] | SMB | RW | `0b0` | Wake up when: the target ACKed a shared SMBus address: the Alert Response Address `0x0C` or the ARP address `0x61`. |
| [2] | START | RW | `0b0` | Wake up when: a START was seen on a free bus. A Repeated START does not count. |
| [1] | GC | RW | `0b0` | Wake up when: The target ACKed the general call address. |
| [0] | ADDR | RW | `0b0` | Wake up when: the target ACKed one of its own addresses: 7-bit or 10-bit. |

<a id="reg-wake-stat"></a>
### 1.3.53 Wake-up Status Register, WAKE_STAT

The WAKE_STAT characteristics are:

- **Purpose**

  Reports which event woke the system. `wakeup_o` is 1 while at least one bit is 1.

- **Usage constraints**

  Clear bits by writing 1. A hardware set wins over a software clear in the same cycle.

  A bit is set only when the `WAKE_CTRL` bit of the same name is 1.

- **Configurations**

  When `SMBUS_EN` = 0, bits `SMB` and `ALERT` always read as 0.

- **Attributes**

  WAKE_STAT is a 32-bit W1C register at offset 0x0D0 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-53 shows the WAKE_STAT bit assignments.

![Figure 1-53 WAKE_STAT bit assignments](figures/WAKE_STAT.svg)

*Figure 1-53 WAKE_STAT bit assignments*

Table 1-54 shows the WAKE_STAT bit assignments.

*Table 1-54 WAKE_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:5] | - | RES0 | - | Reserved, RES0. |
| [4] | ALERT | W1C | `0b0` | SMBALERT# went low because another device pulled it. |
| [3] | SMB | W1C | `0b0` | The target ACKed a shared SMBus address: the Alert Response Address `0x0C` or the ARP address `0x61`. |
| [2] | START | W1C | `0b0` | A START was seen on a free bus. A Repeated START does not count. |
| [1] | GC | W1C | `0b0` | The target ACKed the general call address. |
| [0] | ADDR | W1C | `0b0` | The target ACKed one of its own addresses: 7-bit or 10-bit. |

<a id="reg-clkgate"></a>
### 1.3.54 Clock Gating Control Register, CLKGATE

The CLKGATE characteristics are:

- **Purpose**

  Disables the internal clock gating for debug.

- **Usage constraints**

  Writable at any time. The load enables of the registers are unaffected, so the function does not change, only the power.

- **Attributes**

  CLKGATE is a 32-bit read/write register at offset 0x0D4 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-54 shows the CLKGATE bit assignments.

![Figure 1-54 CLKGATE bit assignments](figures/CLKGATE.svg)

*Figure 1-54 CLKGATE bit assignments*

Table 1-55 shows the CLKGATE bit assignments.

*Table 1-55 CLKGATE bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:1] | - | RES0 | - | Reserved, RES0. |
| [0] | CG_DIS | RW | `0b0` | Forces every explicit clock-gating cell open. No effect when `PARAM.CG_MODE` = 0.<br><br>`0b0` Clock gating active.<br>`0b1` Every cell stays open. |

<a id="reg-clkmon"></a>
### 1.3.55 I2C Clock Monitor Register, CLKMON

The CLKMON characteristics are:

- **Purpose**

  Limits how long an APB write waits for the `I2C_CLK` domain, and reports that `I2C_CLK` is not running.

- **Usage constraints**

  Writable at any time, also while `STATUS.CFG_BUSY` = 1 or while `I2C_CLK` is not running. `CTRL.SWRST` does not affect this register.

  `LIM` × 16 `PCLK` cycles must be longer than (`FIFO_DEPTH` + `TFIFO_DEPTH` + 24) `I2C_CLK` cycles plus 16 `PCLK` cycles. If it is shorter, `CLK_LOST` can be reported while the clock is running. The reset value is sufficient while f_PCLK is at most 72 times f_I2C_CLK with two FIFOs of depth 16, or 46 times with two FIFOs of depth 32.

  Clear bits by writing 1. A hardware set wins over a software clear in the same cycle.

  While the configuration lock is closed (`SF_CTRL.CFG_LOCK` = 1), `LIM` and `BG_EN` cannot be written. `LOST` can still be cleared: write the byte `0x01` to offset `0x0DB`, or write a word with `PSTRB` = `4'b1000`. A write that touches bytes 0–2 is refused as a whole.

- **Configurations**

  Present when parameter `ASYNC_CLK` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  CLKMON is a 32-bit read/write register at offset 0x0D8 from the apb_i2c base address. The reset value is `0x00010100`.

Figure 1-55 shows the CLKMON bit assignments.

![Figure 1-55 CLKMON bit assignments](figures/CLKMON.svg)

*Figure 1-55 CLKMON bit assignments*

Table 1-56 shows the CLKMON bit assignments.

*Table 1-56 CLKMON bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:26] | - | RES0 | - | Reserved, RES0. |
| [25] | STALL | RO | `0b0` | `I2C_CLK` is not running: a handshake or a background check with this domain has exceeded the limit. While this bit is 1, every write that needs the `I2C_CLK` domain returns `PSLVERR` at once and has no effect. Clears itself when `I2C_CLK` runs again and answers. |
| [24] | LOST | W1C | `0b0` | At least one handshake or background check has exceeded the limit. `INTR_STAT.CLK_LOST` is set at the same time; the two bits are cleared separately. |
| [23:17] | - | RES0 | - | Reserved, RES0. |
| [16] | BG_EN | RW | `0b1` | Background check. Does not set `STATUS.CFG_BUSY` and does not delay any write.<br><br>`0b0` Only a write that crosses the clock boundary can detect a lost `I2C_CLK`.<br>`0b1` While `CTRL.EN` = 1, the IP checks the `I2C_CLK` domain every 16 × `LIM` `PCLK` cycles; a lost clock is detected within 32 × `LIM` cycles (82 µs with the reset value at 100 MHz). |
| [15:0] | LIM | RW | `0x0100` | Limit of one handshake, in units of 16 `PCLK` cycles. A value of 0 is used as 1. The reset value is 4096 cycles, which is 41 µs at 100 MHz. |

<a id="reg-txfer"></a>
### 1.3.56 Target Transmit Byte Count Register, TXFER

The TXFER characteristics are:

- **Purpose**

  Reports the number of bytes the target has sent completely in the last finished read.

- **Usage constraints**

  Updated when a transmission ends: together with `TTX_DONE`, or when the transmission is cut by a STOP, Sr, `TARB_LOST`, `TEXT_TOUT` or `SCL_TOUT`. The value is held until the next update. When the transmission is cut by `CTRL.EN` = 0, the value is undefined.

  Software reads this value before it loads data for the next read. Because the target holds SCL at `TX_REQ` until data is available, the value cannot be overwritten before that, except when `TCFG.NOSTRETCH` = 1 or `TCFG.QUICK_RD` = 1: a read can then end without the target holding SCL.

  `CTRL.SWRST` clears the register to 0. Writes are ignored.

- **Attributes**

  TXFER is a 32-bit read-only register at offset 0x0DC from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-56 shows the TXFER bit assignments.

![Figure 1-56 TXFER bit assignments](figures/TXFER.svg)

*Figure 1-56 TXFER bit assignments*

Table 1-57 shows the TXFER bit assignments.

*Table 1-57 TXFER bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:0] | BYTES | RO | `0x0000` | Number of bytes taken from the TTX FIFO for which the external controller read all 8 bits and sent the ACK or NACK bit. Includes the last, NACKed byte; excludes the PEC and the `0xFF` bytes inserted by the hardware. Saturates at `0xFFFF`. |

<a id="reg-ufmcfg"></a>
### 1.3.57 Ultra Fast-mode Configuration Register, UFMCFG

The UFMCFG characteristics are:

- **Purpose**

  Selects Ultra Fast-mode for the bus.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0.

  When `UFM_EN` = 1, a `CMD` entry with `START` = 1 and `DATA[0]` = 1 causes `CMD_ERR`; `CTRL.HS_EN`, `BUSCLR` and `SMBRST` have no effect.

- **Attributes**

  UFMCFG is a 32-bit read/write register at offset 0x0E0 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-57 shows the UFMCFG bit assignments.

![Figure 1-57 UFMCFG bit assignments](figures/UFMCFG.svg)

*Figure 1-57 UFMCFG bit assignments*

Table 1-58 shows the UFMCFG bit assignments.

*Table 1-58 UFMCFG bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:1] | - | RES0 | - | Reserved, RES0. |
| [0] | UFM_EN | RW | `0b0` | Selects the mode of the bus.<br><br>`0b0` Bidirectional I2C bus (Sm, Fm, Fm+, Hs-mode).<br>`0b1` Ultra Fast-mode. When `CTRL.CTRL_EN` = 1, the IP is the controller and drives SCL and SDA push-pull (`ufm_pp_en_o` = 1). When only `CTRL.TGT_EN` = 1, the IP only receives and never drives a line. |

<a id="reg-smb-apin"></a>
### 1.3.58 SMBus Alert Pin Register, SMB_APIN

The SMB_APIN characteristics are:

- **Purpose**

  Shows whether another device pulls the SMBALERT# pin low, and enables its interrupt.

- **Usage constraints**

  Writable at any time. To clear the flag and keep the interrupt enabled, write `0x0000_0101`.

  Clear `ALERT` before reading the ARA, then repeat the ARA read until `LINE` = 0.

  If hardware sets `ALERT` in the same cycle in which software clears it, the set wins. `CTRL.SWRST` clears `ALERT` and keeps `IE`.

- **Configurations**

  Present when parameter `SMBUS_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  SMB_APIN is a 32-bit read/write register at offset 0x0E4 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-58 shows the SMB_APIN bit assignments.

![Figure 1-58 SMB_APIN bit assignments](figures/SMB_APIN.svg)

*Figure 1-58 SMB_APIN bit assignments*

Table 1-59 shows the SMB_APIN bit assignments.

*Table 1-59 SMB_APIN bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:9] | - | RES0 | - | Reserved, RES0. |
| [8] | IE | RW | `0b0` | Interrupt enable.<br><br>`0b0` `ALERT` does not act on any interrupt line.<br>`0b1` `irq_o` = `irq_ctrl_o` = 1 while `ALERT` = 1. |
| [7:2] | - | RES0 | - | Reserved, RES0. |
| [1] | LINE | RO | `0b0` | Level of the pin after the filter.<br><br>`0b0` The line is high, or the IP itself pulls it, or `CTRL.EN` = 0, or `SMB_CTRL.SMBUS` = 0.<br>`0b1` Another device pulls SMBALERT# low. |
| [0] | ALERT | W1C | `0b0` | `LINE` has changed from 0 to 1 since the last clear. |

<a id="reg-param"></a>
### 1.3.59 Parameter Register, PARAM

The PARAM characteristics are:

- **Purpose**

  Tells software the hardware configuration of the IP: FIFO depth and the feature blocks present.

- **Usage constraints**

  Fixed after synthesis. Drivers use `FIFO_DEPTH` (CMD, CRX) and `TFIFO_DEPTH` (TTX, TRX) to compute free space and choose FIFO thresholds.

- **Configurations**

  The value depends on the integration parameters. With the default parameters the register reads `0x1011_FF10`.

- **Attributes**

  PARAM is a 32-bit read-only register at offset 0x0F8 from the apb_i2c base address. The reset value is `0x0011FF00` + `FIFO_DEPTH` + (`TFIFO_DEPTH` << 24) + (`SAFETY_LVL` << 17).

Figure 1-59 shows the PARAM bit assignments.

![Figure 1-59 PARAM bit assignments](figures/PARAM.svg)

*Figure 1-59 PARAM bit assignments*

Table 1-60 shows the PARAM bit assignments.

*Table 1-60 PARAM bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:24] | TFIFO_DEPTH | RO | `TFIFO_DEPTH` | Entries of the TTX FIFO and of the TRX FIFO: 4, 8, 16 or 32. |
| [23:22] | - | RES0 | - | Reserved, RES0. |
| [21:20] | CG_MODE | RO | `0b01` | Value of parameter `CG_MODE`: level of explicit clock-gating cells in the IP.<br><br>`0b00` No explicit cell; the synthesis tool infers both levels (L1 + L2).<br>`0b01` Block-level (L1) cells.<br>`0b10` Block-level and register-group cells (L1 + L2). |
| [19] | SYNC3 | RO | `0b0` | Number of synchronizer stages (parameter `SYNC_STAGES`). Needed to compute LAT.<br><br>`0b0` 2 stages.<br>`0b1` 3 stages. |
| [18:17] | SAFETY_LVL | RO | `0b00` | Value of the parameter `SAFETY_LVL`: the level of functional safety mechanisms in the IP.<br><br>`0b00` None. The `SF_*` registers read 0.<br>`0b01` Detection mechanisms, for targets up to ASIL B.<br>`0b10` As level 1, plus lockstep, for targets up to ASIL D. |
| [16] | DMA2_SUP | RO | `0b1` | Second DMA channel present (parameter `DMA_CH` = 2). |
| [15] | ASYNC_SUP | RO | `0b1` | I2C clock independent of `PCLK` (parameter `ASYNC_CLK` = 1). |
| [14] | ARP_SUP | RO | `0b1` | ARP block present (parameter `ARP_EN` = 1). |
| [13] | SMBUS_SUP | RO | `0b1` | SMBus functions present (parameter `SMBUS_EN` = 1). When 0, the SMBus registers read as 0 and ignore writes. |
| [12] | UFM_SUP | RO | `0b1` | Ultra Fast-mode present (`UFMCFG`, `ufm_pp_en_o`). Always 1. |
| [11] | DMA_END_SUP | RO | `0b1` | DMA end handshake present (`dma_end_req_i`, `dma_end_ack_o`), with `DMA_CTRL.END_EN`, `DMA_CTRL.CLR`, `DMA_STAT.BUSY` and `DMA_STAT.END`. Equals `DMA_SUP`. |
| [10] | DMA_SUP | RO | `0b1` | DMA channel present (parameter `DMA_CH` ≥ 1). |
| [9] | DEVID_SUP | RO | `0b1` | Device ID present. Always 1. |
| [8] | HS_SUP | RO | `0b1` | Hs-mode present. Always 1. |
| [7:0] | FIFO_DEPTH | RO | `FIFO_DEPTH` | Entries of the CMD FIFO and of the CRX FIFO: 4, 8, 16 or 32. |

<a id="reg-version"></a>
### 1.3.60 Version Register, VERSION

The VERSION characteristics are:

- **Purpose**

  Reports the IP version.

- **Usage constraints**

  Drivers should check `MAJOR` before using the other registers. A driver that uses `STATUS.CTRL_WAIT`, or uses `CTRL.CMD_FLUSH` to drop a START command that waits for the bus, needs `MINOR` ≥ 2.

- **Configurations**

  Taken from parameter `VERSION`, which must not be changed at integration.

- **Attributes**

  VERSION is a 32-bit read-only register at offset 0x0FC from the apb_i2c base address. The reset value is `0x00030600`.

Figure 1-60 shows the VERSION bit assignments.

![Figure 1-60 VERSION bit assignments](figures/VERSION.svg)

*Figure 1-60 VERSION bit assignments*

Table 1-61 shows the VERSION bit assignments.

*Table 1-61 VERSION bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | MAJOR | RO | `0x0003` | Major version. Changes when the register layout is no longer compatible. |
| [15:8] | MINOR | RO | `0x06` | Minor version. Incremented at every update of the specification. Older drivers keep working as long as `MAJOR` does not change. |
| [7:0] | PATCH | RO | `0x00` | Patch level. Reserved for a correction between two updates of the specification. |

<a id="reg-sf-cap"></a>
### 1.3.61 Safety Capability Register, SF_CAP

The SF_CAP characteristics are:

- **Purpose**

  Tells software the safety level the IP was synthesized with.

- **Usage constraints**

  The value is fixed after synthesis. The reset value is `0x0000_0001` with `SAFETY_LVL` = 1 and `0x0000_0212` with `SAFETY_LVL` = 2.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_CAP is a 32-bit read-only register at offset 0x100 from the apb_i2c base address. The reset value is `0x0000_0001` / `0x0000_0212`.

Figure 1-61 shows the SF_CAP bit assignments.

![Figure 1-61 SF_CAP bit assignments](figures/SF_CAP.svg)

*Figure 1-61 SF_CAP bit assignments*

Table 1-62 shows the SF_CAP bit assignments.

*Table 1-62 SF_CAP bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:12] | - | RES0 | - | Reserved, RES0. |
| [11:8] | LS_DLY | RO | `0b0010` | Number of clock cycles by which the shadow copy runs behind the main copy. 0 without lockstep. |
| [7:5] | - | RES0 | - | Reserved, RES0. |
| [4] | LS | RO | `SAFETY_LVL` = 2 | Lockstep is present. |
| [3:2] | - | RES0 | - | Reserved, RES0. |
| [1:0] | LVL | RO | `SAFETY_LVL` | Safety level: 1 or 2. Same value as `PARAM.SAFETY_LVL`. |

<a id="reg-sf-key"></a>
### 1.3.62 Safety Lock Register, SF_KEY

The SF_KEY characteristics are:

- **Purpose**

  Opens and closes the lock of the safety registers, and of the configuration registers when `SF_CTRL.CFG_LOCK` = 1.

- **Usage constraints**

  Writing exactly `0x5AFE_12C0` opens the lock. Writing any other value closes it. All 32 bits must be written (`PSTRB` = `4'b1111`); a write with missing bytes also closes the lock.

  The lock is closed after reset. `CTRL.SWRST` does not affect this register.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_KEY is a 32-bit WO/RO register at offset 0x104 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-62 shows the SF_KEY bit assignments.

![Figure 1-62 SF_KEY bit assignments](figures/SF_KEY.svg)

*Figure 1-62 SF_KEY bit assignments*

Table 1-63 shows the SF_KEY bit assignments.

*Table 1-63 SF_KEY bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:1] | KEY | WO | `0x00000000` | Write: bits 31 to 1 of the key value. Reads as 0. |
| [0] | OPEN | WO/RO | `0b0` | Read: 1 while the lock is open. Write: bit 0 of the key value; the key value `0x5AFE_12C0` has this bit 0. |

<a id="reg-sf-ctrl"></a>
### 1.3.63 Safety Control Register, SF_CTRL

The SF_CTRL characteristics are:

- **Purpose**

  Enables the safety mechanisms that must be configured first, or that need the cooperation of an external device. Mechanisms without a bit here are always active.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR`.

  Can be written while `CTRL.EN` = 1. The write crosses the clock boundary like `CTRL` (`STATUS.CFG_BUSY`).

  `CTRL.SWRST` does not affect this register.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_CTRL is a 32-bit read/write register at offset 0x108 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-63 shows the SF_CTRL bit assignments.

![Figure 1-63 SF_CTRL bit assignments](figures/SF_CTRL.svg)

*Figure 1-63 SF_CTRL bit assignments*

Table 1-64 shows the SF_CTRL bit assignments.

*Table 1-64 SF_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:9] | - | RES0 | - | Reserved, RES0. |
| [8] | CFG_LOCK | RW | `0b0` | Locks the configuration with `SF_KEY`.<br><br>`0b0` `SF_KEY` protects only the `SF_*` registers.<br>`0b1` `SF_KEY` also protects every register locked by `CTRL.EN`, and `TADDR`, `TCFG`, `HSCFG`, `TIMEOUT`, `DEVID`, `BUSMON`, `CLKGATE`, `CLKMON.LIM` and `CLKMON.BG_EN`. `CTRL`, `WAKE_CTRL` and the W1C bits are never locked. |
| [7:6] | - | RES0 | - | Reserved, RES0. |
| [5] | CLK_EN | RW | `0b0` | Enables the frequency ratio check with `SF_CLK` and `SF_CLKLIM`. While the bit is 1, `PCLK` must have a constant frequency and must not stop: clear the bit before the SoC stops `PCLK` on purpose or changes its frequency. No effect when `ASYNC_CLK` = 0. |
| [4] | WDG_EN | RW | `0b0` | Enables the progress watchdog with the `SF_WDG` limit. |
| [3] | PAD_EN | RW | `0b0` | Enables the SCL and SDA pad monitor with the `SF_PAD` limits. |
| [2] | BUS_EN | RW | `0b0` | Enables the bus checker: transmitted byte, received byte, pulse count and drive permission; second PEC calculation; second measurement of the SCL phases. |
| [1] | DMACHK_EN | RW | `0b0` | Checks the parity of the DMA handshake inputs. Enable only if the DMAC or glue logic drives `dma_chk_i`. |
| [0] | APBCHK_EN | RW | `0b0` | Checks the parity of the APB request signals. Enable only if the APB of the SoC drives the `*CHK` signals. |

<a id="reg-sf-fstat"></a>
### 1.3.64 Safety Fault Status Register, SF_FSTAT

The SF_FSTAT characteristics are:

- **Purpose**

  Shows which faults have been detected. Each bit stays 1 until software clears it.

- **Usage constraints**

  Write 1 to clear a bit. A hardware set wins over a software clear in the same cycle.

  A bit is set regardless of `SF_FEN`, `SF_SEN` and `SF_IEN`.

  `CTRL.SWRST` does not affect this register. The cause of a fault can therefore still be read after a soft reset.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_FSTAT is a 32-bit W1C register at offset 0x10C from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-64 shows the SF_FSTAT bit assignments.

![Figure 1-64 SF_FSTAT bit assignments](figures/SF_FSTAT.svg)

*Figure 1-64 SF_FSTAT bit assignments*

Table 1-65 shows the SF_FSTAT bit assignments.

*Table 1-65 SF_FSTAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:26] | - | RES0 | - | Reserved, RES0. |
| [25] | CE_THR | W1C | `0b0` | The number of corrected errors has reached `SF_CECNT.THR`. |
| [24] | FIFO_CE | W1C | `0b0` | At least one single-bit error was corrected when a FIFO was read. The returned data are correct. |
| [23:19] | - | RES0 | - | Reserved, RES0. |
| [18] | LOCK_ERR | W1C | `0b0` | A register locked by `SF_KEY` was written. |
| [17] | RST_ERR | W1C | `0b0` | One clock domain has been reset while the other has not. |
| [16] | LS_CMP | W1C | `0b0` | The two rails of the lockstep comparator contradict each other, or the comparator self-test failed (`SAFETY_LVL` = 2). |
| [15] | LS_I | W1C | `0b0` | The main and shadow copies of the `I2C_CLK` part differ (`SAFETY_LVL` = 2). |
| [14] | LS_P | W1C | `0b0` | The main and shadow copies of the `PCLK` part differ (`SAFETY_LVL` = 2). |
| [13] | DMA_PE | W1C | `0b0` | Parity error on the DMA handshake inputs. |
| [12] | CLK_RATIO | W1C | `0b0` | The `I2C_CLK` / `PCLK` frequency ratio is outside the `SF_CLKLIM` range, or `PCLK` has stopped. |
| [11] | CLK_LOST | W1C | `0b0` | `I2C_CLK` does not answer. Set together with `INTR_STAT.CLK_LOST`. |
| [10] | WDG_TO | W1C | `0b0` | The IP takes part in a transfer, but nothing happens on the bus for `SF_WDG`. |
| [9] | PAD_SDA | W1C | `0b0` | The IP pulls SDA low, but SDA does not reach 0 within the `SF_PAD` limit. |
| [8] | PAD_SCL | W1C | `0b0` | The IP pulls SCL low, but SCL does not reach 0 within the `SF_PAD` limit. |
| [7] | BUS_DRV | W1C | `0b0` | The IP pulls SCL or SDA low at a time when it has no right to, or the controller creates an SCL phase that is shorter than configured. |
| [6] | BUS_DAT | W1C | `0b0` | The byte on the bus differs from the byte the IP intended to send, or the byte written to a FIFO differs from the byte on the bus, or the number of SCL pulses in the byte is wrong, or the two PEC calculations give different results. |
| [5] | FSM_PE | W1C | `0b0` | Parity error in one group of control-state flops. `SF_FFI.INFO` gives the group. |
| [4] | CDC_ERR | W1C | `0b0` | Payload parity error, or a mismatched handshake pair, at the clock boundary. |
| [3] | FIFO_UE | W1C | `0b0` | Uncorrectable error when a FIFO entry is read, or a FIFO pointer parity error. |
| [2] | CFGI_PE | W1C | `0b0` | Parity error in the effective configuration copy in the `I2C_CLK` domain. |
| [1] | CFG_PE | W1C | `0b0` | Parity error in a configuration register or a status register in the `PCLK` domain. |
| [0] | APB_PE | W1C | `0b0` | Parity error on an APB request signal. |

<a id="reg-sf-ffi"></a>
### 1.3.65 Safety First Fault Information Register, SF_FFI

The SF_FFI characteristics are:

- **Purpose**

  Records the first fault since the last clear, so that the cause can be told apart from consequential faults.

- **Usage constraints**

  Loaded when `SF_FSTAT` changes from 0 to non-zero. Cleared when `SF_FSTAT` returns to 0. If several bits are set in the same cycle, `ID` is the lowest one.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_FFI is a 32-bit read-only register at offset 0x110 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-65 shows the SF_FFI bit assignments.

![Figure 1-65 SF_FFI bit assignments](figures/SF_FFI.svg)

*Figure 1-65 SF_FFI bit assignments*

Table 1-66 shows the SF_FFI bit assignments.

*Table 1-66 SF_FFI bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:8] | INFO | RO | `0x00` | Location of the fault, depending on `ID`. |
| [7] | VALID | RO | `0b0` | `ID` and `INFO` are valid. |
| [6:5] | - | RES0 | - | Reserved, RES0. |
| [4:0] | ID | RO | `0x00` | Bit number of the fault in `SF_FSTAT`. |

<a id="reg-sf-fen"></a>
### 1.3.66 Safety Fault Output Enable Register, SF_FEN

The SF_FEN characteristics are:

- **Purpose**

  Selects which faults are reported on the two ports `sf_fault_p_o` and `sf_fault_i_o`.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR`.

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

  `CTRL.SWRST` does not affect this register.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_FEN is a 32-bit read/write register at offset 0x114 from the apb_i2c base address. The reset value is `0x0003FFFF`.

Figure 1-66 shows the SF_FEN bit assignments.

![Figure 1-66 SF_FEN bit assignments](figures/SF_FEN.svg)

*Figure 1-66 SF_FEN bit assignments*

Table 1-67 shows the SF_FEN bit assignments.

*Table 1-67 SF_FEN bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:18] | - | RES0 | - | Reserved, RES0. |
| [17] | RST_ERR | RW | `0b1` | Lets `RST_ERR` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [16] | LS_CMP | RW | `0b1` | Lets `LS_CMP` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [15] | LS_I | RW | `0b1` | Lets `LS_I` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [14] | LS_P | RW | `0b1` | Lets `LS_P` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [13] | DMA_PE | RW | `0b1` | Lets `DMA_PE` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [12] | CLK_RATIO | RW | `0b1` | Lets `CLK_RATIO` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [11] | CLK_LOST | RW | `0b1` | Lets `CLK_LOST` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [10] | WDG_TO | RW | `0b1` | Lets `WDG_TO` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [9] | PAD_SDA | RW | `0b1` | Lets `PAD_SDA` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [8] | PAD_SCL | RW | `0b1` | Lets `PAD_SCL` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [7] | BUS_DRV | RW | `0b1` | Lets `BUS_DRV` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [6] | BUS_DAT | RW | `0b1` | Lets `BUS_DAT` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [5] | FSM_PE | RW | `0b1` | Lets `FSM_PE` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [4] | CDC_ERR | RW | `0b1` | Lets `CDC_ERR` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [3] | FIFO_UE | RW | `0b1` | Lets `FIFO_UE` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [2] | CFGI_PE | RW | `0b1` | Lets `CFGI_PE` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [1] | CFG_PE | RW | `0b1` | Lets `CFG_PE` drive `sf_fault_p_o` and `sf_fault_i_o`. |
| [0] | APB_PE | RW | `0b1` | Lets `APB_PE` drive `sf_fault_p_o` and `sf_fault_i_o`. |

<a id="reg-sf-sen"></a>
### 1.3.67 Safety Safe State Enable Register, SF_SEN

The SF_SEN characteristics are:

- **Purpose**

  Selects which faults put the IP into the safe state: SCL and SDA are released and both engines stop.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR`.

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

  `CTRL.SWRST` does not affect this register.

  The reset value selects the faults located inside the IP. Bus data errors, pad errors and time-outs can be caused by another device, so by default they are only reported.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_SEN is a 32-bit read/write register at offset 0x118 from the apb_i2c base address. The reset value is `0x0003D0BE`.

Figure 1-67 shows the SF_SEN bit assignments.

![Figure 1-67 SF_SEN bit assignments](figures/SF_SEN.svg)

*Figure 1-67 SF_SEN bit assignments*

Table 1-68 shows the SF_SEN bit assignments.

*Table 1-68 SF_SEN bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:18] | - | RES0 | - | Reserved, RES0. |
| [17] | RST_ERR | RW | `0b1` | Lets `RST_ERR` put the IP into the safe state. |
| [16] | LS_CMP | RW | `0b1` | Lets `LS_CMP` put the IP into the safe state. |
| [15] | LS_I | RW | `0b1` | Lets `LS_I` put the IP into the safe state. |
| [14] | LS_P | RW | `0b1` | Lets `LS_P` put the IP into the safe state. |
| [13] | DMA_PE | RW | `0b0` | Lets `DMA_PE` put the IP into the safe state. |
| [12] | CLK_RATIO | RW | `0b1` | Lets `CLK_RATIO` put the IP into the safe state. |
| [11] | CLK_LOST | RW | `0b0` | Lets `CLK_LOST` put the IP into the safe state. |
| [10] | WDG_TO | RW | `0b0` | Lets `WDG_TO` put the IP into the safe state. |
| [9] | PAD_SDA | RW | `0b0` | Lets `PAD_SDA` put the IP into the safe state. |
| [8] | PAD_SCL | RW | `0b0` | Lets `PAD_SCL` put the IP into the safe state. |
| [7] | BUS_DRV | RW | `0b1` | Lets `BUS_DRV` put the IP into the safe state. |
| [6] | BUS_DAT | RW | `0b0` | Lets `BUS_DAT` put the IP into the safe state. |
| [5] | FSM_PE | RW | `0b1` | Lets `FSM_PE` put the IP into the safe state. |
| [4] | CDC_ERR | RW | `0b1` | Lets `CDC_ERR` put the IP into the safe state. |
| [3] | FIFO_UE | RW | `0b1` | Lets `FIFO_UE` put the IP into the safe state. |
| [2] | CFGI_PE | RW | `0b1` | Lets `CFGI_PE` put the IP into the safe state. |
| [1] | CFG_PE | RW | `0b1` | Lets `CFG_PE` put the IP into the safe state. |
| [0] | APB_PE | RW | `0b0` | Lets `APB_PE` put the IP into the safe state. |

<a id="reg-sf-ien"></a>
### 1.3.68 Safety Interrupt Enable Register, SF_IEN

The SF_IEN characteristics are:

- **Purpose**

  Selects which faults drive the interrupt line `sf_irq_o`.

- **Usage constraints**

  Can be written at any time; no key is needed. `CTRL.SWRST` does not affect this register.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_IEN is a 32-bit read/write register at offset 0x11C from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-68 shows the SF_IEN bit assignments.

![Figure 1-68 SF_IEN bit assignments](figures/SF_IEN.svg)

*Figure 1-68 SF_IEN bit assignments*

Table 1-69 shows the SF_IEN bit assignments.

*Table 1-69 SF_IEN bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:26] | - | RES0 | - | Reserved, RES0. |
| [25] | CE_THR | RW | `0b0` | Lets `CE_THR` drive `sf_irq_o`. |
| [24] | FIFO_CE | RW | `0b0` | Lets `FIFO_CE` drive `sf_irq_o`. |
| [23:19] | - | RES0 | - | Reserved, RES0. |
| [18] | LOCK_ERR | RW | `0b0` | Lets `LOCK_ERR` drive `sf_irq_o`. |
| [17] | RST_ERR | RW | `0b0` | Lets `RST_ERR` drive `sf_irq_o`. |
| [16] | LS_CMP | RW | `0b0` | Lets `LS_CMP` drive `sf_irq_o`. |
| [15] | LS_I | RW | `0b0` | Lets `LS_I` drive `sf_irq_o`. |
| [14] | LS_P | RW | `0b0` | Lets `LS_P` drive `sf_irq_o`. |
| [13] | DMA_PE | RW | `0b0` | Lets `DMA_PE` drive `sf_irq_o`. |
| [12] | CLK_RATIO | RW | `0b0` | Lets `CLK_RATIO` drive `sf_irq_o`. |
| [11] | CLK_LOST | RW | `0b0` | Lets `CLK_LOST` drive `sf_irq_o`. |
| [10] | WDG_TO | RW | `0b0` | Lets `WDG_TO` drive `sf_irq_o`. |
| [9] | PAD_SDA | RW | `0b0` | Lets `PAD_SDA` drive `sf_irq_o`. |
| [8] | PAD_SCL | RW | `0b0` | Lets `PAD_SCL` drive `sf_irq_o`. |
| [7] | BUS_DRV | RW | `0b0` | Lets `BUS_DRV` drive `sf_irq_o`. |
| [6] | BUS_DAT | RW | `0b0` | Lets `BUS_DAT` drive `sf_irq_o`. |
| [5] | FSM_PE | RW | `0b0` | Lets `FSM_PE` drive `sf_irq_o`. |
| [4] | CDC_ERR | RW | `0b0` | Lets `CDC_ERR` drive `sf_irq_o`. |
| [3] | FIFO_UE | RW | `0b0` | Lets `FIFO_UE` drive `sf_irq_o`. |
| [2] | CFGI_PE | RW | `0b0` | Lets `CFGI_PE` drive `sf_irq_o`. |
| [1] | CFG_PE | RW | `0b0` | Lets `CFG_PE` drive `sf_irq_o`. |
| [0] | APB_PE | RW | `0b0` | Lets `APB_PE` drive `sf_irq_o`. |

<a id="reg-sf-cecnt"></a>
### 1.3.69 Safety Corrected Error Counter Register, SF_CECNT

The SF_CECNT characteristics are:

- **Purpose**

  Counts the single-bit errors corrected when a FIFO is read, and sets the reporting threshold. A growing count at the same location indicates a permanent fault.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR`.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_CECNT is a 32-bit read/write register at offset 0x120 from the apb_i2c base address. The reset value is `0x00000800`.

Figure 1-69 shows the SF_CECNT bit assignments.

![Figure 1-69 SF_CECNT bit assignments](figures/SF_CECNT.svg)

*Figure 1-69 SF_CECNT bit assignments*

Table 1-70 shows the SF_CECNT bit assignments.

*Table 1-70 SF_CECNT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:17] | - | RES0 | - | Reserved, RES0. |
| [16] | CLR | WO | — | Writing 1 clears `CNT`. |
| [15:8] | THR | RW | `0x08` | Threshold. `SF_FSTAT.CE_THR` is set when `CNT` reaches this value. 0: never. |
| [7:0] | CNT | RO | `0x00` | Number of corrected errors. Stops at 255. |

<a id="reg-sf-wdg"></a>
### 1.3.70 Safety Progress Watchdog Register, SF_WDG

The SF_WDG characteristics are:

- **Purpose**

  Sets the longest time without bus activity while the IP takes part in a transfer.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR`.

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_WDG is a 32-bit read/write register at offset 0x124 from the apb_i2c base address. The reset value is `0x00003568`.

Figure 1-70 shows the SF_WDG bit assignments.

![Figure 1-70 SF_WDG bit assignments](figures/SF_WDG.svg)

*Figure 1-70 SF_WDG bit assignments*

Table 1-71 shows the SF_WDG bit assignments.

*Table 1-71 SF_WDG bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:0] | VAL | RW | `0x3568` | Limit in units of 256 `I2C_CLK` cycles. 0 is used as 1. The reset value is 35 ms at 100 MHz. |

<a id="reg-sf-pad"></a>
### 1.3.71 Safety Pad Monitor Register, SF_PAD

The SF_PAD characteristics are:

- **Purpose**

  Sets the maximum time from the IP pulling a line low until the low level is seen again through the input filter.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR`.

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

  Each limit must be longer than LAT + 2 cycles plus the fall time of the line and the pad delays, and shorter than the shortest SCL low period.

  The reset value 64 of `LIM_FS` suits Standard-mode and Fast-mode at `I2C_CLK` = 100 MHz. In Fast-mode Plus the SCL low period can be as short as 50 cycles, so a limit of 64 is never reached and the monitor detects nothing: software must write a smaller value, for example 24 to 49 with `LAT` = 8, t_f = 120 ns and a pad delay of 10 ns.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_PAD is a 32-bit read/write register at offset 0x128 from the apb_i2c base address. The reset value is `0x00000C40`.

Figure 1-71 shows the SF_PAD bit assignments.

![Figure 1-71 SF_PAD bit assignments](figures/SF_PAD.svg)

*Figure 1-71 SF_PAD bit assignments*

Table 1-72 shows the SF_PAD bit assignments.

*Table 1-72 SF_PAD bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:8] | LIM_HS | RW | `0x0C` | Limit in Hs-mode, `I2C_CLK` cycles. 0 is used as 1. |
| [7:0] | LIM_FS | RW | `0x40` | Limit in F/S-mode, `I2C_CLK` cycles. 0 is used as 1. |

<a id="reg-sf-clk"></a>
### 1.3.72 Safety Clock Window Register, SF_CLK

The SF_CLK characteristics are:

- **Purpose**

  Sets the length of the window that measures the frequency ratio of `I2C_CLK` and `PCLK`.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR`.

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_CLK is a 32-bit read/write register at offset 0x12C from the apb_i2c base address. The reset value is `0x00000400`.

Figure 1-72 shows the SF_CLK bit assignments.

![Figure 1-72 SF_CLK bit assignments](figures/SF_CLK.svg)

*Figure 1-72 SF_CLK bit assignments*

Table 1-73 shows the SF_CLK bit assignments.

*Table 1-73 SF_CLK bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:0] | WIN | RW | `0x0400` | Window length in `PCLK` cycles. Must be longer than 8 `I2C_CLK` cycles. 0 is used as 1. |

<a id="reg-sf-clklim"></a>
### 1.3.73 Safety Clock Limit Register, SF_CLKLIM

The SF_CLKLIM characteristics are:

- **Purpose**

  Sets the minimum and maximum number of `I2C_CLK` cycles in one `SF_CLK.WIN` window.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR`.

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

  The reset value is for two clocks of the same frequency with `WIN` = 1024 (deviation ± 6 %). With N = `WIN` × f_I2C_CLK / f_PCLK and the allowed deviation δ: `MIN` = ⌊N × (1 − δ)⌋ − 3, `MAX` = ⌈N × (1 + δ)⌉ + 3.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_CLKLIM is a 32-bit read/write register at offset 0x130 from the apb_i2c base address. The reset value is `0x044003C0`.

Figure 1-73 shows the SF_CLKLIM bit assignments.

![Figure 1-73 SF_CLKLIM bit assignments](figures/SF_CLKLIM.svg)

*Figure 1-73 SF_CLKLIM bit assignments*

Table 1-74 shows the SF_CLKLIM bit assignments.

*Table 1-74 SF_CLKLIM bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | MAX | RW | `0x0440` | Maximum number of cycles. Must be greater than `MIN`. |
| [15:0] | MIN | RW | `0x03C0` | Minimum number of cycles. |

<a id="reg-sf-inj"></a>
### 1.3.74 Safety Fault Injection Register, SF_INJ

The SF_INJ characteristics are:

- **Purpose**

  Creates an artificial fault at the input of a detection mechanism, to check that the mechanism and the reporting path still work.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR`.

  One write with `GO` = 1 creates exactly one fault, the next time the selected mechanism is used. The reaction is real: disable the corresponding bit in `SF_SEN` and inform the fault collector of the SoC beforehand.

  Closing the lock cancels a pending injection.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_INJ is a 32-bit read/write register at offset 0x134 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-74 shows the SF_INJ bit assignments.

![Figure 1-74 SF_INJ bit assignments](figures/SF_INJ.svg)

*Figure 1-74 SF_INJ bit assignments*

Table 1-75 shows the SF_INJ bit assignments.

*Table 1-75 SF_INJ bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | GO | W1SC | `0b0` | Write 1 to request the injection. Reads 1 while the injection is pending. |
| [30:16] | - | RES0 | - | Reserved, RES0. |
| [15:8] | ARG | RW | `0x00` | Parameter: the selected FIFO, bit or group, depending on `ID`. |
| [7:5] | - | RES0 | - | Reserved, RES0. |
| [4:0] | ID | RW | `0x00` | Fault to create: bit number in `SF_FSTAT`. For an `ID` or `ARG` that matches no fault, or belongs to a part that is absent from this configuration, `GO` reads 0 at once and no bit is set. |

<a id="reg-sf-test"></a>
### 1.3.75 Safety Self-test Register, SF_TEST

The SF_TEST characteristics are:

- **Purpose**

  Starts the self-test of the lockstep comparator and enables internal loopback.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR`.

  `LPBK` can be changed only when `CTRL.EN` = 0. `CMP_GO` can be written at any time.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. The lockstep comparator exists only when `SAFETY_LVL` = 2; with `SAFETY_LVL` = 1 the `CMP_*` fields read 0 and writes to them have no effect.

- **Attributes**

  SF_TEST is a 32-bit read/write register at offset 0x138 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 1-75 shows the SF_TEST bit assignments.

![Figure 1-75 SF_TEST bit assignments](figures/SF_TEST.svg)

*Figure 1-75 SF_TEST bit assignments*

Table 1-76 shows the SF_TEST bit assignments.

*Table 1-76 SF_TEST bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:11] | - | RES0 | - | Reserved, RES0. |
| [10] | CMP_OK | RO | `0b0` | Result of the last test, valid when `CMP_DONE` = 1. On a failure, `SF_FSTAT.LS_CMP` is set as well. |
| [9] | CMP_DONE | W1C | `0b0` | The self-test has finished. |
| [8] | CMP_BUSY | RO | `0b0` | The self-test is running. |
| [7:2] | - | RES0 | - | Reserved, RES0. |
| [1] | LPBK | RW | `0b0` | Internal loopback.<br><br>`0b0` Normal operation.<br>`0b1` SCL and SDA of the IP are looped back internally; the pads are released and the pad levels are ignored. The target also answers the controller of the same IP. |
| [0] | CMP_GO | W1SC | `0b0` | Write 1 to run the self-test of both comparators. |

<a id="reg-sf-stat"></a>
### 1.3.76 Safety Status Register, SF_STAT

The SF_STAT characteristics are:

- **Purpose**

  Shows the current safety status, and is where software takes the IP out of the safe state.

- **Usage constraints**

  No key is needed for writes. `CTRL.SWRST` does not affect this register.

  Writing 1 to `SAFE` takes effect only when `CTRL.EN` = 0 and no fault selected in `SF_SEN` is still set. Read back; if `SAFE` is still 1, clear `SF_FSTAT` and write again.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_STAT is a 32-bit read/write register at offset 0x13C from the apb_i2c base address. The reset value is `0x00000008`.

Figure 1-76 shows the SF_STAT bit assignments.

![Figure 1-76 SF_STAT bit assignments](figures/SF_STAT.svg)

*Figure 1-76 SF_STAT bit assignments*

Table 1-77 shows the SF_STAT bit assignments.

*Table 1-77 SF_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:4] | - | RES0 | - | Reserved, RES0. |
| [3] | RSTF | W1C | `0b1` | A hardware reset has occurred since the last clear. Software clears it during initialization; if it later reads 1, the IP was reset unexpectedly. |
| [2] | FLT_I | W1C | `0b0` | `sf_fault_i_o` reports a fault. This path is independent of `SF_FSTAT`. |
| [1] | FLT_P | RO | `0b0` | `sf_fault_p_o` reports a fault. Returns to 0 when all selected `SF_FSTAT` bits are cleared. |
| [0] | SAFE | W1C | `0b0` | The IP is in the safe state: SCL and SDA are released and both engines are stopped. Same level as `sf_safe_o`. |
