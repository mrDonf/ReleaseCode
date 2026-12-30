# apb_i2c — I2C Controller/Target with APB4 Interface

## Technical Reference Manual (Databook)

| Item | Value |
|---|---|
| Product | `apb_i2c` — I2C controller/target interface block for SoCs |
| Document revision | 3.6 |
| Release date | 2026-12-28 |
| System bus | AMBA APB4, 32-bit data, 12-bit address (4 KB region) |
| Peripheral bus | I2C: Standard-mode, Fast-mode, Fast-mode Plus, High-speed mode, Ultra Fast-mode. SMBus 3.3, PMBus 1.3 |
| Functional safety | Optional, according to ISO 26262:2018: `SAFETY_LVL` = 1 for targets up to ASIL B, 2 for targets up to ASIL D |

<div style="page-break-after: always;"></div>

## Contents

- [Preface](#preface)
    - [About this document](#p-about) · [Conventions](#p-conv) · [Glossary](#p-gloss)
- [Chapter 1 — Introduction](#ch1)
    - [1.1 About apb_i2c](#s1-1) · [1.2 Features](#s1-2) · [1.3 Compliance](#s1-3) · [1.4 Configuration options](#s1-4) · [1.5 Unsupported features](#s1-5) · [1.6 Product identification](#s1-6)
- [Chapter 2 — Functional Description](#ch2)
    - [2.1 Overview](#s2-1) · [2.2 Interfaces](#s2-2) · [2.3 Clock and reset](#s2-3) · [2.4 Operating modes](#s2-4) · [2.5 APB interface](#s2-5) · [2.6 Input conditioning](#s2-6) · [2.7 Bus monitor](#s2-7) · [2.8 Controller](#s2-8) · [2.9 Target](#s2-9) · [2.10 Concurrent controller and target](#s2-10) · [2.11 FIFOs](#s2-11) · [2.12 Interrupts](#s2-12) · [2.13 DMA](#s2-13) · [2.14 Bus monitoring and direct control](#s2-14) · [2.15 status_* port](#s2-15) · [2.16 Clock stop](#s2-16) · [2.17 Bus timing and registers](#s2-17) · [2.18 Event priority](#s2-18) · [2.19 Two clock domains](#s2-19) · [2.20 SMBus and PMBus](#s2-20) · [2.21 Extended commands](#s2-21) · [2.22 PEC](#s2-22) · [2.23 Per-byte ACK](#s2-23) · [2.24 Target arbitration](#s2-24) · [2.25 Target addresses](#s2-25) · [2.26 SMBus timeouts](#s2-26) · [2.27 Extended bus clear, SMBus reset](#s2-27) · [2.28 Alert Response](#s2-28) · [2.29 ARP](#s2-29) · [2.30 Second DMA channel](#s2-30) · [2.31 Wake-up](#s2-31) · [2.32 Clock gating](#s2-32) · [2.33 DFT](#s2-33) · [2.34 Functional safety](#s2-34)
- [Chapter 3 — Programmers Model](#ch3)
    - [3.1 About the programmers model](#s3-1) · [3.2 Register summary](#s3-2) · [3.3 Register descriptions](#s3-3)
- [Chapter 4 — Software Programming Sequences](#ch4)
    - [4.1 Conventions and C definitions](#s4-1) · [4.2 IP identification](#s4-2) · [4.3 Timing values](#s4-3) · [4.4 Initialization](#s4-4) · [4.5 Controller write](#s4-5) · [4.6 Controller read](#s4-6) · [4.7 Write-then-read](#s4-7) · [4.8 Complete polling driver](#s4-8) · [4.9 Long transfers](#s4-9) · [4.10 Hs-mode](#s4-10) · [4.11 START byte, general call, Device ID](#s4-11) · [4.12 Target receive](#s4-12) · [4.13 Target transmit](#s4-13) · [4.14 Interrupt handling](#s4-14) · [4.15 Error handling](#s4-15) · [4.16 Bus clear](#s4-16) · [4.17 DMA](#s4-17) · [4.18 Soft reset, disable, clock stop](#s4-18) · [4.19 SMBus initialization](#s4-19) · [4.20 SMBus protocols](#s4-20) · [4.21 Group Command, Zone Read, Zone Write](#s4-21) · [4.22 SMBus target](#s4-22) · [4.23 Alert Response](#s4-23) · [4.24 ARP](#s4-24) · [4.25 Timeout recovery](#s4-25) · [4.26 Two DMA channels](#s4-26) · [4.27 Sleep and wake-up](#s4-27) · [4.28 I2C_CLK not running](#s4-28) · [4.29 Safety functions](#s4-29)
- [Appendix A — Signal Descriptions](#appA)
- [Appendix B — Integration with a DMA Controller](#appB)
- [Appendix C — Quick Reference](#appC)
- [Appendix D — Background](#appD)
    - [D.1 I2C bus](#sD-1) · [D.2 APB bus](#sD-2) · [D.3 Other system concepts](#sD-3)
- [Appendix E — Safety Manual](#appE)

<div style="page-break-after: always;"></div>

<a id="preface"></a>

# Preface

<a id="p-about"></a>

## About this document

This document is the Technical Reference Manual (databook) of the `apb_i2c` IP, an I2C interface block attached to the APB bus of a system-on-chip (SoC). It answers four questions:

- What the IP is for, and which functions and options it has (Chapter 1).
- Which functional blocks the IP has, what each block does, and how it responds to each bus situation (Chapter 2).
- Which registers software uses to access the IP, and what each bit means (Chapter 3).
- Which steps software must perform, and in which order, to initialize the IP, transfer data, handle interrupts, recover from errors and use DMA (Chapter 4).

The document is written for readers who have not worked with I2C or APB before. Appendix D explains the background concepts. In Chapters 2 and 3, each function is introduced by a short statement of its purpose before the details.

This document describes the IP **as seen from the outside**: bus behavior, registers, timing, programming and integration. The internal structure (modules, FSM encoding, flops, logic equations) is not part of this document.

### Intended audience

| Reader | Recommended reading |
|---|---|
| Newcomer to I2C / APB | Appendix D, Chapter 1, 2.1, then Chapter 4 from 4.4 to 4.8 |
| SoC integration engineer | Chapter 1; 2.2 – 2.6; 2.13 – 2.17; 2.19; 2.30 – 2.33; Appendices A and B. With an ASIL target, also 2.34 and Appendix E |
| Software / firmware engineer | 2.1; 2.4; 2.8 – 2.13; Chapter 3; Chapter 4. For SMBus and PMBus, also 2.20 – 2.31. With an ASIL target, also 2.34, 4.29 and E.7 |
| Functional safety engineer | 2.34; 4.29; Appendix E. Background: D.3.5 |
| Verification engineer | All of Chapters 2 and 3 |
| RTL design engineer | Chapter 2 for the behavior that the design must show; section A.8 for the timing constraints |

### Organization

- **Chapter 1 — Introduction.** Purpose of the IP, feature list, standards, configuration parameters and unsupported features.
- **Chapter 2 — Functional Description.** Behavior of each block: input path, bus monitor, controller, target, FIFOs, interrupts and DMA; the SMBus/PMBus functions; clock gating, DFT and functional safety; with block diagrams, conceptual state machines and timing diagrams.
- **Chapter 3 — Programmers Model.** Register map and detailed description of every register and bit field.
- **Chapter 4 — Software Programming Sequences.** Concrete procedures, each with an address / value / reason table and example C code.
- **Appendices.** Signal list, guidelines for connecting a DMA controller, quick-reference and debugging tables, background on I2C, APB, FIFOs, interrupts, DMA and clock stopping, and the safety manual.

<a id="p-conv"></a>

## Conventions

### Typographical conventions

| Notation | Meaning |
|---|---|
| `monospace` | Signal, register and field names, source code. For example `scl_oe_o`, `CTRL`, `CTRL.EN` |
| `REG.FIELD` | Field `FIELD` of register `REG` |
| `REG[n]`, `REG[m:n]` | Bit `n`, or bits `m` down to `n`, of `REG` |
| `0x1A0`, `0x0000_01A0` | Hexadecimal number. The `_` separator is for readability only |
| `8'b0000_1xxx` | 8-bit binary number; `x` means any value |
| `WR(off, val)` / `RD(off)` | Software writes `val` to / reads the register at address `I2C_BASE + off` |
| *T* | Period of `I2C_CLK`. For example *T* = 10 ns at `I2C_CLK` = 100 MHz. In an IP with `ASYNC_CLK = 0`, `I2C_CLK` is `PCLK`; this convention applies to the whole document |
| *LAT* | Latency of the input path, in `I2C_CLK` cycles (section 2.6) |
| `+` in a command value | For example `0x100 + (a << 1)`: sum of non-overlapping fields, equivalent to a bitwise OR |

> **Note:** A paragraph starting with **Note** contains information that is easy to overlook but affects the correctness of the system.

### Signal naming conventions

| Suffix / form | Meaning |
|---|---|
| `*_i` | Input to the IP |
| `*_o` | Output from the IP |
| `*n` (for example `PRESETn`, `I2C_RSTn`) | Active-low: asserted when 0 |
| Upper case (`PSEL`, `PREADY`) | Signal defined by the AMBA APB specification; also the clocks and resets |

### Register access types

| Type | Meaning |
|---|---|
| RW | Read/write |
| RO | Read-only. Writes are ignored |
| WO | Write-only. Reads return 0 |
| WO/RO | The register has write-only and read-only fields. Each field states what it returns when it is read |
| W1C | *Write-1-to-clear*: writing 1 clears the bit to 0; writing 0 has no effect |
| W1SC | *Write-1-to-set, self-clearing*: writing 1 issues a command; hardware clears the bit when the command completes |
| RES0 | Reserved. Reads return 0 and writes are ignored. Software should write 0 |
| RAZ/WI | *Read-As-Zero, Writes Ignored* |

Some RW registers can be written only while `CTRL.EN = 0` (locked registers, section 3.1.4); the condition is stated in the usage constraints of each register.

### Timing diagrams

All timing diagrams in this document use the WaveDrom notation summarized in Figure P-1.

<p align="center"><img src="figures/fig_wave_legend.svg" alt="Figure P-1 Timing diagram conventions"></p>
<p align="center"><em>Figure P-1 Timing diagram conventions</em></p>

- **Clock**: each cell is one cycle, with the rising edge at the start of the cell.
- **1-bit signal**: the upper line is logic 1 (HIGH), the lower line logic 0 (LOW). A slanted edge marks a change of level.
- **Multi-bit value** (bus, state): a labeled "pipe". Crossing diagonals mark a change of value.
- **Unknown**: hatched area. The value is meaningless or irrelevant at that time.
- **White / grey cells**: where it matters who drives a value. In bus diagrams, white cells are driven by the controller and grey cells by the target, whichever of the two roles the IP has. In diagrams of the DMA and trigger handshake, white cells are driven by the IP and grey cells by the DMAC. A line midway between the two levels means that nobody drives the signal.
- **Time compression**: two parallel slanted strokes. A long interval is shortened to keep the figure compact.
- **Double-headed arrow**: a named time interval. **Vertical dashed line**: an instant referred to in the text.

In I2C bus diagrams, each cell usually represents one bit rather than one clock cycle. SDA is drawn slightly to the right of SCL to show the rule that SDA changes only while SCL is low.

<a id="p-gloss"></a>

## Glossary

| Term | Definition |
|---|---|
| ACK / NACK | Ninth (acknowledge) bit after each I2C byte. ACK (SDA = 0): the receiver accepted the byte and can take more. NACK (SDA = 1): the receiver did not accept the byte, or signals the last byte |
| APB | Advanced Peripheral Bus. A simple bus that the CPU uses to read and write the registers of low-speed peripherals |
| Arbitration | Procedure that resolves two controllers transmitting at the same time on an I2C bus. A controller that sends 1 but sees 0 on the bus loses and withdraws |
| Bus clear | Procedure that frees a hung I2C bus, usually caused by a target holding SDA low: up to nine SCL pulses followed by a STOP |
| Bus free / bus busy | No transaction in progress, or a transaction in progress (from START to STOP) |
| Clock stretching | A device holds SCL low for longer than normal to gain time |
| Clock synchronization | Mechanism by which two controllers generate SCL on the same wire. SCL is low while at least one device pulls it low |
| Controller | Device that initiates an I2C transaction: it generates SCL, sends START and STOP, and selects a target by its address. Formerly called master |
| Target | Device addressed by a controller. Formerly called slave |
| Transaction | One exchange on the bus, from START to STOP. May contain Repeated STARTs |
| Transfer | A request that software hands to the IP (a command sequence). A normal transfer is one transaction |
| START (S), Repeated START (Sr), STOP (P) | Bus conditions that mark the beginning, the restart and the end of a transaction |
| FIFO | First-in, first-out queue |
| Level (of a FIFO) | Number of entries in the FIFO |
| DMA / DMAC | Direct Memory Access / DMA controller: hardware that moves data between memory and peripherals on behalf of the CPU |
| Interrupt | Signal that tells the CPU that an event needs attention |
| Event / level interrupt | An event source is set by hardware when the event occurs and stays set until software clears it. A level source reflects a condition directly and clears itself when the condition ends |
| Open-drain | Output type that can only pull the line low or leave it floating. The high level comes from a pull-up resistor |
| Spike / glitch | A very short noise pulse on a line |
| F/S-mode | Standard-mode, Fast-mode and Fast-mode Plus collectively |
| Hs-mode | High-speed mode, up to 3.4 Mbit/s |
| PCLK | APB bus clock (apb_clk) |
| I2C_CLK | Clock of the I2C part (i2c_clk), independent of PCLK. Time base of all I2C bus timing |
| SMBus | System Management Bus: a system-management protocol built on I2C, with a PEC, time limits and ARP |
| PMBus | Power Management Bus: a command set for power converters that runs on SMBus |
| PEC | Packet Error Code: the CRC-8 byte at the end of an SMBus packet |
| ARA | Alert Response Address (`0x0C`): the address the controller reads to find out which device needs service |
| ARP, UDID | Address Resolution Protocol: dynamic address assignment. The UDID is the unique 128-bit code of a device |
| CDC | Clock domain crossing: a signal path between two clock domains |
| ICG | Integrated clock gating cell: a cell that stops a clock without creating glitches |
| W1C | Write-1-to-clear |
| ASIL | Automotive Safety Integrity Level: the level of the safety requirements in ISO 26262, from A (lowest) to D (highest). QM: no safety requirement |
| Parity, ECC | Check bits computed from the data. Parity detects one wrong bit; the ECC (error-correcting code) of this IP corrects one bit and detects two |
| Lockstep | Running two identical copies of a circuit and comparing their outputs in every cycle |
| Diagnostic coverage (DC) | The share of faults that a mechanism detects or corrects |
| E2E | End-to-end protection: CRC, counter and timeout that the application software adds to the data |
| FTTI | Fault tolerant time interval: the time from the occurrence of a fault to a possible hazard if nothing is done |
| FIT | One failure per billion hours of operation |
| AoU | Assumption of Use: a condition that the SoC and software must meet for the safety analysis to hold |

<div style="page-break-after: always;"></div>

<a id="ch1"></a>

# Chapter 1 — Introduction

This chapter introduces the IP: its place in the system, its functions, the standards it follows, its parameters and what it does not support. Readers who are new to I2C, APB, FIFOs, interrupts or DMA should read Appendix D first.

<a id="s1-1"></a>

## 1.1 About apb_i2c

`apb_i2c` is an **I2C** interface block for SoCs. It connects two domains:

- **CPU side.** The CPU, or a DMA controller, operates the IP by reading and writing 32-bit registers over the **APB** bus.
- **Board side.** The IP exchanges data with other devices on the board over the two-wire **I2C** bus, SCL and SDA. Typical devices are temperature sensors, EEPROMs, power-management ICs, small displays and other microcontrollers.

Software does not generate individual clock pulses or bits on the I2C wires. It issues byte-level **commands**, such as "send START and address `0x50`", "send byte `0x10`" or "read one byte, then send STOP". The IP handles all electrical and timing details on the bus and reports the result through status registers and interrupts.

<p align="center"><img src="figures/fig_soc_context_r3.svg" alt="Figure 1-1 apb_i2c in an SoC"></p>
<p align="center"><em>Figure 1-1 apb_i2c in an SoC</em></p>

Figure 1-1 shows a typical SoC with `apb_i2c` and the I2C bus on the board. The IP connects to the following components:

| Component | Connection | Purpose |
|---|---|---|
| APB bridge | APB4 bus | The CPU reads and writes the IP registers |
| Interrupt controller | Four `irq_*` lines | Signal events to the CPU: transfer complete, error, data available, and so on |
| DMA controller | `dma_req` / `dma_ack` handshake, up to two channels | The DMAC moves data between memory and the IP FIFOs without CPU involvement |
| Clock / power controller | `PCLK`, `PRESETn`, `I2C_CLK`, `I2C_RSTn`, `wakeup_o` | Clocks and resets; stops the clocks under software control; wakes the system when the IP is addressed |
| I/O pads | `scl_*`, `sda_*`, `smbalert_*` | Connect to the two I2C lines on the board, and to the SMBALERT# line if it is used |

The IP can act as a **controller** (it initiates transactions), as a **target** (it responds when another controller addresses it), or as both at the same time. For example, an SoC can read a temperature sensor as a controller while another microcontroller on the board reads the SoC status through the target role.

<a id="s1-2"></a>

## 1.2 Features

**System interface**

- 32-bit APB4 slave without wait states, except when a write must wait for the clock boundary; supports `PSTRB` and `PSLVERR`.
- Two independent clocks: `PCLK` for the software side and `I2C_CLK` for the bus side. `PCLK` can change frequency or stop without affecting bus timing (conditions: section 2.16); an `I2C_CLK` that is not running is detected. The parameter `ASYNC_CLK = 0` merges them into one clock.
- Asynchronous active-low reset; software-controlled soft reset.
- Four interrupt lines: combined, controller group, target group and error group; 32 individually maskable interrupt sources.
- Two DMA channels (one channel or none can be selected), each serving one of the four FIFOs. Four-phase handshake with request types (SINGLE / BLOCK / LAST) and response types (OKAY / DENY / LAST_OKAY), plus an end-of-transfer handshake from the DMAC. Connects directly to an Arm DMA-350 trigger input/output pair.
- The SoC can stop `PCLK` while the target waits to be addressed (sections 2.16 and 2.31).
- System wake-up on an address match, general call or START, or when SMBALERT# goes low.
- Four levels of clock gating; scan support with four DFT ports, including a separate test clock and test reset.
- `status_*` port for SoC hardware logic.

**I2C protocol**

- **Controller** role, **target** role, or **controller and target** concurrently.
- Standard-mode, Fast-mode, Fast-mode Plus and Hs-mode; all timing parameters are programmable.
- 7-bit addressing: the target has four address slots, each with a mask. 10-bit addressing in both roles.
- START, Repeated START, STOP, ACK/NACK; no limit on the number of bytes per transfer.
- Multi-controller clock synchronization and arbitration; automatic switch to the target role when arbitration is lost in the address byte.
- Tolerates clock stretching (controller role); stretches at byte level while the FIFOs are not ready (target role, can be disabled).
- General call (handled by software) and detection of the general call reset command.
- START byte generation (controller role).
- Device ID query and response, fully in hardware.
- Hs-mode: generation and detection of the controller code, automatic timing-set switch, control of the SCL current-source pull-up.
- Ultra Fast-mode (UFm): unidirectional push-pull bus up to 5 MHz, write direction only; the IP is either the controller or a target (section 2.36).
- The target does not ACK reserved addresses.
- The target checks arbitration while it transmits.

**SMBus 3.3 and PMBus 1.3**

- PEC generation and checking in hardware in both roles, including the PMBus Group Command and Zone Read.
- Multi-byte and block commands: one command describes up to 256 bytes and handles the byte count, the PEC, the NACK and the STOP.
- Per-byte ACK in the target: software accepts or refuses the command code, data and byte count.
- Quick Command read and write in both roles.
- Measurement of tTIMEOUT, tLOW:TEXT, tLOW:CEXT and a stuck SDA line; STOP after a timeout.
- Automatic response to the Alert Response Address.
- Open-drain SMBALERT# pin: the target pulls and releases the line in hardware; the controller gets an interrupt and can wake up the system (section 2.35).
- Target side of ARP entirely in hardware, with a 128-bit UDID.

**Reliability**

- Synchronization and programmable spike filtering on SCL, SDA and SMBALERT#.
- Detection of SCL held low for too long (SCL timeout), SDA stuck low, misplaced START/STOP (bus error), and a free bus at start-up; time limit when waiting for a free bus.
- Hardware bus clear, which can end early and repeat itself; SMBus reset; direct software control of SCL/SDA when required.

**FIFOs**

- Four FIFOs, CMD, CRX, TTX and TRX; depth of 4, 8, 16 or 32 entries, selected separately for the two roles (parameters); individual interrupt thresholds.

**Functional safety** (optional, section 2.34)

- Level 1: parity on the APB and the registers, ECC for the FIFOs, parity for the control logic, an independent bus checker, and monitoring of pins, clocks, resets and progress.
- Level 2: adds lockstep for all logic of both clock domains.
- A two-wire fault output for each clock domain, a safe state that releases the bus within a few cycles, a configuration lock, and fault injection and loopback for self-test.

<a id="s1-3"></a>

## 1.3 Compliance

| Standard | Compliance |
|---|---|
| I2C-bus specification (UM10204, Rev. 7.0, 1 October 2021) | Controller and target for Sm, Fm, Fm+, Hs-mode and UFm; 7-bit and 10-bit addressing; general call; START byte; Device ID; clock stretching; arbitration and clock synchronization; bus clear. Unsupported features: see section 1.5 |
| SMBus 3.3 (12 May 2024) | All protocols in the controller and target roles, PEC, time limits, Alert Response Address, ARP (target in hardware, controller in software), SMBALERT# pin (section 2.35). Division of work: section 2.20 |
| PMBus 1.3 Parts I and II (March 2014) | Group Command, Zone Read, Zone Write, Extended Command. The command set is implemented by software. Part III (AVSBus) is not supported |
| AMBA APB protocol (APB4) | APB4 slave: `PSTRB`, `PSLVERR`, `PREADY`. `PPROT` is not used. With `SAFETY_LVL` ≥ 1: also the `Odd_Parity_Byte_All` check signals of APB5 (IHI 0024E) |
| ISO 26262:2018, Parts 5 and 11 | Safety mechanisms for targets up to ASIL B (`SAFETY_LVL = 1`) or ASIL D (`SAFETY_LVL = 2`). No claim of compliance is made; section E.8 contains the assessment and section E.9 the missing evidence |

The IP was checked against the editions listed above. Newer editions exist (SMBus 3.3.1 of 20 October 2024; PMBus 1.5, which is distributed on request); their changes have not been analyzed.

<a id="s1-4"></a>

## 1.4 Configuration options

The following parameters are selected when the IP is integrated (Verilog parameters). They are fixed after synthesis and cannot be changed by software.

| Parameter | Default | Legal values | Description |
|---|---|---|---|
| `FIFO_DEPTH` | 16 | 4, 8, 16, 32 | Number of entries in CMD and CRX (controller role). Software reads the value in `PARAM.FIFO_DEPTH` |
| `TFIFO_DEPTH` | `FIFO_DEPTH` | 4, 8, 16, 32 | Number of entries in TTX and TRX (target role). Software reads the value in `PARAM.TFIFO_DEPTH`. An SoC that uses only one role sets the depth of the other role to 4 |
| `APB_AW` | 12 | 12 | Width of `PADDR` (4 KB address region) |
| `DEVID_RST` | `24'h000000` | Any 24-bit value | Reset value of the `DEVID` register, that is, the Device ID returned by the target |
| `VERSION` | `32'h0003_0600` | — | Value of the `VERSION` register. Must not be changed |
| `UDID_RST` | `128'h0` | Any 128-bit value | Reset value of `UDID3`–`UDID0` (section 2.29) |
| `SMBUS_EN` | 1 | 0, 1 | 0: remove the PEC, the SMBus timers, the ARA, ARP and the SMBALERT# pin. The remaining behavior is in section 1.4.1 |
| `ARP_EN` | 1 | 0, 1 | 0: remove the ARP block. Can be 1 only when `SMBUS_EN = 1` |
| `ASYNC_CLK` | 1 | 0, 1 | 1: the I2C part runs on `I2C_CLK`, independent of `PCLK` (section 2.19). 0: the whole IP runs on `PCLK`, with no clock-boundary delay |
| `DMA_CH` | 2 | 0, 1, 2 | Number of DMA channels (section 2.30). 0 removes the DMA logic |
| `SYNC_STAGES` | 2 | 2, 3 | Number of flops in each synchronizer. A value of 3 increases LAT (section 2.6) and every synchronizer delay by one cycle |
| `CG_MODE` | 1 | 0, 1, 2 | Level of explicit clock gating; 0: the synthesis tool infers both levels (section 2.32) |
| `SAFETY_LVL` | 0 | 0, 1, 2 | Level of the functional safety mechanisms (section 2.34). Flop count relative to level 0: about × 1.36 at level 1 and × 2.4 at level 2 |

The choice of `FIFO_DEPTH` and `TFIFO_DEPTH` trades area against CPU load. A deeper FIFO lets the CPU (or DMAC) service the IP less often and tolerate a longer interrupt latency, at the cost of more flops. For typical transfers of a few bytes, a depth of 8 or 16 is sufficient. Section 2.17.5 gives the minimum depth for a bus speed and an interrupt latency.

A parameter value outside its legal range causes an error at elaboration.

The following functions are always present, whatever the parameters: 10-bit addressing, the four address slots with masks, multi-byte commands (`CNT`), the Quick Command, per-byte ACK, target arbitration and wake-up. Software reads the selected configuration in the `PARAM` register. Hs-mode, the Device ID and UFm are always present too; `PARAM.HS_SUP`, `DEVID_SUP` and `UFM_SUP` are constant 1.

### 1.4.1 Behavior when a block is absent

The offsets of an absent block remain valid: reads return 0, writes are ignored, and there is no `PSLVERR`. A common driver can therefore run on every configuration; it checks `PARAM` before it uses a function.

**`SMBUS_EN = 0`**

| Item | Behavior |
|---|---|
| `SMB_CTRL`, `SMB_ALERT`, `SMB_APIN`, `SMB_TLOW`, `PEC_STAT`, `ARP_CTRL`, `ARP_STAT`, `UDID0`–`UDID3` | Read as 0, writes ignored |
| `RECOV` | All fields are present and effective. `TOUT_STOP` applies only to `SCL_TOUT`, because `TEXT_TOUT` and `CEXT_TOUT` do not exist. `SDA_TOUT_EN` and `BFT` work |
| `CTRL.SMBRST`, `STATUS.SMBRST_ACTIVE` | Operate normally: this is a form of bus clear and does not need the SMBus block |
| `CMD.CNT`, `CMD.QUICK`, `CXFER` | Operate normally |
| `CMD.PEC = 1` or `CMD.BLK = 1` | Command error E9: `CSTAT.CMD_ERR`, abort as in section 2.8.11 |
| `TTXDATA.PEC` | Ignored: the target sends `DATA`, and the byte is **not** treated as the last byte |
| `TCFG.ACKCTL`, `ACKCNT`, `TACK` | Operate normally; `TACK.PEC` is ignored |
| `CRXDATA.PEC`, `TRXDATA.PEC` | Always 0 |
| `INTR_STAT` bits 24 and 26–29 | Always 0; `INTR_TEST` has no effect on these bits. `INTR_EN` still stores and returns all 32 bits. The event clear mask is `0xC2FF_FCFC` |
| `CSTAT` bits 7–10 (`PEC_ERR`, `BLK_ERR`, `TEXT_TOUT`, `CEXT_TOUT`) | Always 0. `QUICK_ERR`, `BC_FAIL` and `BUS_TOUT` remain |
| Target at `0x0C`, `0x61` | Ordinary 7-bit addresses; they match only if a slot is programmed with them |
| `smbalert_i`, `smbalert_oe_o`; `WAKE_CTRL.ALERT`, `WAKE_STAT.ALERT` | The input is ignored, the output is always 0; `WAKE_STAT.ALERT` is always 0 |
| `PARAM` | `SMBUS_SUP = ARP_SUP = 0` |

| Other parameter | Behavior |
|---|---|
| `ARP_EN = 0` | `ARP_CTRL`, `ARP_STAT` and `UDID0`–`UDID3` read as 0; `INTR_STAT.ARP` is always 0. The other SMBus functions do not change |
| `DMA_CH = 0` | The registers of both channels read as 0; `PARAM.DMA_SUP` = `DMA_END_SUP` = 0; `INTR_STAT.DMA_DONE` is always 0; all DMA outputs are 0 and the inputs are ignored |
| `DMA_CH = 1` | `DMA1_CTRL`, `DMA1_BLK` and `DMA1_STAT` read as 0; the `dma1_*` outputs are 0 and the inputs are ignored |
| `ASYNC_CLK = 0` | `CLKMON` reads as 0; `INTR_STAT.CLK_LOST` is always 0; `STATUS.CFG_BUSY` and `CTRL.SWRST` always read as 0; `I2C_CLK` and `I2C_RSTn` are not used |
| `SAFETY_LVL = 0` | The `SF_*` registers read as 0; `PARAM.SAFETY_LVL = 0`; the check inputs are ignored; all outputs of A.2 (`*CHK`) and A.7 (`sf_*`, `irq_chk_o`, `dma*_chk_o`) are 0 |

<a id="s1-5"></a>

## 1.5 Unsupported features

| Feature | IP behavior |
|---|---|
| Switching between UFm and another mode while the IP is enabled; both roles at once in UFm | Not implemented. `UFMCFG` is locked while `CTRL.EN = 1`. When `CTRL_EN = 1`, the target role is off (section 2.36) |
| Hardware general call (second byte with B = 1) | No dedicated hardware handling. When `TCFG.GC_EN = 1`, the second byte is ACKed and written to TRX as ordinary data for software to process |
| CBUS | The target NACKs address `0000_001x` |
| Hs ↔ F/S bridge (SDAH/SCLH separated from SDA/SCL) | Not implemented; the IP has a single SCL/SDA pin pair |
| AVSBus (PMBus Part III) | Not implemented; it is a three-wire bus different from I2C |
| Automatic ARP controller and Host Notify controller | Done by software with ordinary commands |
| Low-power handshake with the clock controller (Q-Channel, P-Channel) | Not implemented. Software decides when a clock is stopped (section 2.16) |
| ASIL claim | None. The safety mechanisms (section 2.34) are optional, and the metrics in Appendix E are estimates |
| Continued transfers after a fault inside the IP is detected (fail-operational) | Not implemented. The IP releases the bus and reports the fault (section 2.34.7); a system that must keep operating needs a redundant path |
| DMA service for more than two FIFOs at the same time | Not implemented; the other FIFOs are serviced by the CPU |

<a id="s1-6"></a>

## 1.6 Product identification

Software identifies the IP with two read-only registers:

- `VERSION` (`0x0FC`) = `0x0003_0600`: `[31:16]` major, `[15:8]` minor, `[7:0]` patch. The major field changes when the register layout is no longer compatible; the minor field is incremented at every update of the specification; the patch field is reserved for a correction between two updates of the specification. Older drivers keep working as long as the major field does not change. A driver should check the major field to make sure that the register layout matches this document. A driver that uses `STATUS.CTRL_WAIT`, or uses `CTRL.CMD_FLUSH` to drop a START command that waits for the bus, needs a minor field ≥ 2.
- `PARAM` (`0x0F8`): FIFO depths and feature flags (Hs-mode, Device ID, UFm, DMA, DMA end handshake, SMBus, ARP, separate I2C clock, number of synchronizer stages, number of DMA channels, safety level). A driver uses `FIFO_DEPTH` to determine how many commands it can queue at a time.

<div style="page-break-after: always;"></div>

<a id="ch2"></a>

# Chapter 2 — Functional Description

This chapter describes the behavior of the IP from the outside in: the interfaces, clock and reset, operating modes, the APB interface and the input path from the I2C bus, followed by the main blocks (bus monitor, controller, target, FIFOs, interrupts and DMA). Each section first states what the block is for and then describes its operation in detail.

<a id="s2-1"></a>

## 2.1 Overview

<p align="center"><img src="figures/fig_block_diagram.svg" alt="Figure 2-1 Block diagram"></p>
<p align="center"><em>Figure 2-1 Block diagram</em></p>

In Figure 2-1, SoC-side signals are on the left and the I2C bus pins on the right. Arrows show the direction of the signals; the signal names are given at the pins of the IP. The bold path is the group of bus-state signals (`scl_f`, `sda_f`, edges, START/STOP, bus free, Hs-mode) that the input filters and the bus monitor send to the controller, the target and the register file.

The IP is organized in three layers:

- **SoC-side layer** (left column, `PCLK`): the register file (including the APB interface and the interrupt logic), the two DMA channels and the `status_*` flops. This layer communicates with the CPU, the DMAC and the SoC logic.
- **Boundary layer** (middle column): the four FIFOs, and the synchronizers that carry configuration, events and status between the two clocks. Software and the I2C hardware meet here: software writes into a FIFO and the engine reads from it, and vice versa.
- **I2C-side layer** (two right columns, `I2C_CLK`): the controller engine, the target engine, the bus monitor, the input filters, the PEC block, the SMBus block and the output stage. This layer operates directly on SCL and SDA with the timing required by the I2C specification.

| Block | Function |
|---|---|
| APB slave | Decodes addresses, performs register reads and writes, pushes and pops FIFO data, reports access errors on `PSLVERR`, keeps `PREADY` = 0 while a write waits for the clock boundary |
| Register file | Configuration, command and status registers (Chapter 3). Locks the timing registers while `CTRL.EN = 1` |
| Interrupt logic | `INTR_STAT`, `INTR_EN`, `INTR_TEST`; compares FIFO levels with thresholds; combines the sources into the four `irq_*` lines |
| FIFOs | Four queues: CMD and CRX of `FIFO_DEPTH` entries, TTX and TRX of `TFIFO_DEPTH` entries |
| DMA channel | `DMA_CH` identical channels, each connected to the FIFO selected by `DMA_CTRL.SEL` or `DMA1_CTRL.SEL`; handshake with the DMAC |
| Input filter | Synchronizes `scl_i`, `sda_i` and `smbalert_i` to `I2C_CLK`, removes spikes and detects edges |
| Bus monitor | Observes the bus: START/STOP detection, bus busy/free, Hs-mode, SCL timeout, bus error |
| Controller | Executes commands from the CMD FIFO: generates SCL, sends START/Sr/STOP, transmits and receives bytes, arbitration, Hs-mode, START byte, bus clear |
| Target | Address matching, ACK/NACK decision, TRX writes, transmission from TTX, clock stretching, arbitration while transmitting, general call, Device ID |
| PEC | CRC-8 shared by the controller and the target (section 2.22) |
| SMBus | Responds to the ARA and ARP, measures tLOW:TEXT and tLOW:CEXT (sections 2.26, 2.28, 2.29) |
| Wake | Detects wake-up events and drives `wakeup_o` (section 2.31); drives and monitors the SMBALERT# pin (section 2.35) |
| Clock crossing | Paths between `PCLK` and `I2C_CLK`; bounded wait and detection of a lost `I2C_CLK` (section 2.19) |
| Clock gating | Stops the clock of the parts that are idle (section 2.32) |
| Output stage | Combines the controller and target pull requests, applies the direct-control override, and drives the pins through flops |
| Status flops | Drive selected status bits to the `status_*` port for SoC logic |
| Safety | Only with `SAFETY_LVL` ≥ 1: checkers, fault collector, safe state, fault injection (section 2.34). Drawn separately in Figure 2-52 |

### Life of a byte

The following example shows how the blocks cooperate in a simple write: byte `0x10` to target `0x50`.

1. **Software issues commands.** The CPU writes `0x1A0` ("START, address `0x50`, write") and then `0x210` ("send byte `0x10`, then STOP") to `CMD`. The APB slave pushes both commands into the **CMD FIFO**. The two writes take four `PCLK` cycles in total, after which the CPU is free.
2. **The controller waits for a free bus.** The controller engine sees commands in the CMD FIFO and checks with the **bus monitor** whether the bus is free. When it is, the controller sends a START and shifts the 8 bits of `0xA0` onto SDA, one bit per SCL pulse that it generates.
3. **All line activity is filtered.** The controller does not observe `scl_i` and `sda_i` directly. Every change on the lines passes through the **input filter** (synchronization and spike removal) before the controller sees it. In the ninth pulse, the controller releases SDA and samples it: the target pulls SDA to 0, which is an ACK.
4. **Data byte and STOP.** The controller takes the next command, sends `0x10`, receives an ACK and sends a STOP because the command has its STOP flag set.
5. **Result reporting.** The bus monitor detects the STOP. The controller returns to idle and sets the `CMPL` event bit in `INTR_STAT`. If `INTR_EN.CMPL = 1`, the **interrupt logic** asserts `irq_o` and `irq_ctrl_o`.
6. **Software checks the result.** The ISR reads `INTR_STAT` and finds `CMPL`. It reads `CSTAT`, finds 0 (no error cause) and concludes that the transfer succeeded.

If no device responds at address `0x50` in step 3, SDA remains 1 in the ninth pulse (NACK). The controller discards the remaining commands, sends a STOP, sets `CSTAT.NACK_ADDR` and still sets `CMPL`. Software handles the completion in the same way; only `CSTAT` is non-zero.

<a id="s2-2"></a>

## 2.2 Interfaces

The following table summarizes the signal groups. Appendix A describes each signal in full.

| Group | Signals | Section |
|---|---|---|
| Clock, reset | `PCLK`, `PRESETn`; `I2C_CLK`, `I2C_RSTn` | 2.3, 2.19 |
| APB4 slave | `PSEL`, `PENABLE`, `PWRITE`, `PADDR[11:0]`, `PWDATA[31:0]`, `PSTRB[3:0]`, `PPROT[2:0]`, `PRDATA[31:0]`, `PREADY`, `PSLVERR` | 2.5 |
| I2C pads | `scl_i`, `scl_oe_o`, `sda_i`, `sda_oe_o`, `scl_cs_en_o`, `hs_mode_o`, `ufm_pp_en_o` | 2.2, 2.6, 2.8.9, 2.36 |
| SMBALERT# pin | `smbalert_i`, `smbalert_oe_o` | 2.35 |
| Interrupts | `irq_o`, `irq_ctrl_o`, `irq_tgt_o`, `irq_err_o` | 2.12 |
| DMA | `dma_req_o`, `dma_req_type_o[1:0]`, `dma_ack_i`, `dma_ack_type_i[1:0]`, `dma_end_req_i`, `dma_end_ack_o`; channel 1: `dma1_*` | 2.13, 2.30 |
| Status | `status_bus_busy_o`, `status_ctrl_active_o`, `status_ctrl_wait_o`, `status_ctrl_hold_o`, `status_tgt_active_o`, `status_tgt_hold_o`, `status_dma_sel_o[1:0]`, `status_dma1_sel_o[1:0]`, `status_intr_stat_o[31:0]` | 2.15 |
| Wake-up | `wakeup_o` | 2.31 |
| DFT | `dft_clk`, `dft_rst_n`, `dft_scan_en_i`, `dft_test_en_i` | 2.33 |
| Functional safety | `*CHK` of the APB, `irq_chk_o[4:0]`, `dma_chk_*`, `dma1_chk_*`, `sf_fault_p_o[1:0]`, `sf_fault_i_o[1:0]`, `sf_safe_o`, `sf_irq_o`, `sf_ce_o` | 2.34 |

### 2.2.1 Pad connection

The IP contains no I/O buffers. The SoC connects each I2C line to a bidirectional open-drain pad. The pad output data is tied to 0 and the IP controls only the *output enable*: asserting the output enable pulls the line to 0, and deasserting it releases the line.

<p align="center"><img src="figures/fig_pad_connection.svg" alt="Figure 2-2 Pad connection"></p>
<p align="center"><em>Figure 2-2 Pad connection</em></p>

Figure 2-2 shows the SCL pin of the IP connected to an open-drain pad: `scl_oe_o = 1` turns on the transistor that pulls SCL to 0, `scl_i` reads the actual line level, and the current source, if the pad provides one, is used only in Hs-mode. Behaviorally, the connection is equivalent to the following Verilog:

```verilog
assign SCL   = scl_oe_o ? 1'b0 : 1'bz;   // scl_oe_o = 1: pull SCL to 0
assign SDA   = sda_oe_o ? 1'b0 : 1'bz;   // sda_oe_o = 1: pull SDA to 0
assign scl_i = SCL;                       // actual line level
assign sda_i = SDA;
```

- `scl_cs_en_o` enables the current-source pull-up of SCL in Hs-mode, if the pad has one. A current source makes the SCL rising edge much faster than a resistor alone. `scl_oe_o` and `scl_cs_en_o` are never 1 at the same time. If the pad has no current source, leave this output unconnected.
- `hs_mode_o` is 1 while the bus is in Hs-mode. The SoC can use it to select the pad spike filter or slope mode.
- `ufm_pp_en_o` is 1 while the IP is the controller in Ultra Fast-mode: the pads must then drive the high level too (section 2.36.1). If UFm is not used, leave this output unconnected.
- SMBALERT# uses a third open-drain pad, connected like SDA with `smbalert_oe_o` and `smbalert_i` (section 2.35). If it is not used, tie `smbalert_i` to 1 and leave `smbalert_oe_o` unconnected.
- The pull-up resistor `Rp` is on the board. Its value depends on the bus speed and capacitance: a smaller resistor gives a faster rising edge at the cost of a higher current.

> **Note:** `scl_i` and `sda_i` must reflect the actual line levels, including while the IP itself pulls a line low. The IP relies on this to detect clock stretching, arbitration, and START/STOP conditions from other devices.

<a id="s2-3"></a>

## 2.3 Clock and reset

### 2.3.1 Clock

The IP has **two clock domains**, asynchronous to each other:

- `PCLK`: APB interface, registers, interrupts, DMA. Its frequency can change while the IP runs, and it can stop when the conditions of section 2.16 are met. Exception: while `SF_CTRL.CLK_EN = 1` (`SAFETY_LVL ≥ 1`), its frequency must be constant and it must not stop (section 2.34.5).
- `I2C_CLK`: everything related to SCL and SDA. It must be constant while `CTRL.EN = 1`.

Section 2.19 gives the reasons, the detailed partitioning and the paths between the domains. Every I2C bus interval is generated by **counting `I2C_CLK` cycles**, so the `I2C_CLK` frequency determines the timing resolution and the maximum achievable rate.

| Mode | Maximum f_SCL | Minimum f_I2C_CLK | Recommended f_I2C_CLK |
|---|---|---|---|
| Sm | 100 kHz | 4 MHz | ≥ 10 MHz |
| Fm | 400 kHz | 16 MHz | ≥ 25 MHz |
| Fm+ | 1 MHz | 40 MHz | ≥ 50 MHz |
| Hs, bus load 400 pF | 1.7 MHz | 50 MHz | ≥ 66 MHz |
| Hs, bus load ≤ 100 pF | 3.4 MHz | 100 MHz | exactly 100 MHz, or ≥ 117 MHz |
| UFm, controller role | 5 MHz | 10 MHz | 100 MHz to reach 5 MHz; a slower clock gives a lower f_SCL (section 2.36.4) |
| UFm, target role | 5 MHz | 50 MHz | ≥ 100 MHz |

**In Hs-mode the data hold time limits `I2C_CLK`, not the bit rate alone.** After the SCL falling edge the IP holds SDA for at least 6 cycles with `SYNC_STAGES = 2`. The specification limits this time to 70 ns for a bus load up to 100 pF and to 150 ns for 400 pF; between the two loads the limit is interpolated linearly.

- Load ≤ 100 pF: at 80 MHz, 6 cycles already take 75 ns, so 100 MHz is the minimum, also when the bus runs slower than 3.4 MHz.
- Just above 100 MHz the margin gets **smaller**, because the 10 ns filter then needs two cycles instead of one: at 105 MHz only 3.3 ns are left for the pads, against 10 ns at 100 MHz. Use exactly 100 MHz, or 117 MHz and above.
- Load 400 pF: the bus runs at up to 1.7 MHz and the wider limit allows a slower clock.
- With `SYNC_STAGES = 3` the minimum is 7 cycles. For ≤ 100 pF this needs at least 115 MHz; 134 MHz and above leaves the same 10 ns as above.

The calculation is in section 2.17.4.

The reset values of the timing registers are chosen for `I2C_CLK` = 100 MHz and Standard-mode.

**Choosing the `I2C_CLK` frequency.** A frequency higher than needed only increases power and counter width:

| `I2C_CLK` | Usable modes | `SPKLEN_FS` for 50 ns | Count for a 35 ms timeout |
|---|---|---|---|
| 10 MHz | Sm | 1 | 350 000 (19 bits) |
| 25 MHz | Sm, Fm | 2 | 875 000 (20 bits) |
| 50 MHz | Sm, Fm, Fm+ | 3 | 1 750 000 (21 bits) |
| 100 MHz | all | 5 | 3 500 000 (22 bits) |
| 200 MHz | all | 10 | 7 000 000 (23 bits) |

From 20 MHz upwards, one cycle is no longer than 50 ns, so the filter can be set close to the requirement of the standard; the 10 ns filter of Hs-mode needs 100 MHz. The minimum `PCLK` frequency is in section 2.19.1.

When the `PCLK` frequency changes (for example on an SoC voltage/frequency change), software does **not** have to do anything, unless `SF_CTRL.CLK_EN = 1`: then it clears `CLK_EN` before the change and sets it again when the frequency is back at the value for which `SF_CLKLIM` was calculated (section 2.34.5). When the `I2C_CLK` frequency changes, software must always clear `CTRL.EN`, then recompute and rewrite the timing registers (section 4.3).

The inputs asynchronous to the IP clocks are `scl_i`, `sda_i` and `smbalert_i` (from the pads). Each passes through a synchronizer of `SYNC_STAGES` flops inside the IP. All DMA signals must be synchronous to `PCLK`.

### 2.3.2 Hardware reset

`PRESETn` is an asynchronous active-low reset: it is asserted asynchronously, and its deassertion must be synchronous to `PCLK` (the reset synchronizer is at SoC level). `I2C_RSTn` behaves in the same way for `I2C_CLK`. Both resets must be asserted in every reset; their release order is free. Both clocks should run during reset.

| Signal / state | Value during and immediately after reset |
|---|---|
| `scl_oe_o`, `sda_oe_o`, `smbalert_oe_o` | 0 (lines released) |
| `scl_cs_en_o`, `hs_mode_o`, `ufm_pp_en_o` | 0 |
| `irq_*`, `dma_req_o`, `dma_req_type_o`, `dma_end_ack_o`, `dma1_*_o`, `status_*`, `wakeup_o` | 0 |
| `PREADY` | 1 |
| `PSLVERR` | 0 |
| Registers | Reset values in Table 3-1. `CTRL.EN = 0`, that is, the IP is disabled |

The IP releases both lines during reset, so an SoC in reset never hangs a shared I2C bus.

### 2.3.3 Soft reset

Writing `CTRL.SWRST = 1` resets both clock domains, the I2C side first (section 2.19.4). `SWRST` reads as 1 until the reset is complete, after a few cycles of each clock; software waits until the bit reads as 0. With `ASYNC_CLK = 0`, the soft reset completes in one cycle. Unlike the hardware reset, the soft reset **retains the configuration**, so software can re-enable the IP immediately without reprogramming it:

| Reset | Retained |
|---|---|
| Controller, target and bus monitor FSMs | `CTRL.HS_EN`, `CTRL.STARTBYTE_EN`: not reset, but they **take the value carried by the `SWRST` write itself** |
| All four FIFOs (emptied); the CMD FIFO lock (`STATUS.CMD_LOCKED`) | `INTR_EN`, `FIFO_CTRL` |
| All event bits of `INTR_STAT`; `CSTAT`; `TSTAT`; `ARP_STAT[12:8]`, `ARP_STAT.AR`; `PEC_STAT`; `CXFER`; `TXFER`; the hold state of `TACK` (`HOLD` returns to 0) | `TADDR`, `TADDR2`, `TMASK`, `TADDR10`, `TCFG`, `HSCFG`, `DEVID`, `UDID0`–`UDID3` |
| `CTRL.EN`, `CTRL.CTRL_EN`, `CTRL.TGT_EN`, `CTRL.ABORT`, `CTRL.BUSCLR`, `CTRL.SMBRST`; `SMB_ALERT.REQ`; `SMB_APIN.ALERT`; `WAKE_STAT` | All timing registers, `FILTER`, `TIMEOUT`, `BUSIDLE`, `SMB_CTRL`, `SMB_TLOW`, `RECOV`, `ARP_CTRL`, `UFMCFG`, `SMB_APIN.IE` |
| `EN` of both DMA channels; `DONE`, `DENY`, `END` | `BUSMON[10:8]` (override); `WAKE_CTRL`; `CLKGATE`; `CLKMON` |
| SCL and SDA released | `SEL`, `PFC`, `END_EN` and `BLK` of both DMA channels |

Bits [4:3] and bit 31 of `CTRL` are in the same register. A 32-bit write of `CTRL = 0x8000_0000` clears `HS_EN` and `STARTBYTE_EN`. To keep the two bits, write `0x8000_0000 | (cfg & 0x18)`, as the example function in section 4.18.1 does, or assert only `PSTRB[3]`.

The soft reset does not affect the input filters, because they must always follow the real level of the two lines. If they were forced to 1 while the bus is low, the IP would see an edge that does not exist.

> **Note:** A soft reset does **not** affect a DMA handshake in progress. A DMA request already issued still waits for the DMAC response. Before a soft reset, software must stop the DMAC channel and withdraw any pending request (section 4.18).

<a id="s2-4"></a>

## 2.4 Operating modes

Three `CTRL` bits select the operating mode:

| `EN` | `CTRL_EN` | `TGT_EN` | Mode | Description |
|---|---|---|---|---|
| 0 | x | x | Disabled | All FSMs in reset, SCL/SDA released, bus monitor stopped. Registers remain accessible; FIFO contents are retained |
| 1 | 0 | 0 | Monitor only | The bus monitor observes the bus and can report `BUS_ERR`, `SCL_TOUT`, `SDA_TOUT` and `HS_DET` |
| 1 | 1 | 0 | Controller | The IP only initiates transactions |
| 1 | 0 | 1 | Target | The IP only responds when addressed |
| 1 | 1 | 1 | Controller + target | While it does not own the bus, the IP responds as a target |

There is no speed-select bit for Sm, Fm or Fm+. The speed is determined entirely by the F/S timing registers (`TIM_*`) and `FILTER.SPKLEN_FS`. The Hs timing set (`HS_TIM_*`, `FILTER.SPKLEN_HS`) is used **automatically** while the bus is in Hs-mode. Ultra Fast-mode uses the F/S timing set and is selected with `UFMCFG.UFM_EN` while the IP is disabled; in this mode the IP has only one role at a time (section 2.36).

When `CTRL.EN` changes from 0 to 1, the IP does not know the bus state; another controller may be in the middle of a transaction. The IP therefore treats the bus as **busy** until it detects a STOP, or until SCL = SDA = 1 for `BUSIDLE.IDLE_VAL` consecutive cycles (section 2.7.3). This prevents the IP from inserting a START into another controller's transaction immediately after it is enabled.

<a id="s2-5"></a>

## 2.5 APB interface

### 2.5.1 Access timing

- Every access completes in two cycles, SETUP and ACCESS (Figure D-5), except when a write waits as described below.
- **A read never waits**, for any register and in any state.
- A write can wait for the previous write to cross the clock boundary (section 2.19.2). The wait is bounded; beyond the limit, the write ends with `PSLVERR = 1` (section 2.19.5).
- A write takes effect at the `PCLK` edge that ends the ACCESS phase (`PSEL & PENABLE & PWRITE & PREADY`), exactly once regardless of the number of wait states.
- For a read, `PRDATA` is valid when `PREADY = 1`. A FIFO pop (read of `CRXDATA` or `TRXDATA`) occurs at the edge that ends the ACCESS phase, so one read removes exactly one entry.
- `PADDR[1:0]` is ignored: every access is treated as word-aligned. `PPROT` is not used: every protection level is accepted.

### 2.5.2 Byte strobes `PSTRB`

| Register type | Effect of `PSTRB` |
|---|---|
| RW | Only bytes with strobe = 1 are updated |
| `CMD`, `TTXDATA` (FIFO push) | Pushed when `PSTRB ≠ 0`; bytes with strobe = 0 are taken as 0 |
| W1C, W1SC | Bytes with strobe = 0 have no effect |
| `DMA_CTRL`, `DMA_BLK`, `DMA1_CTRL`, `DMA1_BLK` | Effective only when `PSTRB[0] = 1` |
| `CTRL` | Each group of bits needs its own byte lane: `[4:0]` needs `PSTRB[0]`; `[11:8]` (FIFO flush) needs `PSTRB[1]`; `[18:16]` (`ABORT`, `BUSCLR`, `SMBRST`) needs `PSTRB[2]`; `SWRST` needs `PSTRB[3]` |
| `TACK` | The write is accepted only when `PSTRB[0] = 1` and the target holds a byte (`TACK.HOLD = 1`) when the write is applied (section 2.23); see the table below |

**Writing `TACK` with partial strobes.** `TACK` is a command, not a register that stores a value, so a byte without a strobe is taken as 0 and does not keep an old value:

| `PSTRB` | Result |
|---|---|
| `[0] = 1`, `[1] = 1` | Complete command: `NACK`, `PEC`, `LAST`, `CNT` |
| `[0] = 1`, `[1] = 0` | The command takes effect with `CNT = 0`: ACK (or NACK) the byte being held, then hold again at the next byte; or the next byte is the PEC, or is NACKed, depending on `PEC` and `LAST` |
| `[0] = 0` | The whole write is ignored, including `CNT`. SCL stays held, `HOLD` stays 1, and no error is reported |

Reserved bits read as 0 and writes to them are ignored. Software should always write 0 to reserved bits for compatibility with future revisions.

### 2.5.3 Error response `PSLVERR`

| Condition | Behavior |
|---|---|
| Access to an address outside the register map | `PSLVERR = 1`; write ignored; read returns 0 |
| Write to `CMD` while the CMD FIFO is full | `PSLVERR = 1`; command discarded; `INTR_STAT.FIFO_ERR` set |
| Write to `TTXDATA` while the TTX FIFO is full | `PSLVERR = 1`; data discarded; `FIFO_ERR` set |
| Read of `CRXDATA` while the CRX FIFO is empty | `PSLVERR = 1`; `PRDATA = 0`; `FIFO_ERR` set |
| Read of `TRXDATA` while the TRX FIFO is empty | `PSLVERR = 1`; `PRDATA = 0`; `FIFO_ERR` set |
| Read of `CRXDATA` or `TRXDATA` just after a flush of that FIFO, while it is draining (at most as many `PCLK` cycles as the FIFO is deep) | As for an empty FIFO: `PSLVERR = 1`, `PRDATA = 0`, `FIFO_ERR` set |
| Read of `CRXDATA` or `TRXDATA` while `CTRL.SWRST` reads as 1 | As for an empty FIFO. The same reset can clear `FIFO_ERR` |
| Write to `CMD` while `STATUS.CMD_LOCKED = 1` (section 2.8.11) | No error; the command is accepted and discarded. A fast burst of writes can still meet a full FIFO |
| Write to a register that needs the `I2C_CLK` side while `I2C_CLK` is not running (section 2.19.5) | `PSLVERR = 1`; write ignored; `CLKMON.LOST = 1` |
| Write to an RO register, read of a WO register | No error; write ignored; read returns 0 |
| Write to a register locked by `CTRL.EN` while `CTRL.EN = 1` (section 3.1.4) | No error; write ignored |
| Write to `TACK` while the target holds no byte (section 2.23) | No error; write ignored |
| Access to a register of an absent block (section 1.4.1) | No error; write ignored; read returns 0 |
| `SAFETY_LVL` ≥ 1: access with wrong parity while `SF_CTRL.APBCHK_EN = 1` (section 2.34.3) | `PSLVERR = 1`; write ignored; read returns 0 and removes no FIFO entry; `SF_FSTAT.APB_PE = 1` |
| `SAFETY_LVL` ≥ 1: write to a register locked by `SF_KEY` (section 2.34.8) | `PSLVERR = 1`; write ignored; `SF_FSTAT.LOCK_ERR = 1` |
| `SAFETY_LVL` ≥ 1: read of `CRXDATA` or `TRXDATA` that finds an uncorrectable entry (section 2.34.2) | `PSLVERR = 1`; `PRDATA = 0`; the entry is removed; `SF_FSTAT.FIFO_UE = 1` |

`PSLVERR` is meaningful only when `PREADY = 1`. Many bus fabrics do not forward APB errors to the CPU; software can still detect FIFO access errors through `INTR_STAT.FIFO_ERR`.

<a id="s2-6"></a>

## 2.6 Input conditioning

### 2.6.1 Purpose

`scl_i` and `sda_i` come directly from the pads and have two problems:

- **They are asynchronous to the IP clock.** A line can change exactly when a flop samples it. The flop can then remain in an intermediate state for a short time (*metastability*) and propagate a wrong value into the downstream logic.
- **They are noisy.** The I2C bus runs over long board traces and often carries very short noise pulses. The I2C specification requires devices to ignore spikes shorter than 50 ns (10 ns in Hs-mode).

Each signal therefore passes through three stages before any other block uses it.

1. **Synchronization.** `SYNC_STAGES` flops in series bring the signal into the `I2C_CLK` domain. Each further flop gives the previous one a full cycle to resolve, so the output is always a clean 0 or 1.
2. **Glitch filter.** A level change is accepted only if the new level stays stable for more than `SPKLEN` cycles. If the line returns to the old level earlier, the count is canceled. Changing `SPKLEN` during a count does no harm: the new value applies from the next count.
3. **Edge detection.** Each change of the filtered level produces exactly one pulse of one cycle, so that the downstream blocks respond exactly once to each edge.

### 2.6.2 Operation

<p align="center"><img src="figures/fig_input_filter.svg" alt="Figure 2-3 Synchronization and spike filtering"></p>
<p align="center"><em>Figure 2-3 Synchronization and spike filtering</em></p>

Figure 2-3 shows an example with `SPKLEN = 2`. A one-cycle spike on the pad moves the counter of the filter down by one step; it then reloads, and the spike does not pass the filter. The genuine falling edge appears on `scl_f` after LAT = 5 cycles.

- `SPKLEN = FILTER.SPKLEN_FS` while the bus is in F/S-mode and `FILTER.SPKLEN_HS` while it is in Hs-mode.
- Pulses of ≤ `SPKLEN` cycles are removed completely.
- The latency from the pad to `scl_f`/`sda_f` is **LAT = SPKLEN + SYNC_STAGES + 1** `I2C_CLK` cycles. With `SYNC_STAGES = 2` (default), LAT = `SPKLEN` + 3. Software reads the number of stages in `PARAM.SYNC3`.
- LAT is the maximum. An edge at the pad arrives at any time within a clock cycle, so the actual latency lies between LAT − 1 and LAT cycles (section 2.17.4).
- Program `SPKLEN_FS = ceil(50 ns / T)` and `SPKLEN_HS = ceil(10 ns / T)` to filter the spike widths required by the I2C specification. In Ultra Fast-mode, `SPKLEN_FS = ceil(10 ns / T)` (section 2.36.4).
- `smbalert_i` passes through the same kind of synchronizer and filter, always with `SPKLEN_FS` (section 2.35).
- SCL and SDA use the same `SPKLEN`, so the timing relationship between the two lines (for example, whether SDA changes before or after an SCL edge) is preserved.

All downstream blocks (bus monitor, controller, target) use only `scl_f`, `sda_f` and the filtered edges. While `CTRL.EN = 0`, the filter keeps running with `SPKLEN_FS`, so `BUSMON.SCL_F` / `SDA_F` always reflect the actual bus levels.

> **Note:** LAT has a direct effect on bus timing. Every controller timer starts from the edge that the IP *observes* on `scl_f`, which is LAT cycles later than the line. LAT therefore appears in every timing formula in sections 2.8.3 and 4.3.

<a id="s2-7"></a>

## 2.7 Bus monitor

The bus monitor is the observer of the IP. It never drives the lines; it watches `scl_f` and `sda_f` and derives the information that both the controller and the target need: when a transaction begins and ends, whether the bus is busy or free, which speed mode is active, and whether anything abnormal occurs. The bus monitor operates while `CTRL.EN = 1`, independently of the controller and target roles.

### 2.7.1 START and STOP detection

- **START (S or Sr):** a falling edge on `sda_f` while `scl_f = 1` is stable.
- **STOP (P):** a rising edge on `sda_f` while `scl_f = 1` is stable.

If SCL has just risen in the same cycle, the condition is not counted, because SDA then changes at the boundary of the SCL high phase rather than within it. The bus monitor recognizes START and STOP conditions sent by the IP itself as well as by other devices.

### 2.7.2 Bit counting and bus error

The bus monitor counts the bit position within a byte (`bit_cnt`, 0 to 9). The count increments on every SCL rising edge. It clears at START and STOP, at the falling edge of the ninth pulse, and when the bus is considered free without a STOP (section 2.7.3).

A START or STOP is legal only while the bus is free, or in the SCL high phase of the **first pulse** of a byte (`bit_cnt` = 0 or 1). In every other position, SDA carries a data bit and must not change while SCL is high. A START or STOP in the middle of a byte (`bit_cnt` from 2 to 9) is therefore a **bus error**. The bus monitor sets `INTR_STAT.BUS_ERR`, and the controller and target respond as described in sections 2.8.11 and 2.9.9. A bus error is reported only while the IP knows the byte boundaries: it has seen a START since it was enabled, and the bus has not become free since then. It is not reported during a bus clear. Bus errors are usually caused by noise beyond the capability of the filter, or by a device on the bus being reset in the middle of a transaction.

### 2.7.3 Bus busy, bus free and tBUF

The controller may send a START only while the bus is free. The bus monitor tracks the bus state as follows:

| Event | `STATUS.BUS_BUSY` |
|---|---|
| `CTRL.EN` changes from 0 to 1 | 1 (bus state unknown) |
| START detected | 1 |
| SCL low while the bus is free, without a START | 1 |
| STOP detected | 0; tBUF count starts |
| SCL = SDA = 1 for `BUSIDLE.IDLE_VAL` consecutive cycles while the bus is busy | 0; tBUF considered elapsed. The bus returns to F/S-mode |

The I2C specification also requires a minimum bus free time, tBUF, between a STOP and the next START, so that every device recognizes the free bus. The IP controller therefore sends a START only when the bus is **fully free**: `BUS_BUSY = 0` **and** at least `TIM_STO.TBUF` cycles have elapsed since the STOP. tBUF always uses the F/S timing, because the bus returns to F/S-mode after a STOP. After a STOP, `TBUF` alone sets the wait, even when `IDLE_VAL` is smaller than `TBUF`. In addition, SCL and SDA must both be high at the moment of the START: a line that is stuck low, an SMBus reset by another host, or an SDA line still low after a bus clear makes the START command wait.

<p align="center"><img src="figures/fig_bus_busy.svg" alt="Figure 2-4 Bus busy and tBUF"></p>
<p align="center"><em>Figure 2-4 Bus busy and tBUF</em></p>

As Figure 2-4 shows, `BUS_BUSY` returns to 0 immediately after the STOP, but the IP controller considers the bus free only after `TIM_STO.TBUF` cycles. The next START makes the bus busy again.

The "SCL = SDA = 1 continuously" condition covers the cases without a STOP: the IP has just been enabled, or a controller disappeared in the middle of a transaction. `BUSIDLE.IDLE_VAL` must exceed the longest SCL high time that can occur on the bus (for any controller), plus a margin. If it is too small, the IP can mistake a normal SCL high phase of another controller for a free bus and insert a START. The reset value is 55 µs at 100 MHz: SMBus limits the SCL high time to 50 µs, and 5 µs are added as the margin.

When the bus becomes free in this way while the IP target is still being addressed, the controller has left the transaction without a STOP. The target ends the frame at that moment (section 2.9.9).

**Waiting for a free bus.** By default a START command waits for a free bus without a time limit. `RECOV.BFT` sets a limit; when it expires, the controller gives up and reports it (section 2.8.5).

### 2.7.4 Hs-mode detection

Hs-mode always begins with a controller code sent at F/S speed. After every START while the bus is in F/S-mode, the bus monitor reads the first byte. If the byte has the form `0000_1xxx` (Hs controller code) and the ninth bit is a NACK, then at the falling edge of the ninth pulse the changes below take place. When the IP itself is the controller that sent the code, they take place whatever the level of the ninth bit, so the controller and the bus monitor always use the same timing set (section 2.8.9).


- the bus enters Hs-mode: `STATUS.HS_ACTIVE = 1`, `hs_mode_o = 1`;
- the counters use `HS_TIM_*` and the filter uses `FILTER.SPKLEN_HS` instead of the F/S set;
- the event `INTR_STAT.HS_DET` is set.

When `UFMCFG.UFM_EN = 1`, this byte does not switch the bus to Hs-mode, because in UFm the ninth bit is always 1 and does not mean a NACK.

The bus returns to F/S-mode when a STOP is detected, when it is considered free without a STOP (section 2.7.3), or when `CTRL.EN = 0`. Because of the second condition, an Hs controller that disappears does not leave Hs timing behind for the next transfer. The mechanism applies both to Hs-mode initiated by the IP and to Hs-mode initiated by another controller, so the IP target switches speed without software involvement.

### 2.7.5 SCL timeout

If a device holds SCL low indefinitely (because of a hardware or software fault), every transaction on the bus is frozen. The SCL timeout detects this situation.

While `TIMEOUT.TOUT_EN = 1`, the bus monitor counts consecutive cycles with `scl_f = 0`. After `TIMEOUT.TOUT_VAL` cycles it sets `INTR_STAT.SCL_TOUT`. The event occurs only once per continuous SCL-low interval, except with `RECOV.TOUT_STOP = 1`, where it occurs a second time if SCL stays low for another `TOUT_VAL` (section 2.26.2). `TIMEOUT` can be written while the IP runs; a new `TOUT_VAL` takes effect from the next falling edge of SCL.

The bus monitor reports `SCL_TOUT`, `SDA_TOUT` and `BUS_ERR` for the bus as a whole, also when neither role of the IP takes part. A controller that is only waiting for a free bus is not affected: its commands stay in the CMD FIFO, `CSTAT` does not change, and it sends its START when the bus is free.

On an SCL timeout, a controller that owns the bus aborts the transfer without a STOP (section 2.8.11; `RECOV.TOUT_STOP = 1` changes this behavior, see section 2.26) and the target returns to idle and releases the lines (section 2.9.9). The timeout applies regardless of which device holds SCL, including the IP itself while it waits for software to service a FIFO. `TOUT_VAL` must therefore exceed the longest FIFO service latency of the software. Values of 25 to 35 ms are typical.

<a id="s2-8"></a>

## 2.8 Controller

The controller engine converts the **byte-level commands** that software writes to the CMD FIFO into **bit-level signaling** on SCL and SDA, with the timing set by the timing registers. It also handles, without software intervention, every situation that software could not react to in time: clock stretching by the target, competing controllers, an unresponsive target and bus errors.

### 2.8.1 Command model

Software controls the controller with **commands**. In its basic form, each command corresponds to **exactly one byte** on the bus, together with what happens before the byte (START or Repeated START) and after it (STOP). Commands are written to the `CMD` register and queued in the CMD FIFO:

| Bits | Name | Meaning |
|---|---|---|
| [7:0] | `DATA` | Byte to transmit. With `START = 1`: `DATA = {address[6:0], R/W}`. Ignored when `READ = 1` |
| [8] | `START` | Send a START (if the controller does not own the bus) or a Repeated START (if it does) **before** this byte. The byte is an address byte |
| [9] | `STOP` | Send a STOP **after** this byte (after the ACK/NACK bit) |
| [10] | `READ` | Receive a byte from the target instead of transmitting. Legal only with `START = 0` |
| [11] | `NACK` | Only with `READ = 1`: respond with NACK to the received byte (last byte of a read). With `READ = 1` and `STOP = 1`, a NACK is always sent regardless of this bit |
| [12] | `NAKOK` | For a transmitted byte: on a NACK, do **not** abort the transfer but continue with the next command |
| [16:13] | `QUICK`, `BLK`, `CNT`, `PEC` | Extended commands: multi-byte, block, PEC, Quick Command (section 2.21). 0 for a basic command |

Because each command is one byte, software needs no knowledge of individual bits or clock pulses. To perform the transaction "write register index `0x10` to target `0x50`, then read two bytes", software writes the five commands shown in Figure 2-5.

<p align="center"><img src="figures/fig_cmd_to_bus.svg" alt="Figure 2-5 Commands and bus bytes"></p>
<p align="center"><em>Figure 2-5 Commands and bus bytes</em></p>

The two received bytes are written to the CRX FIFO; the last one has `LAST = 1`. Common command values (7-bit address `a`, byte `d`) are:

| Command | Value |
|---|---|
| START + address, write | `0x100 + (a << 1)` |
| START + address, read | `0x101 + (a << 1)` |
| Transmit byte | `d` |
| Transmit byte, then STOP | `0x200 + d` |
| Read one byte, respond with ACK | `0x400` |
| Read last byte, NACK, then STOP | `0xE00` |
| Read last byte, NACK (the next command is a Repeated START) | `0xC00` |

The second `START` command in Figure 2-5 executes while the controller owns the bus, so it automatically becomes a Repeated START. No separate command is needed for an Sr.

### 2.8.2 Command fetch, command stall and CRX full

The controller fetches the next command when it needs it: in the SCL low phase immediately after the ACK bit of the previous byte. Software can therefore queue commands progressively while a transfer is in progress instead of queuing them all in advance.

- **CMD FIFO empty in the middle of a transaction** (the previous command had no `STOP`). The controller **holds SCL = 0** and waits (`STATUS.CTRL_HOLD = 1`), and sets the event `INTR_STAT.CMD_STALL`. This is clock stretching by the controller itself. It is safe with every target and only slows the transfer down. When software writes further commands, the controller changes SDA and then counts the rest of `SCL_LOW` (Figure 2-6, section 2.8.3).
- **CRX FIFO full before a byte is read** (`READ = 1`). The controller holds SCL = 0 before the first pulse of the byte until software reads from CRX. CRX therefore **never overflows** and no byte is lost.

<p align="center"><img src="figures/fig_cmd_stall.svg" alt="Figure 2-6 Command stall and resume"></p>
<p align="center"><em>Figure 2-6 Command stall and resume</em></p>

In Figure 2-6, the CMD FIFO is empty at the end of the ninth pulse. The controller keeps SCL low, and `CMD_STALL` is set once. After software has written the next command, the controller drives bit 7 onto SDA, counts the rest of `SCL_LOW` and then releases SCL. The controller does not use `TSU_DAT`: this field is only for the target (section 2.9). `CMD_STALL` stays set until software clears it.

> **Note:** While the controller holds SCL waiting for software, the SCL timeout counter (section 2.7.5) keeps running. If software does not supply commands or read CRX within `TIMEOUT.TOUT_VAL` cycles, the transfer is aborted with `SCL_TOUT`.

### 2.8.3 SCL generation and bit timing

The controller generates each bit in three phases. In the following, `L = SCL_LOW`, `H = SCL_HIGH` and `HD = THD_DAT`, taken from `TIM_*`, or from `HS_TIM_*` while the bus is in Hs-mode.

| Phase | Operation |
|---|---|
| LOW | The controller pulls SCL = 0. The counter starts when the SCL falling edge is observed on `scl_f`. When the count reaches `HD`, the controller drives the next bit onto SDA, or releases SDA for a received bit. When the count reaches `L` and there is no need to wait for a command or a FIFO, the controller releases SCL |
| WAIT_HIGH | The controller has released SCL, but the line can still be low because a target is stretching or another controller is pulling it. The controller waits |
| HIGH | Starts when the SCL rising edge is observed. The controller samples SDA (for a received bit) and checks arbitration. When the count reaches `H`, the controller pulls SCL low and starts the LOW phase of the next bit |

<p align="center"><img src="figures/fig_scl_bit_timing.svg" alt="Figure 2-7 Controller bit timing"></p>
<p align="center"><em>Figure 2-7 Controller bit timing</em></p>

Figure 2-7 shows an example with LAT = 3. The controller counts `SCL_LOW` and `SCL_HIGH` from the edge that the IP **observes** on `scl_f`, which is LAT cycles after the line edge. Each actual phase on the bus is therefore about LAT cycles longer than the register value.

The actual bus timing, ignoring threshold-voltage effects, is:

- tLOW ≈ (`SCL_LOW` + LAT) · T + t_r
- tHIGH ≈ (`SCL_HIGH` + LAT) · T + t_f
- SCL period ≈ (`SCL_LOW` + `SCL_HIGH` + 2·LAT) · T + t_r + t_f
- Data hold time driven by the IP: tHD;DAT ≈ (LAT + `THD_DAT` + 1) · T
- Data setup time: tSU;DAT ≈ (`SCL_LOW` − `THD_DAT` − 1) · T − t_r

where t_r and t_f are the rise and fall times of the line, which depend on `Rp` and the bus capacitance.

Programming constraints: `SCL_LOW ≥ THD_DAT + 2` and `SCL_HIGH ≥ 2`.

**Meaning of the value 0:**

| Field | A value of 0 means |
|---|---|
| `TIM_SCL.SCL_HIGH`, `HS_TIM_SCL.SCL_HIGH` | used as 2; so is a value of 1 |
| All other fields of `TIM_*` and `HS_TIM_*`; `BUSIDLE.IDLE_VAL`; `TIMEOUT.TOUT_VAL`; `CLKMON.LIM` | used as 1 |
| `SMB_TLOW.TEXT`, `SMB_TLOW.CEXT`, `RECOV.RSTLOW` | used as 1, that is 256 cycles |
| `FILTER.SPKLEN_FS`, `SPKLEN_HS` | the filter is off: LAT = `SYNC_STAGES` + 1. Figure 2-7 uses this setting |
| `SMB_CTRL.BLK_MAX` | only an empty block is accepted; every byte count above 0 is refused |

> **Note:** If `SCL_LOW < THD_DAT + 2`, the hardware uses `THD_DAT + 2` instead: SCL is released one cycle after SDA has changed. The LOW phase is then longer than programmed and the data setup time can be too short, but the bus keeps running. Software should still check the constraint before it enables the IP.

Because the counters always start from the observed edge, the controller automatically adapts to clock stretching and clock synchronization. A bit is never shorter than the programmed value, however slowly the line rises and whichever device holds SCL.

### 2.8.4 Clock stretching and clock synchronization

When a target holds SCL low for longer than `SCL_LOW`, the controller has released SCL but the line has not risen. The controller stays in WAIT_HIGH until SCL actually rises and only then starts counting `SCL_HIGH`. The high phase of that bit therefore keeps its full length and the target samples the data safely (Figure 2-8).

<p align="center"><img src="figures/fig_ctrl_clock_stretch.svg" alt="Figure 2-8 Clock stretching by the target"></p>
<p align="center"><em>Figure 2-8 Clock stretching by the target</em></p>

In Figure 2-8, `scl_oe = 1` means that a device is pulling SCL low; LAT is omitted for readability.

When another controller also generates the clock (F/S-mode only), SCL can be pulled low while the IP controller is still counting `SCL_HIGH`. The controller then enters the LOW phase immediately and counts `SCL_LOW` from that falling edge. As a result, the two controllers share one clock on the bus (Figure 2-9).

<p align="center"><img src="figures/fig_clock_sync_arbitration.svg" alt="Figure 2-9 Clock synchronization and arbitration"></p>
<p align="center"><em>Figure 2-9 Clock synchronization and arbitration</em></p>

In Figure 2-9, controllers C1 and C2 transmit at the same time. On SCL, the common low phase follows the controller with the longer low phase and the common high phase follows the controller with the shorter high phase. On SDA, in the second bit, C1 sends 1 but reads 0 when SCL rises: C1 loses arbitration and releases both SCL and SDA, while C2 continues unaffected.

### 2.8.5 START, Repeated START and STOP generation

Every interval below is counted from the edge **observed** on `scl_f`/`sda_f`, so each interval always meets its minimum value however fast or slow the lines rise and fall.

<p align="center"><img src="figures/fig_ctrl_cond_timing.svg" alt="Figure 2-10 START, Sr and STOP timing"></p>
<p align="center"><em>Figure 2-10 START, Sr and STOP timing</em></p>

Figure 2-10 shows the register-controlled intervals of the START, Repeated START and STOP conditions generated by the controller. The segment marked with two slanted strokes represents omitted bits.

**START (from idle)**

1. Wait for a free bus with SCL and SDA both high (section 2.7.3).
2. Pull SDA = 0 while SCL is high.
3. Wait until `sda_f = 0` is observed, then count `THD_STA`.
4. Pull SCL = 0 and start the LOW phase of the first bit.

If another controller sends a START while the controller is waiting for a free bus, the controller continues to wait. If two controllers send a START at nearly the same time, both continue and arbitration decides in the following bits.

**Time limit for step 1** (`RECOV.BFT`). A line that is stuck low blocks the START, and without a limit the command would wait forever and raise no event. `BFT` selects the limit as a multiple of `TIMEOUT.TOUT_VAL`: 0 = no limit (reset value), 1 = 1×, 2 = 4×, 3 = 16×. The time starts when the controller has a START command and cannot send it yet, and it covers one wait; a bus clear in between restarts it (section 2.8.12). When it expires, the controller sends nothing, flushes the CMD FIFO, sets `CSTAT.BUS_TOUT` and sets `CMPL`. On a multi-controller bus, choose a limit longer than the longest transaction of the other controllers. The function works without SMBus and does not depend on `TIMEOUT.TOUT_EN`.

**Dropping a START command that waits.** While the controller waits in step 1, the START command has already left the CMD FIFO, so `STATUS.CMD_EMPTY` can already be 1 while `STATUS.CTRL_ACTIVE` is still 0. `STATUS.CTRL_WAIT` = 1 shows that there is such a command. There are two ways to drop it:

| Write | Effect | Trace |
|---|---|---|
| `CTRL.CMD_FLUSH = 1` | Drops the waiting command, flushes and unlocks the CMD FIFO | No event, `CSTAT` unchanged. The driver itself treats that transfer as ended, according to the sequence below |
| `CTRL.ABORT = 1` | Drops the waiting command, flushes the CMD FIFO, locks it if `CMD_LOCK = 1` | `CSTAT.USER_ABORT = 1`, no event |

Sequence for dropping the command with `CMD_FLUSH`:

1. **Stop the writer of the commands.** Disable `INTR_EN.CMD_THR`. With DMA: stop the DMAC channel, clear `EN` and write `CLR = 1` in the channel with `SEL` = CMD, and wait for `BUSY = 0`. `CMD_FLUSH` does not clear `EN` of the DMA channel, and it unlocks the CMD FIFO. A writer that is still active would put the rest of the transfer into the FIFO that was just flushed: the result is `CMD_ERR`, or a START that nobody requested.
2. Write `CMD_FLUSH = 1`, wait for `CFG_BUSY = 0`, then read `STATUS` once more (section 2.19.2). If a bus clear or an SMBus reset is running, also wait for `CTRL.BUSCLR = CTRL.SMBRST = 0` before looking at `CTRL_ACTIVE`: during that time `CTRL_ACTIVE = 1` although there is no START, and `ABORT` would stop the bus clear itself.
3. The bus may have become free right before the write arrived. Evaluate the result in this order:

| Seen | Meaning | What to do |
|---|---|---|
| `INTR_STAT.CMPL = 1`, or a bit of `CSTAT` other than `BC_FAIL` | The transfer ended before the flush, for example `BUS_TOUT` or a very short transfer | Handle it like every transfer that has ended |
| None of these signs, `CTRL_ACTIVE = 1` | The START has been sent | Write `CTRL.ABORT` to end with a STOP. Wait as usual: `CMPL`, or `CSTAT` ≠ 0 together with `CTRL_ACTIVE = 0` |
| None of these signs, `CTRL_ACTIVE = 0` | Nothing was sent | No event will come: the driver itself marks the controller as idle |

Example function: `ctrl_drop_wait()` in section 4.1.

**Repeated START (bus owned, SCL low after the ACK bit)**

1. LOW phase: when the count reaches `HD`, release SDA; when it reaches `L`, release SCL.
2. Wait for SCL to rise. Check that SDA = 1; if SDA = 0, the controller loses arbitration.
3. Count `TSU_STA`, then pull SDA = 0. This is the Sr.
4. Wait until `sda_f = 0` is observed, count `THD_STA`, then pull SCL = 0 to start the first bit of the address byte.

**STOP**

1. LOW phase: when the count reaches `HD`, pull SDA = 0; when it reaches `L`, release SCL.
2. Wait for SCL to rise, count `TSU_STO`, then release SDA. SDA rises while SCL is high, which is a STOP.
3. Wait until the bus monitor detects the STOP. The controller returns to idle and sets the `CMPL` event.

**SCL pulled low by another device before a START, Sr or STOP completes**

On a multi-controller bus, another controller can pull SCL low while the IP controller is in the middle of a START, Sr or STOP condition. The IP responds according to the current phase and the SDA level at that moment:

| Phase | SDA when SCL falls | F/S-mode | Hs-mode |
|---|---|---|---|
| START: holding tHD;STA | 0 (START present on the bus) | Clock synchronization: another controller also sent a START and finished counting first. The controller enters the LOW phase of the first bit immediately; arbitration is not lost | — (START is always F/S) |
| START: holding tHD;STA | 1 (the IP SDA level has not yet appeared) | Arbitration lost | — |
| Sr: counting tSU;STA | Any | Arbitration lost (the Sr collides with a data bit of another controller) | No arbitration: treated as clock stretching; `TSU_STA` is counted again from the next rising edge |
| Sr: holding tHD;STA | 0 | Clock synchronization, as in the first row | As F/S |
| Sr: holding tHD;STA | 1 | Arbitration lost | Wait until SDA = 0, then proceed as in the row above; with a time limit, see below |
| STOP: counting tSU;STO | Any | Arbitration lost (the STOP collides with a data bit) | Clock stretching: `TSU_STO` is counted again from the next rising edge |
| STOP: SDA released, STOP not yet seen | 0 (another device holds SDA) | Arbitration lost | Only the SDA supervision below applies |

**SDA supervision during STOP.** After releasing SDA to form a STOP, if SDA remains 0 for `SCL_LOW + SCL_HIGH + TSU_STO + 1` consecutive cycles, another device is holding SDA and the controller treats the situation as lost arbitration: it releases the bus and returns to idle without setting `CMPL`. This rule applies in both F/S-mode and Hs-mode. It guarantees that the controller never hangs while waiting for a STOP, including when SCL is high and the SCL timeout therefore cannot trigger.

**SDA cannot go low.** When the SDA output is broken, or the line is open or shorted to the supply, SDA stays high while SCL is high as well, and no timeout runs. The controller has a separate limit for this case, in every mode: if SDA does not go low within `SCL_LOW + SCL_HIGH + TSU_STO + 1` cycles after the IP pulls it for a START or Sr, or if no STOP is detected within the same time after SDA has been released, the controller releases the bus and sets `ARB_LOST`. `ARB_LOST` that repeats while both lines are high and there is no other controller is a sign of a pad or line fault (section 4.15).

### 2.8.6 Byte transmission and reception, ACK/NACK

**Transmitting a byte (address or data).** The controller sends 8 bits, MSB first. In the ninth pulse, it releases SDA and samples the ACK:

| Ninth-pulse result | Action |
|---|---|
| ACK | Continue with the next command |
| NACK, `NAKOK = 0` | **NACK abort**: set `CSTAT.NACK_ADDR` (address byte) or `CSTAT.NACK_DATA`, set the `NACK` event, flush the CMD FIFO, send a STOP, then set `CMPL` |
| NACK, `NAKOK = 1` | Continue with the next command as normal |

A NACK to the address byte usually means that no device has that address. A NACK to a data byte means that the target refuses the data (for example, because its buffer is full). `NAKOK` is for cases in which a NACK is normal, such as a general call to which no device may respond.

**Receiving a byte.** The controller releases SDA for 8 pulses and samples each bit at the SCL rising edge. In the ninth pulse, it sends an ACK, or a NACK if the command has `NACK` or `STOP` set. The byte is pushed into CRX at the rising edge of the eighth bit, together with the flag `LAST = NACK | STOP` of the command. `LAST` marks the last byte of a read; the DMA channel uses it to detect the end of the transfer (section 2.13).

The transfer direction is taken from the R/W bit of the most recent address byte.

### 2.8.7 Command sequence rules and `CMD_ERR`

The controller checks each command when it fetches it from the FIFO. The following cases are **command errors**, usually caused by a driver bug:

| # | Condition | Reason |
|---|---|---|
| E1 | The controller does not own the bus and the command has `START = 0` | A transaction must start with a START |
| E2 | `READ = 1` in the write direction, or a transmit command in the read direction | The direction is set by the R/W bit of the address byte |
| E3 | This command has `START = 1`, and the previous command was a READ with ACK (no NACK, no STOP) or a read address that was ACKed | The target is still sending; the byte read before an Sr must be NACKed. At least one byte must be read after a read address |
| E4 | The previous command was a READ with NACK (no STOP) and this command does not have `START = 1` | A NACK can only be followed by an Sr or a STOP |
| E5 | `START = 1` and `READ = 1` together | The address byte is always sent by the controller |
| E6–E9 | Illegal combinations of `PEC`, `CNT`, `BLK`, `QUICK` | See section 2.21.6 |
| E10 | `UFMCFG.UFM_EN = 1`, `START = 1` and `DATA[0] = 1` | UFm has no read direction (section 2.36.2) |

On a command error, the controller sets `CSTAT.CMD_ERR` and the `CMD_ERR` event and flushes the CMD FIFO. If it owns the bus, it performs an abort with STOP (section 2.8.11) and then sets `CMPL`. For E1, and for every error in a START command while the bus is not owned, the command is only discarded: there is no bus activity and `CMPL` is not set.

E3 includes the read address because the target starts to send right after the ACK bit of the address. If the first bit is 0, SDA is held low, and the controller cannot generate an Sr or a STOP until the target receives a NACK. A read address that was NACKed while the command has `NAKOK = 1` does not belong to E3: the target sends nothing.

The legal command sequences can be summarized as follows (`{x}*` = zero or more repetitions):

```text
Write       :  START+addrW  {data}*  data+STOP
Read        :  START+addrR  {READ}*  READ+NACK+STOP
Write→read  :  START+addrW  {data}*  data  START+addrR  {READ}*  READ+NACK+STOP
Read→write  :  START+addrR  {READ}*  READ+NACK  START+addrW  {data}*  data+STOP
```

### 2.8.8 Arbitration

Arbitration exists only in F/S-mode, including the transmission of the controller code that precedes Hs-mode. There is no arbitration in Hs-mode, because each Hs controller has a unique code and has already won arbitration with that code.

The controller **loses arbitration** when:

- it transmits a 1 (SDA released) but sees SDA = 0 at the SCL rising edge or at any time during the SCL high phase of that bit. This applies to address bytes, data bytes and the controller code;
- it is the receiver and sends a **NACK** in the ninth pulse but sees SDA = 0. Another controller reading at the same time has sent an ACK. The losing controller must release the bus immediately; otherwise its STOP would corrupt the data that the target is sending to the winner;
- it sends an Sr and sees SDA = 0 when SCL rises;
- one of the early SCL-low cases in the table of section 2.8.5 occurs;
- the SDA supervision during STOP detects a held line (section 2.8.5).

The controller does not check arbitration on data bits sent by the target or on the ACK bit that it drives itself (SDA = 0).

On losing arbitration, the controller, within one `I2C_CLK` cycle:

1. Releases SDA and SCL.
2. Sets `CSTAT.ARB_LOST` and the `ARB_LOST` event and flushes the CMD FIFO. It does **not** set `CMPL`, because it does not send a STOP.
3. Returns to idle. The bus is still considered busy until the bus monitor detects the STOP of the winning controller.
4. If `TGT_EN = 1`: the target engine has been tracking the address bits on the bus in parallel. If the IP controller loses in the address byte and the winning controller addresses the IP, the IP target ACKs normally.
5. Does **not** flush the CRX FIFO. The bytes already received in the lost transfer remain in CRX, including a byte received in a pulse with a lost NACK (with `LAST = 1`). Software must discard these bytes (section 4.15).

After a loss, software only needs to queue the whole transfer again from its START command. The controller waits for a free bus and retries.

### 2.8.9 Hs-mode

Hs-mode allows transfers at up to 3.4 Mbit/s but must begin at F/S speed, so that every slow device on the bus knows that the following part is not addressed to it.

With `CTRL.HS_EN = 1`, every command with `START = 1` executed while the controller does **not** own the bus is automatically expanded to:

```text
 F/S timing                               | Hs timing
 S  0000_1{MCODE}  Ā  | Sr  ADDR R/W  A  DATA ...  | P (back to F/S)
```

1. START (F/S timing), then the controller code `{5'b00001, HSCFG.MCODE}` with F/S arbitration and clock synchronization.
2. Ninth pulse: release SDA. No device is allowed to ACK the controller code, so the controller does not check this bit.
3. At the falling edge of the ninth pulse, the IP enters Hs-mode, whatever the level of the ninth bit: the counters use `HS_TIM_*` and the filter uses `SPKLEN_HS`.
4. Sr (Hs timing), then the address byte from the command `DATA`, then the following commands in Hs-mode.
5. Further `START = 1` commands in the same transaction are Sr conditions in Hs-mode; the controller code is not repeated.
6. The STOP ends Hs-mode.

If arbitration is lost in the controller code, the controller proceeds as described in section 2.8.8 and waits for the STOP of the winner before retrying. Each Hs controller on a bus must have a different `MCODE`; `MCODE = 000` is reserved for test purposes.

<p align="center"><img src="figures/fig_hs_mode.svg" alt="Figure 2-11 Hs-mode transaction"></p>
<p align="center"><em>Figure 2-11 Hs-mode transaction</em></p>

If a faulty device does ACK the code, the other devices on the bus can stay in F/S-mode. They then do not answer the address, and the transfer ends with `CSTAT.NACK_ADDR`.

In Figure 2-11, the first part runs in F/S-mode; from the NACK of the controller code until the STOP, the bus runs in Hs-mode.

**SCL current-source pull-up (`scl_cs_en_o`).** In Hs-mode, a pull-up resistor alone cannot raise SCL fast enough. The controller that owns the bus therefore enables the current source while it releases SCL:

| SCL rising edge | When the current source turns on | Reason |
|---|---|---|
| First edge after an Sr, and after each ACK/NACK bit | After SCL has actually risen | A target can be stretching here; an early turn-on would fight the target |
| Every other rising edge within a byte | As soon as the controller releases SCL | A target must not stretch within a byte |

<p align="center"><img src="figures/fig_hs_cs_en.svg" alt="Figure 2-12 Current-source pull-up in Hs-mode"></p>
<p align="center"><em>Figure 2-12 Current-source pull-up in Hs-mode</em></p>

Figure 2-12 shows both cases. In the first bit after the Sr and after the ACK, `scl_cs_en_o` rises only after SCL has risen; the target stretches SCL after the ACK, and the current source stays off during this time. In the other bits, `scl_cs_en_o` rises when the controller releases SCL.

The current source turns off as soon as the controller pulls SCL low and when the bus leaves Hs-mode.

`CTRL.HS_EN` and `CTRL.STARTBYTE_EN` are mutually exclusive; if both are 1, `HS_EN` takes priority.

### 2.8.10 START byte

Some devices sample the bus in software (for example, small microcontrollers without I2C hardware) and need time to detect the start of a transaction. The START byte gives these devices a long preamble.

With `CTRL.STARTBYTE_EN = 1` (and `HS_EN = 0`), every command with `START = 1` executed from idle is expanded to:

```text
S  0000_0001  Ā(not checked)  Sr  ADDR R/W  A ...
```

The byte `0x01` is sent with normal arbitration; the ninth pulse is not sampled for an ACK.

### 2.8.11 Transfer abort

| Cause | Abort type | Action |
|---|---|---|
| NACK (without `NAKOK`), `CMD_ERR`, byte count too large (section 2.21.3), write to `CTRL.ABORT`, clearing `CTRL.CTRL_EN`; any timeout with `RECOV.TOUT_STOP = 1` (section 2.26) | **Abort with STOP** | Complete the current byte (including the ACK bit). While the target is sending, it must receive a NACK before the STOP: a byte being read whose ninth pulse has not been reached is NACKed; if the controller has sent or is sending an ACK for a byte, **or the target has ACKed the read address and no byte has been read yet**, the controller reads one more dummy byte (data discarded) with NACK. Exception: a Quick Command read (`QUICK = 1`) reads no dummy byte (section 2.21.5). Then send a STOP and set `CMPL` |
| `SCL_TOUT` with `RECOV.TOUT_STOP = 0`, the second `SCL_TOUT` with `TOUT_STOP = 1`, `BUS_ERR` | **Abort without STOP** | Release SDA/SCL immediately, return to idle, do not set `CMPL` |
| Arbitration lost | — | As described in section 2.8.8 |

The abort with STOP is used while the bus is healthy: the controller ends cleanly so that the bus returns to free and no target is left in the middle of a transfer. The dummy read with NACK is needed because a target stops sending only when it receives a NACK. The abort without STOP is used when the bus is faulty, in which case an attempt to send a STOP could make the situation worse.

<p align="center"><img src="figures/fig_abort_read.svg" alt="Figure 2-13 Abort during a read"></p>
<p align="center"><em>Figure 2-13 Abort during a read</em></p>

In Figure 2-13, software writes `CTRL.ABORT` while the controller is ACKing a data byte. The target is now entitled to send another byte. The controller reads this byte, discards it, answers with NACK and sends the STOP. CRX receives only the byte before the abort.

**State after each cause**

| Cause | CMD FIFO | `CSTAT` | Events in order | STOP | `CXFER` | Final event ("the controller has left the bus") |
|---|---|---|---|---|---|---|
| Address / data NACK (`NAKOK = 0`) | flushed | `NACK_ADDR` / `NACK_DATA` | `NACK`, `CMPL` | yes | updated | `CMPL` |
| `CMD_ERR`, bus owned | flushed | `CMD_ERR` | `CMD_ERR`, `CMPL` | yes | updated | `CMPL` |
| `CMD_ERR`, bus not owned (E1) | flushed | `CMD_ERR` | `CMD_ERR` | no | unchanged | `CMD_ERR` |
| Block count > `BLK_MAX` | flushed | `BLK_ERR` | `CMPL` | yes | updated | `CMPL` |
| `CTRL.ABORT` or `CTRL_EN → 0`, bus owned | flushed | `USER_ABORT` | `CMPL` | yes | updated | `CMPL` |
| `CTRL.ABORT`, or `CTRL_EN → 0` while a START command waits for the bus; bus not owned | flushed | `USER_ABORT` | none | no | unchanged | `CTRL.ABORT` reads as 0 |
| `ARB_LOST` | flushed | `ARB_LOST` | `ARB_LOST` | no | updated | `ARB_LOST` |
| `SCL_TOUT`, `TOUT_STOP = 0` | flushed | `SCL_TOUT` | `SCL_TOUT` | no | updated | `SCL_TOUT` |
| `SCL_TOUT`, `TOUT_STOP = 1` | flushed the first time | `SCL_TOUT` | `SCL_TOUT`, `CMPL` | yes | updated | `CMPL` |
| … SCL still low for another `TOUT_VAL` | — | `SCL_TOUT` | second `SCL_TOUT` | no | updated | second `SCL_TOUT` (`STATUS.CTRL_ACTIVE = 0`) |
| `TEXT_TOUT`, `CEXT_TOUT`, `TOUT_STOP = 1` | flushed | `TEXT_TOUT` / `CEXT_TOUT` | event of the same name, `CMPL` | yes | updated | `CMPL` |
| `TEXT_TOUT`, `CEXT_TOUT`, `TOUT_STOP = 0` | kept | unchanged | event of the same name | — | — | no abort, the transfer continues |
| `BUS_ERR` | flushed | `BUS_ERR` | `BUS_ERR` | no | updated | `BUS_ERR` |
| The bus stays busy longer than `RECOV.BFT` (section 2.8.5) | flushed | `BUS_TOUT` | `CMPL` | no, nothing was sent | unchanged | `CMPL` |
| `CMD_FLUSH` while a START command waits for the bus (section 2.8.5) | flushed, unlocked | unchanged | none | no, nothing was sent | unchanged | according to the sequence in section 2.8.5 |
| `BUSCLR` or `SMBRST` while a START command waits for the bus | **kept** | according to the bus clear | `BUSCLR_DONE` | according to the bus clear | unchanged | no abort: the START command keeps waiting and is then sent (section 2.8.12) |
| `CTRL_EN → 0` while the controller is idle | **kept** | unchanged | none | no | unchanged | at once |
| `SCL_TOUT` or `BUS_ERR` of a transaction of another controller, bus not owned | kept | unchanged | event of the same name | — | — | no abort, the command keeps waiting |
| `CTRL.EN → 0` | **kept** | unchanged | none | no | unchanged | as soon as `STATUS.CTRL_ACTIVE = 0` |
| `CTRL.SWRST` | flushed | cleared to 0 | none | no | 0 | `CTRL.SWRST` reads as 0 |

General rules:

| Item | After an abort (every row with "flushed" in the CMD FIFO column, except `SWRST`) |
|---|---|
| CRX FIFO | Not flushed. Holds the bytes received before the abort. The last byte might **not** have `LAST = 1`; software must not wait for `LAST` after an abort |
| DMA channel with `SEL = CMD` | `EN` is cleared. A pending request is kept until it is acknowledged or `CLR` is written |
| DMA channel with `SEL = CRX` | `EN` unchanged. The channel can wait forever for data that never arrives; software must stop it |
| DMA channel with `SEL = TTX`, `TRX` | Not affected: these belong to the target role |
| `CMD_STALL` | Does not occur again |

With `CTRL.EN → 0`, the CMD FIFO still holds the old commands, is not locked, and the DMA channel stays enabled. Software must disable the DMA channel and write `CMD_FLUSH` before it sets `EN` again; otherwise the rest of the old transfer runs.

**CMD FIFO lock** (`RECOV.CMD_LOCK`). The flush removes only the commands that are already in the FIFO. Software or a DMAC that does not yet know about the abort can still write the remaining commands, and a command with `START = 1` among them would open a transaction that nobody requested.

- `CMD_LOCK = 1`: every hardware flush of the CMD FIFO also locks it, including the rows of the table in which the controller does not own the bus, and `STATUS.CMD_LOCKED = 1`. An entry written while the FIFO is locked is accepted without an error and discarded: no bus activity, no event.
- Unlock: `CTRL.CMD_FLUSH = 1` or `CTRL.SWRST`. Clearing `CSTAT` or writing `EN = 0` does not unlock. If an abort and a `CMD_FLUSH` occur in the same cycle, the FIFO is locked.
- While the FIFO is locked, `CMD_LVL` is 0, so the level bit `CMD_THR` is 1. Software disables `INTR_EN.CMD_THR` when it sees an error.
- `CMD_LOCK = 0` (reset value): the CMD FIFO accepts commands again immediately after a flush. A driver should set the bit to 1.

**When new commands can be queued**

| Step | Action | Reason |
|---|---|---|
| 1 | Wait for the final event in the table above | Until then the controller is still sending the STOP, and an early `CMD_FLUSH` would unlock the FIFO while the old writer is still active |
| 2 | Stop the old writer: disable `INTR_EN.CMD_THR`; with DMA, stop the DMAC channel, withdraw a pending request (`DENY` or `DMA_CTRL.CLR`) and wait for `DMA_STAT.BUSY = 0` | Nobody writes old commands any more |
| 3 | Read `CXFER` if needed, drain or flush the CRX FIFO, clear `CSTAT` | `CXFER` holds its value until the next transfer |
| 4 | `CTRL.CMD_FLUSH = 1` | Drops commands written late, unlocks |
| 5 | Write the new commands | Hardware waits for a free bus. A `CMD` write waits for `CFG_BUSY` by itself |

A write to `CTRL.ABORT` while the controller does not own the bus only flushes the CMD FIFO, clears `EN` of the DMA channel that has `SEL` = CMD and sets `CSTAT.USER_ABORT`. There is no bus activity, and the `ABORT` bit clears itself.

Do not write `ABORT` together with `BUSCLR` or `SMBRST` in one access: the result depends on whether a START command is waiting. Write `ABORT`, wait until the bit is 0, and then write the other command.

### 2.8.12 Bus clear

The bus clear frees the bus when a stuck target holds SDA = 0 (section D.1.10). Write `CTRL.BUSCLR = 1` to start it. The command takes effect only when `EN = CTRL_EN = 1` and the controller does not own the bus; otherwise the bit clears immediately and nothing happens, **without** a `BUSCLR_DONE` event. Software therefore waits for `CTRL.BUSCLR = 0` instead of waiting only for the event (section 4.16).

**Use the bus clear only on a stuck bus.** The hardware checks that the IP does not own the bus; it cannot check that no other controller is using it, and nine extra pulses would destroy a running transaction. Software must have one of these indications first:

- `SDA_TOUT`, `SCL_TOUT` or `CSTAT.BUS_TOUT` has been reported and no transaction is running;
- the IP is the only controller on the bus;
- `BUSMON` shows SDA low and SCL high over a time longer than the longest SCL high phase on the bus.

The hardware performs these steps:

1. Ignore the bus busy state (a hung bus never becomes free).
2. Release SDA and send **nine SCL pulses** with F/S timing, honoring clock stretching.
3. Send a STOP: pull SDA in the LOW phase, release SCL, count `TSU_STO`, release SDA.
4. Wait until the STOP is seen (SDA has risen), or for at most `SCL_LOW + SCL_HIGH + TSU_STO + 1` cycles after the release of SDA if SDA is still held low. Then set the `BUSCLR_DONE` event and clear `CTRL.BUSCLR`. If SDA is still low, `CSTAT.BC_FAIL` is set at the same time; with `RECOV.BC_RST = 1`, however, nothing is reported yet and an SMBus reset follows first (section 2.27.2). The limit is longer than the delay of the input path plus the rise time of SDA, so a bus that has been freed is not reported as still stuck.

<p align="center"><img src="figures/fig_bus_clear.svg" alt="Figure 2-14 Bus clear"></p>
<p align="center"><em>Figure 2-14 Bus clear</em></p>

In Figure 2-14, a stuck target holds SDA = 0. During the nine SCL pulses it shifts out its remaining bits and releases SDA. A pulse is counted from its rising edge, so the low phase before that edge belongs to the pulse before. In this example the target releases SDA in the low phase after the third pulse, and SDA is seen high in the fourth pulse. The IP then sends a STOP and reports `BUSCLR_DONE`.

Nine pulses are usually sufficient, because a stuck target is somewhere within a 9-bit frame (8 data bits and 1 ACK bit). Within at most nine pulses it reaches a bit in which it releases SDA. As soon as SDA is released, the STOP returns every device to idle. The Note at the end of this section describes the exception.

If SCL is held low, the procedure stops in the wait for SCL to rise. The SCL timeout, if enabled, then terminates the bus clear: the lines are released, and `SCL_TOUT`, `BUSCLR_DONE` and `CSTAT.BC_FAIL` are set. No SMBus reset follows, whatever `RECOV.BC_RST` is. If the timeout is disabled, software ends the wait with `CTRL.ABORT`.

**A START command that waits.** A stuck SDA is often found at exactly this moment: software has queued a transfer, and the controller waits for a free bus without owning it. `BUSCLR` and `SMBRST` are still accepted, and the waiting transfer is not lost:

| Result of the bus clear or SMBus reset | Waiting transfer |
|---|---|
| The bus is free | Sent after tBUF, as if nothing had happened |
| The bus is still stuck (`BC_FAIL = 1`) | Keeps waiting; no START is sent while a line is low. The `RECOV.BFT` limit restarts |
| Stopped by `CTRL.ABORT` or `CTRL_EN = 0` | Dropped, the CMD FIFO is flushed |
| `CTRL.CMD_FLUSH` written while it runs | Dropped; the bus clear continues until `BUSCLR_DONE` |

- To drop the waiting transfer, write `CMD_FLUSH` before `BUSCLR` (section 2.8.5).
- Read the result of the bus clear from `CSTAT.BC_FAIL`. Do not derive it from `BUSMON`: the START of the waiting transfer can pull SDA low before software reads the register.
- `CTRL.BUSCLR` stays 1 until the whole command has ended, including an SMBus reset that hardware starts by itself. `BC_FAIL` is set only at that end, and only when SDA is still low or the command was cut short by `SCL_TOUT` or `ABORT`. `BC_FAIL = 1` therefore always means that the bus is not known to be free.
- `BC_FAIL` describes the bus clear, not the transfer. Code that checks the result of a transfer must ignore this bit (sections 4.5 and 4.14.3).

**Cancelling.** `CTRL.ABORT = 1` during a bus clear or an SMBus reset releases both lines at once, without a STOP. `BUSCLR` or `SMBRST` returns to 0, and `BUSCLR_DONE` and `CSTAT.BC_FAIL` are set. `USER_ABORT` is set as well, and the CMD FIFO is flushed.

> **Note:** With `RECOV.BC_EARLY = 0`, the bus clear always sends exactly nine pulses followed by a STOP. If the stuck target is in a position where the STOP pulse falls into its ACK slot, SDA can still be low after the first attempt. A second bus clear frees the bus (section 4.16). With `BC_EARLY = 1`, hardware does this by itself (section 2.27).

### 2.8.13 Controller state machine

<p align="center"><img src="figures/fig_controller_fsm_r3.svg" alt="Figure 2-15 Controller state machine"></p>
<p align="center"><em>Figure 2-15 Controller state machine</em></p>

Figure 2-15 shows the conceptual states of the controller. The state with a grey background is the reset state.

| State | Meaning |
|---|---|
| IDLE | Bus not owned; waits for a command with `START`, or for `BUSCLR` or `SMBRST` |
| WAIT_BUS | START command pending; waits for a free bus (after STOP + tBUF, or bus idle), at most for the time set by `RECOV.BFT`. Accepts `BUSCLR` and `SMBRST` and keeps the START command; `CMD_FLUSH` drops it. `STATUS.CTRL_WAIT = 1` |
| START / RSTART | Sends a START or a Repeated START |
| BYTE | Transmits or receives 8 bits |
| ACK | Ninth pulse: samples the ACK (transmit) or sends ACK/NACK (receive) |
| FETCH | Fetches and checks the next command; holds SCL low if CMD is empty or CRX is full |
| DUMMY | Abort during a read, after the controller has already sent an ACK: reads one more byte, drops it and answers with a NACK, so that the target releases SDA for the STOP (section 2.8.11) |
| STOP | Sends a STOP, waits for the bus monitor to detect it, sets `CMPL` |
| BUS_CLEAR | Nine SCL pulses + STOP. Returns to WAIT_BUS if a START command is waiting, otherwise to IDLE |
| SMB_RESET | Holds SCL low for `RECOV.RSTLOW`, then STOP. Ends like BUS_CLEAR |

After the Hs controller code or the START byte, the controller moves to RSTART without a command. `STATUS.CTRL_ACTIVE` is 1 from the moment the controller pulls SDA to send a START until it detects its own STOP, or until an abort without STOP or a lost arbitration. `CTRL_ACTIVE` is also 1 during a bus clear and during an SMBus reset.

<a id="s2-9"></a>

## 2.9 Target

The target engine operates when another controller on the bus addresses the IP. It must respond within each SCL pulse, much faster than software can. The target engine therefore decides ACK or NACK by itself, writes what it receives into the TRX FIFO, takes the data to send from the TTX FIFO, and holds SCL (stretches) only when it actually needs software.

### 2.9.1 Address recognition

The target engine reads the address byte after **every** START (S or Sr), including those sent by the IP controller. If the IP controller loses arbitration in the address byte, the target can therefore still respond. However, while the IP controller **owns the bus and has not lost arbitration**, the target does not respond: the IP target never responds to the IP controller.

`CTRL.TGT_EN`, `TADDR`, `TCFG.GC_EN`, `TCFG.DEVID_EN`, `TCFG.ACKCTL` and `TCFG.ACKCNT` are latched at every START. Changes to these registers during a transaction take effect from the next START.

| Received byte `{A[6:0], R/W}` | Condition | Target response |
|---|---|---|
| `0000_000` + W (general call) | `GC_EN = 1` | ACK; address entry written to TRX; `TSTAT.GC = 1`; `TADDR` event; receive data |
| `0000_000` + W | `GC_EN = 0` | NACK |
| `0000_000` + R (START byte) | — | NACK; wait for Sr/P |
| `0000_001x`, `0000_010x`, `0000_011x` | — | NACK |
| `0000_1xx` + x (Hs controller code) | — | NACK; the bus enters Hs-mode after the NACK (section 2.7.4); wait for Sr |
| `1111_0xx` + x (10-bit address) | `TADDR10.EN = 1` and the two upper bits match | ACK; see section 2.25.3 |
| `1111_0xx` + x | otherwise | NACK |
| `1111_100` + W (`0xF8`) | `DEVID_EN = 1` | ACK; Device ID sequence starts (section 2.9.7) |
| `1111_100` + R (`0xF9`) | Device ID sequence armed | ACK; send the Device ID |
| Other `1111_1xx` + x | — | NACK |
| `A = TADDR.ADDR0` | `ADDR0_EN = 1`, `A` not reserved | ACK; address entry written to TRX; `TADDR` event; receive (W) or transmit (R) |
| `A = TADDR.ADDR1` | `ADDR1_EN = 1`, `A` not reserved | As above; `TSTAT.SLOT = 1`, `ADDR1_HIT = 1` |
| `A` matches `TADDR2.ADDR2` or `ADDR3` | slot enabled, `A` not reserved | As above; `TSTAT.SLOT` = 2 or 3 (section 2.25.1) |
| `0001_100` (ARA), `1100_001` (ARP) | the function is enabled | Hardware responds; nothing is written to TRX (sections 2.28, 2.29) |
| Other | — | NACK; no action until the next S/Sr/P |

Each slot has a mask (`TMASK`) with which it can accept a range of addresses (section 2.25.1).

The reserved range is `0x00`–`0x07` and `0x78`–`0x7F`. A slot address programmed in this range never matches.

A matching address byte is always ACKed, whatever the FIFO state. If TRX does not have room for the address entry, the target stretches SCL **after** the ACK bit (section 2.9.4). Exception: with `NOSTRETCH = 1` and insufficient room in TRX, the target NACKs the address and sets `TRX_OVF` (`TCFG.AACK = 1` changes this behavior, see section 2.25.5).

### 2.9.2 TRX FIFO format

The TRX FIFO holds more than data bytes. It records the **complete course** of each transaction in which the target takes part: which address was called, in which direction, whether a Repeated START occurred, and when the STOP came. Each entry has 11 bits and is read through `TRXDATA`: `TAG[1:0]` gives the entry type, `DATA[7:0]` its content and `PEC` the result of the PEC check (section 2.22.4).

| `TAG` | Entry type | `DATA` |
|---|---|---|
| `00` | Data byte received by the target | Data byte |
| `01` | ACKed address byte that is the first address byte on the bus after S (or after S + START byte + Sr, or S + Hs code + Sr) | `{A[6:0], R/W}` |
| `11` | ACKed address byte after an Sr, when the transaction already contains an address byte, for the IP **or for another device** | `{A[6:0], R/W}` |
| `10` | End entry of a transaction in which the target was addressed | `0x00`: STOP. `0x01`: the target released the bus because of `SCL_TOUT`, or because of an SMBus reset sent by the IP itself (section 2.27.2). `0x02`: the bus was considered free without a STOP (section 2.9.9). Bit 7 = 1: the frame has lost a byte (see below) |

<p align="center"><img src="figures/fig_trx_frame.svg" alt="Figure 2-16 TRX entries of a transaction"></p>
<p align="center"><em>Figure 2-16 TRX entries of a transaction</em></p>

In Figure 2-16, an external controller writes index `0x05` and data `0x11` to target `0x3A`, then sends an Sr and reads. Software reads the five entries in the order in which they appeared on the bus.

A frame of the IP therefore starts with `TAG = 01`, or with `TAG = 11` when the controller addressed another device first, as in a PMBus Group Command. Software recognizes the start of a frame as the first address entry after an entry with `TAG = 10`.

With `TAG`, software can separate transactions and determine which address the controller is accessing and in which direction, even when several consecutive transactions are queued in the FIFO.

- An address entry is also written for a read transaction (R/W = 1), so that software knows the requested direction.
- **Reserved space for the end entry.** An address or data entry is written only when TRX has **at least two free entries**, so that there is always room for the end entry. Software therefore always receives the indication that a frame has ended.
- **Consequence.** Before the transaction ends, TRX holds at most `TFIFO_DEPTH − 1` entries. The largest effective `TRX_THR` is therefore `TFIFO_DEPTH − 2`, and the DMA block for TRX must be ≤ `TFIFO_DEPTH − 1` (section 2.13.3).
- A NACKed byte is not written.

**A frame that has lost a byte: bit 7 of `DATA` in the end entry.** `INTR_STAT.TRX_OVF` is one flag for the whole FIFO. When TRX holds several frames, it does not tell which frame lacks a byte. The end entry of that very frame does:

| `DATA` of the end entry | The frame ended because of | Data |
|---|---|---|
| `0x00` | STOP | The target has lost no byte |
| `0x01`, `0x02` | `SCL_TOUT` or an SMBus reset; bus free without a STOP | The frame was cut off, but the bytes before that are complete |
| `0x80`, `0x81`, `0x82` | As for `0x00`, `0x01`, `0x02` | The target has lost at least one byte of the frame |

- Bit 7 is 1 if, and only if, `TRX_OVF` occurred in this very transaction: TRX lacked room for an address or data byte (UFm, or `NOSTRETCH = 1`), or an ACKed byte waiting for room was discarded because of `SCL_TOUT` or `TEXT_TOUT`. A byte NACKed on purpose by software (`TNACK`, `TACK`, wrong PEC) does not count as a lost byte.
- The bit covers the whole transaction, across every Sr, because each transaction has only one end entry.
- Rule for software: discard a frame with bit 7 = 1. The other frames in the FIFO remain usable. Do not use `TRX_OVF` to choose the frame to discard; this flag only serves for logging and for tuning the threshold.
- When bit 7 is 1, bit `PEC` of the end entry is always 0. The CRC is computed on the bus, so it is still correct when the FIFO lacks a byte.
- The way the frame ended is in `DATA[1:0]`. Software that compares `DATA` with `0x01` or `0x02` must mask bit 7 first.
- If there was no room even for the address byte and no other address was accepted in that transaction, the whole frame leaves no entry, not even an end entry. Only `TRX_OVF` reports this. To find out which frame is missing, put a sequence number in the data.

### 2.9.3 Target receive (target-receiver)

- The target samples SDA at the SCL rising edge of each of the 8 bits.
- The target decides ACK or NACK at the falling edge of the eighth bit:

| Condition | Response |
|---|---|
| `TCFG.TNACK = 1` | NACK, nothing written; wait for S/Sr/P |
| TRX has ≥ 2 free entries | ACK, written immediately |
| TRX lacks room, `NOSTRETCH = 0` | ACK, byte held in a temporary register, SCL stretched after the ninth pulse (section 2.9.4) |
| TRX lacks room, `NOSTRETCH = 1` | NACK, nothing written, `TRX_OVF` event |

- On an ACK, the target pulls SDA `THD_DAT` cycles after the falling edge of bit 8 and releases SDA `THD_DAT` cycles after the falling edge of the ninth pulse.

### 2.9.4 Target clock stretching

The target stretches only at **byte level**: in the SCL low phase immediately after the ninth pulse (and before the ninth pulse with per-byte ACK, see section 2.23). This is legal in both F/S-mode and Hs-mode (Hs-mode does not allow stretching within a byte).

| Situation | Stretch condition | Ends when |
|---|---|---|
| Receive: byte (address or data) ACKed but not yet written to TRX | TRX has < 2 free entries | Software reads from TRX and frees enough room |
| Receive, `ACKCTL = 1`: 8 bits received, decision needed | Always, before the ninth pulse → `TACK_REQ` event | Software writes `TACK` |
| Transmit: next byte needed (after the ACK of a read address, or after the controller ACKs the previous byte) | TTX empty → `TX_REQ` event set | Software writes `TTXDATA` |

<p align="center"><img src="figures/fig_target_stretch.svg" alt="Figure 2-17 Target clock stretching"></p>
<p align="center"><em>Figure 2-17 Target clock stretching</em></p>

In Figure 2-17, the controller wants to read but TTX is empty. The target holds SCL low and sets `TX_REQ`. When software writes `TTXDATA`, the target drives bit 7 onto SDA, waits `TSU_DAT`, and then releases SCL.

The target pulls SCL within one cycle after the falling edge of the ninth pulse. At that moment the controller is also pulling SCL low, so the target taking over the line causes no glitch. When the stretch condition is resolved:

- Transmit: the target loads the byte, drives bit 7 onto SDA, counts `TSU_DAT`, then releases SCL. `TSU_DAT` guarantees that the data is stable on SDA before the controller sees SCL rise.
- Receive: the target ensures that SDA has been released for at least `THD_DAT` cycles, then releases SCL.

<p align="center"><img src="figures/fig_trx_full.svg" alt="Figure 2-18 Target receiving while TRX is full"></p>
<p align="center"><em>Figure 2-18 Target receiving while TRX is full</em></p>

In Figure 2-18, TRX has only one free entry when a byte arrives (`TFIFO_DEPTH` = 16). The byte is ACKed and waits outside the FIFO while the target holds SCL. After software has read one entry, two entries are free: the byte is written and SCL is released.

`STATUS.TGT_HOLD = 1` for the whole stretch. For the target to pull SCL in time, LAT + 2 cycles, from the falling edge of SCL at the pin to the moment when the output of the IP pulls SCL, must be shorter than the tLOW of the controller on the bus. This condition is always met with an `I2C_CLK` frequency according to the table in section 2.3.1.

If the external controller disappears while the target holds SCL, nothing on the bus ends the hold. Software still ends it by servicing the FIFO, or the SCL timeout does.

With `TCFG.NOSTRETCH = 1`, the target never holds SCL. When receiving without room, it NACKs and sets `TRX_OVF`; when transmitting with TTX empty, it sends `0xFF` and sets `TTX_UNF`. This mode is for buses with controllers that do not tolerate clock stretching.

### 2.9.5 Target transmit (target-transmitter)

- After ACKing a read address byte (R/W = 1), at the falling edge of the ninth pulse: if TTX has data, the target pops a byte and drives bit 7 onto SDA after `THD_DAT`. If TTX is empty, the target stretches (or sends `0xFF` if `NOSTRETCH = 1`). With `TTX_ACLR = 1`, TTX is treated as empty until `TX_REQ` is set (see below).
- Each bit changes `THD_DAT` cycles after the SCL falling edge. In the ninth pulse, the target releases SDA and samples the controller's ACK at the rising edge.
  - ACK: the controller wants another byte; the target prepares the next byte as above.
  - NACK: the controller has read enough; the target sets the `TTX_DONE` event, releases SDA and waits for Sr/P. Data remaining in TTX is flushed when `TCFG.TTX_ACLR = 1` and kept when it is 0.
- The target checks arbitration on every bit that it sends. If it loses, it releases the bus and sets `TARB_LOST` (section 2.24).
- A TTX entry with `LAST = 1` is the last byte of the response: if the controller keeps reading, the target sends `0xFF` without stretching and without setting `TX_REQ`. An entry with `PEC = 1` sends the PEC and also acts as `LAST` (section 2.22.4).

Recommended practice: **keep TTX empty outside read transactions**, and fill TTX only after receiving `TX_REQ` and reading TRX to determine what the controller is requesting (section 4.13). If TTX is filled in advance, its bytes can be sent to a different read transaction than intended.

**Automatic TTX flush** (`TCFG.TTX_ACLR = 1`). An external controller often reads fewer bytes than software has loaded. The surplus stays in the FIFO and becomes wrong data for the next read. Hardware flushes TTX at two points:

| Flush at | Removes | Does not occur when |
|---|---|---|
| End of a transmission: NACK, STOP, Sr, `TARB_LOST`, `TEXT_TOUT`, `SCL_TOUT` | The surplus of the read that has just ended | — |
| From the ACK of a read address until `INTR_STAT.TX_REQ` of that read is set | Every byte written before `TX_REQ`, including bytes loaded late for the previous read | `NOSTRETCH = 1`; or `QUICK_RD = 1` with a 7-bit address directly after S. These two modes need data in TTX before the address |

- During the interval in the second row, the target treats TTX as empty, whatever it contains: it holds SCL and sets `TX_REQ`. A byte written to `TTXDATA` before `INTR_STAT.TX_REQ` becomes 1 is dropped without an error report; a byte written after that moment is the first byte sent. This boundary is exact to a single APB write, also with two clocks.
- Software therefore fills TTX only **after** `TX_REQ`. With DMA `SEL = TTX`: enable the channel on `TX_REQ`, stop the channel on `TTX_DONE`.
- The flush does not apply to the Device ID, ARA and ARP, which do not use TTX.
- `TTX_ACLR = 0` (reset value): when a transmission ends, surplus data stays in TTX until software flushes it; `TARB_LOST` and `TEXT_TOUT` still flush TTX, according to the rule below. A driver should set the bit to 1.

**TTX flush on `TARB_LOST` and `TEXT_TOUT`** (whether `TTX_ACLR` is 0 or 1):

- These two events flush TTX if, and only if, the target is answering a read with data from TTX, including while it holds SCL to wait for the next byte.
- Target receiving: `TEXT_TOUT` does not flush TTX, so data loaded in advance for a later read is kept.
- The Device ID, ARA and ARP never flush TTX. ARA and ARP do not set `TARB_LOST`; the Device ID does.

**Transmitted byte count** (`TXFER.BYTES`): the number of bytes from TTX that the external controller read completely and answered with ACK or NACK in the most recent transmission. It includes the last, NACKed byte; it excludes the PEC and the `0xFF` bytes inserted by hardware. It is updated when a transmission ends, for the causes in the first row of the table above, whatever the value of `TTX_ACLR`. Software uses it to advance its register pointer without knowing how many surplus bytes hardware flushed. If `EN = 0` cuts a transmission, the value is undefined.

### 2.9.6 General call and general call reset

With `GC_EN = 1`, the target ACKs the general call address (`0x00` + W), writes the entry `{01, 0x00}` to TRX and receives the following bytes as data. If the second byte is `0x06` ("reset and reload address"), the target also sets the `GC_SWRST` event; the byte is still written to TRX. The IP does **not** reset itself: software decides on the action appropriate to the application. Byte `0x04` and other codes are written to TRX as ordinary data.

### 2.9.7 Device ID

The Device ID is a 24-bit value through which a controller can query the identity of a target: `[23:12]` manufacturer, `[11:3]` part identification, `[2:0]` revision. With `TCFG.DEVID_EN = 1` (and `TGT_EN = 1`), the target responds to Device ID queries entirely in hardware. The sequence uses no FIFO and requires no software involvement.

<p align="center"><img src="figures/fig_device_id.svg" alt="Figure 2-19 Device ID read"></p>
<p align="center"><em>Figure 2-19 Device ID read</em></p>

Figure 2-19 shows a controller reading the Device ID of target `0x50`. The sequence is:

1. `S 0xF8`: the target ACKs.
2. Next byte: if `[7:1]` matches one of the four enabled slots, with its `TMASK` mask applied (section 2.25.1), the target ACKs and becomes armed (`TSTAT.DEVID_ACTIVE = 1`); otherwise it NACKs. Bit 0 of this byte is ignored.
3. `Sr 0xF9`: if armed, the target ACKs.
4. The target sends `DEVID[23:16]`, `DEVID[15:8]` and `DEVID[7:0]`. If the controller still ACKs after the third byte, the target wraps around to the first byte. When the controller NACKs, the target stops and waits for Sr/P.
5. STOP: the target is disarmed.

`TSTAT.DEVID_ACTIVE` is 1 exactly while the target is armed. It returns to 0 at the STOP or earlier, as the last column of the table shows.

The complete rules are:

| # | Byte / event | Condition | Response | Armed state afterwards |
|---|---|---|---|---|
| D1 | `0xF8` after S or Sr | `DEVID_EN = 1` | ACK, wait for the address byte | Cleared (sequence restarts) |
| D2 | `0xF8` after S or Sr | `DEVID_EN = 0` | NACK | No |
| D3 | Second byte after `0xF8` | `[7:1]` matches one of the four enabled slots (with `TMASK`), not reserved | ACK, `DEVID_ACTIVE = 1`, wait for Sr | Armed |
| D4 | Second byte after `0xF8` | No match | NACK | No |
| D5 | Third or later byte after `0xF8` (no Sr yet) | — | NACK | Unchanged |
| D6 | Sr immediately after `0xF8` (no address byte) followed by `0xF9` | — | NACK `0xF9` | No |
| D7 | `0xF9` after Sr | Armed and `DEVID_EN = 1` | ACK, send three bytes, wrap around while the controller ACKs | Kept |
| D8 | `0xF9` again after Sr in the same transaction | As D7 | ACK, resend from `DEVID[23:16]` | Kept |
| D9 | `0xF9` | Not armed, or `DEVID_EN = 0` | NACK | No |
| D10 | Another address after Sr | — | Normal handling (section 2.9.1) | No |
| D11 | STOP, bus free without a STOP, or `SCL_TOUT` | — | Return to idle | No |

- The Device ID sequence creates no TRX entry, does not set `TADDR`/`TSTOP`, and does not update `TSTAT.MATCH_ADDR/RW/GC/ADDR1_HIT`.
- `TNACK` and `NOSTRETCH` do not affect the Device ID sequence; the target never stretches during it.
- Each byte is taken from the `DEVID` register when it is loaded. Software should not write `DEVID` while `TSTAT.DEVID_ACTIVE = 1`.
- The sequence operates identically in F/S-mode and Hs-mode.

### 2.9.8 Target in Hs-mode

The target recognizes the Hs controller code through the bus monitor (section 2.7.4) and NACKs it. It then uses `HS_TIM_DAT` and `SPKLEN_HS` until the STOP. The target stretches only after the ACK bit (as required in Hs-mode) and never asserts `scl_cs_en_o`.

### 2.9.9 Target error handling

| Error | Behavior |
|---|---|
| `BUS_ERR` (misplaced START/STOP) | Release SDA/SCL. Misplaced START: start receiving a new address. Misplaced STOP: return to idle (write the end entry if addressed). Details below |
| Bus free without a STOP: the controller has left with SCL = SDA = 1 for `BUSIDLE.IDLE_VAL` cycles | Return to idle, write the end entry `0x02`, set `TSTOP`. The target ignores the bus until the next START |
| `SCL_TOUT` | Release SDA/SCL, return to idle. A byte that was ACKed but is still waiting for room in TRX is discarded, and `TRX_OVF` is then set. Write the end entry `0x01` |
| `TEXT_TOUT` | Release SDA/SCL, wait for S/Sr/P, flush TTX if answering a read with data from TTX (section 2.9.5). A byte waiting for room is discarded and `TRX_OVF` is set. The transaction is still on the bus, so the end entry and `TSTOP` come later, at the STOP |
| `TARB_LOST` | Release SDA/SCL, wait for S/Sr/P, flush TTX if sending data from TTX (section 2.9.5). The end entry and `TSTOP` come at the STOP |
| `TCFG`/`TADDR` changed during a transaction | `TADDR`, `GC_EN`, `DEVID_EN`, `ACKCTL` and `ACKCNT` take effect from the next START. `TNACK`, `NOSTRETCH`, `AACK`, `QUICK_RD` and `TTX_ACLR` take effect immediately |
| `CTRL.TGT_EN` → 0 during a transaction | The target completes the current transaction (until Sr/P), then stops responding |

<p align="center"><img src="figures/fig_tgt_bus_idle.svg" alt="Figure 2-20 End of a frame without a STOP"></p>
<p align="center"><em>Figure 2-20 End of a frame without a STOP</em></p>

In Figure 2-20, the external controller disappears after sending two data bits. After `IDLE_VAL` cycles with both lines at 1, `BUS_BUSY` returns to 0; the target writes the end entry `0x02`, sets `TSTOP` and returns to idle.

**State seen by software after each error** (target being addressed)

| Error | End entry in TRX | `TSTOP` | TTX FIFO | `TGT_ACTIVE` | `TSTAT` | Software action |
|---|---|---|---|---|---|---|
| `SCL_TOUT` | `0x01`, at the same time | no | kept; flushed if transmitting and `TTX_ACLR = 1` | 0 at once | keeps the old address and R/W | Drain TRX up to the end entry, discard the frame. `TTX_FLUSH` if `TTX_ACLR = 0` |
| `TEXT_TOUT` | `0x00`, at the STOP | at the STOP | flushed if transmitting | 1 until S/Sr/P | kept | Mark the frame as bad, wait for `TSTOP`, then discard the frame |
| `BUS_ERR`, misplaced STOP | `0x00`, at once | yes, at once | as for `SCL_TOUT` | 0 | kept | The partial byte is dropped (it never entered TRX); check whether the frame has its full length |
| `BUS_ERR`, misplaced START | none at once: the START is handled as an Sr. If the next address matches, it enters with `TAG = 11`; the end entry comes at the STOP | at the STOP | as for `SCL_TOUT` | 1 until the next address does not match, or a STOP | kept until the next address | Discard the part of the frame before the new address entry |
| `TARB_LOST` | `0x00`, at the STOP | at the STOP | flushed if sending from TTX | 1 until S/Sr/P | kept | Read `TXFER` if needed, wait for `TSTOP`; answer again at the next read |
| Bus free by `IDLE_VAL`, no STOP | `0x02`, as soon as `BUS_BUSY` = 0 | yes, at the same time | flushed if transmitting and `TTX_ACLR = 1` | 0 at once | kept | As for `SCL_TOUT` |
| `CTRL.EN → 0` | **none** | no | kept | 0 | kept | `TRX_FLUSH` and `TTX_FLUSH` before re-enabling |
| `CTRL.SWRST` | TRX flushed | no | flushed | 0 | 0 | Initialize again |

- Rule for software and DMA: every frame that has an address entry gets **exactly one** entry with `TAG = 10`, unless software itself disables the IP, performs a soft reset or flushes TRX. DMA with `PFC = 1` therefore always ends frame by frame and never joins two frames in one buffer.
- Software checks `DATA` of the end entry: a value other than `0x00` means that the frame is incomplete: cut off (bits [1:0]), or with a lost byte (bit 7, section 2.9.2). The table above gives the values when no byte was lost; if a byte was lost, bit 7 is set in addition, for example `0x81`. For `0x01` there is no `TSTOP`; software notices it through `SCL_TOUT`, `TRX_THR` or `DMA_DONE`.
- `TSTOP` means "the frame has ended": with a STOP (`DATA[1:0] = 0`), or because the bus was left free without one (`DATA[1:0] = 2`).
- A controller that keeps SCL high for longer than `IDLE_VAL` in the middle of a transaction is treated as gone. The target does not ACK the rest of its transaction. For this reason `IDLE_VAL` must be longer than the longest SCL high phase on the bus.
- If the controller disappears while the target drives SDA = 0, the bus does not become free. `SDA_TOUT` reports this case (section 2.26), and a bus clear by any controller frees SDA.
- There is always room for the end entry, because of the reservation rule in section 2.9.2.

The target handles a **START or STOP in any position**, legal or not, in the same way:

- **START (S/Sr):** release SDA and SCL immediately; discard the byte being received or sent; re-latch `TADDR`/`TCFG`; start receiving a new address. If the transaction already contained a genuine address byte, the next ACKed address carries `TAG = 11` and the target is still considered addressed; the end entry is written at the STOP of the transaction.
- **STOP:** release SDA and SCL. If the target was addressed in the transaction, write the end entry and set `TSTOP`. Return to idle; disarm the Device ID sequence.
- A misplaced START/STOP does not make the target set `TTX_DONE`, `TRX_OVF` or `TTX_UNF`.

| Target state at a misplaced S/P | Effect on data |
|---|---|
| Receiving an address | The partial address is discarded |
| Receiving data | The partial byte is discarded; previously ACKed bytes are already in TRX |
| Driving ACK (SDA = 0) or stretching (SCL = 0) | An S/P cannot occur |
| Transmitting data | Possible only while the current bit is 1. The byte being sent has already been popped from TTX and is lost; the bytes remaining in TTX are kept, or flushed if `TTX_ACLR = 1` |

Software recovery after a `BUS_ERR` while the target is active: read TRX up to the end entry (or up to the next address entry for a misplaced START) and discard the incomplete frame. If the target was transmitting (`TSTAT.RW = 1`) and `TTX_ACLR = 0`, flush TTX (`CTRL.TTX_FLUSH`). `TXFER` gives the number of bytes that the controller received completely.

### 2.9.10 Target state machine

<p align="center"><img src="figures/fig_target_fsm_r3.svg" alt="Figure 2-21 Target state machine"></p>
<p align="center"><em>Figure 2-21 Target state machine</em></p>

Figure 2-21 shows the conceptual states of the target. `STATUS.TGT_ACTIVE` is 1 from the ACK of an address until the STOP, until the bus becomes free without a STOP, until an `SCL_TOUT`, or until an Sr followed by a non-matching address or by one that starts a Device ID, ARA or ARP access. `STATUS.TGT_RW` gives the current direction (1 = the target transmits, that is, the controller reads).

<a id="s2-10"></a>

## 2.10 Concurrent controller and target

With both roles enabled, the controller and the target share the SCL and SDA pins through the output stage.

Every output to the pads is driven from a flop. The following rules ensure that the controller and the target do not interfere:

- A line is pulled low when the controller **or** the target requests it. While the IP controller owns the bus, the requests of the target are blocked, so the target pulls neither line.
- While `CTRL.EN = 0`, the pins are controlled by the direct-control bits of `BUSMON` (section 2.14), not by the controller and the target.
- The current-source pull-up is never enabled while SCL is pulled low.
- The outputs are registered, so they are glitch-free and lag the internal decision by one cycle.
- When the controller has a START command pending while the IP target is addressed, the controller waits for a free bus (after STOP + tBUF).
- When the IP controller loses arbitration in the address byte, the IP target can still be addressed by the winning controller in that same byte.

<a id="s2-11"></a>

## 2.11 FIFOs

The four FIFOs are the interface between software (running at CPU pace) and the I2C hardware (running at bus pace). Each FIFO decouples the two sides: one side pushes when it has data, and the other pops when it needs data.

<p align="center"><img src="figures/fig_fifo_model.svg" alt="Figure 2-22 FIFO overview"></p>
<p align="center"><em>Figure 2-22 FIFO overview</em></p>

Figure 2-22 shows the four FIFOs between the software side and the I2C side. Grey cells are occupied entries; data always leaves at the end nearest the "pop" arrow.

| FIFO | Entry width | Direction | Pushed when | Popped when |
|---|---|---|---|---|
| CMD | 17 bits | Software → controller | `CMD` written | The controller fetches a command |
| CRX | 10 bits `{PEC, LAST, DATA}` | Controller → software | The controller receives a byte | `CRXDATA` read |
| TTX | 10 bits `{PEC, LAST, DATA}` | Software → target | `TTXDATA` written | The target needs a byte to send |
| TRX | 11 bits `{PEC, TAG, DATA}` | Target → software | The target receives an address, data or STOP | `TRXDATA` read |

- **Depth and level.** CMD and CRX have `FIFO_DEPTH` entries, TTX and TRX have `TFIFO_DEPTH` entries (section 1.4). The current number of entries (level), from 0 to the depth, is read in `FIFO_STAT`. With two independent clocks, the level seen on either side can lag by a few cycles, but always on the safe side: it never overstates the free space or the available data. Full/empty flags are available in `STATUS[15:8]` for polling loops.
- **Interrupt thresholds.** Each FIFO has a threshold in `FIFO_CTRL` that generates a level interrupt (section 2.12). The transmit-side FIFOs (CMD, TTX) signal when level ≤ threshold, meaning "almost empty, refill". The receive-side FIFOs (CRX, TRX) signal when level > threshold, meaning "data available, read". The largest effective threshold is `FIFO_DEPTH − 1` for CMD and CRX, `TFIFO_DEPTH − 1` for TTX and `TFIFO_DEPTH − 2` for TRX. Section 2.17.5 shows how to choose the thresholds for a bus speed.
- **Flush.** Write `CTRL.CMD_FLUSH` / `CRX_FLUSH` / `TTX_FLUSH` / `TRX_FLUSH` (W1SC). Hardware flushes the CMD FIFO when the controller aborts a transfer or loses arbitration, and locks it if `RECOV.CMD_LOCK = 1` (section 2.8.11). TTX is flushed when `TARB_LOST` or `TEXT_TOUT` occurs while the target is sending data from TTX, and according to `TCFG.TTX_ACLR` (section 2.9.5). A soft reset flushes all four FIFOs. Software should flush CMD only while `STATUS.CTRL_ACTIVE = 0`, and TTX only while the target is inactive, so as not to cut a transaction short. `CMD_FLUSH` also drops a START command that waits for the bus (section 2.8.5).
- **Illegal access.** A write to a full FIFO or a read of an empty FIFO causes `PSLVERR` and `FIFO_ERR` (section 2.5.3); the FIFO contents do not change.
- **Retention.** FIFO contents are retained while `CTRL.EN = 0`.
- **Last entry (for DMA).** CRX marks the last byte of a read with `LAST = 1`; TRX marks the end of a transaction with the entry that has `TAG = 10`. The DMA channel uses the position of the first marked entry to determine when a read or a transaction ends (section 2.13).

<a id="s2-12"></a>

## 2.12 Interrupts

### 2.12.1 Interrupt sources

The IP has 32 interrupt sources in three groups. The group determines which interrupt line a source drives (section 2.12.2).

| Bit | Name | Type | Group | Condition |
|---|---|---|---|---|
| 0 | `CMD_THR` | Level | Ctrl | CMD level ≤ `FIFO_CTRL.CMD_THR` |
| 1 | `CRX_THR` | Level | Ctrl | CRX level > `FIFO_CTRL.CRX_THR` |
| 2 | `CMPL` | Event | Ctrl | The controller has completed a STOP and returned to idle (normal completion or abort with STOP), or has given up waiting for a free bus (`CSTAT.BUS_TOUT`) |
| 3 | `NACK` | Event | Ctrl | The controller received an unexpected NACK (`NAKOK = 0`) |
| 4 | `ARB_LOST` | Event | Ctrl | The controller lost arbitration |
| 5 | `CMD_ERR` | Event | Ctrl | Illegal command (section 2.8.7) |
| 6 | `CMD_STALL` | Event | Ctrl | The controller started holding SCL because CMD became empty mid-transaction |
| 7 | `BUSCLR_DONE` | Event | Ctrl | Bus clear or SMBus reset complete |
| 8 | `TRX_THR` | Level | Tgt | TRX level > `FIFO_CTRL.TRX_THR` |
| 9 | `TTX_THR` | Level | Tgt | TTX level ≤ `FIFO_CTRL.TTX_THR` |
| 10 | `TX_REQ` | Event | Tgt | The target needs a byte to send but TTX is empty (stretch begins) |
| 11 | `TADDR` | Event | Tgt | The target ACKed an address (own address or general call) |
| 12 | `TSTOP` | Event | Tgt | End of a transaction in which the target was addressed: a STOP, or a bus left free without a STOP |
| 13 | `TTX_DONE` | Event | Tgt | The controller NACKed a byte sent by the target (end of read) |
| 14 | `GC_SWRST` | Event | Tgt | General call + `0x06` received |
| 15 | `HS_DET` | Event | Tgt | The bus entered Hs-mode: the bus monitor detected an Hs controller code + NACK, or the IP itself sent the code (whatever the ninth bit, section 2.7.4) |
| 16 | `TRX_OVF` | Event | Err | The target NACKed a byte because TRX was full (`NOSTRETCH = 1`), or discarded a byte waiting for room on `SCL_TOUT` or `TEXT_TOUT` |
| 17 | `TTX_UNF` | Event | Err | The target sent `0xFF` because TTX was empty (`NOSTRETCH = 1`, or `QUICK_RD = 1` and the controller read a whole byte) |
| 18 | `SCL_TOUT` | Event | Err | SCL low for longer than `TIMEOUT.TOUT_VAL` |
| 19 | `BUS_ERR` | Event | Err | Misplaced START/STOP |
| 20 | `FIFO_ERR` | Event | Err | APB write to a full FIFO or read from an empty FIFO |
| 21 | `DMA_DONE` | Event | by `SEL` | DMA channel complete (section 2.13). Group Ctrl when the channel serves CMD or CRX, Tgt when it serves TTX or TRX |
| 22 | `TACK_REQ` | Event | Tgt | The target holds SCL before the ACK bit, waiting for a write to `TACK` (section 2.23) |
| 23 | `TARB_LOST` | Event | Tgt | The target lost arbitration while transmitting (section 2.24) |
| 24 | `PEC_ERR` | Event | Err | A received PEC byte was wrong (section 2.22) |
| 25 | `CLK_LOST` | Event | Err | `I2C_CLK` did not answer within the limit (section 2.19.5) |
| 26 | `ARA_DONE` | Event | Tgt | The IP has responded to the ARA (section 2.28) |
| 27 | `ARP` | Event | Tgt | ARP event; the type is in `ARP_STAT` (section 2.29) |
| 28 | `TEXT_TOUT` | Event | Err | tLOW:TEXT exceeded (section 2.26) |
| 29 | `CEXT_TOUT` | Event | Err | tLOW:CEXT exceeded (section 2.26) |
| 30 | `SDA_TOUT` | Event | Err | SDA stuck low while SCL is high (section 2.26) |
| 31 | `QUICK` | Event | Tgt | The target received a Quick Command (section 2.25.4) |

### 2.12.2 Interrupt lines

- `INTR_STAT` holds the **raw** status, before masking. An event bit is set even when the corresponding `INTR_EN` bit is 0; `INTR_EN` only determines whether the bit drives an `irq_*` line. Software can therefore poll `INTR_STAT` without enabling interrupts.
- There are four interrupt lines:

| Line | Bits of `INTR_STAT & INTR_EN` | In addition |
|---|---|---|
| `irq_ctrl_o` | `0x0000_00FF` | `DMA_DONE`, while a channel with `SEL` = CMD or CRX has `DONE` = 1; `SMB_APIN.ALERT` while `SMB_APIN.IE` = 1 |
| `irq_tgt_o` | `0x8CC0_FF00` | `DMA_DONE`, while a channel with `SEL` = TTX or TRX has `DONE` = 1 |
| `irq_err_o` | `0x731F_0000` | — |
| `irq_o` | all bits | `SMB_APIN.ALERT` while `SMB_APIN.IE` = 1 |

- **`DMA_DONE` follows the role that the channel serves.** `DONE` is the bit of `DMA_STAT` or `DMA1_STAT`. If both channels complete, one for each role, both lines rise. Clear `DONE` before changing `SEL`; otherwise the line of the other role rises. When `INTR_TEST` sets the bit and no channel has `DONE` = 1, only `irq_o` rises.
- **The SMBALERT# source is outside `INTR_STAT`.** Its flag and mask are `SMB_APIN.ALERT` and `SMB_APIN.IE` (section 2.35); `INTR_EN` and `INTR_TEST` do not act on it. The ISR of `irq_o` or `irq_ctrl_o` must also read `SMB_APIN` when `IE` is set.
- All four lines are active-high levels driven from flops, so they lag `INTR_STAT` by one cycle.
- Each level bit is the result of comparing a FIFO level with its threshold in `FIFO_CTRL`; it is not stored. A threshold that is too large is used as the FIFO depth minus 1 for CMD, CRX and TTX, and as `TFIFO_DEPTH − 2` for TRX.
- The SoC can connect only `irq_o` to the interrupt controller, or connect the three group lines to three separate vectors so that the ISR does not need to search for the source.

### 2.12.3 Setting and clearing event bits

<p align="center"><img src="figures/fig_intr_timing.svg" alt="Figure 2-23 Event bit set and clear"></p>
<p align="center"><em>Figure 2-23 Event bit set and clear</em></p>

In Figure 2-23, hardware sets `INTR_STAT[i]` at edge E0 and the interrupt line rises at E0+1. Software writes 1 to the bit; the bit clears at the edge that ends the ACCESS phase (Ew) and the interrupt line falls at Ew+1.

- If hardware sets and software clears a bit in the same cycle, **the set wins**. No event is ever lost.
- Writing 0 to a bit has no effect. Software clears exactly the bits it intends to clear, without a read-modify-write.
- A bit is a flag, not a counter. A repeated event while the bit is 1 is not counted.
- Level bits: writes have no effect; a level bit clears itself when its condition ends.
- `INTR_TEST`: writing 1 sets the corresponding event bit, which allows the interrupt handler to be tested without creating the real bus situation. `INTR_TEST` does not affect level bits.
- `CSTAT` (controller abort cause) is a separate W1C register. It generates no interrupt and is cleared independently of `INTR_STAT`.

<a id="s2-13"></a>

## 2.13 DMA

The DMA channel lets a DMAC read or write one FIFO on behalf of the CPU. The IP has up to two identical channels. This section describes channel 0; everything here also applies to channel 1 with the `dma1_*` signals and the `DMA1_*` registers (section 2.30). The principle is simple: the IP signals that the FIFO needs service with a request, the DMAC performs a number of APB accesses to the FIFO data register, and then signals completion with an acknowledge. The difficulty lies in the agreement between the two sides on **how many elements each request transfers** and **when to stop**.

### 2.13.1 Concepts

| Concept | Definition |
|---|---|
| Channel | The DMA channel being described (`dma_req_o` / `dma_ack_i`), enabled by `DMA_CTRL.EN` |
| Selected FIFO | `DMA_CTRL.SEL`: 0 = CMD (transmit), 1 = CRX (receive), 2 = TTX (transmit), 3 = TRX (receive) |
| Element | One 32-bit APB access by the DMAC to the data register of the selected FIFO, at a fixed address: CMD → write `0x01C`; CRX → read `0x020`; TTX → write `0x024`; TRX → read `0x028` |
| `avail` | Transmit FIFO: number of free entries (FIFO depth − level). Receive FIFO: number of occupied entries (`level`) |
| `BLK` | `DMA_BLK.BLK`: number of elements in a BLOCK request. 0 = BLOCK not used. A value above the depth of the selected FIFO is used as that depth. The DMAC must be configured with the same block size |
| Last entry | CRX: the byte with `LAST = 1` (last byte of a read). TRX: the entry with `TAG = 10` (end of a transaction, also when there is no STOP, section 2.9.9) |
| `lpos` | Receive FIFO: position of the first last-entry in the FIFO (1 = the entry read next), 0 = none. Transmit FIFO: always 0 |
| `PFC` | `DMA_CTRL.PFC`. Effective only when the selected FIFO is CRX or TRX |
| DMAC flow control (`PFC = 0`) | The DMAC knows the total element count (programmed in the DMAC by software) and signals the last transfer with `ack_type = LAST_OKAY` |
| Peripheral flow control (`PFC = 1`) | The IP determines the end point from the last entry and signals it with `LAST_SINGLE` / `LAST_BLOCK` |

The two flow-control modes solve different problems. When transmitting (CMD, TTX), software knows in advance how much to send, so counting in the DMAC is sufficient. When the target receives (TRX), software does **not** know in advance how many bytes the external controller will send; only the IP knows when the STOP arrives. Peripheral flow control lets the IP tell the DMAC which element is the last.

**Configuration lock.** `DMA_CTRL.SEL`, `PFC`, `END_EN` and `DMA_BLK` can be written only while `DMA_CTRL.EN = 0` **and** the handshake is idle (`DMA_STAT.BUSY = 0`). Otherwise writes to these fields are ignored without error. This ensures that the FIFO of a pending request never changes during the request.

### 2.13.2 Request and response encoding

`dma_req_type_o` (IP → DMAC):

| Code | Name | Meaning |
|---|---|---|
| `00` | `SINGLE` | Transfer one element |
| `01` | `LAST_SINGLE` | Transfer one element; it is the last element (IP is the flow controller) |
| `10` | `BLOCK` | Transfer `BLK` elements |
| `11` | `LAST_BLOCK` | Transfer `BLK` elements; element `BLK` is the last element (IP is the flow controller) |

`dma_ack_type_i` (DMAC → IP):

| Code | Name | Meaning |
|---|---|---|
| `00` | `OKAY` | The elements of the request have been transferred |
| `01` | `DENY` | The DMAC refuses the request; **no** element is transferred |
| `10` | `LAST_OKAY` | The elements have been transferred, and this is the last transfer of the DMA operation (DMAC is the flow controller) |
| `11` | — | Reserved; the IP treats it as `OKAY` |

### 2.13.3 Request type selection

While the channel is idle, the IP evaluates the selected FIFO every cycle with the following algorithm:

```text
pfc = PFC && (SEL == CRX || SEL == TRX);      // PFC has no effect on CMD and TTX
want = 0; type = SINGLE;
if (pfc && lpos != 0) {                       // end point present in the FIFO
    want = 1;
    if      (lpos == 1)                type = LAST_SINGLE;
    else if (BLK != 0 && lpos == BLK)  type = LAST_BLOCK;
    else if (BLK != 0 && lpos >  BLK)  type = BLOCK;
    else                               type = SINGLE;   // drain entries before the last entry
} else if (BLK != 0 && avail >= BLK) {
    want = 1; type = BLOCK;
} else if (avail != 0 && !(pfc && BLK != 0)) {
    want = 1; type = SINGLE;
} else if (pfc && BLK != 0 && SEL == TRX && avail != 0
           && (STATUS.TGT_HOLD || avail == TFIFO_DEPTH - 1)) {
    want = 1; type = SINGLE;                  // target waiting, or TRX full
}
```

| Configuration | Requests issued |
|---|---|
| Transmit (CMD, TTX), `BLK = 0` | `SINGLE` while ≥ 1 entry is free |
| Transmit, `BLK > 0` | `BLOCK` when ≥ `BLK` entries are free; otherwise `SINGLE` when ≥ 1 entry is free (the DMAC can `DENY` to wait for a full block) |
| Receive (CRX, TRX), `PFC = 0` | As for transmit, with `avail` = level |
| Receive, `PFC = 1`, `BLK = 0` | `SINGLE` for each entry; `LAST_SINGLE` for the last entry |
| Receive, `PFC = 1`, `BLK > 0` | `BLOCK` when `BLK` entries are present and no last entry is present. With a last entry: `BLOCK` if `lpos > BLK`, `LAST_BLOCK` if `lpos = BLK`, otherwise `SINGLE` requests, ending with `LAST_SINGLE` |
| TRX, `PFC = 1`, `BLK > 0`, target holding SCL | `SINGLE` until TRX is empty |
| TRX, `PFC = 1`, `BLK = TFIFO_DEPTH` | `SINGLE` whenever TRX holds `TFIFO_DEPTH − 1` entries. The channel does not hang, but a `BLOCK` never occurs either; do not use this setting |

**Block size with TRX.** TRX holds at most `TFIFO_DEPTH − 1` entries before the end entry (section 2.9.2). With `BLK = TFIFO_DEPTH`, a block never fills: the target holds SCL waiting for room while the DMA channel waits for a full block. The last branch of the algorithm resolves this deadlock when `PFC = 1`. When `PFC = 0`, the IP still issues `SINGLE`, but the DMAC can `DENY` every `SINGLE` to wait for a block. Therefore:

| `SEL` | Requirement on `BLK` |
|---|---|
| `TRX` | Must be ≤ `TFIFO_DEPTH − 1`; should be ≤ `TFIFO_DEPTH / 2` so that the target seldom holds SCL |
| `CMD`, `CRX` | ≤ `FIFO_DEPTH`; should be ≤ `FIFO_DEPTH / 2` |
| `TTX` | ≤ `TFIFO_DEPTH`; should be ≤ `TFIFO_DEPTH / 2` |

The examples with `BLK = 4` need a depth of at least 8. With a depth of 4, use `BLK = 2`.

**Remainder while the target holds SCL.** When a controller writes an index and then reads (`S A+W index Sr A+R`), TRX stops at three entries: not a full block, and no end entry yet. At that point the target holds SCL at `TX_REQ` and waits for the response data, and software needs the index to know what to respond. While `STATUS.TGT_HOLD = 1`, the channel drains the remainder with `SINGLE` requests, so the index always reaches memory. A DMAC used with `PFC = 1` must therefore accept `SINGLE` at any time, not only at the end of a frame. For the software sequence, see section 4.17.4.

A request is issued only while the channel is idle, `dma_ack_i = 0`, `DMA_CTRL.EN = 1` and the channel is not blocked. The request type is fixed at the same time and does not change until the acknowledge.

**Blocking after DENY.** On a `DENY`, the channel stores the current `avail` and issues no new request until `avail` changes (or `EN` returns to 0). The DMAC can therefore deny `SINGLE` requests to wait for a full block without creating a continuous request/deny loop.

### 2.13.4 Handshake protocol

<p align="center"><img src="figures/fig_dma_handshake.svg" alt="Figure 2-24 DMA handshake"></p>
<p align="center"><em>Figure 2-24 DMA handshake</em></p>

Figure 2-24 shows a BLOCK request (`BLK` = 4) on CRX. The IP requests at E0; the DMAC performs four reads and then acknowledges; the IP drops the request at Ea; the DMAC drops the acknowledge; the channel returns to IDLE at Eb; the earliest next request is at Eb+1.

The channel is a three-state machine. `DMA_STAT.REQ` = 1 while the channel is in REQ; `DMA_STAT.BUSY` = 1 while it is not in IDLE.

| State | `dma_req_o` | Behavior |
|---|---|---|
| IDLE | 0 | If `dma_ack_i = 1` is seen (late acknowledge of a withdrawn request, section 2.13.6): go to ACK without processing `ack_type`. Otherwise, if `EN = 1`, `want = 1` and the channel is not blocked after a DENY: assert `dma_req_o`, drive `dma_req_type_o`, go to REQ |
| REQ | 1 | Hold `dma_req_o` and `dma_req_type_o` stable. On `dma_ack_i = 1`: deassert `dma_req_o`, process `ack_type`, go to ACK. If software writes `DMA_CTRL.CLR = 1` (not in the same cycle as the acknowledge): deassert `dma_req_o`, go to ACK |
| ACK | 0 | Wait for `dma_ack_i = 0`, then return to IDLE |

Processing of `ack_type`:

| `ack_type` | Action |
|---|---|
| `OKAY` / reserved | If the request was `LAST_SINGLE`/`LAST_BLOCK`: **channel complete** |
| `LAST_OKAY` | **Channel complete** |
| `DENY` | No data transferred; set `DMA_STAT.DENY`; block requests until `avail` changes |

**Channel complete**: hardware clears `DMA_CTRL.EN` (the channel issues no new request until software re-enables it), and sets `DMA_STAT.DONE` and the event `INTR_STAT.DMA_DONE`.

Protocol rules:

1. An issued request is **never withdrawn by the IP itself** before it is acknowledged, even if software clears `EN`, flushes the FIFO or performs a soft reset, or the DMAC signals an end event. The channel leaves REQ without an acknowledge only on `PRESETn` or on the `DMA_CTRL.CLR` command (section 2.13.6).
2. The DMAC asserts the acknowledge only after **all** APB accesses of the request have completed: `SINGLE` = 1 element; `BLOCK` = `BLK` elements (the last block of a DMAC-controlled DMA operation can be shorter and is acknowledged with `LAST_OKAY`). With `DENY`, the DMAC does not access the IP.
3. The DMAC holds the acknowledge at 1 (with `ack_type` stable) until it sees `dma_req_o = 0`, then deasserts it.
4. The IP issues the next request at the earliest one cycle after it sees the acknowledge at 0. By then the FIFO level reflects every element of the previous request.
5. While a request is pending, its condition cannot disappear, because the I2C side only increases `avail`. This holds only if **the CPU does not access the data register of the FIFO served by DMA** and does not flush that FIFO while a request is pending. The other FIFOs are serviced by the CPU as normal.

Example request sequences (`FIFO_DEPTH = 16`, `BLK = 4`):

| Scenario | `req_type` (`ack_type`) sequence |
|---|---|
| `SEL` = CRX, `PFC = 0`, DMAC programmed for 6 elements, DMAC denies `SINGLE` while ≥ 4 elements remain | `SINGLE`(DENY) ×3 → `BLOCK`(OKAY) → `SINGLE`(OKAY) → `SINGLE`(LAST_OKAY) |
| `SEL` = CMD, DMAC programmed for 6 commands, FIFO initially empty | `BLOCK`(OKAY) → `BLOCK`(LAST_OKAY, the DMAC writes only 2 commands) |
| `SEL` = CRX, `PFC = 1`, 12-byte read (byte 12 has `LAST`) | `BLOCK` → `BLOCK` → `LAST_BLOCK` |
| `SEL` = TRX, `PFC = 1`, transaction = address + 5 data + STOP (7 entries) | `BLOCK` (address, D0..D2) → `SINGLE` (D3) → `SINGLE` (D4) → `LAST_SINGLE` (STOP) |
| `SEL` = TRX, `PFC = 1`, write-then-read: address, index, Sr + address, STOP (4 entries) | target holding SCL at `TX_REQ`: `SINGLE` ×3; after the controller has finished reading: `LAST_SINGLE` (STOP) |

### 2.13.5 End event from the DMAC (`dma_end_req_i` / `dma_end_ack_o`)

Some DMACs signal the end of a DMA operation on a separate signal instead of with `LAST_OKAY`. The IP receives this signal through a four-phase handshake in which the DMAC is the requester.

<p align="center"><img src="figures/fig_dma_end.svg" alt="Figure 2-25 DMA end handshake"></p>
<p align="center"><em>Figure 2-25 DMA end handshake</em></p>

In Figure 2-25, `dma_end_ack_o` is `dma_end_req_i` delayed by one cycle. At E0 the IP records the end event and sets `DMA_STAT.END`; because `END_EN = 1` and `EN = 1`, the channel completes (`EN` cleared, `DMA_DONE` set).

| Edge | Event |
|---|---|
| E0 | The IP sees `dma_end_req_i = 1` while `dma_end_ack_o = 0` → **end event**; `dma_end_ack_o = 1` |
| … | `dma_end_ack_o` stays 1 as long as `dma_end_req_i = 1` |
| Ea | The IP sees `dma_end_req_i = 0` → `dma_end_ack_o = 0` |

- The IP **always** responds immediately, independently of any other state, so the DMAC never hangs waiting for the acknowledge.
- A pulse source (one cycle wide) can be connected directly: each pulse is one end event, and two consecutive pulses must be separated by at least one cycle at 0. If the `PCLK` of the IP can stop while the DMAC runs, the four-phase handshake form is mandatory, because a pulse that arrives while the clock is stopped is lost.
- Each end event sets `DMA_STAT.END` (informational, no interrupt). If `DMA_CTRL.END_EN = 1` and `DMA_CTRL.EN = 1` at that time, the **channel completes** (as with `LAST_OKAY`).
- An end event does not affect a pending request. If `DMA_STAT.REQ = 1` remains after `DMA_DONE`, software cancels the request (`DENY` or `CLR`) or leaves it for the next DMA operation.

| DMAC | `END_EN` |
|---|---|
| Signals the last transfer with `LAST_OKAY`, or the IP is the flow controller (`PFC = 1`) | 0 (the end signal, if connected, is only recorded in `DMA_STAT.END`) |
| DMAC is the flow controller but has no `LAST_OKAY`; signals the end on a separate signal | 1 |

### 2.13.6 Software request withdrawal (`DMA_CTRL.CLR`)

This function is for DMACs that cannot return `DENY`. With such a DMAC, once the DMAC channel has stopped, an IP request is never acknowledged and the IP channel remains stuck in REQ.

- Writing `DMA_CTRL.CLR = 1` while the channel is in REQ: `dma_req_o = 0` from the next cycle, and the channel goes to ACK (waits for the acknowledge at 0) and then to IDLE. `ack_type` is not processed and `DONE`/`DENY` are not set.
- In IDLE/ACK, or when an acknowledge arrives in the same cycle, `CLR` has no effect (the acknowledge wins).
- `CLR` is a command bit and always reads as 0. It is usually written together with `EN = 0`: `WR(DMA_CTRL, 0x08)`.
- Precondition: the corresponding DMAC channel has stopped. If the DMAC still services the request when it is withdrawn, the elements transferred are recorded by the FIFO as normal, and the late acknowledge is ignored.
- With a DMAC that supports `DENY` (such as the Arm DMA-350), use `DENY` instead of `CLR`.

### 2.13.7 DMAC configuration requirements

| Item | Requirement |
|---|---|
| Transfer width | 32 bits; data in the low-order bits (`CMD[16:0]`, `CRXDATA[9:0]`, `TTXDATA[9:0]`, `TRXDATA[10:0]`). The raw data of a `CNT`/`BLK` command can be written to `CMD` with 8-bit accesses (section 2.21.2) |
| Peripheral address | Fixed (not incremented): `0x01C`, `0x020`, `0x024` or `0x028` |
| Block size | Equal to `DMA_BLK.BLK`. For TRX: ≤ `TFIFO_DEPTH − 1` (section 2.13.3) |
| Flow control | CMD, TTX: DMAC. CRX, TRX: DMAC (`PFC = 0`) or IP (`PFC = 1`: the DMAC ends on `LAST_*`; the element count programmed in the DMAC is only the upper bound of the buffer) |
| Trigger mode | Acknowledge per request, after the elements of the request have been transferred. Do not use a mode in which one trigger starts the whole operation |
| Request cancellation | `DENY` when the DMAC channel is stopped; or software stops the DMAC channel and then writes `DMA_CTRL.CLR` |

With TRX and `PFC = 1`, each DMA operation receives exactly **one transaction** (from the address entry to the entry with `TAG = 10`), also when `SCL_TOUT` cuts the transaction. Software checks `DATA` of the last word: a value other than `0x00` means an incomplete frame, cut off or with a lost byte (section 2.9.2). After `DMA_DONE`, software processes the frame and re-enables the channel; entries that arrive in the meantime wait in TRX (the target stretches if TRX is full).

Appendix B describes the connection to different types of DMAC.

<a id="s2-14"></a>

## 2.14 Bus monitoring and direct control

The `BUSMON` register lets software observe the two lines and, when necessary, drive them directly:

- **Monitoring** (always active): read the filtered SCL and SDA levels (`SCL_F`, `SDA_F`) and the actual IP output state (`SCL_OE`, `SDA_OE`). This is the quickest way to determine whether the bus is hung.
- **Direct control (override)** while `CTRL.EN = 0` and `BUSMON.OVRD_EN = 1`: `scl_oe_o = ~SCL_OVRD` and `sda_oe_o = ~SDA_OVRD` (1 = release, 0 = pull low). While `CTRL.EN = 1`, the override is ignored.

**Change one line per write.** `SCL_OVRD` and `SDA_OVRD` cross into the `I2C_CLK` domain bit by bit, so a write that changes both lines can move them one `I2C_CLK` cycle apart, in either order. That can look like a START or STOP. These bits do not use the `CFG_BUSY` handshake; wait at least (`SYNC_STAGES` + 2) `I2C_CLK` cycles between two writes, which is always shorter than half a bit time.

The override mode is intended for board diagnostics (for example, checking whether a line is shorted to ground) and as a bit-bang fallback when the bus must be recovered by software (section 4.16).

<a id="s2-15"></a>

## 2.15 status_* port

The `status_*` outputs provide status that **SoC hardware logic** can use directly, without a CPU register read. Examples are an interrupt/wake-up controller, a clock/power manager, an I2C pin multiplexer, a watchdog, or DMA glue logic. Each signal is a registered copy of a status bit (same meaning, one cycle later) and is glitch-free. These are functional outputs with timing requirements like any other output, not debug-only signals. An SoC that does not use them leaves them unconnected.

| Signal | Width | Equals | Example use |
|---|---|---|---|
| `status_intr_stat_o` | 32 | Raw `INTR_STAT` (before masking) | SoC interrupt controller using individual sources independently of `INTR_EN`; for example `DMA_DONE` triggers another DMA channel. Changes only while `PCLK` runs: to wake the system while `PCLK` is stopped, use `wakeup_o` (section 2.31) |
| `status_bus_busy_o` | 1 | `STATUS.BUS_BUSY` | Prevent I2C pin switching while a transaction is in progress. **Not** sufficient for stopping `I2C_CLK`: see the conditions in section 2.16.1, which include `CTRL.EN = 0` |
| `status_ctrl_active_o` | 1 | `STATUS.CTRL_ACTIVE` | Keep the clock running while the IP initiates a transaction; arbitrate between several SoC controllers sharing the pins |
| `status_ctrl_wait_o` | 1 | `STATUS.CTRL_WAIT` | Keep `PCLK` running while `status_ctrl_active_o \| status_ctrl_wait_o`: a START command that waits for the bus is sent as soon as the bus is free, even if `PCLK` has been stopped. These two ports do not show commands that are still in the CMD FIFO; the complete conditions are in section 2.16.1 |
| `status_ctrl_hold_o` | 1 | `STATUS.CTRL_HOLD` | Monitoring: the IP slows the bus because software/DMA has not serviced a FIFO |
| `status_tgt_active_o` | 1 | `STATUS.TGT_ACTIVE` | Keep `PCLK` running while an external controller accesses the IP. The wake-up itself uses `wakeup_o` |
| `status_tgt_hold_o` | 1 | `STATUS.TGT_HOLD` | Detect the bus being held for a long time by the IP because of slow software |
| `status_dma_sel_o` | 2 | `DMA_CTRL.SEL`; bit 0 = 1 for the receive direction | Split `dma_req_o` into separate TX/RX requests for a DMAC with two request lines: `tx_req = dma_req_o & ~status_dma_sel_o[0]`, `rx_req = dma_req_o & status_dma_sel_o[0]` |
| `status_dma1_sel_o` | 2 | `DMA1_CTRL.SEL` | As above, for channel 1 |

<a id="s2-16"></a>

## 2.16 Clock stop by the SoC

The root clock gate is in the SoC, outside the IP (level L0 in section 2.32). The SoC opens and closes it under software control and according to `wakeup_o`. The IP has no handshake with the clock controller and cannot prevent a clock from being stopped at the wrong time, so the conditions below are mandatory.

While a clock is stopped, every flop keeps its value. When the clock restarts, the IP continues from its previous state without initialization.

### 2.16.1 When a clock can be stopped

| Clock | Can be stopped when all of these are true | If stopped at the wrong time |
|---|---|---|
| `PCLK`, IP with two clocks | No APB access is in progress; `CTRL.SWRST = 0`; each DMA channel has `EN = 0` and `DMA_STAT.BUSY = 0`, and `dma_end_req_i = 0`; with `SAFETY_LVL` ≥ 1, `SF_CTRL.CLK_EN = 0`; the controller is completely idle: `CTRL_ACTIVE = 0`, `CTRL_WAIT = 0`, `CMD_EMPTY = 1` | An access hangs or is lost; a soft reset is left incomplete; a `dma_end_req_i` pulse is lost; the IP reports `CLK_RATIO` and by default enters the safe state; the IP sends a START and then holds SCL low forever |
| `I2C_CLK` | `CTRL.EN = 0`; `STATUS.CFG_BUSY = 0`; `CTRL.SWRST = 0`; at least 8 more `I2C_CLK` cycles have passed | SCL or SDA can be held low forever, which blocks the whole bus |
| `PCLK`, `ASYNC_CLK = 0` | `CTRL.EN = 0`; the conditions of the first row; at least 8 more cycles have passed | As in the two rows above |

- With two clocks, `PCLK` can stop even when `CTRL.EN = 1` and the target is being addressed. The I2C side keeps running: it receives the address, sends an ACK and pushes data into TRX. When TRX is full, the target stretches the clock as usual.
- Data in a FIFO, or a pending interrupt, does **not** prevent the clock from being stopped. The `irq_*` lines are driven from flops and keep their levels.
- **The controller must be completely idle.** The I2C side keeps running while `PCLK` is stopped, so a START command that waits for the bus, or that is still in the CMD FIFO, is sent when the bus becomes free. The controller sends the commands it has and then holds SCL low to wait for the next one. Controller events cannot wake the system, and reach `INTR_STAT` only after `PCLK` runs again. Drop commands that are no longer needed according to section 2.8.5.
- A write that is crossing the clock boundary (`STATUS.CFG_BUSY = 1`) does not prevent `PCLK` from being stopped either: the I2C side still receives it.
- Changing the frequency of `PCLK` needs none of these conditions, except that `SF_CTRL.CLK_EN` must be 0: while it is 1, the IP compares the two frequencies and reports a change as `CLK_RATIO` (section 2.34.5).
- With `ASYNC_CLK = 0`, the target does not recognize its address while the clock is stopped. A system that must sleep while waiting to be addressed needs two clocks.

### 2.16.2 Accesses while `PCLK` is stopped

Such an access is illegal. `PREADY` is still 1, so an APB bridge running on another clock considers the access complete, although the IP has not taken the write and `PRDATA` has no meaning. One case differs: if `PCLK` stopped while `CFG_BUSY = 1`, a further write that must cross the clock boundary gets `PREADY = 0`, and the bridge waits until `PCLK` runs again. Software must restart `PCLK` before it accesses the IP.

### 2.16.3 When a clock restarts

- `PCLK`: events held on the I2C side reach `INTR_STAT` after a few `PCLK` cycles.
- `I2C_CLK`: restart it **before** writing registers. Old events can appear in `INTR_STAT` immediately afterwards; clear them before enabling interrupts.
- The timers run on `I2C_CLK`, so stopping `PCLK` does not affect them. When `CTRL.EN` becomes 1, the IP waits for a free bus as after a reset.

Software sequences: section 4.18.3 (both clocks stopped) and section 4.27 (sleep, target still addressable).

<a id="s2-17"></a>

## 2.17 Bus timing and register mapping

This section lists the timing requirements of the I2C specification and the register that controls each of them. Section 4.3 describes how to compute the values.

### 2.17.1 I2C timing requirements

Values are measured at the 0.3·VDD / 0.7·VDD thresholds. The two Hs columns are for a bus load ≤ 100 pF and for 400 pF; for a load in between, interpolate linearly. The additional SMBus limits are in section 2.17.3; uncertainty and margins are in section 2.17.4; Ultra Fast-mode is in section 2.36.4.

| Parameter | Description | Sm | Fm | Fm+ | Hs, ≤ 100 pF | Hs, 400 pF | Unit |
|---|---|---|---|---|---|---|---|
| f_SCL | SCL frequency (max) | 100 | 400 | 1000 | 3400 | 1700 | kHz |
| tLOW | SCL low (min) | 4.7 | 1.3 | 0.5 | 0.16 | 0.32 | µs |
| tHIGH | SCL high (min) | 4.0 | 0.6 | 0.26 | 0.06 | 0.12 | µs |
| tHD;STA | Hold after (repeated) START (min) | 4.0 | 0.6 | 0.26 | 0.16 | 0.16 | µs |
| tSU;STA | Repeated START setup (min) | 4.7 | 0.6 | 0.26 | 0.16 | 0.16 | µs |
| tSU;STO | STOP setup (min) | 4.0 | 0.6 | 0.26 | 0.16 | 0.16 | µs |
| tBUF | Bus free between STOP and START (min) | 4.7 | 1.3 | 0.5 | — (F/S used) | — (F/S used) | µs |
| tSU;DAT | Data setup (min) | 250 | 100 | 50 | 10 | 10 | ns |
| tHD;DAT | Data hold (min / max) | 0 / — | 0 / — | 0 / — | 0 / 70 | 0 / 150 | ns |
| tVD;DAT | Data valid after SCL↓ (max) | 3.45 | 0.9 | 0.45 | — | — | µs |
| tVD;ACK | ACK bit valid after SCL↓ (max) | 3.45 | 0.9 | 0.45 | — | — | µs |
| t_r | Rise time (max) | 1000 | 300 | 120 | 40 (SCL), 80 (SDA) | 80 (SCL), 160 (SDA) | ns |
| t_f | Fall time (max) | 300 | 300 | 120 | 40 (SCL), 80 (SDA) | 80 (SCL), 160 (SDA) | ns |
| tSP | Spike width to suppress (max) | 50 | 50 | 50 | 10 | 10 | ns |

The first SCL rise after an Sr or an ACK bit in Hs-mode may take up to 80 ns (160 ns at 400 pF). In Hs-mode, the recommended SCL high:low ratio is 1:2. When the IP target stretches SCL, the data must be stable for at least tSU;DAT + t_r(max) before SCL is released.

### 2.17.2 Register mapping

| Parameter | F/S register | Hs register | Count starts at | Value (`I2C_CLK` cycles) |
|---|---|---|---|---|
| tLOW | `TIM_SCL.SCL_LOW` | `HS_TIM_SCL.SCL_LOW` | SCL↓ | `ceil(tLOW / T) − LAT + 1` (+ margin to meet f_SCL) |
| tHIGH | `TIM_SCL.SCL_HIGH` | `HS_TIM_SCL.SCL_HIGH` | SCL↑ | `ceil(tHIGH / T) − LAT + 1` (+ margin) |
| tHD;STA | `TIM_STA.THD_STA` | `HS_TIM_STA.THD_STA` | SDA↓ | `ceil(tHD;STA / T)` |
| tSU;STA | `TIM_STA.TSU_STA` | `HS_TIM_STA.TSU_STA` | SCL↑ | `ceil(tSU;STA / T)` |
| tSU;STO | `TIM_STO.TSU_STO` | `HS_TIM_STO.TSU_STO` | SCL↑ | `ceil(tSU;STO / T)` |
| tBUF | `TIM_STO.TBUF` | — (always F/S) | STOP | `ceil(tBUF / T)` |
| tHD;DAT (output) | `TIM_DAT.THD_DAT` | `HS_TIM_DAT.THD_DAT` | SCL↓ | Actual = (LAT + `THD_DAT` + 1)·T; must be ≤ tVD;DAT(max) − t_f (Hs: ≤ 70 ns, or ≤ 150 ns at 400 pF) |
| tSU;DAT after stretch | `TIM_DAT.TSU_DAT` | `HS_TIM_DAT.TSU_DAT` | SDA update | `ceil((tSU;DAT + t_r(max)) / T)` |
| tSP | `FILTER.SPKLEN_FS` | `FILTER.SPKLEN_HS` | — | `ceil(tSP / T)` |

`SCL_LOW` and `SCL_HIGH` are reduced by LAT because the counter starts LAT cycles after the actual edge (section 2.8.3). The `+ 1` compensates for the sampling uncertainty (section 2.17.4). The START/STOP parameters are not reduced, because they are counted after the corresponding edge has been observed and therefore always err on the long side.

### 2.17.3 SMBus time limits

In addition to the I2C parameters at the same speed, SMBus sets the following limits:

| Parameter | Meaning | Limit | Register | Value at 100 MHz |
|---|---|---|---|---|
| tTIMEOUT | SCL continuously low; devices must release the bus | 25–35 ms | `TIMEOUT.TOUT_VAL` | 3 000 000 (30 ms) |
| tLOW:TEXT | Total SCL stretching by the target within one transaction (max) | 25 ms | `SMB_TLOW.TEXT` × 256 | `0x249F` (24 ms) |
| tLOW:CEXT | Total SCL stretching by the controller within one byte (max) | 10 ms | `SMB_TLOW.CEXT` × 256 | `0x0DBB` (9 ms) |
| tHIGH | SCL high (max); beyond this limit the bus is considered free | 50 µs | `BUSIDLE.IDLE_VAL` | 5500 (55 µs, that is, with a margin of 5 µs) |
| SMBus reset SCL low time | Exceeds the maximum tTIMEOUT of every device | > 35 ms | `RECOV.RSTLOW` × 256 | `0x36EF` (36 ms) |

### 2.17.4 Timing uncertainty and margins

**Sampling uncertainty.** An edge at the pad arrives at any time within an `I2C_CLK` cycle. From the edge at the pad until the filtered level changes takes between LAT − 1 and LAT cycles. Every interval that starts at a bus edge therefore has an uncertainty of one cycle, always toward a value **shorter** than nominal. This is the reason for the `+ 1` in the formulas of tLOW and tHIGH. The interval between two output changes that the IP derives from the same edge (tSU;DAT) does not have this uncertainty.

**Delays outside the logic.** t_o is the time from the output flop until the pad changes; t_i is the time from the pad to the first synchronizer flop. t_f and t_r are the fall and rise times on the bus.

| Parameter at the pad | Minimum | Maximum |
|---|---|---|
| tLOW (controller) | `(LAT + SCL_LOW − 1)·T + t_i + t_o` | `(LAT + SCL_LOW)·T + t_i + t_o + t_r` |
| tHIGH (controller) | `(LAT + SCL_HIGH − 1)·T + t_i + t_o` | `(LAT + SCL_HIGH)·T + t_i + t_o + t_f` |
| tHD;DAT (both roles) | `(LAT + THD_DAT)·T + t_i + t_o` | `(LAT + THD_DAT + 1)·T + t_i + t_o` |
| tVD;DAT, tVD;ACK (both roles) | — | `(LAT + THD_DAT + 1)·T + t_i + t_o + max(t_r, t_f)` |
| tSU;DAT (controller transmits) | `(SCL_LOW − THD_DAT − 1)·T − max(t_r, t_f)` of SDA | — |
| SCL period | `(SCL_LOW + SCL_HIGH + 2·LAT)·T` | plus t_r, t_f, 2·(t_i + t_o) and the rounding of each edge |

**Check with the values of section 4.3.3** (100 MHz, `SYNC_STAGES = 2`, t_i = t_o = 0, t_r and t_f at the maximum of the specification):

| Mode | tLOW min | tHIGH min | tHD;DAT | tVD;DAT, tVD;ACK max | tSU;DAT min |
|---|---|---|---|---|---|
| Sm | 5.07 µs (4.7) | 4.97 µs (4.0) | 380–390 ns | 1.39 µs (3.45) | 3.69 µs (250 ns) |
| Fm | 1.42 µs (1.3) | 1.07 µs (0.6) | 380–390 ns | 0.69 µs (0.9) | 740 ns (100 ns) |
| Fm+ | 570 ns (500) | 410 ns (260) | 180–190 ns | 310 ns (450) | 270 ns (50 ns) |
| Hs | 200 ns (160) | 80 ns (60) | 50–60 ns (≤ 70) | — | 70 ns (10 ns) |

The values in parentheses are the limits of the specification.

**Why SDA is held for about 300 ns in Sm and Fm.** The specification allows tHD;DAT = 0 but requires a transmitting device to hold SDA by itself for at least 300 ns after the SCL falling edge. SCL can take up to 300 ns to fall from V_IH to V_IL. During that time another device can still see SCL as high; if SDA changes then, that device sees a false START or STOP. A hold of 300 ns covers the longest t_f. In Fm+, t_f is at most 120 ns, so about 180 ns is sufficient. The upper limit is tVD;DAT.

**Hs-mode.** tHD;DAT must not exceed the limit for the bus load, t_lim = 70 ns up to 100 pF and 150 ns at 400 pF (t_lim = 70 + 80·(C_b − 100)/300 ns in between, C_b in pF):

```text
(SPKLEN_HS + SYNC_STAGES + 2 + HS_THD_DAT)·T + t_i + t_o ≤ t_lim ,   HS_THD_DAT ≥ 1
```

Bus load ≤ 100 pF (t_lim = 70 ns):

| f_I2C_CLK | `SPKLEN_HS` | `SYNC_STAGES = 2` | `SYNC_STAGES = 3` |
|---|---|---|---|
| 80 MHz | 1 | 75 ns, fails | 87.5 ns, fails |
| 100 MHz | 1 | 60 ns, 10 ns left for t_i + t_o | 70 ns, nothing left for t_i + t_o |
| 105 MHz | 2 | 66.7 ns, only 3.3 ns left | 76.2 ns, fails |
| 117 MHz | 2 | 59.8 ns, 10 ns left | 68.4 ns, 1.6 ns left |
| 125 MHz | 2 | 56 ns, 14 ns left | 64 ns, 6 ns left |
| 134 MHz | 2 | 52.2 ns, 17 ns left | 59.7 ns, 10 ns left |
| 200 MHz | 2 | 35 ns, 35 ns left | 40 ns, 30 ns left |

`SPKLEN_HS` must be 2 as soon as the clock is faster than 100 MHz, because one cycle is then shorter than 10 ns. This adds one cycle to the hold time, so the range from just above 100 MHz to 116 MHz is worse than 100 MHz itself.

Bus load 400 pF (t_lim = 150 ns, 1.7 MHz):

| f_I2C_CLK | `SPKLEN_HS` | `SYNC_STAGES = 2` | `SYNC_STAGES = 3` |
|---|---|---|---|
| 40 MHz | 1 | 150 ns, nothing left | 175 ns, fails |
| 50 MHz | 1 | 120 ns, 30 ns left | 140 ns, 10 ns left |
| 66 MHz | 1 | 90.9 ns, 59 ns left | 106 ns, 43 ns left |
| 100 MHz | 1 | 60 ns, 90 ns left | 70 ns, 80 ns left |

The integrator checks this inequality with the actual pad delays.

### 2.17.5 Throughput and tolerated latency

This section answers one question: when the IP raises an interrupt or a DMA request, how much time does software or the DMAC have to service it? The values below are calculated from the byte length on the bus; they are not measurements.

**Byte time.** Each byte takes 9 SCL cycles:

| Mode | f_SCL | t_byte | Maximum data rate |
|---|---|---|---|
| Sm | 100 kHz | 90 µs | 11.1 kB/s |
| Fm | 400 kHz | 22.5 µs | 44.4 kB/s |
| Fm+ | 1 MHz | 9 µs | 111 kB/s |
| Hs | 3.4 MHz | 2.65 µs | 378 kB/s |

Each transaction also needs a START, a STOP, tBUF and the address byte. A write of N bytes takes about (9·(N + 1) + 2)/f_SCL + tBUF; a register read (write one index byte, Sr, read N bytes) takes about (9·(N + 3) + 3)/f_SCL + tBUF. Hs-mode adds one controller-code byte at F/S speed.

**Tolerated latency.** From the time the threshold condition becomes true until the FIFO is empty or full:

| FIFO | Condition | Time left |
|---|---|---|
| CMD | level ≤ `CMD_THR` | `CMD_THR` × t_byte |
| TTX | level ≤ `TTX_THR` | `TTX_THR` × t_byte |
| CRX | level > `CRX_THR` | (`FIFO_DEPTH` − 1 − `CRX_THR`) × t_byte |
| TRX | level > `TRX_THR` | (`TFIFO_DEPTH` − 2 − `TRX_THR`) × t_byte |

The CMD formula assumes that each entry is one byte on the bus; a `CNT` entry for a read generates many bytes and therefore gives much more time. With DMA, replace the level by the number of entries in a block: the channel issues a `BLOCK` when `BLK` entries are present, so the time left is (`FIFO_DEPTH − BLK`) × t_byte for CRX and (`TFIFO_DEPTH − 1 − BLK`) × t_byte for TRX.

With the thresholds at half the FIFO (`CMD_THR` = `TTX_THR` = `FIFO_DEPTH`/2; `CRX_THR` = `TRX_THR` = `FIFO_DEPTH`/2 − 1), where `FIFO_DEPTH` stands for the depth of the FIFO concerned (`TFIFO_DEPTH` for TTX and TRX):

| Depth | Entries left CMD, TTX, CRX / TRX | Sm | Fm | Fm+ | Hs |
|---|---|---|---|---|---|
| 4 | 2 / 1 | 180 / 90 µs | 45 / 22 µs | 18 / 9 µs | 5.3 / 2.6 µs |
| 8 | 4 / 3 | 360 / 270 µs | 90 / 67 µs | 36 / 27 µs | 10.6 / 7.9 µs |
| 16 | 8 / 7 | 720 / 630 µs | 180 / 157 µs | 72 / 63 µs | 21.2 / 18.5 µs |
| 32 | 16 / 15 | 1440 / 1350 µs | 360 / 337 µs | 144 / 135 µs | 42.4 / 39.7 µs |

This time must exceed the sum of the interrupt entry latency (or the time the DMAC needs to win the bus), the time to read or write the entries, and the latency of the IP itself from the bus to `irq_*`: about 2 `I2C_CLK` cycles plus (`SYNC_STAGES` + 3) `PCLK` cycles, usually below 0.1 µs.

**When service is slower.** No data is lost; the bus only slows down:

| Situation | Consequence |
|---|---|
| CMD empty, CRX full | The controller holds SCL (`CTRL_HOLD`). With SMBus, this time counts toward tLOW:CEXT (10 ms per byte) |
| TTX empty, TRX full, `NOSTRETCH = 0` | The target holds SCL (`TGT_HOLD`). With SMBus, this time counts toward tLOW:TEXT (25 ms per transaction) |
| TTX empty, TRX full, `NOSTRETCH = 1` | **Data is lost**: `0xFF` is sent (`TTX_UNF`) or a byte is NACKed (`TRX_OVF`). This is the only case in which the table above is a hard limit |

**When the target must answer a read.** With the recommended method (fill TTX after `TX_REQ`), the target always holds SCL from the ACK of the read address until software loads the first byte. The interrupt latency is therefore added to every read. For example, a latency of 10 µs in Fm makes a 2-byte register read (about 120 µs) 8 % longer.

<a id="s2-18"></a>

## 2.18 Event priority

When several events occur in the same cycle, the IP handles them in the following priority order (highest first):

1. `PRESETn` / soft reset
2. `CTRL.EN = 0`
3. SCL timeout; tLOW:TEXT timeout of the target
4. START / STOP detection (including bus error)
5. Arbitration loss (controller and target)
6. Normal bit/byte events
7. Software commands (`ABORT`, `BUSCLR`, `SMBRST`, FIFO flush)

Other priority rules:

- For `INTR_STAT` and `DMA_STAT.DONE/DENY/END`: a hardware set wins over a software clear.
- For `SMB_ALERT.REQ`: a hardware clear wins over a software write.
- For `SMB_APIN.ALERT`: a hardware set wins over a software clear.
- For `DMA_CTRL.EN`: a hardware clear (channel complete, controller abort with `SEL` = CMD) wins over a software write.
- For the DMA handshake: the acknowledge wins over `CLR`.
- For the CMD FIFO lock: the hardware lock wins over a software `CMD_FLUSH` (section 2.8.11).
- For `TADDR.ADDR0` with `ARP_CTRL.MODE = 3`: hardware is the only owner, so there is no conflict (section 2.29.3).
- For the FIFOs: flush wins over push/pop; a push and a pop in the same cycle are allowed (level unchanged).

<a id="s2-19"></a>

## 2.19 Two clock domains

The IP uses two independent clocks: `PCLK` (apb_clk) for the software side and `I2C_CLK` (i2c_clk) for the I2C bus side. The main reason is that `PCLK` follows the SoC bus clock, which can change frequency or stop, whereas I2C timing needs a fixed time base.

| SoC `PCLK` | One clock: divider set for 400 kHz at 50 MHz | One clock: timeout set to 25 ms at 50 MHz | Two clocks, `I2C_CLK` = 50 MHz |
|---|---|---|---|
| 25 MHz | 200 kHz | 50 ms | 400 kHz, 25 ms |
| 50 MHz | 400 kHz | 25 ms | 400 kHz, 25 ms |
| 100 MHz | 800 kHz, violates Fast-mode | 12.5 ms | 400 kHz, 25 ms |

Software cannot correct the dividers in time when the frequency changes during a transaction, because the timing registers are writable only while `CTRL.EN = 0`. Two clocks also allow `PCLK` to stop while the IP still recognizes its address (section 2.31), and allow each side to detect that the other clock is not running (section 2.19.5).

A small SoC with a single clock sets the parameter `ASYNC_CLK = 0`: the whole IP runs on `PCLK`, `I2C_CLK` and `I2C_RSTn` are ignored, and there is no clock-boundary delay.

### 2.19.1 Domain partitioning

Each block is placed by five criteria, applied in order: **K1** it measures I2C bus time or connects to SCL or SDA → `I2C_CLK`; **K2** it must work while `PCLK` is stopped → `I2C_CLK`; **K3** it communicates with APB, the DMAC, the interrupt controller or SoC logic → `PCLK`; **K4** it must work while `I2C_CLK` is stopped → `PCLK`; **K5** any other block goes to the side with fewer signals across the boundary.

<p align="center"><img src="figures/fig_clk_partition.svg" alt="Figure 2-26 Clock domain partitioning"></p>
<p align="center"><em>Figure 2-26 Clock domain partitioning</em></p>

In Figure 2-26, the gray column gives the deciding criteria. X1 to X7 are the types of path across the boundary: X1 configuration that is stable while the IP runs; X2 register writes with a handshake (section 2.19.2); X3 events (section 2.19.3); X4 single level bits such as `STATUS`; X5 FIFOs; X6 the byte in `TACK.DATA`, stable while it can be read; X7 the soft reset (section 2.19.4).

| Block | Domain | Reason |
|---|---|---|
| Input filters, bus monitor, controller, target, output stage | `I2C_CLK` | All bus time is counted here |
| PEC | `I2C_CLK` | The CRC result decides ACK or NACK within the ninth bit; a round trip between the domains would be too slow |
| SMBus timeouts, ARA, ARP, wake-up, SMBALERT# pin | `I2C_CLK` | Must keep correct time and work while `PCLK` is stopped |
| APB, registers, interrupt logic | `PCLK` | Reading status and clearing interrupts does not wait for `I2C_CLK` |
| Both DMA channels, `status_*` | `PCLK` | The DMAC and SoC logic are synchronous to `PCLK` |
| Four FIFOs | both | Each side accesses the FIFO with its own clock |
| `I2C_CLK` monitor (`CLKMON`) | `PCLK` | Must work when `I2C_CLK` is dead |

- The two clocks can have any frequency and phase relationship. `PCLK` can change frequency while the IP runs, and can stop under the conditions of section 2.16; while `SF_CTRL.CLK_EN = 1`, both are forbidden. `I2C_CLK` must be constant while `CTRL.EN = 1`.
- All timing registers (`TIM_*`, `HS_TIM_*`, `FILTER`, `TIMEOUT`, `BUSIDLE`, `SMB_TLOW`, `RECOV.RSTLOW`) count `I2C_CLK` cycles. Only `CLKMON.LIM` counts `PCLK` cycles.
- `PCLK` has a minimum frequency in two cases:

| When using | Requirement | Example in Fm+ |
|---|---|---|
| Per-byte ACK (`ACKCTL = 1`, section 2.23) | f_PCLK ≥ (`SYNC_STAGES` + 1) · f_SCL, so that every hold of SCL that waits for `TACK` is seen | 3 MHz |
| The sleep and wake-up sequence (section 4.27) | f_PCLK ≥ 8 · f_SCL while `PCLK` runs, so that `STATUS` shows the latest address match in time | 8 MHz |

Data and events that cross between the domains are never lost or corrupted at any frequency ratio. The timing constraints for integration are in section A.8.

### 2.19.2 Register writes: `STATUS.CFG_BUSY`

The timing registers and most registers locked by `CTRL.EN` need no wait, because they are stable while the IP runs. The following registers need a handshake: `CTRL`, `TADDR`, `TCFG`, `HSCFG`, `FILTER`, `TIMEOUT`, `DEVID`, `TACK`, `SMB_ALERT`, `WAKE_CTRL`, `WAKE_STAT`, `CLKGATE`, and with `SAFETY_LVL ≥ 1` also `SF_CTRL`, `SF_INJ`, `SF_STAT`, `SF_TEST`. `BUSMON[10:8]` crosses without a handshake, bit by bit; section 2.14 gives the rule for writing it. `FILTER` is in the list although it is locked while `EN = 1`: the filter also runs while `EN = 0`, so its value is in use at the moment of the write.

<p align="center"><img src="figures/fig_cdc_cfg.svg" alt="Figure 2-27 Two consecutive register writes across the clock boundary"></p>
<p align="center"><em>Figure 2-27 Two consecutive register writes across the clock boundary</em></p>

In Figure 2-27, `I2C_CLK` is three times slower than `PCLK`. At "write 1" the write of W0 completes on APB and `CFG_BUSY` becomes 1. At "takes effect" the `I2C_CLK` side starts to use W0. The second write has started in the meantime; it is held with `PREADY = 0` until the answer of the first one has returned. Just before "write 2", `CFG_BUSY` is 0 for one cycle and W1 is accepted; then `CFG_BUSY` becomes 1 again until W1 has crossed as well. The steps for one write are:

1. The write completes on APB without wait states. The new value can be read back immediately. `STATUS.CFG_BUSY` becomes 1 in the next cycle.
2. The `I2C_CLK` side takes the value and responds; `CFG_BUSY` returns to 0.
3. While `CFG_BUSY = 1`, every other write is held with `PREADY = 0`, except writes to `INTR_STAT`, `INTR_EN`, `INTR_TEST`, `FIFO_CTRL`, `CSTAT`, `ARP_STAT`, `DMA_*`, `DMA1_*`, `CLKMON`, `SMB_APIN`, `SF_KEY`, `SF_FSTAT`, `SF_IEN` and `SF_CECNT`. The order of a `CTRL` write followed by a `CMD` write is therefore always preserved. Reads are not held.

Software does not need to check `CFG_BUSY` before a write. Maximum wait while both clocks run:

| Case | Maximum | `PCLK` = 200 MHz, `I2C_CLK` = 50 MHz, `SYNC_STAGES` = 2 |
|---|---|---|
| No FIFO is being flushed | (`SYNC_STAGES` + 2) `I2C_CLK` cycles + (`SYNC_STAGES` + 1) `PCLK` cycles | 95 ns |
| The write contains `CMD_FLUSH` or `TTX_FLUSH`, or hardware is flushing a FIFO (after an aborted transfer, or because of `TTX_ACLR`) | (`FIFO_DEPTH` + `TFIFO_DEPTH` + 2 × `SYNC_STAGES` + 7) `I2C_CLK` cycles + (2 × `SYNC_STAGES` + 3) `PCLK` cycles | 0.90 µs with two FIFOs of depth 16; 1.54 µs with depth 32 |

Hardware flushes a FIFO one entry at a time, and the flush of TTX can follow directly after that of CMD, so the second case adds up both depths. `CLKMON.LIM` must be longer than this case (section 4.28).

> **Note:** In the very read of `STATUS` that shows `CFG_BUSY = 0`, the other level bits can still have the old value. Every later read sees the levels that the write changes directly: `TACK.HOLD`, `STATUS.CTRL_WAIT` after `CMD_FLUSH`, `WAKE_STAT`. To see the result of a write in `STATUS`, therefore, wait for `CFG_BUSY = 0` and then read `STATUS` once more. A level that depends on bus activity, for example `CTRL_ACTIVE` and `CTRL_WAIT` after `ABORT`, changes when that activity has finished.

### 2.19.3 Events, status and FIFOs

<p align="center"><img src="figures/fig_cdc_event.svg" alt="Figure 2-28 Event transfer to PCLK"></p>
<p align="center"><em>Figure 2-28 Event transfer to PCLK</em></p>

In Figure 2-28, the target receives a frame of one address entry. The `TADDR` event starts a transfer to `PCLK`. The `TSTOP` event occurs while that transfer is still running, so it waits and goes with the next one; it reaches `INTR_STAT` later, but it is not lost. The first dashed line shows the order that software can rely on: the address entry is visible in the TRX FIFO before `INTR_STAT.TADDR` is set, and the end entry before `INTR_STAT.TSTOP`.

- No event is lost. An event that occurs while a handshake is in progress is accumulated and sent with the next one. Two occurrences of the same event in one transfer merge into one, consistent with the flag semantics of `INTR_STAT`.
- A CRX or TRX entry is always visible no later than the event generated with it. When software sees `TSTOP`, the end entry is already in TRX. This holds at any clock ratio.
- `STATUS.CTRL_ACTIVE` and `STATUS.TGT_ACTIVE` return to 0 only after every event of that transfer is in `INTR_STAT` and its cause is in `CSTAT`. Software that sees `CTRL_ACTIVE = 0` can therefore clear old events without missing a late one. `STATUS.CTRL_WAIT` follows the same rule when the wait for the bus ends with `BUS_TOUT` or `ABORT`; when the START is on the bus, or when `CMD_FLUSH` has dropped the command, it returns to 0 at once.
- `STATUS`, `SMB_APIN.LINE` and `BUSMON[3:0]` are bit-by-bit synchronized copies that lag by a few `PCLK` cycles. In the other direction, the direct-control bits `BUSMON[10:8]` (section 2.14) reach the SCL and SDA pins after a few `I2C_CLK` cycles.
- A read of `CRXDATA` or `TRXDATA` while the corresponding FIFO is being flushed returns `PSLVERR` as for an empty FIFO; it is not held (section 2.5.3).

### 2.19.4 Reset of the two domains

<p align="center"><img src="figures/fig_cdc_srst.svg" alt="Figure 2-29 Soft reset across the two domains"></p>
<p align="center"><em>Figure 2-29 Soft reset across the two domains</em></p>

In Figure 2-29, software writes `CTRL.SWRST = 1` while the controller is sending. At "I2C in" the `I2C_CLK` side enters reset, which releases SCL (`scl_oe_o` = 0) and clears the read position of the CMD FIFO. Only then, at "PCLK in", is the `PCLK` side reset and the write position cleared. The `I2C_CLK` side leaves reset first ("I2C out"), then the `PCLK` side ("PCLK out"); `CTRL.SWRST` reads 0 from that moment.

- **Soft reset** (`CTRL.SWRST`): `SWRST` reads as 1 until both domains have been reset, which takes a few cycles of each clock. The I2C side enters reset first. If the `PCLK` side were reset first, a running controller would read stale commands from the CMD FIFO and send them on the bus.
- While `SWRST = 1`: every write is held, except writes to `CLKMON`; reads of `CRXDATA` and `TRXDATA` return `PSLVERR`; the I2C side generates no interrupt.
- **Hardware reset**: `PRESETn` and `I2C_RSTn` must both be asserted in every hardware reset. Their skew and release order are free. Resetting only one domain is not allowed.

### 2.19.5 When a clock is not running

| | `PCLK` stopped | `I2C_CLK` stopped according to the rules (section 2.16.1) | `I2C_CLK` lost |
|---|---|---|---|
| The IP answers its address | Yes | No: the IP is disabled | No |
| The I2C bus is released after tTIMEOUT | Yes | The IP does not hold the bus | No, a reset is needed |
| Register read | Illegal | Yes | Yes |
| Register write | Illegal | Restart the clock first | `PSLVERR` after a bounded time; at once while `STALL = 1` |

A write that waits for `I2C_CLK` must never hang the APB bus. The `CLKMON` register sets the limit: when a handshake takes longer than `16 × LIM` `PCLK` cycles, the waiting write ends with `PSLVERR = 1` and the IP reports a lost clock. The limit must be longer than the maximum wait of section 2.19.2; section 4.28 gives the formula. If it is too small, a normal write is also taken as a lost clock.

<p align="center"><img src="figures/fig_cdc_lost.svg" alt="Figure 2-30 I2C_CLK stops while a write is crossing the boundary"></p>
<p align="center"><em>Figure 2-30 I2C_CLK stops while a write is crossing the boundary</em></p>

In Figure 2-30, `LIM = 1`. W0 is applied when the clock runs again. W1 and W2 receive `PSLVERR` and have no effect.

- `CLKMON.LOST` becomes 1 and stays set until software clears it. The event `INTR_STAT.CLK_LOST` is set at the same time and drives `irq_err_o` and `irq_o` like every other error event. The two bits are cleared separately.
- `CLKMON.STALL` is 1 while the clock has not yet restarted, whether a write or the background check detected the loss; during that time every write that needs the I2C side returns `PSLVERR` immediately and has no effect at all: `CMD` and `TTXDATA` accept no entry, and the commands in `CTRL` are not executed.
- **Background check** (`CLKMON.BG_EN = 1`, the reset value). While `CTRL.EN = 1`, the `PCLK` side sends a check signal to the `I2C_CLK` side and waits for the answer, once every `16 × LIM` `PCLK` cycles. A lost clock is therefore found within `32 × LIM` `PCLK` cycles, also when software writes nothing. With the reset value at 100 MHz this is 82 µs. The check does not set `CFG_BUSY` and delays no write. A write that crosses the boundary is supervised as well.
- With `BG_EN = 0`, or while `CTRL.EN = 0`, only a write detects a lost clock.
- `CLKMON` detects a clock that is not running; it does not measure frequency. The monitoring is useful only when `PCLK` and `I2C_CLK` have independent sources.

<a id="s2-20"></a>

## 2.20 SMBus and PMBus

**SMBus** is a protocol built on I2C for system management: batteries, power supplies, fans, sensors. It adds fixed packet formats, an error-check byte (PEC), time limits, a way for a target to signal that it needs service (ARA) and an address assignment mechanism (ARP). **PMBus** is a command set for power converters that runs on SMBus. The IP follows SMBus 3.3 and PMBus 1.3 Parts I and II. AVSBus (PMBus Part III) is not an I2C bus and is not supported.

`SMB_CTRL.SMBUS = 1` enables the SMBus functions. With `SMBUS = 0`, the IP is a plain I2C device. The following table shows what hardware does:

| Protocol | Controller role | Target role |
|---|---|---|
| Quick Command | Address + STOP command (write), `CMD.QUICK` (read) (section 2.21.5) | `QUICK` event, `TCFG.QUICK_RD` (section 2.25.4) |
| Send/Receive Byte, Write/Read Byte, Word, 32, 64 | Ordinary commands, hardware PEC (section 2.22) | Per-byte ACK (section 2.23), hardware PEC |
| Block Write, Block Read, Block Process Call | `CMD.BLK` (section 2.21.3) | Software handles the byte count; hardware PEC |
| Process Call | Ordinary commands with an Sr | Sr entry in TRX, then TTX is loaded |
| Host Notify | Ordinary commands to `0x08`, no PEC | Set an address slot to `0x08` |
| Alert Response | Read command to `0x0C` | Hardware responds (section 2.28) |
| SMBALERT# pin | Hardware raises an interrupt and wakes up the system (section 2.35) | Hardware pulls and releases the line (section 2.35) |
| ARP | Software runs the ARP controller with ordinary commands | Hardware (section 2.29) |
| PMBus Group Command | Ordinary commands with an Sr between packets (section 2.22.2) | Execute the command on the end entry |
| PMBus Zone Read / Zone Write | Ordinary commands to `0x28` / `0x37`, `SMB_CTRL.ZONE_PEC` | Address slots `0x28`, `0x37`; target arbitration (section 2.24) |
| Time limits | Hardware (section 2.26) | Hardware (section 2.26) |

Addresses defined by the two standards: Host `0x08`, Alert Response `0x0C`, Zone Read `0x28`, Zone Write `0x37`, Device Default `0x61`. The software sequence for each protocol is given in sections 4.20 and 4.21.

<a id="s2-21"></a>

## 2.21 Extended controller commands

In the basic command model (section 2.8.1), each byte on the bus needs one CMD entry, and software marks the last byte itself. For a block of 255 bytes, software must build 255 commands. The extended commands let **one** command describe many bytes and leave the byte count, the PEC, the NACK of the last byte and the STOP to hardware.

### 2.21.1 Command format

A CMD FIFO entry is 17 bits wide. Bits [12:0] have the meaning given in section 2.8.1; a command with bits [16:13] = 0 is a basic command as described there.

| Bit | Name | Description |
|---|---|---|
| [13] | `PEC` | Single-byte command: this byte is the PEC. Command with `CNT`/`BLK`: add one PEC byte after the last data byte |
| [14] | `CNT` | Multi-byte command, `N = DATA`; 0 means 256 |
| [15] | `BLK` | Block command: a byte count is present on the bus |
| [16] | `QUICK` | Quick Command read |

In a multi-byte command, `NAKOK` applies to each transmitted byte. `NACK` and `STOP` apply to the **last byte** of the command, including the PEC byte.

### 2.21.2 Multi-byte commands (`CNT`)

`N` is 1 to 255 in `DATA`; for 256 bytes write `DATA = 0`. Do not add 256 to a command value: that sets bit 8 (`START`) and causes `CMD_ERR` (E6).

- **Write** (`READ = 0`): the command itself produces no byte on the bus. The next N entries of the CMD FIFO are **raw data**: only bits [7:0] are used, and the entries are not checked as commands. Software must write bits [16:8] of these entries as 0. An 8-bit write to `CMD` guarantees this, so a DMAC can copy directly from a byte buffer. This is the only case in which an access narrower than 32 bits is useful (section 3.1.1).
- **Read** (`READ = 1`): the controller receives N bytes and ACKs every byte except the last one (if `NACK` or `STOP`). Software writes a single CMD entry for the whole read.
- CMD empty within the raw data: the controller holds SCL and sets `CMD_STALL`, as in section 2.8.2. CRX full: the controller holds SCL before the next byte.
- `CTRL.CMD_FLUSH` does not cancel a multi-byte command in progress; the controller still waits for all N entries. To stop in the middle, use `CTRL.ABORT`.

### 2.21.3 Block commands (`BLK`)

The SMBus block protocols put a **byte count** before the data.

<p align="center"><img src="figures/fig_block_write.svg" alt="Figure 2-31 Block Write with PEC"></p>
<p align="center"><em>Figure 2-31 Block Write with PEC</em></p>

<p align="center"><img src="figures/fig_block_read.svg" alt="Figure 2-32 Block Read with PEC"></p>
<p align="center"><em>Figure 2-32 Block Read with PEC</em></p>

In Figure 2-31, one `BLK` command plus N raw data entries produce the byte count, N data bytes and the PEC. In Figure 2-32, the controller takes the number of bytes from the byte count sent by the target, and NACKs only the PEC byte.

- **Write**: the controller sends `DATA = N` (0–255) as the byte count, then N raw data entries, then the PEC if `PEC = 1`.
- **Read**: the controller receives the byte count N, writes it to CRX like data, receives N more bytes, then the PEC if `PEC = 1`. Software does not need to know N in advance.

| Block read case | Behavior |
|---|---|
| `1 ≤ N ≤ BLK_MAX` | ACK the byte count, receive N bytes |
| `N = 0`, `PEC = 1` | ACK the byte count, receive the PEC |
| `N = 0`, `PEC = 0` | The byte count is the last byte: `NACK`/`STOP` of the command apply to it |
| `N > BLK_MAX` | NACK the byte count, STOP, set `CSTAT.BLK_ERR`, flush CMD, `CMPL` |

`SMB_CTRL.BLK_MAX` protects the software buffer against a target that sends a wrong byte count.

### 2.21.4 `CXFER` register

When the controller leaves the bus, `CXFER.BYTES` receives the number of data bytes ACKed (write) or received (read) since the last address byte. `CXFER.BLKLEN` receives the byte count of the most recent block read. The byte count is included in `BYTES`; addresses and the PEC are not. On `CSTAT.NACK_DATA`, software reads `BYTES` to find out which byte the target refused.

### 2.21.5 Quick Command read (`QUICK`)

A Quick Command is a transaction with only an address byte: the R/W bit is the information itself, for example "on" and "off". The write form uses an ordinary address + STOP command. The read form needs hardware support, because after it ACKs a read address the target starts to transmit data.

<p align="center"><img src="figures/fig_quick_read.svg" alt="Figure 2-33 Quick Command read"></p>
<p align="center"><em>Figure 2-33 Quick Command read</em></p>

As Figure 2-33 shows, the controller sends the STOP immediately after the ACK bit, without reading any byte.

Legal command: `START = STOP = QUICK = 1`, `READ = 0`, `DATA[0] = 1`. `QUICK = 1` with a write address (`DATA[0] = 0`) is a command error (E7): the write form does not need the bit. SMBus requires the target to leave SDA released in the first data bit. If the target does not comply and sends a 0, the STOP cannot occur. The controller then reads the rest of the byte, NACKs it, sends a STOP, discards the byte (nothing is written to CRX) and sets `CSTAT.QUICK_ERR`, followed by `CMPL`.

With `QUICK = 0`, a read address + STOP command makes the controller read one dummy byte before the STOP. The dummy byte is discarded: it is not written to CRX and does not count in `CXFER.BYTES`.

### 2.21.6 Additional command rules

These rules extend the table in section 2.8.7, and errors are handled in the same way. E1–E5 also apply to multi-byte commands.

| # | `CMD_ERR` condition |
|---|---|
| E6 | `START = 1` together with `PEC`, `CNT` or `BLK` |
| E7 | `QUICK = 1` without `START` or `STOP`, with `READ = 1`, or with `DATA[0] = 0` |
| E8 | `CNT = BLK = 1` |
| E9 | `PEC = 1` or `BLK = 1` while `SMB_CTRL.SMBUS = 0` |

<a id="s2-22"></a>

## 2.22 PEC

The PEC (Packet Error Code) is a CRC byte at the end of a packet. The receiver recomputes the CRC and compares it, which detects bit errors on the bus that the ACK cannot detect.

### 2.22.1 Calculation

CRC-8, polynomial `x⁸ + x² + x + 1` (`0x07`), initial value 0, most significant bit first, no inversion. The check value of the ASCII string `123456789` is `0xF4`. Every byte on the bus is included, including the address byte and its R/W bit. ACK/NACK bits, START and STOP are not included.

The CRC is calculated directly from the bus, so it is the same in the controller role and in the target role.

### 2.22.2 Where the calculation starts

| Event | CRC |
|---|---|
| START | cleared to 0 |
| Sr, read address byte (R/W = 1) | continues |
| Sr, write address byte (R/W = 0) | restarts from this address byte |
| Sr, address `0x28` read with `SMB_CTRL.ZONE_PEC = 1` | restarts from this address byte |
| Sr after a START byte or an Hs controller code | restarts from this address byte |

The third rule makes a PMBus Group Command work without any configuration: each packet has its own PEC, computed from the address of that packet.

<p align="center"><img src="figures/fig_group_pec.svg" alt="Figure 2-34 PEC in a Group Command"></p>
<p align="center"><em>Figure 2-34 PEC in a Group Command</em></p>

Figure 2-34 shows two packets for two devices, joined by an Sr. Each packet carries its own PEC, and both devices execute their command at the STOP.

### 2.22.3 Controller

<p align="center"><img src="figures/fig_pec_write.svg" alt="Figure 2-35 Write Word with PEC"></p>
<p align="center"><em>Figure 2-35 Write Word with PEC</em></p>

<p align="center"><img src="figures/fig_pec_read.svg" alt="Figure 2-36 Read Byte with PEC"></p>
<p align="center"><em>Figure 2-36 Read Byte with PEC</em></p>

- **Transmit** (`PEC = 1`, `READ = 0`; Figure 2-35): the byte sent is the current CRC; `CMD.DATA` is ignored. A NACK from the target on the PEC byte is reported as a data NACK (`CSTAT.NACK_DATA`).
- **Receive** (`PEC = 1`, `READ = 1`; Figure 2-36): after the PEC byte the CRC must be 0. Otherwise `CSTAT.PEC_ERR` and `INTR_STAT.PEC_ERR` are set, and `PEC_STAT` holds the calculated and received values. The transfer still ends normally. The PEC byte is written to CRX with `CRXDATA.PEC = 1`.

### 2.22.4 Target

- **Transmit**: a TTX entry with `TTXDATA.PEC = 1` makes the target send the current CRC. This entry is also the last entry.
- **Receive with per-byte ACK** (section 2.23): software gives the position of the PEC byte in `TACK.PEC`. A correct PEC is ACKed; a wrong PEC is NACKed and sets `PEC_ERR`.
- **Receive without per-byte ACK** (`TCFG.ACKCTL = 0`): the target does not know which byte is the PEC and ACKs every byte. The end entry has `TRXDATA.PEC = 1` if the CRC of the packet sent **to the IP** was 0 at the end of that packet. Software checks this bit before it executes the command. The drawback is that the controller receives no NACK when the PEC is wrong.

**The result belongs to the packet, not to the transaction.** In a Group Command, other packets can follow the packet of the IP, and the CRC of the last packet says nothing about the packet of the IP. The hardware therefore stores the result at the Sr or STOP that ends each packet addressed to the IP and keeps it until it writes the end entry.

<p align="center"><img src="figures/fig_group_pec_bad.svg" alt="Figure 2-37 Group Command with a wrong PEC in the packet of the IP"></p>
<p align="center"><em>Figure 2-37 Group Command with a wrong PEC in the packet of the IP</em></p>

In Figure 2-37, the packet to the IP (`0x5A`) carries a wrong PEC and the packet to `0x5B` a correct one. The result 0 is stored at the Sr. The CRC is 0 again at the STOP, but the end entry has `PEC = 0`, so software does not execute the command.

| Entry in TRX | `TRXDATA.PEC` |
|---|---|
| `TAG = 10`, `DATA = 0x00` | Result of the last packet addressed to the IP |
| `TAG = 10`, `DATA` not `0x00` | 0: the packet is incomplete or has lost a byte (section 2.9.2) |
| `TAG = 11` | Result of the previous packet addressed to the IP in this transaction, 0 if there was none or if the transaction has already lost a byte. It is needed only when one Group Command contains packets for two addresses of the IP |
| `TAG = 01` | 0 |
| `TAG = 00` (data) | With per-byte ACK and `TACK.PEC = 1`: 1 if this byte is the PEC and it is correct. Otherwise 0 |

A packet runs from a START, or from an Sr with a write address, to the next Sr with a write address, or to the STOP. An Sr with a read address continues the packet, so for a write-then-read the `TAG = 11` entry normally shows 0; ignore it.

<a id="s2-23"></a>

## 2.23 Per-byte ACK in the target

In the basic mode, the target ACKs every byte while TRX has room. SMBus and PMBus require more: the target must NACK a command code that it does not support, and must NACK a wrong PEC. Only software knows which command codes are valid and how long the packet is. `TCFG.ACKCTL = 1` lets software see the byte **before** the target responds.

<p align="center"><img src="figures/fig_tack_hold.svg" alt="Figure 2-38 SCL held before the ACK bit"></p>
<p align="center"><em>Figure 2-38 SCL held before the ACK bit</em></p>

In Figure 2-38, the target holds SCL after the eighth bit. Software reads `TACK.DATA` and writes `TACK`, and the target then sends an ACK or a NACK.

When all 8 bits of a data byte have been received:

1. If automatic ACKs remain (`TCFG.ACKCNT` directly after a write address, or `TACK.CNT`): the byte is handled as in section 2.9.3 and the counter is decremented. SCL is not held.
2. If this byte has been declared as the PEC: ACK when the CRC is 0, otherwise NACK and set `PEC_ERR`.
3. If `LAST` has been declared, or the PEC byte has passed: NACK.
4. Otherwise: hold SCL low, set `TACK.HOLD = 1`, place the received byte in `TACK.DATA`, raise the `TACK_REQ` event and wait for a write to `TACK`.

| Write to `TACK` | Result |
|---|---|
| `NACK = 1` | NACK this byte and every byte until S/Sr/P. Nothing is written to TRX |
| `NACK = 0` | ACK this byte and write it to TRX. The next `CNT` bytes are ACKed automatically; after them comes the PEC byte (`PEC = 1`), the end of the packet (`LAST = 1`), or another hold (both 0) |

<p align="center"><img src="figures/fig_tgt_pec_rx.svg" alt="Figure 2-39 Target receiving a Write Word with PEC"></p>
<p align="center"><em>Figure 2-39 Target receiving a Write Word with PEC</em></p>

In Figure 2-39, software intervenes only once, at command code `0x21`: it writes `TACK = 0x0202` (`CNT = 2`, `PEC = 1`). Hardware ACKs the two data bytes and checks the PEC.

- An ACK written while TRX has no room (fewer than two free entries) is sent at once; the byte is then held and SCL is stretched **after** the ninth pulse until TRX has room, as in section 2.9.4.
- The data bytes of a general call are handled in the same way as those of a normal write.
- `NOSTRETCH` and `TNACK` are sampled when the eighth bit ends. Changing them while `TACK.HOLD = 1` does not end the hold and does not change the decision; only a write to `TACK`, a timeout, `EN = 0` or `SWRST` does.
- The address byte is always ACKed by hardware.
- `ACKCTL` is ignored in Hs-mode, where the standard allows clock stretching only after the ACK bit, and when `NOSTRETCH = 1`.
- `TNACK = 1` has priority: the byte is NACKed and SCL is not held.
- The hold time counts towards tLOW:TEXT (section 2.26).

**Late `TACK`.** Software can write `TACK` after the target has stopped holding the byte, because a timeout has occurred or because the controller has moved on to another frame. The IP does not store the write for later use, and does not know which byte the write was meant for. It only examines whether the target holds a byte at the very moment when the write is applied in the `I2C_CLK` domain:

| When the write is applied | Result |
|---|---|
| `HOLD = 0`: a timeout has occurred, waiting for S/Sr/P, receiving a byte of a new frame, idle, or the byte already has a decision | The write is dropped. No `PSLVERR`, no event, no effect on any byte or frame |
| `HOLD = 1`: the target holds a byte, even a byte of a new frame | The write is accepted and applied to the byte that is held **now** |

- If a timeout falls in the same cycle as the write, the timeout has priority and the write is dropped.
- The second row is the only exception in which a late decision takes effect: the new frame also holds a byte, and the decision meant for the old byte is applied to the new one. Software must avoid this case.
- `HOLD` reads 0 after the write, whether the write was accepted or dropped. To tell the two apart, check `INTR_STAT.TEXT_TOUT` and `INTR_STAT.SCL_TOUT`.

Rules for software:

1. Read `TACK`, decide from the `DATA` of that very read, and write `TACK` in the same interrupt service.
2. If the decision has to be deferred (for example to a task), do the following right before the write: read `TACK` again, then read `INTR_STAT`. Write only if `HOLD = 1` and neither `TEXT_TOUT` nor `SCL_TOUT` has been set since `DATA` was read. The write must follow the second read within 9 SCL cycles. This limit is safe, because after a timeout the next hold needs at least one address byte and one data byte, that is 18 SCL cycles.
3. On `TEXT_TOUT` or `SCL_TOUT`: drop the pending decision and return the packet state of the software to the start of a packet.

<a id="s2-24"></a>

## 2.24 Target arbitration

Several targets can respond to the same address: Alert Response, ARP Get UDID, PMBus Zone Read. Each target must then compare the SDA level that it drives with the level on the bus, as two competing controllers do in section 2.8.8.

<p align="center"><img src="figures/fig_tgt_arbitration.svg" alt="Figure 2-40 Target losing arbitration"></p>
<p align="center"><em>Figure 2-40 Target losing arbitration</em></p>

In Figure 2-40, the IP sends a 1 but sees SDA = 0. It releases the bus within that bit, and the other target is not disturbed.

- The target **loses** when it is sending a 1 and SDA is 0 at the rising edge of SCL.
- For the first bit after a 7-bit read address only, the target decides at the next falling edge of SCL. SDA low in this bit can also mean that the controller creates the STOP of a Quick Command read; in that case only `QUICK` is set (section 2.25.4).
- On a loss: release SDA and SCL, wait for S/Sr/P, set `INTR_STAT.TARB_LOST`, and flush TTX if data from TTX is being sent. For the Device ID, `TARB_LOST` is set but TTX is not flushed. For ARA and ARP, hardware handles the loss itself: `TARB_LOST` is not set and TTX is not flushed.
- The check covers every byte that the target sends in F/S-mode, including the Device ID and the PEC. There is no check in Hs-mode.

On a bus with only one target at each address, `TARB_LOST` does not appear in normal operation. If it does, two devices share an address, or the controller sent a STOP or Sr in the middle of a read byte, or a fault pulls SDA low.

<a id="s2-25"></a>

## 2.25 Target addresses

### 2.25.1 Four address slots with masks

| Slot | Address | Mask |
|---|---|---|
| 0 | `TADDR.ADDR0`, `ADDR0_EN` | `TMASK.MASK0` |
| 1 | `TADDR.ADDR1`, `ADDR1_EN` | `TMASK.MASK1` |
| 2 | `TADDR2.ADDR2`, `ADDR2_EN` | `TMASK.MASK2` |
| 3 | `TADDR2.ADDR3`, `ADDR3_EN` | `TMASK.MASK3` |

Slot n matches when `ADDRn_EN = 1`, `((A ^ ADDRn) & ~MASKn) = 0`, and A is outside the ranges `0x00`–`0x07` and `0x78`–`0x7F`. A mask bit of 1 means "do not compare this bit", so one slot can accept a range of addresses, for example to emulate a multi-page EEPROM. If several slots match, the lowest-numbered slot wins. `TSTAT.SLOT` gives the slot; `TSTAT.MATCH_ADDR` and the TRX entry give the address actually received. The Device ID sequence (section 2.9.7) accepts all four slots.

### 2.25.2 Decoding priority

1. Device ID (`0xF8`, `0xF9`).
2. ARP: `0x61` when `ARP_CTRL.MODE ≠ 0`.
3. Alert Response: `0x0C` when `SMB_CTRL.ARA_EN = 1`. A read is ACKed only while `SMB_ALERT.REQ = 1`; a write is always NACKed.
4. General call.
5. The four 7-bit slots.
6. The 10-bit address.

Items 2 and 3 apply only when `SMB_CTRL.SMBUS = 1`. While they are disabled, `0x61` and `0x0C` are ordinary addresses that can be placed in a slot.

### 2.25.3 10-bit addressing

<p align="center"><img src="figures/fig_addr10.svg" alt="Figure 2-41 Read from a target with a 10-bit address"></p>
<p align="center"><em>Figure 2-41 Read from a target with a 10-bit address</em></p>

As Figure 2-41 shows, a write sends two address bytes; after the Sr, only the first byte is repeated with R/W = 1.

**Target**: set `TADDR10.EN = 1` and `TADDR10.ADDR`.

| Byte on the bus | Condition | Response |
|---|---|---|
| `11110 A9 A8 0` | the two upper bits match | ACK; wait for the second byte |
| `A[7:0]` | match | ACK; write the address entry `{TAG, 11110 A9 A8 0}` to TRX; `TADDR`; receive data |
| `A[7:0]` | no match | NACK |
| Sr, `11110 A9 A8 1` | already selected in the same transaction | ACK; write the entry `{11, 11110 A9 A8 1}`; `TADDR`; transmit data |
| `11110 xx 1` | not selected | NACK |

The second address byte is not written to TRX. `TSTAT.A10 = 1` when the most recent address was a 10-bit address.

The bus can have another 10-bit device with the same `A9 A8`. The target then ACKs the first byte and NACKs the second one, and writes no entry and sets no event. Every START or Sr begins a new address decode, so a 10-bit address that does not match or is cut off does not affect the next frame.

The "already selected" state is kept across an Sr. It ends with any address byte other than a matching `11110 A9 A8 1`, and whenever the transaction ends: STOP, bus free, `SCL_TOUT`, `CTRL.EN = 0` or a soft reset. States that do not belong to the 10-bit address are kept across an Sr according to their own rules: the Device ID sequence (section 2.9.7), `TAG = 11` (section 2.9.2), the end entry and `TSTOP` (section 2.9.9), the PEC result of the previous packet (section 2.22), an accepted Get UDID command (section 2.29).

**Controller**: there is no special mode. Software sends the bytes above with ordinary commands: `0x1F0 | (A[9:8] << 1)`, `A[7:0]`, and for a read also `0x1F1 | (A[9:8] << 1)`. A NACK on the second byte is reported as `CSTAT.NACK_DATA`.

### 2.25.4 Quick Command

The `INTR_STAT.QUICK` event is set when S/Sr/P follows the ACK bit of a 7-bit address directly, with no data bit. 10-bit addresses and the general call do not create this event: a general call without data (`S 0x00 A P`) creates only the address entry, the end entry and `TSTOP`.

- **Write**: the target does not hold SCL, so the STOP can always occur.
- **Read**: with TTX empty, the target normally holds SCL to wait for data, which prevents the controller from sending the STOP. With `TCFG.QUICK_RD = 1`, if TTX is empty after a read address that follows a **START**, the target releases both lines in the first byte (equivalent to sending `0xFF`). A read address that follows an **Sr** is not affected: the target holds SCL and sets `TX_REQ` as usual.

As a consequence, with `QUICK_RD = 1` the data for the Receive Byte protocol must be loaded into TTX beforehand. If the controller reads a whole byte while TTX is empty, it receives `0xFF` and `TTX_UNF` is set.

**Data loaded in advance and the Quick Command read.** If TTX already holds a byte when the read address arrives, the target sends the first bit of that byte at once, because it cannot know yet whether the controller wants a Quick Command or a Receive Byte:

| MSB of the byte loaded in advance | Result of the Quick Command read |
|---|---|
| 1 | The STOP can occur. `QUICK` is set and the byte is lost; software flushes TTX |
| 0 | The target pulls SDA low, the controller cannot create the STOP and has to read the whole byte. The controller of the IP reports `CSTAT.QUICK_ERR` |

For an address that must answer a Quick Command read, therefore, set `QUICK_RD = 1`, and keep TTX empty or load in advance only bytes with MSB = 1. Do not use one address for both a Quick Command read and a Receive Byte with arbitrary data.

### 2.25.5 Always ACK own address (`TCFG.AACK`)

SMBus requires a device to ACK its own address even when it is busy. With `NOSTRETCH = 0` this is always the case (section 2.9.1). With `NOSTRETCH = 1` and insufficient room in TRX, `AACK = 1` replaces the address NACK with: ACK the address, set `TRX_OVF`, then NACK every written byte or send `0xFF` for every read byte. The rest of the transaction leaves no other trace in TRX, `TSTAT` or `INTR_STAT`. If this address comes after an Sr, in a transaction in which the target has already been addressed, the end entry of that transaction has bit 7 = 1 (section 2.9.2).

<a id="s2-26"></a>

## 2.26 SMBus timeouts and STOP after a timeout

I2C allows SCL to be held for any length of time. SMBus does not: a device that holds the bus for too long must release it, and the controller must end the transaction with a STOP. The IP measures four intervals, all with `I2C_CLK`.

### 2.26.1 Counters

| Counter | Counts while | Cleared by | Threshold | Event |
|---|---|---|---|---|
| tTIMEOUT | SCL is continuously low | SCL high | `TIMEOUT.TOUT_VAL` | `SCL_TOUT` |
| Stuck SDA (`RECOV.SDA_TOUT_EN = 1`) | SDA is low and SCL is continuously high | SDA high or an SCL edge | `TIMEOUT.TOUT_VAL` | `SDA_TOUT` |
| tLOW:TEXT (`TEXT_EN = 1`) | A target stretches SCL | START from a free bus, STOP | `SMB_TLOW.TEXT` × 256 | `TEXT_TOUT` |
| tLOW:CEXT (`CEXT_EN = 1`) | The IP controller stretches SCL | START, end of the ninth pulse of each byte, STOP | `SMB_TLOW.CEXT` × 256 | `CEXT_TOUT` |

<p align="center"><img src="figures/fig_low_extend.svg" alt="Figure 2-42 Accumulated SCL stretching"></p>
<p align="center"><em>Figure 2-42 Accumulated SCL stretching</em></p>

In Figure 2-42, tLOW:TEXT accumulates over the whole transaction and tLOW:CEXT over one byte.

- The stuck-SDA counter is an I2C function: it works with `SMB_CTRL.SMBUS = 0` and with `SMBUS_EN = 0`, and does not depend on `TIMEOUT.TOUT_EN`. The other two extended counters need `SMBUS = 1`.
- A new `TOUT_VAL` takes effect from the next count. `SMB_TLOW` is locked while `EN = 1`.
- tLOW:TEXT, controller role: counts the cycles in which the IP has released SCL but SCL is still low. Target role: counts the cycles in which the IP target holds SCL.
- tLOW:CEXT: counts the cycles in which the controller holds SCL because CMD is empty or CRX is full (`STATUS.CTRL_HOLD`).

**Choice of `SMB_TLOW.TEXT`.** The limit of the standard is 25 ms. The two roles need margins in opposite directions:

- Target role: the counter limits the stretching of the IP itself. The threshold must be **below** 25 ms, so that the IP releases SCL before it breaks the standard. The reset value of 24 ms leaves 1 ms.
- Controller role: the counter judges other devices. It also counts the rise time of SCL and the delay of the filter, about `t_r + LAT × T` for each SCL pulse, although no target stretches there. A threshold that is too low therefore reports a legal target. To avoid this for a transaction of N bytes, address bytes included: `TEXT ≥ (25 ms + 9 × N × (t_r + LAT × T)) / (256 × T)`, rounded up.
- Example at 100 MHz, Standard-mode, t_r = 1 µs, `LAT = 8`, N = 257: the additional part is 2.5 ms, so the threshold is 27.5 ms, `TEXT = 0x29F6`.
- If the IP uses both roles, keep 24 ms: the rule for the target is mandatory. `TEXT_TOUT` in the controller role can then come up to `1 ms + 9 × N × (t_r + LAT × T)` earlier than the standard allows a target to stretch. This matters for long blocks on a bus with a long rise time.

### 2.26.2 Response

| Role | Event | `RECOV.TOUT_STOP = 0` | `RECOV.TOUT_STOP = 1` |
|---|---|---|---|
| Controller | `SCL_TOUT` | Release the bus at once, no STOP, no `CMPL` | STOP after the current byte |
| Controller | `TEXT_TOUT`, `CEXT_TOUT` | Report the event only | STOP after the current byte |
| Target | `SCL_TOUT` | Release the bus, return to idle, write the end entry `0x01` to TRX (section 2.9.9) | same |
| Target | `TEXT_TOUT` | Release the bus, wait for S/Sr/P, flush TTX if answering a read with data from TTX (section 2.9.5) | same |
| Any | `SDA_TOUT` | Report the event only; software runs a bus clear | same |

<p align="center"><img src="figures/fig_timeout_stop.svg" alt="Figure 2-43 STOP after a timeout"></p>
<p align="center"><em>Figure 2-43 STOP after a timeout</em></p>

In Figure 2-43, the target holds SCL for too long. When SCL is released, the controller completes the byte and sends a STOP.

**STOP after the current byte**: CMD is flushed and the `CSTAT` bit is set at the event. The controller waits for SCL to be released, completes the byte (a byte being read is NACKed), sends a STOP and sets `CMPL`. If SCL stays low for another `TOUT_VAL` interval, the controller releases the bus and returns to idle without a STOP and without `CMPL`; `SCL_TOUT` is then set a second time.

An SMBus system sets `TOUT_STOP = 1`. Recommended values at 100 MHz: `TIMEOUT = 0x802D_C6C0` (30 ms), `SMB_TLOW = 0x0DBB_249F` (9 ms and 24 ms), `BUSIDLE = 5500` (55 µs, longer than the 50 µs limit of tHIGH).

<a id="s2-27"></a>

## 2.27 Extended bus clear and SMBus reset

The basic bus clear (section 2.8.12) always sends nine pulses. If the last pulse falls into the slot in which the target drives an ACK, the STOP does not occur and software must repeat the procedure. The `RECOV` register lets hardware handle this case. The conditions of section 2.8.12 for starting a bus clear apply here too, and even more to the SMBus reset, which holds SCL low for 36 ms.

### 2.27.1 `RECOV.BC_EARLY`

<p align="center"><img src="figures/fig_bus_clear_early.svg" alt="Figure 2-44 Early end of a bus clear"></p>
<p align="center"><em>Figure 2-44 Early end of a bus clear</em></p>

In Figure 2-44, the target releases SDA in the low phase after the third pulse. The controller sees SDA high in the fourth pulse and sends the STOP in the next SCL cycle. A pulse is counted from its rising edge, as in Figure 2-14.

1. Round one: after each SCL high phase, if SDA is high, the next cycle is the STOP.
2. If SDA has not risen after nine pulses, or the STOP does not occur because SDA is pulled low again, the controller runs round two. Round two always sends all nine pulses before the STOP, whether SDA is high or low.
3. If both rounds fail: with `RECOV.BC_RST = 0`, `CSTAT.BC_FAIL` and `BUSCLR_DONE` are set together. With `RECOV.BC_RST = 1`, neither is set yet; the controller continues with an SMBus reset (section 2.27.2), which decides the result.

Round two does not end early, because a high SDA can be just a data bit of 1 from a transmitting target: if the next bit is 0, the target pulls SDA low again and the STOP does not occur. Nine consecutive pulses always pass through the ACK slot of that target; it sees a NACK and releases the bus.

With `BC_EARLY = 0` there is a single round of nine pulses. `BC_FAIL` and `BC_RST` work in the same way after that round.

### 2.27.2 SMBus reset

SMBus requires every device to reset its interface when SCL is low for more than 35 ms. The controller can use this rule to free a hung device.

<p align="center"><img src="figures/fig_smbus_reset.svg" alt="Figure 2-45 SMBus reset"></p>
<p align="center"><em>Figure 2-45 SMBus reset</em></p>

The sequence of Figure 2-45 starts on a write of `CTRL.SMBRST = 1`, or when a bus clear fails with `BC_RST = 1`:

1. The controller pulls SCL low for `RECOV.RSTLOW × 256` cycles. `STATUS.SMBRST_ACTIVE = 1`. `SCL_TOUT` is not reported during this time. At its end, the target of the IP itself also returns to idle like every other device: it releases SCL and SDA and writes end entry `0x01` if it was addressed, without `TSTOP`.
2. The controller sends a STOP with F/S timing.
3. `BUSCLR_DONE` is set and `CTRL.SMBRST` clears itself. If SDA is still low, `CSTAT.BC_FAIL = 1`.

When the reset was started by a failed bus clear (`BC_RST = 1`), software reads:

| Phase | `CTRL.BUSCLR` | `CTRL.SMBRST` | `STATUS.BUSCLR_ACTIVE` | `STATUS.SMBRST_ACTIVE` | `CSTAT.BC_FAIL`, `BUSCLR_DONE` |
|---|---|---|---|---|---|
| Nine pulses (up to two rounds) | 1 | 0 | 1 | 0 | unchanged |
| SMBus reset | 1 | 0 | 0 | 1 | unchanged |
| End | 0 | 0 | 0 | 0 | `BUSCLR_DONE = 1`; `BC_FAIL = 1` only if SDA is still low |

Waiting for `CTRL.BUSCLR = 0` or for `BUSCLR_DONE` therefore covers both parts, and `BC_FAIL = 1` always means that the bus is not known to be free. The wait must allow for `RSTLOW × 256` cycles more.

The command is accepted only when `EN = CTRL_EN = 1` and the controller does not own the bus; otherwise the bit clears itself at once. A START command that waits for the bus is kept, as with the bus clear (section 2.8.12). An I2C device that does not follow SMBus might not reset; the last resort is to power-cycle the device. `CTRL.ABORT` ends the sequence early (section 2.8.12).

<a id="s2-28"></a>

## 2.28 Alert Response Address

A target cannot start a transaction by itself, so it needs a way to signal that it needs service. SMBus uses the special address `0x0C` (Alert Response Address, ARA): the controller reads this address, every device with a pending request responds with its own address, and the device with the lowest address wins the arbitration.

The controller reads the ARA periodically, or when it is notified through the SMBALERT# pin (section 2.35).

<p align="center"><img src="figures/fig_ara.svg" alt="Figure 2-46 Alert Response Address"></p>
<p align="center"><em>Figure 2-46 Alert Response Address</em></p>

In Figure 2-46, the target software sets `REQ`. The controller reads `0x0C` and receives the address of the target. When the controller NACKs the address byte, the hardware clears `REQ` and sets `ARA_DONE`.

**Target role**

- With `SMB_CTRL.ARA_EN = 1` and `SMB_ALERT.REQ = 1`, the target ACKs a read of `0x0C` and sends `{ADDR0, 0}`. With `REQ = 0`, the target NACKs it. If `ARA_PEC = 1` and the controller ACKs the address byte, the target also sends the PEC.
- When the response has been sent without losing arbitration and the controller NACKs the last byte: hardware clears `REQ` and sets `ARA_DONE`.
- With `ADDR0_EN = 0` the target has no address to return and NACKs the ARA; `REQ` stays 1.
- The response is always the address in slot 0. If the request belongs to a function at slot 1, 2 or 3, software finds the cause after the controller addresses slot 0.
- On an arbitration loss: `REQ` stays 1; the target waits for the controller to read the ARA again.
- `REQ` is effective only while `CTRL.EN = CTRL.TGT_EN = 1`.
- Software sets `REQ = 1` again only after it has seen `ARA_DONE` for the previous request.
- An ARA transaction writes nothing to TRX, does not set `TADDR` and does not change `TSTAT`.

**Controller role**

- Software reads the ARA with ordinary commands, services the device that responded, and reads again.
- A NACK on the ARA address means that no device has a pending request. When the SMBALERT# pin is used, `SMB_APIN.LINE = 0` tells the same.

<a id="s2-29"></a>

## 2.29 ARP: dynamic address assignment

ARP (Address Resolution Protocol) resolves address conflicts. Each device has a unique 128-bit code, the **UDID**. The ARP controller calls the common address `0x61`; the devices send their UDIDs and arbitration selects one of them; the controller assigns an address to that device and repeats the procedure until no device responds. The target side of ARP is implemented entirely in hardware, because the ARP commands have tight time limits and need arbitration.

### 2.29.1 Device types

| `ARP_CTRL.MODE` | Directed Get UDID | Prepare, general Reset, general Get UDID | Assign Address |
|---|---|---|---|
| 0: no ARP | NACK (`0x61` is not answered) | NACK | NACK |
| 1: fixed address, not discoverable | answered | NACK | NACK |
| 2: fixed address, discoverable | answered | executed | ACK, sets the `AR` flag, address unchanged |
| 3: assignable address | answered | executed | executed |

With `MODE = 3` and `CTRL.EN = 1`, hardware manages `TADDR.ADDR0` and `ADDR0_EN`; software writes to these two fields have no effect (section 2.29.3).

The two flags of the standard are read in `ARP_STAT`: `AV` (address valid: the device has an address) and `AR` (address resolved: the ARP controller has confirmed the address).

### 2.29.2 Commands

Every ARP command must carry a PEC. A wrong or missing PEC, a wrong byte count or a forbidden address is NACKed and sets `ARP_STAT.REJ`. A UDID that does not match is NACKed as well, but sets nothing and raises no interrupt: the command is meant for another device. A write command takes effect only at the **STOP** that follows a correct PEC byte.

| Command | Bus sequence | Accepted when | Effect |
|---|---|---|---|
| Prepare to ARP | `S 0xC2 01 PEC P` | `MODE ≥ 2` | `AR = 0`; `PREP` bit |
| Reset Device (general) | `S 0xC2 02 PEC P` | `MODE ≥ 2` | `AR = 0`; with `MODE = 3` and `PTA = 0`: return to the default address if `DEF_EN = 1`, otherwise `AV = 0`; `RST` bit |
| Reset Device (directed) | `S 0xC2 {addr,0} PEC P` | `MODE ≥ 2`, `AV = 1`, addr = `ADDR0` | as above |
| Get UDID (general) | `S 0xC2 03 Sr 0xC3 [0x11 UDID×16 address PEC] N P` | `MODE ≥ 2`, `AR = 0` | send 19 bytes; `UDID` bit |
| Get UDID (directed) | `S 0xC2 {addr,1} Sr 0xC3 […] N P` | `MODE ≥ 1`, `AV = 1`, addr = `ADDR0` | send 19 bytes; `UDID` bit |
| Assign Address | `S 0xC2 04 0x11 UDID×16 {addr,x} PEC P` | `MODE ≥ 2`, UDID matches | `AR = 1`; with `MODE = 3`: `ADDR0 = addr`, `AV = 1`; `ASSIGN` bit |

<p align="center"><img src="figures/fig_arp_assign.svg" alt="Figure 2-47 Address assignment with ARP"></p>
<p align="center"><em>Figure 2-47 Address assignment with ARP</em></p>

Figure 2-47 shows an Assign Address command that assigns address `0x3A`. The new address takes effect at the STOP. The value of the PEC depends on the UDID of the device; with the reset value of `UDID0`–`UDID3`, all zeros, it is `0x95`.

- The UDID is sent and compared with `UDID3[31:24]` first and `UDID0[7:0]` last.
- The address byte in the Get UDID response is `{ADDR0, 1}` when `AV = 1` and `0xFF` when `AV = 0`.
- A device that loses arbitration during Get UDID stops sending and does not change `AR` or `AV`.
- `ARP_STAT.UDID` is set only after all 19 bytes have been sent. Forbidden addresses in an Assign command are `0x00`–`0x07`, `0x78`–`0x7F`, `0x0C` and `0x61`; the last two are decoded for the ARA and ARP before the address slots, so the device could not be reached there. The hardware accepts `0x08`, `0x28` and `0x37`, which SMBus and PMBus also reserve; not assigning them is the duty of the ARP controller.
- With `MODE = 2`, the device still accepts the Assign command in order to set `AR`. Otherwise the ARP controller would keep discovering the device forever.

Each change sets a bit of `ARP_STAT` and the `INTR_STAT.ARP` event. If the address must survive a power loss (PTA), software reads `ARP_STAT.ADDR` on `ASSIGN` and stores it in non-volatile memory.

### 2.29.3 Writing `TADDR` while hardware assigns an address

`ARP_CTRL.MODE`, `SMB_CTRL.SMBUS` and `CTRL.EN` determine who owns `ADDR0` and `ADDR0_EN`; the order of arrival does not. There is therefore no conflict:

| State | Write to `ADDR0`, `ADDR0_EN` | Write to `ADDR1`, `ADDR1_EN` | Who changes `ADDR0` |
|---|---|---|---|
| `EN = 0`, `SMBUS = 0`, or `MODE ≠ 3`; or `UFM_EN = 1` | effective | effective | software |
| `EN = SMBUS = 1` and `MODE = 3`, not in UFm | ignored, no error | effective | hardware, at the STOP of an Assign or Reset command |

- A write to `TADDR` in the second state of the table, even in the very cycle in which hardware assigns the address, changes only `ADDR1` and `ADDR1_EN`. The address just assigned is not lost, and software does not need a read-modify-write to preserve `ADDR0`.
- A read of `TADDR.ADDR0` returns the current address. After an assignment, the value read back on the `PCLK` side is updated together with `ARP_STAT.ASSIGN`. Software takes the new address from `ARP_STAT.ADDR`, which holds the value of the most recent assignment.
- Two assignments before software reads: `ARP_STAT.ADDR` is the later one. Because `ADDR` always matches `TADDR.ADDR0`, only the last one needs to be stored.
- `MODE` can change only while `EN = 0`, so the ownership does not change in the middle of an ARP command. To set the initial address, write `TADDR` and then `ARP_CTRL` while `EN = 0`, and then set `EN = 1`.
- While a write of `EN = 0` is crossing the clock boundary (`CFG_BUSY = 1`), an ARP command whose STOP arrives before the write reaches the I2C side is still executed. Software waits for `CFG_BUSY = 0`, reads `ARP_STAT`, and only then writes `TADDR`.

<a id="s2-30"></a>

## 2.30 Second DMA channel

A long read needs two data streams at the same time: commands into CMD and data out of CRX. With one DMA channel, the CPU has to handle one of them. `DMA_CH = 2` (default) adds channel 1, with the `dma1_*` signals and the `DMA1_CTRL`, `DMA1_BLK` and `DMA1_STAT` registers. Channel 1 works exactly like channel 0 (section 2.13).

<p align="center"><img src="figures/fig_dma_dual.svg" alt="Figure 2-48 Two DMA channels in operation"></p>
<p align="center"><em>Figure 2-48 Two DMA channels in operation</em></p>

In Figure 2-48, channel 0 writes commands to CMD and channel 1 reads data from CRX. The CPU receives a single interrupt at the end.

- The two channels cannot serve the same FIFO: writing `EN = 1` to a channel is ignored while the other channel has `EN = 1` or `BUSY = 1` and its `SEL` equals the value of `SEL` that this channel has after that very write. If `SEL` is not locked, this is the value being written, not the old one: `DMA1_CTRL = 0x13` enables channel 1 even if its `SEL` was 0 before and channel 0 is serving CMD. Only bit `EN` is ignored; the other fields of the write still take effect. After `EN` of the other channel has returned to 0, its pending request remains: wait for `BUSY = 0`, or withdraw the request with `CLR`, before enabling.
- `INTR_STAT.DMA_DONE` is shared; `DMA_STAT.DONE` and `DMA1_STAT.DONE` identify the channel.
- When the controller aborts a transfer, hardware clears `EN` of the channel with `SEL = CMD`.
- Combined with `CMD.CNT`, a complete 256-byte read needs only a few command entries.

<a id="s2-31"></a>

## 2.31 System wake-up

`wakeup_o` tells the power controller that the CPU is needed. It is the OR of the `WAKE_STAT` bits, is driven from a flop, and does **not** depend on `INTR_EN`.

<p align="center"><img src="figures/fig_wakeup.svg" alt="Figure 2-49 Wake-up on address match"></p>
<p align="center"><em>Figure 2-49 Wake-up on address match</em></p>

In Figure 2-49, `I2C_CLK` runs all the time and `PCLK` is stopped. A transaction to another device does not wake the system. When the address matches, `wakeup_o` rises, `PCLK` runs again and the `TADDR` interrupt reaches the CPU.

| Bit of `WAKE_CTRL` / `WAKE_STAT` | Event |
|---|---|
| `ADDR` | The target ACKs its own address (7-bit or 10-bit) |
| `GC` | The target ACKs a general call |
| `START` | START on a free bus. A Repeated START does not count |
| `SMB` | The target ACKs the ARA or the ARP address `0x61`. The hardware answers these by itself, so enable this source only when the CPU must run on such traffic |
| `ALERT` | SMBALERT# goes low because another device pulls it (section 2.35). Meant for a system in which the IP is the controller |

- Wake-up needs a running `I2C_CLK`. `PCLK` and the CPU sleep, and a transaction to another device does not wake them. With `ASYNC_CLK = 0`, `PCLK` must run for the IP to recognize the address, so `wakeup_o` is useful only when the CPU alone sleeps.
- `wakeup_o` is a **level**; it stays 1 until software clears `WAKE_STAT`. The SoC runs `PCLK` while `wakeup_o = 1`, and must not stop `PCLK` while `wakeup_o = 1`.
- The bus places no constraint on the restart time of `PCLK`: the address byte has already been ACKed, and the target stretches SCL when it needs software. The only limit is tTIMEOUT.
- Section 4.27 gives a sleep sequence that misses no transaction.

<a id="s2-32"></a>

## 2.32 Clock gating

An I2C IP is idle most of the time, and even when it is busy each flop changes in only a few percent of the cycles. Almost all of the dynamic power is therefore in the clock tree. The IP stops the clock at four levels, as close to the root as possible.

| Level | Gated by | What is gated | When |
|---|---|---|---|
| L0 | Clock gate in the SoC, under software control and by `wakeup_o` | A whole clock domain | According to section 2.16 |
| L1 | Clock gating cell in the IP | A functional block | The block cannot change state |
| L2 | Clock gating cell in the IP | One register or a small group | No new value |
| L3 | Ordinary logic | Data and counter activity | The result is not used |

L0 is the only level that involves software or the SoC. The other three are automatic and cannot be seen from outside:

| `CG_MODE` | L1 | L2 | Use |
|---|---|---|---|
| 0 | inferred by the tool | inferred by the tool | ASIC synthesis flow that inserts both levels; FPGA (uses the enable pin of the flops, no ICG) |
| 1 (default) | instantiated | inferred by the tool | Typical ASIC |
| 2 | instantiated | instantiated | When the clock tree must be fixed in advance |

- The cycle-by-cycle function is identical for all three values. Software reads the selected value in `PARAM.CG_MODE`.
- `CG_MODE = 0`: the IP has no explicit ICG, but the enable of each flop is written as two terms, one shared by the whole block (L1) and one of its own (L2). A tool such as Design Compiler can therefore create one ICG for the block and the leaf ICGs below it. Multi-stage clock gating must be enabled at synthesis (section A.8).
- `CLKGATE.CG_DIS = 1` forces every instantiated ICG open, and has no effect when `CG_MODE = 0`. It is used to rule out clock gating during silicon debug, not in normal operation.
- The input filters, the wake-up block and the circuit of the SMBALERT# pin always have a clock, so that the IP can see external events.

<a id="s2-33"></a>

## 2.33 DFT support

The IP is designed for scan insertion with a standard flow. It has four DFT ports:

| Port | Function |
|---|---|
| `dft_clk` | Test clock: clocks every flop of both domains while `dft_test_en_i = 1` |
| `dft_rst_n` | Test reset, active low: replaces `PRESETn` and `I2C_RSTn` while `dft_test_en_i = 1` |
| `dft_scan_en_i` | Scan enable: 1 while the chains shift, 0 during capture |
| `dft_test_en_i` | Test enable: 1 throughout every test mode |

**In the RTL, these four ports are connected to no logic.** The clock multiplexers, the reset multiplexers, the scan chains and the gates that force the pad outputs are inserted into the netlist after synthesis, together with the scan-in and scan-out pins. This section describes the netlist after the insertion.

<p align="center"><img src="figures/fig_dft.svg" alt="Figure 2-50 DFT architecture"></p>
<p align="center"><em>Figure 2-50 DFT architecture</em></p>

In Figure 2-50, while `dft_test_en_i = 1`, the multiplexers at the root of each domain select `dft_clk` and `dft_rst_n`. The dashed parts are inserted into the netlist after synthesis.

| Item | Normal operation (`test_en = 0`, `scan_en = 0`) | Shift (`test_en = 1`, `scan_en = 1`) | Capture (`test_en = 1`, `scan_en = 0`) |
|---|---|---|---|
| Clock of the `PCLK` domain; of the `I2C_CLK` domain | `PCLK`; `I2C_CLK` | `dft_clk`; `dft_clk` | `dft_clk`; `dft_clk` |
| Reset of the two domains | `PRESETn`; `I2C_RSTn` | `dft_rst_n`, held at 1 | `dft_rst_n` |
| ICG cells | follow the enable | always open | follow the enable |
| `scl_oe_o`, `sda_oe_o`, `scl_cs_en_o`, `ufm_pp_en_o`, `smbalert_oe_o` | functional | 0 | 0 |
| `irq_*`, `dma*_req_o`, `wakeup_o` | functional | shift with the chain | captured value |

<p align="center"><img src="figures/fig_scan.svg" alt="Figure 2-51 Scan sequence"></p>
<p align="center"><em>Figure 2-51 Scan sequence</em></p>

In Figure 2-51 every flop runs on `dft_clk`: shift-in, one launch pulse and one capture pulse, and shift-out. `PCLK` and `I2C_CLK` have no effect. SCL and SDA are released throughout.

- In the RTL, every flop uses the rising edge of `PCLK` or `I2C_CLK`, with an asynchronous reset connected directly to `PRESETn` or `I2C_RSTn`. The only latch is inside the ICG cell.
- The clock multiplexer is at the root of the clock tree of each domain, before every ICG. When `ASYNC_CLK = 0` there is only one domain, so there is only one clock multiplexer and one reset multiplexer.
- `dft_test_en_i` may change only while `PRESETn`, `I2C_RSTn` and `dft_rst_n` are all 0, because the clock multiplexers are not glitch-free.
- In test mode, the two domains run on the same clock but have two separate clock trees. Use separate chains for each domain, or place a lockup latch where a chain crosses from one domain to the other. The paths between the two domains must meet hold in slow capture, and are declared false paths in at-speed capture.
- The test clock generator (OCC) is in the SoC, in front of `dft_clk`. The SoC releases `dft_rst_n` synchronously to `dft_clk`.
- The SoC must isolate `irq_*`, `dma*_req_o` and `wakeup_o` if the blocks that receive them are not in test mode.
- Normal operation: tie `dft_clk`, `dft_scan_en_i` and `dft_test_en_i` to 0, and hold `dft_rst_n` at a constant level.

<a id="s2-34"></a>

## 2.34 Functional safety

In a car, a medical device or an industrial machine, wrong data that nobody notices is more dangerous than a device that stops. This section describes how the IP **detects** its own hardware faults (a bit flipped by radiation, a broken transistor, a clock at the wrong frequency), **reports** them, and **releases the bus** instead of continuing to send wrong data. The applicable standard is ISO 26262:2018.

The mechanisms exist only when the parameter `SAFETY_LVL` is at least 1. Software reads the value in `PARAM.SAFETY_LVL`.

| `SAFETY_LVL` | Contents | Supported target |
|---|---|---|
| 0 (default) | No mechanisms | QM (no safety requirement) |
| 1 | Parity, ECC, checks of the bus, pins, clocks and resets; fault outputs; safe state; fault injection | Up to ASIL B, together with the software measures in Appendix E.8 |
| 2 | Level 1 plus lockstep: a copy of all logic runs in parallel and is compared in every cycle | Up to ASIL D, under the conditions in Appendix E.8 |

> **Note:** This document does **not** claim that the IP has reached any ASIL. The IP is specified as a *Safety Element out of Context*: its safety requirements are assumptions, and the integrator must check them against the real system. Appendix E contains the assumptions, the estimated metrics, the assessment for each level and the evidence that is still missing.

### 2.34.1 Overview

<p align="center"><img src="figures/fig_sf_arch.svg" alt="Figure 2-52 Safety architecture"></p>
<p align="center"><em>Figure 2-52 Safety architecture</em></p>

Figure 2-52 shows the safety mechanisms and where they are. `SM1`–`SM15` are the mechanism numbers of Appendix E.3. Every mechanism reports to one fault collector, which signals the fault to the outside and releases the bus when required. Dashed blocks exist only at level 2.

| Group | Detects | Section |
|---|---|---|
| Registers, FIFOs, control logic | Flipped bits in storage and state machines | 2.34.2 |
| Check signals on APB, interrupts and DMA | Faults on the connections between the IP and the SoC | 2.34.3 |
| Bus checker, pin monitor, watchdog | Wrong bytes on the wire, a wrong PEC calculation, SCL pulses that are too short, unintended bus driving, broken pads, a stuck IP | 2.34.4 |
| Clocks and resets | A clock that stops or has the wrong frequency, a reset of only one domain | 2.34.5 |
| Lockstep (level 2) | Every logic fault that changes an output | 2.34.6 |

A detected fault sets a bit in `SF_FSTAT`. For each bit, software selects whether the fault drives the outputs to the SoC (`SF_FEN`), puts the IP in the safe state (`SF_SEN`) and raises an interrupt (`SF_IEN`).

### 2.34.2 Registers, FIFOs and control logic

**Configuration registers.** Each byte of each configuration register has a parity bit. The parity of **every** register is checked in **every** cycle, without a software read. The copy of the configuration in effect on the `I2C_CLK` side has its own parity. The status registers that change with events (`INTR_STAT`, `CSTAT`, `TSTAT`, `CXFER`, `TXFER`, `ARP_STAT`, `PEC_STAT`, `DMA_STAT`, `DMA1_STAT`, `SMB_APIN`) are protected in the same way. A mismatch sets `CFG_PE` or `CFGI_PE`. Hardware does not correct the value; software initializes the IP again.

Parity detects a value that changes after it has been written. It does not detect a write to the wrong register, or a wrong value that is written with its own correct parity. At level 1, software must read back the configuration to cover this part (Appendix E.7, AoU-S5).

**FIFOs.** Each entry of the four FIFOs has an error-correcting code that corrects one wrong bit and detects two. A read from the wrong row and a wrong pointer are also detected.

| Result | Behavior |
|---|---|
| One wrong bit | The returned data is corrected. `FIFO_CE` is set and `SF_CECNT.CNT` increments. When the count reaches `SF_CECNT.THR`, `CE_THR` is set |
| Not correctable, in CMD or TTX | The entry is never used: the command is not executed and the byte is not sent. `FIFO_UE` is set |
| Not correctable, in CRX or TRX | The read returns `PSLVERR = 1` and `PRDATA = 0`; the entry is removed. `FIFO_UE` is set |

`CNT` is a lower bound: several corrections in the same event transfer count once.

**Clock boundary** (`ASYNC_CLK = 1`). Configuration data, event data and the FIFO flush commands carry parity bits, and each handshake signal uses two wires with opposite levels. Wrong data is not used; `CDC_ERR` is set. The synchronizers of the level bits in `STATUS` and `BUSMON` have no mechanism at either level: a flipped bit there disappears after a few cycles, and the software timeout covers a synchronizer that is permanently broken.

**Control logic.** The state of the controller, target, bus monitor, SMBus block, ARP block, DMA channels and wake-up block, the byte counters, the configuration that the target latches at a START, the PEC diagnostic registers and the event accumulation are divided into 21 groups (numbers in section 2.34.7). Each group has a parity bit that is checked in every cycle. A mismatch sets `FSM_PE`. With the reset value of `SF_SEN`, the IP enters the safe state before the wrong state can start a transfer.

### 2.34.3 Check signals on APB, interrupts and DMA

**APB.** The IP has the check signals of AMBA APB5 (`Check_Type = Odd_Parity_Byte_All`; list in section A.2): each check bit is the odd parity of at most 8 bits. The IP always generates `PRDATACHK`, `PREADYCHK` and `PSLVERRCHK`, and checks the request signals when `SF_CTRL.APBCHK_EN = 1`.

- An access with wrong parity completes with `PSLVERR = 1` and has no effect: a write is ignored; a read returns 0 and removes no FIFO entry. `APB_PE` is set.
- `PSELCHK` is checked in every cycle. An error while `PSEL = 0` only sets `APB_PE`.
- `PADDR` is 12 bits wide; bits [15:12] count as 0 in `PADDRCHK[1]`. The APB bridge must compute the parity again after it shortens the address.
- On an SoC without APB5, tie the check inputs to 0 and keep `APBCHK_EN = 0`.

**Interrupts.** `irq_chk_o` is the inverse of the five interrupt lines. The receiver compares the two groups of wires.

**DMA.** `dma_chk_o` and `dma1_chk_o` are the odd parity of the handshake outputs of each channel. When `SF_CTRL.DMACHK_EN = 1`, the IP checks `dma_chk_i` and `dma1_chk_i`; a cycle with an error is treated as if it had no `ack` and no `end_req`, and `DMA_PE` is set.

### 2.34.4 Bus checker, pin monitor and watchdog

**Bus checker** (`SF_CTRL.BUS_EN`). A block independent of the controller and the target samples SCL and SDA itself and compares:

| Check | Contents | On a mismatch |
|---|---|---|
| Transmitted byte | The byte taken from CMD, TTX or the PEC block must equal the 8 bits seen on the wire | `BUS_DAT` |
| Received byte | The byte written to CRX or TRX must equal the 8 bits sampled by the checker | `BUS_DAT` |
| Clock count | Each byte has exactly 9 SCL pulses according to both counts | `BUS_DAT` |
| Right to drive | The IP can pull SCL or SDA low only while it executes a command, during a bus clear or SMBus reset, under direct control (`BUSMON.OVRD_EN`), or after the target has received a complete address byte | `BUS_DRV` |
| Second PEC calculation (with `SMBUS_EN = 1`) | The checker calculates the PEC again with a different circuit, from the 8 bits that it samples itself, and compares the two results at the end of each byte | `BUS_DAT` |
| SCL phases | While the controller of the IP generates SCL, a second counter measures the low phase, the high phase and the hold time after START from the real SCL level. No phase can be shorter than configured, not even by one cycle | `BUS_DRV` |

- Losing arbitration is not a fault: the byte under comparison is ignored.
- For bytes that the IP generates itself (Hs controller code, START byte, Device ID, ARA and ARP responses), only the clock count is checked.
- A wrong PEC calculation does not corrupt data, but it makes a corrupted packet look correct. The two results are therefore compared at **every** byte, and the fault is reported before software receives the PEC result.
- The PEC comparison starts at an address byte of a transaction (a general call counts as an address; the START byte `0x01` and the Hs controller code `0000_1xxx` do not), and stops at a STOP, a free bus, `SCL_TOUT`, a bus clear or a misplaced START. Legal sequences such as `S 0x0B Sr 0xB5` or `S 0x00 0x06 Sr 0xB5` therefore cause no false fault.
- An SCL phase **longer** than configured is allowed: stretching, waiting for a command, or another controller pulling SCL. The watchdog covers a phase that never ends. The SCL phases are not checked when `SCL_LOW` is less than 4, and while the controller leaves the bus.
- Noise that changes a bit of a transmitted byte also sets `BUS_DAT`. With the reset value of `SF_SEN`, this fault is therefore reported but does not put the IP in the safe state.
- When the target of the IP releases the bus because of `SCL_TOUT`, `TEXT_TOUT` or an SMBus reset, the byte being sent is no longer compared: the IP does not create the rest of it.

**Pin monitor** (`SF_CTRL.PAD_EN`). When the IP pulls SCL or SDA low, the low level must be read back within `SF_PAD.LIM_FS` cycles of `I2C_CLK` (`LIM_HS` in Hs-mode). Otherwise `PAD_SCL` or `PAD_SDA` is set. This detects a broken pull-down transistor, a line shorted to the supply, and an input stuck at 1.

> LAT + 2 + (t_f + t_pad) / *T*  <  `LIM_FS`  <  tLOW / *T*

Example at 100 MHz, Fast-mode Plus, LAT = 8, t_f = 120 ns, t_pad = 10 ns: `LIM_FS` from 24 to 49. The reset value 64 is meant for Standard-mode and Fast-mode. In Ultra Fast-mode with the 100 MHz values of section 2.36.4, use 13. In Fast-mode Plus the reset value is longer than the SCL low phase, so the limit is never reached and nothing is detected: software must write a smaller value. A line stuck at 0 cannot be distinguished from a line pulled low by another device; `SCL_TOUT` (section 2.7.5), `SDA_TOUT` (section 2.26.1) and the watchdog cover that case.

**Progress watchdog** (`SF_CTRL.WDG_EN`). `WDG_TO` is set when the controller has an unfinished transfer (including the wait for the bus), or the target is addressed, and there is no SCL edge, START or STOP for `256 × SF_WDG.VAL` cycles of `I2C_CLK`.

- Unlike `SCL_TOUT`, the watchdog also covers an SCL line that stays high: a stuck state machine, or a CPU or DMA that does not supply the next command.
- `VAL` must be longer than the longest SCL hold allowed on the bus. The reset value gives 35 ms at 100 MHz.
- The watchdog does not run during a bus clear or SMBus reset.

### 2.34.5 Clock and reset monitoring

This section applies when `ASYNC_CLK = 1`.

<p align="center"><img src="figures/fig_sf_clkwin.svg" alt="Figure 2-53 Clock ratio window"></p>
<p align="center"><em>Figure 2-53 Clock ratio window</em></p>

Figure 2-53 shows how the ratio of the two clocks is measured. `PCLK` generates windows of `WIN` cycles, and the IP counts the `I2C_CLK` cycles in each window. An open circle is a good result. A filled dot marks the time at which `CLK_RATIO` is reported.

| Fault | Detection | Bit |
|---|---|---|
| `I2C_CLK` stops | `CLKMON` with `BG_EN = 1` (section 2.19.5) | `CLK_LOST`, together with `INTR_STAT.CLK_LOST` |
| Wrong frequency | The number of cycles in a window is below `SF_CLKLIM.MIN` or reaches `MAX` | `CLK_RATIO` |
| `PCLK` stops | The window never ends, so the counter reaches `MAX`. Reported on `sf_fault_i_o`, an output of the `I2C_CLK` side | `CLK_RATIO` |
| Only one domain is reset | Each domain watches the other | `RST_ERR` |
| Both domains are reset | Software has cleared `SF_STAT.RSTF` and reads it as 1 | — |

> N = `WIN` × f_I2C_CLK / f_PCLK;  `MIN` = ⌊N × (1 − δ)⌋ − 3;  `MAX` = ⌈N × (1 + δ)⌉ + 3

`δ` is the allowed deviation of the ratio, including the tolerance of both clock sources; the number 3 covers the sampling error. A longer `WIN` gives a more accurate and slower measurement. With `WIN` = 1024 and two 100 MHz clocks, the sampling error is 0.3 % and the longest detection time is about 20 µs.

- When both clocks deviate by the same factor, the IP sees nothing. The two clocks often come from the same PLL, so the SoC must monitor the PLL with a different reference.
- While `SF_CTRL.CLK_EN = 1`, `PCLK` must have a constant frequency and must not stop. Clear `CLK_EN` before changing the frequency of `PCLK` or stopping it (sections 2.16 and 4.27).
- If `I2C_CLK` dies while the IP pulls SCL or SDA low, the IP cannot release the line. The SoC asserts both `PRESETn` and `I2C_RSTn` to release it; resetting only one domain is not allowed (section 2.19.4).

### 2.34.6 Lockstep

Lockstep exists only at `SAFETY_LVL = 2`.

<p align="center"><img src="figures/fig_sf_lockstep.svg" alt="Figure 2-54 Lockstep"></p>
<p align="center"><em>Figure 2-54 Lockstep</em></p>

Figure 2-54 shows lockstep with a delay of two cycles. In (a), the copy receives the same inputs 2 cycles later; the outputs of the main logic are delayed by 2 cycles and compared with those of the copy. In (b), a wrong output in cycle 0 releases the bus in cycle 4.

- Each clock domain has its own lockstep pair: `LS_P` for the `PCLK` side and `LS_I` for the `I2C_CLK` side. The copy drives no pins. With `ASYNC_CLK = 0`, the whole IP is a single pair that reports in `LS_P`; `LS_I` is always 0, and the reaction time is still 4 cycles.
- Because of the 2-cycle delay, a common disturbance such as a voltage drop hits the two copies at different points of the computation, so it does not create two identical wrong results.
- The comparator has two complementary branches. If they contradict each other, the comparator itself is broken: `LS_CMP`.
- From a wrong output to the release of SCL and SDA: 4 cycles of `I2C_CLK`, the detection included. At 100 MHz this is 40 ns, shorter than the 50 ns spikes that the input filters of Fast-mode and Fast-mode Plus devices must suppress, so the other devices do not see the wrong level. This holds only when `I2C_CLK` is faster than 80 MHz and the bus runs in Fast-mode or Fast-mode Plus. At 50 MHz the time is 80 ns, and in Hs-mode the filters suppress only 10 ns: there another device can see the wrong level, and the end-to-end protection in software must cover the result.
- The FIFO storage, pads, clocks and resets are outside the lockstep; the other mechanisms cover them.
- After `LS_P`, `LS_I` or `LS_CMP`, a soft reset is not sufficient to make the two copies agree again. Software requests a hardware reset of both domains (section 4.29.3).

### 2.34.7 Fault reporting and safe state

<p align="center"><img src="figures/fig_sf_safe.svg" alt="Figure 2-55 Sequence after a fault"></p>
<p align="center"><em>Figure 2-55 Sequence after a fault</em></p>

Figure 2-55 shows a fault that is detected on the `I2C_CLK` side and selected in `SF_SEN`, `SF_FEN` and `SF_IEN`. The reaction time is counted from the `I2C_CLK` cycle in which the check finds the fault, marked "fault", to the cycle in which the bus is released. It is at most 3 cycles; the figure shows 2, the usual value. For a fault found on the `PCLK` side it is at most 2 `PCLK` cycles + (`SYNC_STAGES` + 1) `I2C_CLK` cycles, for every ratio of the two clocks. `sf_fault_i_o` signals at the same time as the bus is released; the `PCLK` side is informed after one transfer across the clock boundary. Software then writes: 1 disable the IP; 2 clear `SF_FSTAT`; 3 clear `SAFE` and `FLT_I`; 4 enable the IP.

**Reporting paths**

| Path | Contents | Fault selection | For |
|---|---|---|---|
| `sf_fault_p_o[1:0]`, `sf_fault_i_o[1:0]` | Two-wire code: `2'b01` normal, `2'b10` fault. `2'b00` and `2'b11` mean that the reporting path itself is broken | `SF_FEN` | Fault collector of the SoC |
| `sf_irq_o` | Level interrupt | `SF_IEN` | Software |
| `sf_ce_o` | The number of corrected errors has reached the threshold (`CE_THR`) | Always active | SoC or software, to schedule maintenance |
| `SF_FSTAT`, `SF_FFI` | All faults; the first fault and its location | Always recorded | Diagnosis |

- `sf_fault_i_o` covers the faults detected on the `I2C_CLK` side. `sf_fault_p_o` covers all bits of `SF_FSTAT`. The SoC connects **both**, because each output still works when the clock of the other has stopped.
- With `SAFETY_LVL = 0`, all outputs of this section and the check outputs of section 2.34.3 are constant 0. For a receiver that checks them, this is an error code (`2'b00`) or wrong parity, not "normal". The SoC must therefore leave them unconnected at this level.
- `sf_fault_p_o` returns to `2'b01` when the selected bits of `SF_FSTAT` are cleared; `sf_fault_i_o` returns to `2'b01` when software writes 1 to `SF_STAT.FLT_I`.
- A fault whose cause is still present, for example `RST_ERR`, sets its bit again immediately after a clear.

**Safe state.** When a fault selected in `SF_SEN` occurs:

1. SCL, SDA and SMBALERT# are released within the reaction time given above, without a STOP; `ufm_pp_en_o` returns to 0. Other devices can continue to use the bus.
2. The controller and the target stop, as with `CTRL.EN = 0`. The current transfer is dropped without `CMPL`. No command is taken from the CMD FIFO.
3. `SF_STAT.SAFE = 1` and `sf_safe_o = 1`. All registers remain accessible.

Hardware never leaves this state by itself. Software disables the IP, clears `SF_FSTAT` and then writes 1 to `SF_STAT.SAFE` (section 4.29.3).

**`SF_FFI.INFO`** gives the location of the first fault:

| Fault | `INFO` |
|---|---|
| `APB_PE` | [0] `PSEL`, [1] `PENABLE`, [2] `PWRITE` and `PPROT`, [3] `PADDR`, [4] `PWDATA`, [5] `PSTRB` |
| `CFG_PE` | Offset of the configuration or status register, divided by 4 |
| `CFGI_PE` | Register on the `I2C_CLK` side: 0 `CTRL`, 1 `TADDR`, 2 `TCFG`, 3 `HSCFG`, 4 `FILTER`, 5 `TIMEOUT`, 6 `DEVID`, 7 `TACK`, 8 `SMB_ALERT`, 9 `WAKE_CTRL`, 10 `WAKE_STAT`, 11 `CLKGATE`, 12 `SF_CTRL`, 13 `SF_INJ`, 14 `SF_STAT`, 15 `SF_TEST` |
| `FIFO_UE`, `FIFO_CE` | [1:0] FIFO: 0 CMD, 1 CRX, 2 TTX, 3 TRX. [2] 1: pointer error. [7:3] row |
| `CDC_ERR` | 0 configuration write, 1 event; 2–5 handshake signals of configuration, events, soft reset and background check |
| `FSM_PE` | Parity group: 0–4 controller; 5–8 target; 9, 10 bus monitor; 11 SMBus and ARP; 12, 13 DMA channel 0; 14, 15 DMA channel 1; 16 wake-up; 17 byte counters and `CXFER`; 18 latched target configuration and `TXFER`; 19 PEC diagnostics; 20 event accumulation. 31: safe state flag |
| `BUS_DAT` | [0] transmitted byte, [1] received byte, [2] clock count, [3] second PEC calculation; [4] 0: controller, 1: target |
| `BUS_DRV` | Pull without the right to drive: [0] SCL, [1] SDA. [2] SCL phase shorter than configured |
| `CLK_RATIO` | 0: `I2C_CLK` too slow; 1: too fast, or `PCLK` slow or stopped |
| `RST_ERR` | 0: the `I2C_CLK` domain was reset; 1: the `PCLK` domain |
| `LS_P`, `LS_I` | Group of outputs that differ, 0–7. Group 0 of `LS_I` contains the outputs to the pads; group 0 of `LS_P` contains the APB response, the interrupts and the DMA outputs |
| `LS_CMP` | 0: the two branches contradict each other; 1: the self-test failed |
| Other faults | 0 |

### 2.34.8 Configuration lock

The lock prevents other software, or a stray pointer, from changing the safety configuration.

- Write `0x5AFE_12C0` to `SF_KEY` to open the lock; any other value closes it. The lock is closed after reset. A read returns the state of the lock in bit 0 (`SF_KEY.OPEN`, 1 = open) and 0 in the other bits, never the key.
- While the lock is closed, `SF_CTRL`, `SF_FEN`, `SF_SEN`, `SF_CECNT`, `SF_WDG`, `SF_PAD`, `SF_CLK`, `SF_CLKLIM`, `SF_INJ` and `SF_TEST` cannot be written.
- With `SF_CTRL.CFG_LOCK = 1`, the lock also covers every register locked by `CTRL.EN` (section 3.1.4) and `TADDR`, `TCFG`, `HSCFG`, `TIMEOUT`, `DEVID`, `BUSMON`, `CLKGATE`, `CLKMON.LIM` and `CLKMON.BG_EN`.
- Never locked: `CTRL`, the FIFO, threshold, DMA and interrupt registers, `TACK`, `WAKE_CTRL`, `SMB_APIN` and all W1C bits, because software needs them during operation.
- `CLKMON` contains both kinds. The W1C bit `LOST` is in byte 3: a write that touches only byte 3 (a byte write to offset `0x0DB`, that is `PSTRB = 4'b1000`) is always accepted; a write that touches bytes 0–2 needs the lock to be open.
- The sequences for sleep and wake-up (section 4.27) and for the loss of the clock (section 4.28) run while the lock is closed. Only a change of `SF_CTRL.CLK_EN` needs the lock to be opened around one write.
- A write to a locked register is ignored, returns `PSLVERR = 1` and sets `LOCK_ERR`.

The IP does not check `PPROT`. Access rights between software components remain the task of the SoC.

### 2.34.9 Self-test and fault injection

A broken detection mechanism does no harm at once, but it lets the next fault through. Every mechanism must therefore be tested periodically, at the latest at every start-up. There are three tools:

| Tool | Tests | Time |
|---|---|---|
| Fault injection (`SF_INJ`) | Each detection mechanism, each parity group and the reporting path to the SoC | A few µs per fault; `WDG_TO` needs its full limit |
| Comparator self-test (`SF_TEST.CMP_GO`, level 2) | Every input of the two lockstep comparators. Can run while the IP is active | Less than 200 cycles of each clock |
| Loopback (`SF_TEST.LPBK`) | Data path of the controller, the target, the bus checker, the FIFOs and the interrupts | Depends on the test pattern |

**Fault injection.** Each write to `SF_INJ` with `GO = 1` creates **one** fault of type `ID`:

| `ID` | Fault created | `ARG` | Activity required afterwards |
|---|---|---|---|
| 0 `APB_PE` | Wrong parity on the next APB access, except an access to `SF_INJ` | — | One access; it receives `PSLVERR` |
| 1 `CFG_PE` | Wrong parity on one register | Offset divided by 4 | — |
| 2 `CFGI_PE` | The same, on the `I2C_CLK` side | Index; 0 works in every configuration | — |
| 3 `FIFO_UE` | Two wrong bits in the next entry written. With `ARG[7] = 1`: wrong parity on a pointer | [1:0] FIFO, [6:2] bit. With `ARG[7] = 1`: [2] 0 write pointer, 1 read pointer | One loopback transfer; pointer: none |
| 4 `CDC_ERR` | One wrong parity bit in the next transfer across the boundary, or the two wires of a handshake signal without opposite levels | 0 configuration, 1 event; 2–5 handshake signals as in `INFO` | 0: write 0 to `WAKE_STAT`; 1: one transfer; 2–5: none |
| 5 `FSM_PE` | Wrong parity in one group; 31: one wrong safe state flag | 0–20, 31, as in `INFO` | — |
| 6 `BUS_DAT` | One different bit in the selected comparison | [4:3] comparison: 0 transmitted byte, 1 received byte, 2 clock count, 3 PEC; [2:0] bit, not used for the clock count | One loopback transfer; for the PEC: `SMB_CTRL.SMBUS` = 1 |
| 7 `BUS_DRV` | 0: no right to drive at the next pull-down. 1: the next SCL phase appears too short | 0, 1 | One loopback transfer |
| 8, 9 `PAD_SCL`, `PAD_SDA` | The line appears high at the next pull-down | — | One loopback transfer |
| 10 `WDG_TO` | Bus activity is ignored until the watchdog expires | — | One loopback transfer that is not finished before the watchdog expires, for example one without a STOP |
| 11 `CLK_LOST` | One background check is not answered | — | `EN = 1`, `BG_EN = 1`; wait `32 × LIM` cycles of `PCLK` |
| 12 `CLK_RATIO` | 0: one end of window is ignored, so the count reaches `MAX`. 1: a window ends too early, so the count stays below `MIN` | 0, 1 | Wait 2 × `WIN` cycles of `PCLK` |
| 13 `DMA_PE` | Wrong parity at the next `ack` or `end_req` | [0] channel | One transfer with DMA |
| 14, 15 `LS_P`, `LS_I` | One different bit at the comparator input for one cycle | [4:0] bit, [7:5] group | — |
| 16 `LS_CMP` | The two comparator branches contradict each other for one cycle | [0] 0: `PCLK`, 1: `I2C_CLK` | — |
| 17 `RST_ERR` | The other domain appears to have been reset | 0: seen in `PCLK`, 1: seen in `I2C_CLK` | — |
| 24 `FIFO_CE` | One wrong bit in the next entry written | As for `FIFO_UE` | One loopback transfer |

For an `ID` or `ARG` that is not in the table, or that belongs to a part absent from this configuration, `GO` reads as 0 at once and no bit is set. Software uses `PARAM` to skip these rows.

`LOCK_ERR` is tested by writing a register while the lock is closed, and `CE_THR` by injecting `FIFO_CE` `THR` times.

**Loopback.** When `SF_TEST.LPBK = 1` (change it only while `CTRL.EN = 0`), SCL and SDA are looped back inside the IP and the two pins are released, so external devices see nothing. The controller and the target of the same IP communicate with each other; this is the only mode in which the target answers the internal controller. Both roles share the PEC block, so comparing the data of the two roles does not reveal a fault in that block. The second PEC calculation (section 2.34.4) does; software can also compare the received PEC byte with its own calculation. During loopback, `smbalert_oe_o` and `ufm_pp_en_o` are 0; the test needs `UFMCFG.UFM_EN = 0`, because in UFm the two roles do not run together. Loopback does not test the pads either; the pin monitor does so during normal operation.

Section 4.29.2 contains example code.

### 2.34.10 Interaction with other functions

| Function | Interaction |
|---|---|
| Soft reset (`CTRL.SWRST`) | Does not clear the `SF_*` registers and does not end the safe state |
| Sleep and wake-up (section 4.27) | Clear `SF_CTRL.CLK_EN` first. Faults on the `I2C_CLK` side still reach `sf_fault_i_o` while `PCLK` is stopped, and `SF_FSTAT` when `PCLK` runs again |
| Direct control (`BUSMON`) | Counts as a right to drive the bus. The pin monitor remains active. While the configuration lock is closed, open it before writing `BUSMON` |
| Clock gating | `CLKGATE.CG_DIS` does not affect any mechanism |
| DFT | During scan the `sf_*` outputs shift with the chain: the SoC masks its fault collector in test mode. During DFT insertion, add no gate that forces `sf_fault_*_o` to "normal" with `dft_test_en_i`: a fault of that gate could hide every other fault |
| `ASYNC_CLK = 0` | `CDC_ERR`, `CLK_LOST`, `CLK_RATIO` and `RST_ERR` do not exist. There is one lockstep pair, which reports in `LS_P`; `LS_I` is always 0. The two `sf_fault_*_o` outputs are identical |
| `SMBUS_EN = 0` | There is no second PEC calculation |
| Ultra Fast-mode (section 2.36) | The bus checker can compare the transmitted byte at any time, because there is no arbitration. The target role only listens, so every attempt to drive a line is reported as `BUS_DRV`. The bus has no ACK: the controller does not know that a target has lost data, so the end-to-end protection must be in the target or must use a return channel |
| SMBALERT# pin (section 2.35) | The filter of the pin and the line have no mechanism at level 1. The pin is therefore only a hint: a safety-related function must read the ARA or the device status periodically |
| Hardware reset | When the SoC asserts the two resets at different times, `sf_fault_*_o` can signal a fault in between. The SoC ignores the two outputs while it resets the IP |

<a id="s2-35"></a>

## 2.35 SMBALERT# pin

SMBALERT# is an open-drain, active-low line shared by all targets on an SMBus. A target pulls the line low to tell the controller that there is a request; the controller reads the ARA (section 2.28) to find out whose request it is. Present when `SMBUS_EN = 1`, usable while `SMB_CTRL.SMBUS = 1`.

<p align="center"><img src="figures/fig_smbalert.svg" alt="Figure 2-56 SMBALERT# pin"></p>
<p align="center"><em>Figure 2-56 SMBALERT# pin</em></p>

Figure 2-56 shows two devices on one line. At A, the target software sets `REQ` and hardware pulls the line. In the controller, `LINE` goes to 1, the flag `ALERT` is set and the interrupt rises. At B, the controller software clears the flag and then reads the ARA. At C, the controller NACKs the address byte; the target clears `REQ`, sets `ARA_DONE` and releases the line, and `LINE` returns to 0.

**Target role.** `smbalert_oe_o = 1` while `CTRL.EN = TGT_EN = 1`, `SMB_CTRL.SMBUS = ALERT_OE = 1` and `SMB_ALERT.REQ = 1`. Software only sets `REQ`; hardware pulls and releases the line.

| Event | SMBALERT# line |
|---|---|
| Software sets `REQ = 1` | Pulled 1 `I2C_CLK` cycle after `REQ` has taken effect in the `I2C_CLK` domain. At that moment the target is ready to answer the ARA |
| The IP has answered the ARA and hardware clears `REQ` (`ARA_DONE`) | Released 1 cycle later |
| The IP loses arbitration while it answers the ARA | Still pulled: the request has not been served |
| Software withdraws the request (`REQ = 0`) | Released |
| `CTRL.EN = 0`, `TGT_EN = 0`, `SWRST`, safe state, `dft_test_en_i = 1` | Released |

- When `ARA_EN = 0` or `ADDR0_EN = 0`, the IP still pulls the line but does not answer the ARA. Software must clear `REQ` itself.
- `ALERT_OE = 0`: `REQ` only allows the answer to an ARA, and the pin is not pulled.

**Controller role.** `smbalert_i` passes through a synchronizer and a filter like SCL, with `SPKLEN_FS`. `SMB_APIN.LINE = 1` while `CTRL.EN = SMB_CTRL.SMBUS = 1`, the line is low and the IP itself does not pull it. `SMB_APIN.ALERT` is set each time `LINE` changes from 0 to 1, also when the line was already low before the IP was enabled. When `SMB_APIN.IE = 1`, this flag drives `irq_o` and `irq_ctrl_o`.

- `ALERT` reports the **edge**, `LINE` reports the **level**. Several targets can pull the line together, and it stays low until the last target has been served. Software therefore clears `ALERT` first, then reads the ARA repeatedly until `LINE = 0` or the ARA address is NACKed. In this order no request is missed.
- `LINE` reaches the `PCLK` side a few cycles later. If the line goes high and low again within one `PCLK` cycle, `ALERT` may not be set again, but `LINE` still reads 1, so the loop above is still correct.
- When the IP itself has just released the line, the pull-up needs some time to raise it. During that time `LINE` can go to 1 although no device has a request. The ARA read is then NACKed; this is a normal case.
- The wake-up source `WAKE_CTRL.ALERT` works in the `I2C_CLK` domain, so it also reports while `PCLK` is stopped (section 2.31).
- `SMB_APIN` does not depend on `CTRL_EN`. A device that is only a target can also read the state of the line.
- The software sequence is in section 4.23.

**In UFm** there is no ARA, because the bus has no read direction. The pin still works and is the only way for a target to notify the controller. The target software clears `REQ` itself when it sees that the request has been served.

<a id="s2-36"></a>

## 2.36 Ultra Fast-mode (UFm)

UFm is a unidirectional mode up to 5 MHz: the controller drives both SCL and SDA push-pull, and the targets only listen. The mode is common to the whole bus and does not change during operation. Software selects it with `UFMCFG.UFM_EN` while `CTRL.EN = 0`. The software sequence is in section 4.30.

| Property of the standard | Consequence |
|---|---|
| There is only one controller; SCL and SDA are push-pull | No arbitration and no clock synchronization. Two controllers on the same bus would drive against each other |
| A target never drives a line | No ACK, no clock stretching, no read direction |
| The controller always drives the 9th bit high | The controller does not know whether a target has received the byte |
| Free bus: the controller drives both lines high | No pull-up is needed for operation, but a weak pull-up is needed to hold the level while the controller is not enabled |

### 2.36.1 Pad connection

<p align="center"><img src="figures/fig_ufm_pads.svg" alt="Figure 2-57 Pad connection for UFm"></p>
<p align="center"><em>Figure 2-57 Pad connection for UFm</em></p>

Figure 2-57 shows both modes. On the left, in the bidirectional modes, the pads only pull the lines down. On the right, in UFm, the controller drives both levels and the targets only listen.

- `ufm_pp_en_o = 1` from 1 cycle after `EN = CTRL_EN = UFM_EN = 1` has taken effect in the `I2C_CLK` domain. If `CTRL_EN` is cleared during a transfer, it stays 1 until the STOP has been sent.
- While `ufm_pp_en_o = 1`: `*_oe_o = 1` drives the low level, `*_oe_o = 0` drives the high level. The rest of the IP does not need to know this difference.
- In the target role, `scl_oe_o = sda_oe_o = ufm_pp_en_o = 0` at all times.
- During reset, with `EN = 0` or in the safe state, both lines are released. The weak pull-ups hold the bus high.
- Do not connect a bidirectional I2C device to a UFm bus. Such a device ACKs by pulling SDA low, and a short-circuit current flows through the two pads.

### 2.36.2 Controller role

<p align="center"><img src="figures/fig_ufm_transfer.svg" alt="Figure 2-58 Write transfer in UFm"></p>
<p align="center"><em>Figure 2-58 Write transfer in UFm</em></p>

Figure 2-58 shows a write of one byte to address `0x50`. In every ninth pulse the controller drives SDA high and does not sample it.

Commands, FIFOs, DMA, PEC and interrupts do not change. Differences:

| Subject | Behavior in UFm |
|---|---|
| `START` command with `DATA[0] = 1` | Command error E10: `CSTAT.CMD_ERR`. Nothing is sent if it is the first START. The same applies to a Quick Command read |
| `READ` command | Always error E1, E2 or E5, because there is never a read direction |
| 9th bit | SDA is high and is not sampled. No `NACK`, `CSTAT.NACK_ADDR`, `CSTAT.NACK_DATA`. `CMD.NAKOK` has no effect |
| Arbitration, clock synchronization | Off, as in Hs-mode. A level on SDA that differs from the transmitted value does not stop the transfer; with `SAFETY_LVL ≥ 1`, the bus checker detects it (section 2.34.4) |
| SDA does not go high at a STOP (section 2.8.8) | `ARB_LOST` is still reported. In UFm it means that the line is shorted or another device drives it |
| `CTRL.HS_EN` | Ignored |
| `CTRL.STARTBYTE_EN` | Works: the START byte is the only byte whose 8th bit is 1 |
| `CTRL.BUSCLR`, `CTRL.SMBRST` | Refused: the bit clears itself at once, without `BUSCLR_DONE`. A target cannot hold SDA, so no bus clear is needed |
| CMD FIFO empty during a transfer | SCL is held low as usual. The standard has no minimum frequency |
| 10-bit address, general call, Software Reset (`0x00`, `0x06`) | Work, write direction only |
| `CMD.CNT`, `CMD.BLK`, `CMD.PEC` | Work with write commands |
| `CXFER.BYTES` | Number of data bytes sent, because there is no ACK to count |

In UFm, `CMPL` only means that the controller has finished sending. To be sure that the data has arrived, use the PEC and a return channel, for example the SMBALERT# pin.

### 2.36.3 Target role

The target role works only while `CTRL_EN = 0`. When `CTRL_EN = TGT_EN = 1`, the IP is the controller and receives nothing.

<p align="center"><img src="figures/fig_ufm_overrun.svg" alt="Figure 2-59 UFm target when TRX has no space"></p>
<p align="center"><em>Figure 2-59 UFm target when TRX has no space</em></p>

Figure 2-59 shows a frame that is too long for the FIFO. When TRX has fewer than 2 free entries, the received byte is lost and `TRX_OVF` is set. The target ignores the rest of the frame, but still writes the end entry at the STOP; `DATA = 0x80` tells that this frame has lost a byte.

| Subject | Behavior in UFm |
|---|---|
| Matching write address (slots 0–3, 10-bit, general call) | The address entry goes to TRX, `TADDR` is set, SDA is not pulled. "The target ACKs" in this document then reads as "the target matches" |
| Address with R/W = 1 | No match, ignored |
| Data byte | Goes to TRX. The target never pulls SCL: `NOSTRETCH` is taken as 1 |
| TRX has fewer than 2 free entries | The byte is lost. `TRX_OVF` is set, the rest of the frame is ignored until Sr or STOP, and the end entry is still written, with bit 7 of `DATA` = 1. Software discards exactly the frame that has this bit (section 2.9.2) |
| `ACKCTL`, `AACK`, `QUICK_RD`, Device ID, ARA, ARP | No effect: all of them need to drive SDA or need the read direction |
| PEC (`SMB_CTRL.SMBUS = 1`) | The CRC is checked over the whole packet. The result is only in bit `PEC` of the end entry; `PEC_ERR` is not set, because there is no ACK per byte. A frame that has lost a byte always has `PEC = 0` |
| `QUICK` (write address followed by a STOP), `GC_SWRST`, `TSTOP`, wake-up | Work |

In UFm the controller does not know that the target has lost a byte, and several frames can arrive before software reads TRX. Example with four consecutive frames:

| Frame on the bus | In TRX | Software |
|---|---|---|
| 1: enough room | address, D0, D1, `{10, 0x00}` | Processes it |
| 2: TRX has no room at D1 | address, D0, `{10, 0x80}` | Discards it |
| 3: no room even for the address byte | nothing | Does not see this frame; only `TRX_OVF` |
| 4: software has read part of TRX | address, D0, D1, `{10, 0x00}` | Processes it |

At 5 MHz one byte takes 1.8 µs. A TRX FIFO of 16 entries holds about 28 µs of data, so a frame longer than 14 bytes needs DMA or a CPU that drains the FIFO in time.

### 2.36.4 Timing

Limits of the standard, measured at V_IL = 0.3·VDD and V_IH = 0.7·VDD:

| f_SCL | tLOW | tHIGH | tHD;STA, tSU;STA, tSU;STO | tBUF | tSU;DAT | tHD;DAT, tVD;DAT | t_r, t_f | tSP |
|---|---|---|---|---|---|---|---|---|
| ≤ 5 MHz | ≥ 50 ns | ≥ 50 ns | ≥ 50 ns | ≥ 80 ns | ≥ 30 ns | ≥ 10 ns | ≤ 50 ns | ≤ 10 ns |

UFm uses the F/S registers (`TIM_*`, `FILTER.SPKLEN_FS`) with the formulas of section 2.17.2. With `SPKLEN_FS = ceil(10 ns / T)`, the recommended values are:

| f_I2C_CLK, `SYNC_STAGES` | `SPKLEN_FS` | `SCL_LOW` | `SCL_HIGH` | `THD_STA`, `TSU_STA`, `TSU_STO` | `TBUF` | `THD_DAT` | f_SCL | tLOW min | tHIGH min | tSU;DAT min (t_r = 50 ns) |
|---|---|---|---|---|---|---|---|---|---|---|
| 100 MHz, 2 | 1 | 10 | 2 | 5 | 8 | 1 | 5.0 MHz | 130 ns | 50 ns | 30 ns |
| 100 MHz, 3 | 1 | 10 | 2 | 5 | 8 | 1 | 4.5 MHz | 140 ns | 60 ns | 30 ns |
| 200 MHz, 2 | 2 | 22 | 8 | 10 | 16 | 1 | 5.0 MHz | 130 ns | 60 ns | 50 ns |
| 50 MHz, 2 | 1 | 6 | 2 | 3 | 4 | 1 | 3.1 MHz | 180 ns | 100 ns | 30 ns |

- f_SCL in the table is calculated with t_r = t_f = 0 and pads without delay. Real delays make the period longer, so the actual f_SCL is slightly lower.
- `TSU_DAT` is not used in UFm. `SCL_HIGH` = 0 and 1 are used as 2.
- The target role only needs `SPKLEN_FS` and the clock frequency. An SCL pulse of 50 ns and tSU;DAT of 30 ns need an `I2C_CLK` period of at most 20 ns.
- `BUSIDLE.IDLE_VAL` keeps its usual value; it only decides the waiting time after the IP is enabled.

<div style="page-break-after: always;"></div>

<a id="ch3"></a>

# Chapter 3 — Programmers Model

This chapter describes the IP from the software point of view. Section 3.1 gives the general register access rules: the address space, how to write `CTRL`, the locked registers and the FIFO data registers. Section 3.2 lists all registers. Section 3.3 describes each register and bit field in a common format.

<a id="s3-1"></a>

## 3.1 About the programmers model

### 3.1.1 Address space

- The IP occupies a **4 KB** region starting at the base address `I2C_BASE`, assigned by the SoC. The registers are at offsets `0x000` – `0x0E4`, `0x0F8` – `0x0FC`, and `0x100` – `0x13C` (functional safety).
- All registers are 32 bits wide and word-aligned. `PADDR[1:0]` is ignored, so every access is treated as word-aligned. Use 32-bit accesses. Exception: the raw data of a `CNT` or `BLK` command can be written to `CMD` with 8-bit accesses (section 2.21.2).
- An access to an offset not listed in Table 3-1 returns `PSLVERR`: a write is ignored and a read returns 0.
- Do not access the registers while the `PCLK` of the IP is stopped (section 2.16.2).

### 3.1.2 General access rules

- **Reserved bits** (RES0) read as 0, and writes to them are ignored. Software should write 0 to these bits for compatibility with future revisions.
- **Read-only and write-only fields.** Writes to an RO field have no effect. Reads of a WO field return 0. Neither case reports an error.
- **Effective time.** A write takes effect at the `PCLK` edge that ends the ACCESS phase, that is, with `PREADY` = 1. The new value can be read back from the next access. With `ASYNC_CLK = 1`, the bus side uses the new value a few cycles later, when `STATUS.CFG_BUSY` returns to 0 (section 2.19.2). The figures of this chapter show `ASYNC_CLK = 1`.
- **Byte strobes** (section 2.5.2). For RW, W1C and W1SC fields, only the byte lanes with `PSTRB` = 1 are affected. `CMD` and `TTXDATA` accept a write when `PSTRB` is non-zero and treat byte lanes without a strobe as 0. `DMA_CTRL`, `DMA_BLK`, `DMA1_CTRL` and `DMA1_BLK` are updated only when `PSTRB[0]` = 1. A register with a different rule, such as `TACK` and `SF_KEY`, states it in its description.
- **W1C bits.** Writing 1 clears the bit; writing 0 has no effect. Software can therefore clear exactly the required bits with a single write, without a read-modify-write. If hardware sets a bit in the same cycle in which software clears it, the bit remains 1 and the event is not lost (Figure 2-23).

### 3.1.3 Writing the `CTRL` register

`CTRL` contains two kinds of bit:

- **Configuration bits** (bits [4:0]: `EN`, `CTRL_EN`, `TGT_EN`, `HS_EN`, `STARTBYTE_EN`), of type RW: they hold the value written.
- **Command bits** (`*_FLUSH`, `ABORT`, `BUSCLR`, `SMBRST`, `SWRST`), of type W1SC: writing 1 issues the command, and hardware clears the bit when the command completes. Writing 0 to a command bit has no effect.

Because every write to `CTRL` also updates the configuration bits, a write that issues a command must carry the correct configuration value. The obvious method — read `CTRL`, set the command bit and write the value back — is **not safe**, as Figure 3-1 shows.

<p align="center"><img src="figures/fig_reg_ctrl_abort_r3.svg" alt="Figure 3-1 CTRL.ABORT command bit"></p>
<p align="center"><em>Figure 3-1 CTRL.ABORT command bit</em></p>

In Figure 3-1 the controller owns the bus. At A the write to `ABORT` is accepted without wait states. The command crosses to `I2C_CLK` while `STATUS.CFG_BUSY` = 1; then the CMD FIFO is flushed and `CSTAT.USER_ABORT` is set. The controller must still complete the current byte and send a STOP, and `ABORT` reads as 1 throughout this interval: a read of `CTRL` at B still returns `ABORT` = 1. At C the controller has sent the STOP, `ABORT` clears itself and `INTR_STAT.CMPL` is set. If software reads `CTRL` at B, modifies a configuration bit and writes the value back, it issues `ABORT` a second time. If that write arrives after C, it flushes the CMD FIFO and thereby cancels the commands already queued for the next transfer. `BUSCLR` and `SMBRST` have the same problem.

Recommended method: keep the configuration value in a software variable, and issue every command by writing `CTRL` = (configuration) | (command bit). The example driver in Chapter 4 uses the functions `ctrl_set_cfg()` and `ctrl_cmd()` for this purpose (section 4.1).

The FIFO flush commands need no wait: `CMD_FLUSH`, `CRX_FLUSH`, `TTX_FLUSH` and `TRX_FLUSH` take effect at the write edge and always read as 0. A following write to `CMD` or `TTXDATA` is held automatically until the flush is complete; a following read of `CRXDATA` or `TRXDATA` can find the FIFO empty (section 2.5.3). `CMD_FLUSH` also unlocks the CMD FIFO (section 2.8.11). `SWRST` reads as 1 until both clock domains have been reset (section 2.19.4).

### 3.1.4 Registers locked by `CTRL.EN`

The registers that determine bus timing, the SMBus configuration and the safety limits can be written only while the IP is disabled (`CTRL.EN` = 0):

- `TIM_SCL`, `TIM_STA`, `TIM_STO`, `TIM_DAT`;
- `HS_TIM_SCL`, `HS_TIM_STA`, `HS_TIM_STO`, `HS_TIM_DAT`;
- `FILTER`, `BUSIDLE`;
- `TADDR2`, `TMASK`, `TADDR10`;
- `SMB_CTRL`, `SMB_TLOW`, `RECOV`, `ARP_CTRL`, `UDID0`–`UDID3`, `UFMCFG`;
- with `SAFETY_LVL` ≥ 1: `SF_FEN`, `SF_SEN`, `SF_WDG`, `SF_PAD`, `SF_CLK`, `SF_CLKLIM`. These six also need the `SF_KEY` lock to be open (section 2.34.8).

Among the address registers, only `TADDR` can be written while the IP runs, because ARP and software may have to change the main address. The target samples it at each START. To change slots 2 and 3, the masks or the 10-bit address, disable the IP first (section 4.18.2).

Changing these values during a transaction could produce non-compliant SCL pulses. While `CTRL.EN` = 1, writes are ignored **without an error response** (`PSLVERR` = 0), as Figure 3-2 shows. Software can detect an ignored write only by reading the register back.

<p align="center"><img src="figures/fig_reg_lock_r3.svg" alt="Figure 3-2 Write to a locked register"></p>
<p align="center"><em>Figure 3-2 Write to a locked register</em></p>

In Figure 3-2, a write to `TIM_SCL` while the IP is enabled is ignored (A), without `PSLVERR`. After `CTRL.EN` = 0 is written, the same write is held with `PREADY` = 0 until `CFG_BUSY` = 0 and then takes effect (B). The value `0x0064_0087` (`SCL_HIGH` = 100, `SCL_LOW` = 135) is a Fast-mode configuration for `I2C_CLK` = 100 MHz.

The standard procedure is to configure every register while the IP is disabled and only then set `CTRL.EN` (section 4.4). `TIMEOUT`, `TADDR` and `TCFG` are not locked and can be written at any time (exception: while ARP manages the address, `TADDR.ADDR0` cannot be written, see section 2.29.1).

With `SAFETY_LVL` ≥ 1, software can also lock the configuration with `SF_KEY` and `SF_CTRL.CFG_LOCK` (section 2.34.8). Unlike the lock by `CTRL.EN`, a write refused by this lock returns `PSLVERR`.

`SEL`, `PFC`, `END_EN` and `BLK` of each DMA channel have their own lock, tied to the state of the DMA channel instead of `CTRL.EN` (section 3.3.30).

### 3.1.5 FIFO data registers

`CMD`, `CRXDATA`, `TTXDATA` and `TRXDATA` do not store a value like ordinary registers. They are the input and output ports of the four FIFOs: each write to `CMD` or `TTXDATA` adds one entry to a FIFO, and each read of `CRXDATA` or `TRXDATA` removes one entry. Figure 3-3 shows two consecutive reads of `CRXDATA`.

<p align="center"><img src="figures/fig_reg_fifo_read.svg" alt="Figure 3-3 FIFO data register read"></p>
<p align="center"><em>Figure 3-3 FIFO data register read</em></p>

In Figure 3-3 the CRX FIFO holds one entry. The first read returns `0x15A` (`LAST` = 1, `DATA` = `0x5A`) and pops the entry (A). The second read finds the FIFO empty: `PSLVERR` = 1, `PRDATA` = 0, and `INTR_STAT.FIFO_ERR` is set in the next cycle (B).

This has four consequences for software:

- Do not read `CRXDATA` or `TRXDATA` only to inspect the value, including from a debugger: the read removes an entry. If a debugger reads every register of a peripheral automatically, exclude these two offsets.
- A read never waits for data. A FIFO that is draining after a flush, or an IP in `SWRST`, is treated as empty.
- Check `STATUS` or `FIFO_STAT` before an access. A write to a full FIFO or a read of an empty FIFO returns `PSLVERR`, discards the data and sets `INTR_STAT.FIFO_ERR`.
- If the bus fabric does not forward APB errors to the CPU, `INTR_STAT.FIFO_ERR` is the only way to detect these access errors.

### 3.1.6 Register description format

Section 3.3 describes each register in the same format:

- **Purpose**: what the register is for.
- **Usage constraints**: when and how software may access the register, for example lock conditions, write order and the effect of `PSTRB`.
- **Configurations**: integration parameters on which the register depends. Present only for some registers.
- **Attributes**: width, access type, offset and reset value.
- **Bit-assignment figure**: position of the fields; grey areas are reserved bits.
- **Field table**: bit position, name, access type, reset value and function of each field.

The **Type** column of Table 3-1 gives the overall type of the register. A register with several field types is listed as RW; for example, `INTR_STAT` contains W1C and RO bits. The exact type of each field is given in its field table, and the meaning of each type in the Conventions. Reset values are written in hexadecimal (`0x`) or binary (`0b`). The reset values of the timing registers correspond to `I2C_CLK` = 100 MHz.


<a id="s3-2"></a>

## 3.2 Register summary

Table 3-1 shows the registers in offset order from the base address.

*Table 3-1 apb_i2c register summary*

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

<a id="s3-3"></a>

## 3.3 Register descriptions

This section describes the apb_i2c registers. Table 3-1 provides cross-references to individual registers.

<a id="reg-ctrl"></a>
### 3.3.1 Control Register, CTRL

The CTRL characteristics are:

- **Purpose**

  Enables and disables the IP, selects the controller and target roles, selects how the controller opens a transaction, and accepts one-shot commands: FIFO flush, transfer abort, bus clear and soft reset.

- **Usage constraints**

  The register holds both configuration bits (bits [4:0]) and W1SC command bits. To issue a command, write the current configuration value together with the command bit. Do not use read-modify-write (section 3.1.3).

  Each bit group is updated only when its byte lane has `PSTRB` = 1: bits [4:0] need `PSTRB[0]`, bits [11:8] need `PSTRB[1]`, bits [18:16] need `PSTRB[2]` and bit [31] needs `PSTRB[3]`.

  Clearing `EN` while the controller owns the bus releases the bus immediately without a STOP. Use this only for error recovery. To stop a transfer cleanly, use `ABORT`.

  With `ASYNC_CLK` = 1, `CTRL` crosses the clock boundary: a further write while `STATUS.CFG_BUSY` = 1 is stalled with `PREADY` = 0 (section 2.19).

- **Attributes**

  CTRL is a 32-bit read/write register at offset 0x000 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-4 shows the CTRL bit assignments.

<p align="center"><img src="figures/CTRL.svg" alt="Figure 3-4 CTRL bit assignments"></p>
<p align="center"><em>Figure 3-4 CTRL bit assignments</em></p>

Table 3-2 shows the CTRL bit assignments.

*Table 3-2 CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | SWRST | W1SC | `0b0` | Soft reset. Writing 1 resets both clock domains, the `I2C_CLK` side first (section 2.19): SCL and SDA are released, the FSMs return to their reset state, the four FIFOs are emptied, all event bits of `INTR_STAT`, `CSTAT`, `TSTAT`, `CXFER`, `TXFER`, `PEC_STAT`, `WAKE_STAT`, `STATUS.CMD_LOCKED`, `ARP_STAT.AR` and the events of `ARP_STAT`, `SMB_ALERT.REQ`, `SMB_APIN.ALERT`, the hold state of `TACK`, and `EN`, `DONE`, `DENY`, `END` of both DMA channels are cleared, and `CTRL.EN`, `CTRL_EN`, `TGT_EN`, `ABORT`, `BUSCLR`, `SMBRST` return to 0. Configuration is retained (section 2.3.3).<br><br>The bit reads as 1 until the reset is complete, after a few cycles of each clock; software waits until it reads as 0. Until then every write is stalled with `PREADY` = 0, except writes to `CLKMON`. `HS_EN` and `STARTBYTE_EN` take the values written in the same access.<br><br>With `ASYNC_CLK` = 0, the reset completes in one `PCLK` cycle and the bit always reads as 0. |
| [30:19] | - | RES0 | - | Reserved, RES0. |
| [18] | SMBRST | W1SC | `0b0` | SMBus reset (section 2.27). Write 1 to hold SCL low for `RECOV.RSTLOW` × 256 cycles, long enough for every SMBus device on the bus to reset its interface, and then send a STOP. The bit reads as 1 while the operation runs and clears itself when it completes; `INTR_STAT.BUSCLR_DONE` is then set.<br><br>The command is accepted only when `EN` = `CTRL_EN` = 1 and the controller does not own the bus. Otherwise the bit clears immediately. A START command that waits for a free bus is kept, as with `BUSCLR`.<br><br>`ABORT` stops an SMBus reset that is running. Do not write `ABORT` and `SMBRST` in the same access. |
| [17] | BUSCLR | W1SC | `0b0` | Bus clear. Write 1 to free the bus when a target holds SDA low: the controller sends nine SCL pulses followed by a STOP (section 2.8.12). Use it only when the bus is known to be stuck: on a working bus, these pulses destroy the transaction of another controller. The bit reads as 1 while the bus clear runs, including the SMBus reset that hardware adds when `RECOV.BC_RST` = 1 and SDA is still low, and clears itself when everything has completed; `INTR_STAT.BUSCLR_DONE` is then set.<br><br>The command is accepted only when `EN` = `CTRL_EN` = 1 and the controller does not own the bus. Otherwise the bit clears immediately and nothing happens on the bus. A START command that waits for a free bus does not prevent the bus clear: it is kept and sent afterwards.<br><br>`ABORT` stops a bus clear that is running. Do not write `ABORT` and `BUSCLR` in the same access. |
| [16] | ABORT | W1SC | `0b0` | Controller transfer abort (section 2.8.11). Write 1 to request an abort. The CMD FIFO is flushed, `CSTAT.USER_ABORT` is set, and `EN` of the DMA channel with `SEL` = CMD is cleared. With `RECOV.CMD_LOCK` = 1, the CMD FIFO is locked.<br><br>If the controller owns the bus, it completes the current byte, sends a STOP and then sets `INTR_STAT.CMPL`; the bit reads as 1 until then (Figure 3-1). If the controller does not own the bus, the bit clears immediately and no event occurs.<br><br>If a bus clear or an SMBus reset is running, SCL and SDA are released at once; `INTR_STAT.BUSCLR_DONE` and `CSTAT.BC_FAIL` are set. |
| [15:12] | - | RES0 | - | Reserved, RES0. |
| [11] | TRX_FLUSH | W1SC | `0b0` | TRX FIFO flush. Writing 1 empties the TRX FIFO. Reads as 0. |
| [10] | TTX_FLUSH | W1SC | `0b0` | TTX FIFO flush. Writing 1 empties the TTX FIFO. Use only when the target is not acting as target-transmitter. Reads as 0. |
| [9] | CRX_FLUSH | W1SC | `0b0` | CRX FIFO flush. Writing 1 empties the CRX FIFO. Reads as 0. |
| [8] | CMD_FLUSH | W1SC | `0b0` | CMD FIFO flush. Writing 1 empties the CMD FIFO, and unlocks it if `STATUS.CMD_LOCKED` = 1. A START command that waits for the bus (`STATUS.CTRL_WAIT` = 1) is cancelled as well, without any event (section 2.8.5). Stop the writer of the commands first (CPU, and the DMA channel with `SEL` = CMD): this bit does not disable the DMA channel. Use only when `STATUS.CTRL_ACTIVE` = 0; to stop a transfer that is running on the bus, use `ABORT`. Reads as 0. |
| [7:5] | - | RES0 | - | Reserved, RES0. |
| [4] | STARTBYTE_EN | RW | `0b0` | START byte. Ignored when `HS_EN` = 1.<br><br>`0b0` The controller opens a transaction with a normal START.<br>`0b1` On every new START, the controller sends `S 0000_0001 Ā Sr` before the address byte (section 2.8.10). |
| [3] | HS_EN | RW | `0b0` | Controller Hs-mode.<br><br>`0b0` The controller uses F/S-mode.<br>`0b1` On every new START, the controller sends the controller code `0000_1` + `HSCFG.MCODE` in F/S-mode, then a Repeated START, and runs in Hs-mode until the STOP (section 2.8.9). |
| [2] | TGT_EN | RW | `0b0` | Target enable. Sampled at every START (S or Sr). If the bit is cleared during a transaction, the target completes that transaction before it stops responding. This is the safe way to disable the target on a running bus (section 4.18.2).<br><br>`0b0` The target does not respond to any address.<br>`0b1` The target responds to the addresses configured in `TADDR` and `TCFG`. |
| [1] | CTRL_EN | RW | `0b0` | Controller enable. Clearing the bit while the controller owns the bus, or while a START command waits for a free bus, acts as `ABORT`. Clearing it while the controller is idle keeps the commands in the CMD FIFO.<br><br>`0b0` Controller disabled.<br>`0b1` The controller fetches and executes commands from the CMD FIFO. |
| [0] | EN | RW | `0b0` | IP enable.<br><br>`0b0` IP disabled. The FSMs are held in reset, SCL and SDA are released, the bus monitor stops and the bus state returns to F/S-mode. FIFO contents and registers are retained. Locked registers are writable (section 3.1.4).<br>`0b1` IP enabled. The bus monitor starts observing the bus; `STATUS.BUS_BUSY` = 1 until the IP detects a STOP, or detects SCL = SDA = 1 continuously for `BUSIDLE.IDLE_VAL` cycles. |

<a id="reg-status"></a>
### 3.3.2 Status Register, STATUS

The STATUS characteristics are:

- **Purpose**

  Reports the current state of the bus, the controller, the target and the four FIFOs.

- **Usage constraints**

  The value changes continuously with bus activity; each read is a snapshot. Writes are ignored.

- **Attributes**

  STATUS is a 32-bit read-only register at offset 0x004 from the apb_i2c base address. The reset value is `0x0000AA00`.

  The reset value corresponds to four empty FIFOs.

Figure 3-5 shows the STATUS bit assignments.

<p align="center"><img src="figures/STATUS.svg" alt="Figure 3-5 STATUS bit assignments"></p>
<p align="center"><em>Figure 3-5 STATUS bit assignments</em></p>

Table 3-3 shows the STATUS bit assignments.

*Table 3-3 STATUS bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:21] | - | RES0 | - | Reserved, RES0. |
| [20] | CTRL_WAIT | RO | `0b0` | A START command has left the CMD FIFO and waits for the bus. 1 from the moment the controller accepts the command until the START appears on the bus, also while a bus clear or an SMBus reset comes in between. Drop this command with `CTRL.CMD_FLUSH` or `CTRL.ABORT` (section 2.8.5). When the wait ends because of `RECOV.BFT` or `ABORT`, the bit returns to 0 only after the cause can be read in `CSTAT`. To conclude that the controller is idle, also check `CTRL_ACTIVE` = 0 and `CMD_EMPTY` = 1, and read `STATUS` twice. |
| [19] | CMD_LOCKED | RO | `0b0` | The CMD FIFO is locked after an abort (section 2.8.11). Can be 1 only when `RECOV.CMD_LOCK` = 1. While locked, every entry written to `CMD` is accepted without an error and discarded, and causes no bus activity. Unlock with `CTRL.CMD_FLUSH` = 1; a soft reset also unlocks it. |
| [18] | CFG_BUSY | RO | `0b0` | A register write is being transferred to the `I2C_CLK` domain. Always 0 when `ASYNC_CLK` = 0. While this bit is 1, every write is stalled with `PREADY` = 0, except writes to registers that belong to the `PCLK` domain only (section 2.19). The wait is bounded by `CLKMON.LIM`. The background check of `CLKMON.BG_EN` does not set this bit. |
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
| [7] | BUSCLR_ACTIVE | RO | `0b0` | Bus clear in progress. 1 from acceptance of the `CTRL.BUSCLR` command until its SCL pulses and its STOP have ended. If an SMBus reset follows (`RECOV.BC_RST` = 1), this bit returns to 0 and `SMBRST_ACTIVE` becomes 1, while `CTRL.BUSCLR` stays 1 (section 2.27). |
| [6] | HS_ACTIVE | RO | `0b0` | Bus in Hs-mode. 1 from the moment the bus monitor detects an Hs controller code, sent by the IP or by another controller, until the next STOP, until the bus becomes free without a STOP (`BUSIDLE.IDLE_VAL`), or until `CTRL.EN` = 0. Same value as the `hs_mode_o` output. |
| [5] | TGT_HOLD | RO | `0b0` | Target clock stretching. 1 while the target holds SCL low waiting for software: no room in the TRX FIFO while receiving, TTX FIFO empty while transmitting (section 2.9.4), or waiting for `TACK` (section 2.23; `TACK.HOLD` = 1 in that case). |
| [4] | TGT_RW | RO | `0b0` | Target direction in the current transaction.<br><br>`0b0` Target receives (the external controller writes).<br>`0b1` Target transmits (the external controller reads). |
| [3] | TGT_ACTIVE | RO | `0b0` | Target addressed. 1 from the moment the target ACKs one of its addresses until the STOP, until a Repeated START with a non-matching address or with one that starts a Device ID, ARA or ARP access, until `SCL_TOUT`, or until the bus becomes free without a STOP (section 2.9.9). When the bit returns to 0, every event of that transaction is already in `INTR_STAT` (section 2.19.3). |
| [2] | CTRL_HOLD | RO | `0b0` | The controller holds SCL low because the CMD FIFO is empty (waiting for the next command) or the CRX FIFO is full (waiting for software to read). |
| [1] | CTRL_ACTIVE | RO | `0b0` | Controller active. 1 while the controller owns the bus, from the START it sends until the STOP or a lost arbitration, and while a bus clear or an SMBus reset is running. A START command that still waits for the bus does not set this bit: see `CTRL_WAIT`. When the bit returns to 0, all events and all `CSTAT` bits of that transfer can already be read (section 2.19.3). |
| [0] | BUS_BUSY | RO | `0b0` | Bus busy.<br><br>`0b0` Bus free: the IP has detected a STOP, or SCL = SDA = 1 continuously for `BUSIDLE.IDLE_VAL` cycles.<br>`0b1` Bus busy: the IP has detected a START or SCL low but no STOP yet, or the IP has just been enabled and has not yet established that the bus is free. |

<a id="reg-intr-stat"></a>
### 3.3.3 Interrupt Status Register, INTR_STAT

The INTR_STAT characteristics are:

- **Purpose**

  Reports the raw status, that is before masking, of the 32 interrupt sources.

- **Usage constraints**

  An event bit (W1C) is set by hardware when the event occurs and stays set until software writes 1 to it. Writing 0 has no effect. If hardware sets and software clears the bit in the same cycle, the bit stays 1 (section 2.12.3). Writing `0xFFFF_FCFC` clears all event bits.

  A level bit (RO) reflects a FIFO threshold condition directly. Software cannot clear it; it returns to 0 when the condition ends.

  Bits are set even when the corresponding `INTR_EN` bit is 0, so software can poll this register without enabling interrupts.

- **Configurations**

  When `SMBUS_EN` = 0, bits `PEC_ERR`, `ARA_DONE`, `ARP`, `TEXT_TOUT` and `CEXT_TOUT` always read as 0; `SDA_TOUT` still works. When `ARP_EN` = 0, bit `ARP` always reads as 0. When `ASYNC_CLK` = 0, bit `CLK_LOST` always reads as 0. When `DMA_CH` = 0, bit `DMA_DONE` always reads as 0.

- **Attributes**

  INTR_STAT is a 32-bit read/write register at offset 0x008 from the apb_i2c base address. The reset value is `0x00000201`.

  After reset, `CMD_THR` and `TTX_THR` read as 1 because the CMD and TTX FIFOs are empty and the thresholds are 0. They do not cause an interrupt because `INTR_EN` = 0.

Figure 3-6 shows the INTR_STAT bit assignments.

<p align="center"><img src="figures/INTR_STAT.svg" alt="Figure 3-6 INTR_STAT bit assignments"></p>
<p align="center"><em>Figure 3-6 INTR_STAT bit assignments</em></p>

Table 3-4 shows the INTR_STAT bit assignments.

*Table 3-4 INTR_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | QUICK | W1C | `0b0` | The target received a Quick Command: a STOP (or Sr) right after the address ACK. Direction in `TSTAT.RW`. Does not apply to the general call and 10-bit addresses. Group `irq_tgt_o`. |
| [30] | SDA_TOUT | W1C | `0b0` | SDA stuck. Set when `RECOV.SDA_TOUT_EN` = 1 and SDA stays low while SCL is high for `TIMEOUT.TOUT_VAL` `I2C_CLK` cycles (section 2.26). Reported only; the IP takes no action. Group `irq_err_o`. |
| [29] | CEXT_TOUT | W1C | `0b0` | The cumulative time by which the controller of the IP stretched SCL within one byte exceeded `SMB_TLOW.CEXT`. Group `irq_err_o`. |
| [28] | TEXT_TOUT | W1C | `0b0` | The cumulative time by which a target stretched SCL in the transaction exceeded `SMB_TLOW.TEXT`. If the IP target was stretching, it has released SCL and SDA; the TTX FIFO is flushed if the target was answering a read with data from TTX. Group `irq_err_o`. |
| [27] | ARP | W1C | `0b0` | An ARP event occurred. The event type is in `ARP_STAT`. Group `irq_tgt_o`. |
| [26] | ARA_DONE | W1C | `0b0` | The IP has answered the Alert Response Address, and hardware has cleared `SMB_ALERT.REQ`. Group `irq_tgt_o`. |
| [25] | CLK_LOST | W1C | `0b0` | `I2C_CLK` lost. Set together with `CLKMON.LOST`, when the `I2C_CLK` domain does not answer a handshake or a background check within the limit (section 2.19.5). Group `irq_err_o`. |
| [24] | PEC_ERR | W1C | `0b0` | A received PEC byte was wrong, in the controller or the target role. Details in `PEC_STAT`. Group `irq_err_o`. |
| [23] | TARB_LOST | W1C | `0b0` | The target lost arbitration while transmitting: it released SDA (bit 1) but the bus was 0 (section 2.24). The TTX FIFO is flushed if the target was sending data from TTX; the Device ID sets this bit but does not flush TTX. ARA and ARP do not set this bit. Group `irq_tgt_o`. |
| [22] | TACK_REQ | W1C | `0b0` | The target has received the 8 bits of a byte and holds SCL, waiting for the ACK/NACK decision through `TACK`. Group `irq_tgt_o`. |
| [21] | DMA_DONE | W1C | `0b0` | DMA channel done. Set together with `DMA_STAT.DONE` or `DMA1_STAT.DONE`. Drives `irq_ctrl_o` when the channel with `DONE` = 1 serves CMD or CRX, `irq_tgt_o` when it serves TTX or TRX, and always `irq_o` (section 2.12.2). |
| [20] | FIFO_ERR | W1C | `0b0` | FIFO access error. Set when a write to `CMD` or `TTXDATA` finds the FIFO full, or a read of `CRXDATA` or `TRXDATA` finds the FIFO empty. That access also returns `PSLVERR`. Group `irq_err_o`. |
| [19] | BUS_ERR | W1C | `0b0` | Bus error. Set when the bus monitor detects a START or STOP at an illegal position within a byte. If the controller owns the bus, the transfer is aborted without a STOP. If it is waiting for the bus, its command is not affected. Group `irq_err_o`. |
| [18] | SCL_TOUT | W1C | `0b0` | SCL timeout. Set when `TIMEOUT.TOUT_EN` = 1 and SCL stays low for `TIMEOUT.TOUT_VAL` `I2C_CLK` cycles; set once per SCL-low interval. The target releases the bus. With `RECOV.TOUT_STOP` = 0, the controller releases the bus. With `TOUT_STOP` = 1, the controller ends the byte and sends a STOP; if SCL stays low for another `TOUT_VAL` cycles, the bit is set a second time and the controller releases the bus (section 2.26). Group `irq_err_o`. |
| [17] | TTX_UNF | W1C | `0b0` | Target transmit underflow. The target had to send a byte with an empty TTX FIFO while not allowed to hold SCL, and sent `0xFF` instead. Occurs when `TCFG.NOSTRETCH` = 1, or when `TCFG.QUICK_RD` = 1 and the controller reads the whole first byte. Group `irq_err_o`. |
| [16] | TRX_OVF | W1C | `0b0` | Target receive overflow. Set when `TCFG.NOSTRETCH` = 1 and the TRX FIFO lacks space; the target NACKs and discards the byte. Also set when an ACKed byte that waits for space in the TRX FIFO is dropped because of `SCL_TOUT` or `TEXT_TOUT`. This flag does not tell which frame lost a byte: see bit 7 of `TRXDATA.DATA` in the end entry (section 2.9.2). Group `irq_err_o`. |
| [15] | HS_DET | W1C | `0b0` | Hs-mode detected. Set when the bus monitor receives an Hs controller code (`0000_1xxx`) followed by a NACK, whether sent by the IP or by another controller. For a code sent by the IP itself, the bit is set regardless of the ACK bit level (section 2.7.4). Group `irq_tgt_o`. |
| [14] | GC_SWRST | W1C | `0b0` | General call reset. Set when the target receives a general call whose second byte is `0x06`. The byte is still written to the TRX FIFO. The IP does not reset itself; software decides how to respond. Group `irq_tgt_o`. |
| [13] | TTX_DONE | W1C | `0b0` | Target transmit done. Set when the external controller NACKs a byte sent by the target, which ends the read. Data left in the TTX FIFO is kept when `TCFG.TTX_ACLR` = 0 and flushed when `TTX_ACLR` = 1. Group `irq_tgt_o`. |
| [12] | TSTOP | W1C | `0b0` | Target transaction end. Set at the STOP of a transaction in which the target was addressed, and when the bus becomes free by `BUSIDLE.IDLE_VAL` without a STOP while the target is addressed. The end entry is written to the TRX FIFO at the same time. Group `irq_tgt_o`. |
| [11] | TADDR | W1C | `0b0` | Target addressed. Set when the target ACKs one of its addresses or the general call address; `TSTAT` gives the address and direction. The Device ID sequence does not set this bit. Group `irq_tgt_o`. |
| [10] | TX_REQ | W1C | `0b0` | Target data request. Set when the target must send the next byte but the TTX FIFO is empty, and starts holding SCL low until software writes `TTXDATA` (section 2.9.4). Group `irq_tgt_o`. |
| [9] | TTX_THR | RO | `0b1` | TTX FIFO threshold (level bit). 1 when the TTX FIFO level ≤ `FIFO_CTRL.TTX_THR`. Group `irq_tgt_o`. |
| [8] | TRX_THR | RO | `0b0` | TRX FIFO threshold (level bit). 1 when the TRX FIFO level > `FIFO_CTRL.TRX_THR`. Group `irq_tgt_o`. |
| [7] | BUSCLR_DONE | W1C | `0b0` | Bus clear or SMBus reset ended, including when it was stopped by `CTRL.ABORT`. When an SMBus reset follows the bus clear (`RECOV.BC_RST` = 1), the bit is set only after that reset. The result is in `CSTAT.BC_FAIL`, which is set at the same time. Group `irq_ctrl_o`. |
| [6] | CMD_STALL | W1C | `0b0` | Controller waiting for a command. Set when the controller owns the bus, the previous command had no `STOP`, the CMD FIFO is empty and the controller starts holding SCL low. Group `irq_ctrl_o`. |
| [5] | CMD_ERR | W1C | `0b0` | Command sequence error. Set when the controller fetches a command that breaks the rules of section 2.8.7; the CMD FIFO is flushed and `CSTAT.CMD_ERR` is set. Group `irq_ctrl_o`. |
| [4] | ARB_LOST | W1C | `0b0` | Arbitration lost. The controller releases the bus, the CMD FIFO is flushed and `CSTAT.ARB_LOST` is set (section 2.8.8). Group `irq_ctrl_o`. |
| [3] | NACK | W1C | `0b0` | Unexpected NACK. Set when a byte sent by the controller is NACKed and the command has no `NAKOK`; the controller aborts the transfer with a STOP. `CSTAT.NACK_ADDR` or `CSTAT.NACK_DATA` tells which byte was NACKed. Group `irq_ctrl_o`. |
| [2] | CMPL | W1C | `0b0` | Controller transfer complete. Set when the controller has sent a STOP and returned to idle, including the STOP of an abort; and when the controller stops waiting for a free bus because of `RECOV.BFT` (`CSTAT.BUS_TOUT`). Not set when a transfer ends without a STOP (`SCL_TOUT`, `BUS_ERR`, lost arbitration). Group `irq_ctrl_o`. |
| [1] | CRX_THR | RO | `0b0` | CRX FIFO threshold (level bit). 1 when the CRX FIFO level > `FIFO_CTRL.CRX_THR`. Group `irq_ctrl_o`. |
| [0] | CMD_THR | RO | `0b1` | CMD FIFO threshold (level bit). 1 when the CMD FIFO level ≤ `FIFO_CTRL.CMD_THR`. Group `irq_ctrl_o`. |

<a id="reg-intr-en"></a>
### 3.3.4 Interrupt Enable Register, INTR_EN

The INTR_EN characteristics are:

- **Purpose**

  Selects which interrupt sources drive the `irq_*` lines.

- **Usage constraints**

  Bits have the same positions and names as in `INTR_STAT`. Each interrupt line is the OR of `INTR_STAT & INTR_EN` over one bit group: `irq_ctrl_o` for bits [7:0]; `irq_tgt_o` for bits [15:8], 22, 23, 26, 27 and 31; `irq_err_o` for bits [20:16], 24, 25, 28, 29 and 30; `irq_o` for bits [31:0]. Bit 21 (`DMA_DONE`) also drives `irq_ctrl_o` or `irq_tgt_o`, depending on the FIFO that the channel serves (section 2.12.2).

  The interrupt lines are driven from flops and lag `INTR_STAT` by one `PCLK` cycle. Enabling a bit whose `INTR_STAT` bit is already 1 raises the line in the next cycle.

- **Configurations**

  The bit of an interrupt that is not present (see `INTR_STAT`) can still be written and read back, but has no effect.

- **Attributes**

  INTR_EN is a 32-bit read/write register at offset 0x00C from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-7 shows the INTR_EN bit assignments.

<p align="center"><img src="figures/INTR_EN.svg" alt="Figure 3-7 INTR_EN bit assignments"></p>
<p align="center"><em>Figure 3-7 INTR_EN bit assignments</em></p>

Table 3-5 shows the INTR_EN bit assignments.

*Table 3-5 INTR_EN bit assignments*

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
### 3.3.5 Interrupt Test Register, INTR_TEST

The INTR_TEST characteristics are:

- **Purpose**

  Lets software set the event bits of `INTR_STAT`, to test the interrupt handler without creating the real condition on the bus.

- **Usage constraints**

  Writing 1 to an event bit sets the corresponding `INTR_STAT` bit exactly as the real event would; the `irq_*` line rises if the bit is enabled in `INTR_EN`. Writing 0 has no effect.

  Level bits cannot be set through this register. Reads return 0.

- **Configurations**

  Writing 1 to the bit of an interrupt that is not present (see `INTR_STAT`) has no effect.

- **Attributes**

  INTR_TEST is a 32-bit write-only register at offset 0x010 from the apb_i2c base address. The register holds no value and has no reset value.

Figure 3-8 shows the INTR_TEST bit assignments.

<p align="center"><img src="figures/INTR_TEST.svg" alt="Figure 3-8 INTR_TEST bit assignments"></p>
<p align="center"><em>Figure 3-8 INTR_TEST bit assignments</em></p>

Table 3-6 shows the INTR_TEST bit assignments.

*Table 3-6 INTR_TEST bit assignments*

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
### 3.3.6 FIFO Threshold Register, FIFO_CTRL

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

Figure 3-9 shows the FIFO_CTRL bit assignments.

<p align="center"><img src="figures/FIFO_CTRL.svg" alt="Figure 3-9 FIFO_CTRL bit assignments"></p>
<p align="center"><em>Figure 3-9 FIFO_CTRL bit assignments</em></p>

Table 3-7 shows the FIFO_CTRL bit assignments.

*Table 3-7 FIFO_CTRL bit assignments*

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
### 3.3.7 FIFO Level Register, FIFO_STAT

The FIFO_STAT characteristics are:

- **Purpose**

  Reports the number of entries in each FIFO.

- **Usage constraints**

  Writes are ignored.

  Use this register to know how many entries can be read or written back-to-back without checking the full or empty flags after each access. For example, with `CRX_LVL` = 5, software can read `CRXDATA` five times without causing `FIFO_ERR`; the CMD FIFO accepts `FIFO_DEPTH − CMD_LVL` more commands.

- **Attributes**

  FIFO_STAT is a 32-bit read-only register at offset 0x018 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-10 shows the FIFO_STAT bit assignments.

<p align="center"><img src="figures/FIFO_STAT.svg" alt="Figure 3-10 FIFO_STAT bit assignments"></p>
<p align="center"><em>Figure 3-10 FIFO_STAT bit assignments</em></p>

Table 3-8 shows the FIFO_STAT bit assignments.

*Table 3-8 FIFO_STAT bit assignments*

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
### 3.3.8 Controller Command Register, CMD

The CMD characteristics are:

- **Purpose**

  Pushes one command into the CMD FIFO. A single command produces exactly one byte on the bus (section 2.8.1). A command with `CNT` or `BLK` produces several bytes (section 2.21).

- **Usage constraints**

  The command is pushed when `PSTRB` is non-zero; byte lanes with a strobe of 0 are taken as 0.

  A write while the CMD FIFO is full returns `PSLVERR` and sets `INTR_STAT.FIFO_ERR`; the command is dropped.

  The command sequence must follow the rules in sections 2.8.7 and 2.21; otherwise the controller reports `CMD_ERR`.

  Reads return 0.

  After a write command with `CNT` or `BLK`, the next entries are **raw data bytes**: only bits [7:0] are used. Write bits [16:8] of these entries as 0; writing `CMD` with 8-bit accesses (only `PSTRB[0]` = 1) guarantees this. A command with a flag in bits [16:8] must be written in one access.

- **Attributes**

  CMD is a 32-bit write-only register at offset 0x01C from the apb_i2c base address. The register holds no value and has no reset value.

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

Figure 3-11 shows the CMD bit assignments.

<p align="center"><img src="figures/CMD.svg" alt="Figure 3-11 CMD bit assignments"></p>
<p align="center"><em>Figure 3-11 CMD bit assignments</em></p>

Table 3-9 shows the CMD bit assignments.

*Table 3-9 CMD bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:17] | - | RES0 | - | Reserved, RES0. |
| [16] | QUICK | WO | - | Quick Command read: send a STOP right after the address ACK without reading any byte (section 2.21.5). Valid only with `START` = `STOP` = 1 and `DATA[0]` = 1; any other combination is error E7 (`CMD_ERR`). A Quick Command write does not use this bit: a `START` + `STOP` command with `DATA[0]` = 0 is enough.<br><br>`0b0` An address-read command with `STOP` = 1 reads one dummy byte, NACKs it and sends a STOP. The dummy byte is not written to the CRX FIFO and not counted in `CXFER`.<br>`0b1` SMBus-compliant Quick Command read, 9 SCL pulses. |
| [15] | BLK | WO | - | SMBus block transfer with a byte count (section 2.21.3). Not allowed together with `CNT`. Requires `SMB_CTRL.SMBUS` = 1.<br><br>`0b0` Not a block transfer.<br>`0b1` Write: send `DATA` = N as the byte count, then the next N entries. Read: receive the byte count N from the target, then N bytes. |
| [14] | CNT | WO | - | Multi-byte transfer with one command (section 2.21.2). `DATA` = N with N from 1 to 255; `DATA` = 0 means 256.<br><br>`0b0` One-byte command.<br>`0b1` Write: send the next N entries. Read: receive N bytes. |
| [13] | PEC | WO | - | Packet Error Code (section 2.22). Requires `SMB_CTRL.SMBUS` = 1. Not allowed together with `START`.<br><br>`0b0` No PEC.<br>`0b1` Single command: this byte is the PEC; on a write the hardware sends the computed CRC and ignores `DATA`; on a read it checks the byte. Command with `CNT`/`BLK`: one PEC byte is appended after the last data byte. |
| [12] | NAKOK | WO | - | NACK accepted. Applies only to bytes sent by the controller (address or data).<br><br>`0b0` A NACKed byte makes the controller abort the transfer and set `INTR_STAT.NACK`.<br>`0b1` A NACKed byte does not abort; the controller executes the next command. |
| [11] | NACK | WO | - | NACK the received byte. Applies only when `READ` = 1. When `READ` = 1 and `STOP` = 1, the controller always NACKs, whatever the value of this bit.<br><br>`0b0` The controller ACKs the received byte; the target continues sending.<br>`0b1` The controller NACKs the received byte; it is the last byte of the read. |
| [10] | READ | WO | - | Byte direction. Must not be combined with `START` = 1.<br><br>`0b0` The controller sends byte `DATA`.<br>`0b1` The controller receives one byte from the target; `DATA` is ignored. |
| [9] | STOP | WO | - | STOP after this byte.<br><br>`0b0` No STOP. The controller keeps the bus and waits for the next command.<br>`0b1` Send a STOP after the ACK/NACK bit of this byte. |
| [8] | START | WO | - | START before this byte.<br><br>`0b0` The byte is a data byte.<br>`0b1` Send a START, or a Repeated START if the controller already owns the bus, before this byte. The byte is an address byte. |
| [7:0] | DATA | WO | - | Byte to send. With `START` = 1, `DATA` = `{address[6:0], R/W}`. Ignored when `READ` = 1. |

<a id="reg-crxdata"></a>
### 3.3.9 Controller Receive Data Register, CRXDATA

The CRXDATA characteristics are:

- **Purpose**

  Pops the oldest byte received by the controller from the CRX FIFO.

- **Usage constraints**

  Each read pops one entry (section 3.1.5).

  A read while the CRX FIFO is empty returns `PSLVERR` and 0, and sets `INTR_STAT.FIFO_ERR`.

  A read is never stalled. While the FIFO is draining after a `CTRL.CRX_FLUSH` command (at most `FIFO_DEPTH` `PCLK` cycles), or while `CTRL.SWRST` reads as 1, the FIFO is treated as empty.

  Writes are ignored.

- **Attributes**

  CRXDATA is a 32-bit read-only register at offset 0x020 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-12 shows the CRXDATA bit assignments.

<p align="center"><img src="figures/CRXDATA.svg" alt="Figure 3-12 CRXDATA bit assignments"></p>
<p align="center"><em>Figure 3-12 CRXDATA bit assignments</em></p>

Table 3-10 shows the CRXDATA bit assignments.

*Table 3-10 CRXDATA bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:10] | - | RES0 | - | Reserved, RES0. |
| [9] | PEC | RO | `0b0` | This byte is the PEC that the hardware has checked. The result is in `CSTAT.PEC_ERR`. |
| [8] | LAST | RO | `0b0` | Last byte of a read. The DMA uses this flag when the IP is the flow controller (section 2.13).<br><br>`0b0` The controller ACKed this byte; the read continues.<br>`0b1` Last byte of the read; the controller NACKed it. For a command with PEC, this is the PEC byte. |
| [7:0] | DATA | RO | `0x00` | Received byte. |

<a id="reg-ttxdata"></a>
### 3.3.10 Target Transmit Data Register, TTXDATA

The TTXDATA characteristics are:

- **Purpose**

  Pushes one byte into the TTX FIFO. The target sends this byte when an external controller reads from the IP.

- **Usage constraints**

  The byte is pushed when `PSTRB` is non-zero.

  A write while the TTX FIFO is full returns `PSLVERR` and sets `INTR_STAT.FIFO_ERR`; the byte is dropped.

  Keep the TTX FIFO empty outside read transactions and load it only after `TX_REQ` (section 2.9.5). Preloaded bytes can be sent to a different read transaction than intended; `TCFG.TTX_ACLR` = 1 removes this case.

  Reads return 0.

- **Attributes**

  TTXDATA is a 32-bit write-only register at offset 0x024 from the apb_i2c base address. The register holds no value and has no reset value.

Figure 3-13 shows the TTXDATA bit assignments.

<p align="center"><img src="figures/TTXDATA.svg" alt="Figure 3-13 TTXDATA bit assignments"></p>
<p align="center"><em>Figure 3-13 TTXDATA bit assignments</em></p>

Table 3-11 shows the TTXDATA bit assignments.

*Table 3-11 TTXDATA bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:10] | - | RES0 | - | Reserved, RES0. |
| [9] | PEC | WO | - | Send the hardware-computed PEC instead of `DATA` (section 2.22). Also acts as `LAST` = 1. When `SMB_CTRL.SMBUS` = 0 or `SMBUS_EN` = 0, this bit is ignored: the target sends `DATA` and does not treat the byte as the last one. Same position as `CRXDATA.PEC`. |
| [8] | LAST | WO | - | Last byte of the response. If the controller keeps reading, the target sends `0xFF` without holding SCL and without setting `TX_REQ` or `TTX_UNF`. |
| [7:0] | DATA | WO | - | Byte for the target to send. |

<a id="reg-trxdata"></a>
### 3.3.11 Target Receive Data Register, TRXDATA

The TRXDATA characteristics are:

- **Purpose**

  Pops the oldest entry recorded by the target (address, data or STOP) from the TRX FIFO.

- **Usage constraints**

  Each read pops one entry (section 3.1.5).

  A read while the TRX FIFO is empty returns `PSLVERR` and 0, and sets `INTR_STAT.FIFO_ERR`.

  A read is never stalled. While the FIFO is draining after a `CTRL.TRX_FLUSH` command (at most `TFIFO_DEPTH` `PCLK` cycles), or while `CTRL.SWRST` reads as 1, the FIFO is treated as empty.

  An address entry is written even when the external controller reads (R/W = 1), so that software knows the requested address and direction. NACKed bytes are not written (section 2.9.2).

  Writes are ignored.

- **Attributes**

  TRXDATA is a 32-bit read-only register at offset 0x028 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-14 shows the TRXDATA bit assignments.

<p align="center"><img src="figures/TRXDATA.svg" alt="Figure 3-14 TRXDATA bit assignments"></p>
<p align="center"><em>Figure 3-14 TRXDATA bit assignments</em></p>

Table 3-12 shows the TRXDATA bit assignments.

*Table 3-12 TRXDATA bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:11] | - | RES0 | - | Reserved, RES0. |
| [10] | PEC | RO | `0b0` | PEC result (section 2.22.4). Always 0 when `SMB_CTRL.SMBUS` = 0. Data entry: this byte is a PEC and it is correct. Entry with `TAG` = `0b11`: the previous packet to the target ended with a correct PEC; 0 when there was none or when the transaction has already lost a byte. End entry: the last packet to the target ended with a correct PEC; 0 when `DATA` is not `0x00`. Entry with `TAG` = `0b01`: always 0. |
| [9:8] | TAG | RO | `0b00` | Entry type.<br><br>`0b00` Data byte received by the target.<br>`0b01` START + address: the first address byte of a transaction ACKed by the target.<br>`0b10` End of a transaction in which the target was addressed. `DATA` tells how it ended.<br>`0b11` Repeated START + address: an address byte ACKed by the target after an Sr, when the same transaction already contained an address byte, also one for another device. |
| [7:0] | DATA | RO | `0x00` | `TAG` = `0b00`: data byte. `TAG` = `0b01` or `0b11`: address byte `{A[6:0], R/W}`. `TAG` = `0b10`: `0x00` is a STOP; `0x01` means the target released the bus because of `SCL_TOUT` or an SMBus reset sent by the IP; `0x02` means the bus became free by `BUSIDLE.IDLE_VAL` without a STOP (section 2.9.9). Bit 7 is set in addition when the target has lost at least one byte of the frame: `0x80`, `0x81`, `0x82` (section 2.9.2). |

<a id="reg-taddr"></a>
### 3.3.12 Target Address Register, TADDR

The TADDR characteristics are:

- **Purpose**

  Sets the first two 7-bit addresses the target answers. Two more are in `TADDR2`, the 10-bit address in `TADDR10`, the masks in `TMASK` (section 2.25).

- **Usage constraints**

  Sampled at every START (S or Sr). A change takes effect from the next START.

  Addresses `0x00`–`0x07` and `0x78`–`0x7F` are reserved by the I2C specification and never match, even when the corresponding enable bit is 1.

  While ARP is active (`CTRL.EN` = 1, `SMB_CTRL.SMBUS` = 1, `ARP_CTRL.MODE` = 3), `ADDR0` and `ADDR0_EN` are managed by the ARP block: writes to these two fields are ignored and reads return the assigned address (section 2.29).

  The hardware assigns an address at the STOP of the ARP command. A write to `TADDR` at that very moment does not lose the assigned address: `ADDR0` and `ADDR0_EN` of the write are ignored, `ADDR1` and `ADDR1_EN` are still updated (section 2.29).

- **Attributes**

  TADDR is a 32-bit read/write register at offset 0x02C from the apb_i2c base address. The reset value is `0x00000000`.

- **Example**

  For the target to respond to address `0x3A`, write `TADDR` = `0x0000_00BA` (`ADDR0_EN` = 1, `ADDR0` = `0x3A`).

Figure 3-15 shows the TADDR bit assignments.

<p align="center"><img src="figures/TADDR.svg" alt="Figure 3-15 TADDR bit assignments"></p>
<p align="center"><em>Figure 3-15 TADDR bit assignments</em></p>

Table 3-13 shows the TADDR bit assignments.

*Table 3-13 TADDR bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15] | ADDR1_EN | RW | `0b0` | Second address enable.<br><br>`0b0` The target does not respond to `ADDR1`.<br>`0b1` The target responds to `ADDR1`. |
| [14:8] | ADDR1 | RW | `0x00` | Second 7-bit address. When this address is ACKed, `TSTAT.SLOT` = 1 and `TSTAT.ADDR1_HIT` = 1. |
| [7] | ADDR0_EN | RW | `0b0` | First address enable.<br><br>`0b0` The target does not respond to `ADDR0`.<br>`0b1` The target responds to `ADDR0`. |
| [6:0] | ADDR0 | RW | `0x00` | First 7-bit address. |

<a id="reg-tcfg"></a>
### 3.3.13 Target Configuration Register, TCFG

The TCFG characteristics are:

- **Purpose**

  Selects how the target responds: general call and Device ID support, NACK of data, and clock stretching.

- **Usage constraints**

  `GC_EN`, `DEVID_EN`, `ACKCTL` and `ACKCNT` are sampled at every START and take effect from the next START. `TNACK`, `NOSTRETCH`, `AACK`, `QUICK_RD` and `TTX_ACLR` take effect immediately.

  `TNACK`, `NOSTRETCH` and `ACKCTL` do not affect the Device ID, ARA and ARP sequences.

- **Attributes**

  TCFG is a 32-bit read/write register at offset 0x030 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-16 shows the TCFG bit assignments.

<p align="center"><img src="figures/TCFG.svg" alt="Figure 3-16 TCFG bit assignments"></p>
<p align="center"><em>Figure 3-16 TCFG bit assignments</em></p>

Table 3-14 shows the TCFG bit assignments.

*Table 3-14 TCFG bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:8] | ACKCNT | RW | `0x00` | Used only when `ACKCTL` = 1: number of data bytes after each write address that are ACKed automatically before the first hold. 0: hold at the first data byte. Sampled at every START. |
| [7] | TTX_ACLR | RW | `0b0` | Clears the TTX FIFO automatically so that data left over from one read is not sent in the next read (section 2.9.5). Does not affect Device ID, ARA and ARP.<br><br>`0b0` TTX FIFO data is kept between reads, except when `TARB_LOST` or `TEXT_TOUT` cuts a transmission off: hardware then flushes the TTX FIFO. Software clears it with `CTRL.TTX_FLUSH`.<br>`0b1` The hardware flushes the TTX FIFO when a transmission ends. In each read, every byte written before `INTR_STAT.TX_REQ` rises to 1 is dropped. This drop does not happen when `NOSTRETCH` = 1, or when `QUICK_RD` = 1 and the address follows S. |
| [6] | QUICK_RD | RW | `0b0` | Answer a Quick Command read without holding SCL (section 2.25.4).<br><br>`0b0` After a read address, an empty TTX FIFO makes the target hold SCL and set `TX_REQ`.<br>`0b1` After a read address that follows S, if the TTX FIFO is empty, the target releases SDA (sends `0xFF`) for the first byte so that the controller can send a STOP. A read address that follows Sr is not affected. A byte loaded in advance with MSB = 0 makes a Quick Command read fail. |
| [5] | ACKCTL | RW | `0b0` | Software control of the ACK of each byte (section 2.23). Ignored when `NOSTRETCH` = 1 or the bus is in Hs-mode. Sampled at every START.<br><br>`0b0` The target ACKs or NACKs data bytes by itself, according to `TNACK` and the free space of the TRX FIFO.<br>`0b1` The target holds SCL before the ACK bit and waits for `TACK`, except for the bytes allowed by `ACKCNT` or `TACK.CNT`. |
| [4] | AACK | RW | `0b0` | Always ACK the own address (SMBus). Makes a difference only when `NOSTRETCH` = 1 and the TRX FIFO lacks space.<br><br>`0b0` The address is NACKed and `TRX_OVF` is set.<br>`0b1` The address is ACKed, the address entry is dropped and `TRX_OVF` is set; every data byte up to the next S/Sr/P is NACKed, or read as `0xFF`. |
| [3] | DEVID_EN | RW | `0b0` | Device ID enable.<br><br>`0b0` The target NACKs `0xF8` and `0xF9`.<br>`0b1` The target answers the Device ID sequence with the value of `DEVID` (section 2.9.7). |
| [2] | TNACK | RW | `0b0` | NACK data. Use when the application buffer is full.<br><br>`0b0` The target ACKs data bytes according to the TRX FIFO state.<br>`0b1` The target NACKs every data byte received. Address bytes are still ACKed. |
| [1] | NOSTRETCH | RW | `0b0` | Clock stretching disable (section 2.9.4).<br><br>`0b0` The target may hold SCL low after the ACK bit when the TRX FIFO lacks space or the TTX FIFO is empty.<br>`0b1` The target never holds SCL. Lack of space: NACK and set `TRX_OVF`; lack of data: send `0xFF` and set `TTX_UNF`. |
| [0] | GC_EN | RW | `0b0` | General call enable.<br><br>`0b0` The target NACKs the general call address.<br>`0b1` The target ACKs the general call address (`0x00` + W) and receives the following bytes as data. |

<a id="reg-hscfg"></a>
### 3.3.14 Hs-mode Configuration Register, HSCFG

The HSCFG characteristics are:

- **Purpose**

  Sets the three low bits of the controller code that the IP sends to enter Hs-mode.

- **Usage constraints**

  Change only while the controller does not own the bus (`STATUS.CTRL_ACTIVE` = 0).

- **Attributes**

  HSCFG is a 32-bit read/write register at offset 0x034 from the apb_i2c base address. The reset value is `0x00000001`.

Figure 3-17 shows the HSCFG bit assignments.

<p align="center"><img src="figures/HSCFG.svg" alt="Figure 3-17 HSCFG bit assignments"></p>
<p align="center"><em>Figure 3-17 HSCFG bit assignments</em></p>

Table 3-15 shows the HSCFG bit assignments.

*Table 3-15 HSCFG bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:3] | - | RES0 | - | Reserved, RES0. |
| [2:0] | MCODE | RW | `0b001` | Hs controller code. The controller sends `0000_1` + `MCODE` to enter Hs-mode. Each Hs controller on a bus must use a unique code. The value `0b000` is reserved by the I2C specification for test and diagnostics. |

<a id="reg-cstat"></a>
### 3.3.15 Controller Abort Status Register, CSTAT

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

Figure 3-18 shows the CSTAT bit assignments.

<p align="center"><img src="figures/CSTAT.svg" alt="Figure 3-18 CSTAT bit assignments"></p>
<p align="center"><em>Figure 3-18 CSTAT bit assignments</em></p>

Table 3-16 shows the CSTAT bit assignments.

*Table 3-16 CSTAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:14] | - | RES0 | - | Reserved, RES0. |
| [13] | BUS_TOUT | W1C | `0b0` | The controller stopped waiting for a free bus because the limit `RECOV.BFT` passed (section 2.8.5). Nothing was sent. `INTR_STAT.CMPL` is set at the same time. |
| [12] | BC_FAIL | W1C | `0b0` | Bus clear or SMBus reset did not free the bus: it ended with SDA still low, was ended by `SCL_TOUT`, or was stopped by `CTRL.ABORT`. Set only when the whole command has ended, together with `INTR_STAT.BUSCLR_DONE`. With `RECOV.BC_RST` = 1, nine pulses that fail do not set this bit: the result after the SMBus reset decides. Applies to both values of `RECOV.BC_EARLY`. Not a transfer-abort cause. |
| [11] | QUICK_ERR | W1C | `0b0` | A Quick Command read could not send its STOP immediately because the target pulled SDA in the first data bit. The controller read out that byte, NACKed it and sent a STOP. |
| [10] | CEXT_TOUT | W1C | `0b0` | Abort because the IP held SCL beyond `SMB_TLOW.CEXT`: software or the DMA supplied commands too slowly, or the CRX FIFO was full and not read. Set only when `RECOV.TOUT_STOP` = 1; with `TOUT_STOP` = 0 there is only the event `INTR_STAT.CEXT_TOUT` and the transfer continues. |
| [9] | TEXT_TOUT | W1C | `0b0` | Abort because a target stretched SCL beyond `SMB_TLOW.TEXT`. Set only when `RECOV.TOUT_STOP` = 1; with `TOUT_STOP` = 0 there is only the event `INTR_STAT.TEXT_TOUT` and the transfer continues. |
| [8] | BLK_ERR | W1C | `0b0` | The byte count received in a block read exceeded `SMB_CTRL.BLK_MAX`. The controller NACKed the count byte and sent a STOP. |
| [7] | PEC_ERR | W1C | `0b0` | The PEC byte received by the controller was wrong. Recorded only; the transfer ends normally. |
| [6] | BUS_ERR | W1C | `0b0` | Aborted by a bus error. The controller released the bus immediately, without a STOP. |
| [5] | SCL_TOUT | W1C | `0b0` | Abort due to SCL timeout. With `RECOV.TOUT_STOP` = 0 the controller releases the bus immediately without a STOP. With `TOUT_STOP` = 1 it ends the byte and sends a STOP; if SCL still does not go high, it releases the bus after another `TOUT_VAL` (section 2.26). |
| [4] | CMD_ERR | W1C | `0b0` | Aborted by a command sequence error (section 2.8.7). |
| [3] | USER_ABORT | W1C | `0b0` | Aborted by software: `CTRL.ABORT` = 1 was written, or `CTRL.CTRL_EN` was cleared while the controller owned the bus or waited for the bus to send a START. |
| [2] | ARB_LOST | W1C | `0b0` | Arbitration lost, or a START, Sr or STOP sent by the IP did not appear on the bus within the time limit (section 2.8.5). |
| [1] | NACK_DATA | W1C | `0b0` | A data byte was NACKed and the command had no `NAKOK`. |
| [0] | NACK_ADDR | W1C | `0b0` | An address byte was NACKed, usually because no target has that address. |

<a id="reg-tstat"></a>
### 3.3.16 Target Status Register, TSTAT

The TSTAT characteristics are:

- **Purpose**

  Reports which address the target ACKed last, in which direction, and whether a Device ID sequence is in progress.

- **Usage constraints**

  All fields except `DEVID_ACTIVE` are updated whenever the target ACKs one of its addresses or the general call. The Device ID, ARA and ARP sequences do not update them.

  Writes are ignored.

- **Attributes**

  TSTAT is a 32-bit read-only register at offset 0x03C from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-19 shows the TSTAT bit assignments.

<p align="center"><img src="figures/TSTAT.svg" alt="Figure 3-19 TSTAT bit assignments"></p>
<p align="center"><em>Figure 3-19 TSTAT bit assignments</em></p>

Table 3-17 shows the TSTAT bit assignments.

*Table 3-17 TSTAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:14] | - | RES0 | - | Reserved, RES0. |
| [13:12] | SLOT | RO | `0b00` | Index of the 7-bit address that matched: 0 = `ADDR0`, 1 = `ADDR1`, 2 = `ADDR2`, 3 = `ADDR3`. 0 when `GC` = 1 or `A10` = 1. |
| [11] | A10 | RO | `0b0` | The last address was the 10-bit address `TADDR10.ADDR`. `MATCH_ADDR` is then `{0b11110, ADDR[9:8]}`. |
| [10] | DEVID_ACTIVE | RO | `0b0` | Device ID sequence in progress. 1 from the ACK of the address byte that follows `0xF8`. Returns to 0 at the STOP, or earlier: when `0xF8` appears again, or when a Repeated START is followed by an address other than `0xF9` (section 2.9.7). |
| [9] | ADDR1_HIT | RO | `0b0` | Whether the last address matched `TADDR.ADDR1`. This bit covers slot 1 only; use `SLOT`, `GC` and `A10` to tell exactly which address matched.<br><br>`0b0` Not `ADDR1`: it can be `ADDR0`, `ADDR2`, `ADDR3`, the 10-bit address or the general call.<br>`0b1` Matched `TADDR.ADDR1` (`SLOT` = 1). |
| [8] | GC | RO | `0b0` | General call. 1 when the last address was the general call address. |
| [7] | RW | RO | `0b0` | R/W bit of the last address.<br><br>`0b0` The external controller writes to the IP.<br>`0b1` The external controller reads from the IP. |
| [6:0] | MATCH_ADDR | RO | `0x00` | Last 7-bit address ACKed by the target. |

<a id="reg-tim-scl"></a>
### 3.3.17 F/S SCL Timing Register, TIM_SCL

The TIM_SCL characteristics are:

- **Purpose**

  Sets the SCL low and high times generated by the controller in F/S-mode, which set the bus speed.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0; while `CTRL.EN` = 1, writes are ignored without error (section 3.1.4).

  Unit: `I2C_CLK` cycles. `SCL_LOW` = 0 is used as 1; `SCL_HIGH` = 0 and 1 are used as 2. `SCL_LOW` should be ≥ `TIM_DAT.THD_DAT` + 2. If it is smaller, the hardware extends the SCL low phase to `THD_DAT` + 2 cycles, so the bus works but is slower than the programmed value (section 2.8.3).

  How to compute the values: sections 2.17 and 4.3.

- **Attributes**

  TIM_SCL is a 32-bit read/write register at offset 0x040 from the apb_i2c base address. The reset value is `0x01EA01F4`.

  Reset values in decimal: `SCL_HIGH` = 490, `SCL_LOW` = 500. These values suit Standard-mode with `I2C_CLK` = 100 MHz.

Figure 3-20 shows the TIM_SCL bit assignments.

<p align="center"><img src="figures/TIM_SCL.svg" alt="Figure 3-20 TIM_SCL bit assignments"></p>
<p align="center"><em>Figure 3-20 TIM_SCL bit assignments</em></p>

Table 3-18 shows the TIM_SCL bit assignments.

*Table 3-18 TIM_SCL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | SCL_HIGH | RW | `0x01EA` | SCL high time: the number of cycles the controller leaves SCL high, counted from the observed rising edge. Actual tHIGH ≈ (`SCL_HIGH` + LAT) × T + t_f, with LAT = `FILTER.SPKLEN_FS` + `SYNC_STAGES` + 1 (section 2.6.2). |
| [15:0] | SCL_LOW | RW | `0x01F4` | SCL low time: the number of cycles the controller holds SCL low, counted from the observed falling edge. Actual tLOW ≈ (`SCL_LOW` + LAT) × T + t_r. |

<a id="reg-tim-sta"></a>
### 3.3.18 F/S START Timing Register, TIM_STA

The TIM_STA characteristics are:

- **Purpose**

  Sets the START hold time and the Repeated START setup time in F/S-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  TIM_STA is a 32-bit read/write register at offset 0x044 from the apb_i2c base address. The reset value is `0x01D60190`.

  Reset values in decimal: `TSU_STA` = 470, `THD_STA` = 400. These values suit Standard-mode with `I2C_CLK` = 100 MHz.

Figure 3-21 shows the TIM_STA bit assignments.

<p align="center"><img src="figures/TIM_STA.svg" alt="Figure 3-21 TIM_STA bit assignments"></p>
<p align="center"><em>Figure 3-21 TIM_STA bit assignments</em></p>

Table 3-19 shows the TIM_STA bit assignments.

*Table 3-19 TIM_STA bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | TSU_STA | RW | `0x01D6` | Repeated START setup time (tSU;STA): cycles from the SCL rising edge until the controller pulls SDA low to form an Sr. Recommended: `ceil(tSU;STA / T)`. |
| [15:0] | THD_STA | RW | `0x0190` | START hold time (tHD;STA): cycles from the SDA falling edge (START or Sr) until the controller pulls SCL low. Recommended: `ceil(tHD;STA / T)`. |

<a id="reg-tim-sto"></a>
### 3.3.19 F/S STOP Timing Register, TIM_STO

The TIM_STO characteristics are:

- **Purpose**

  Sets the STOP setup time and the minimum bus free time between a STOP and a START.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  TIM_STO is a 32-bit read/write register at offset 0x048 from the apb_i2c base address. The reset value is `0x01D60190`.

  Reset values in decimal: `TBUF` = 470, `TSU_STO` = 400. These values suit Standard-mode with `I2C_CLK` = 100 MHz.

Figure 3-22 shows the TIM_STO bit assignments.

<p align="center"><img src="figures/TIM_STO.svg" alt="Figure 3-22 TIM_STO bit assignments"></p>
<p align="center"><em>Figure 3-22 TIM_STO bit assignments</em></p>

Table 3-20 shows the TIM_STO bit assignments.

*Table 3-20 TIM_STO bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | TBUF | RW | `0x01D6` | Bus free time (tBUF): minimum cycles from the detected STOP to the next START sent by the controller. Also used in Hs-mode, because the bus always returns to F/S-mode after a STOP. Recommended: `ceil(tBUF / T)`. |
| [15:0] | TSU_STO | RW | `0x0190` | STOP setup time (tSU;STO): cycles from the SCL rising edge until the controller releases SDA to form a STOP. Recommended: `ceil(tSU;STO / T)`. |

<a id="reg-tim-dat"></a>
### 3.3.20 F/S Data Timing Register, TIM_DAT

The TIM_DAT characteristics are:

- **Purpose**

  Sets the data hold time and the data setup time after clock stretching, in F/S-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  TIM_DAT is a 32-bit read/write register at offset 0x04C from the apb_i2c base address. The reset value is `0x007D001E`.

  Reset values in decimal: `TSU_DAT` = 125, `THD_DAT` = 30. These values suit Standard-mode with `I2C_CLK` = 100 MHz.

Figure 3-23 shows the TIM_DAT bit assignments.

<p align="center"><img src="figures/TIM_DAT.svg" alt="Figure 3-23 TIM_DAT bit assignments"></p>
<p align="center"><em>Figure 3-23 TIM_DAT bit assignments</em></p>

Table 3-21 shows the TIM_DAT bit assignments.

*Table 3-21 TIM_DAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | TSU_DAT | RW | `0x007D` | Data setup time after stretching (tSU;DAT): when the IP target stretches the clock, the number of cycles data must be stable on SDA before the target releases SCL. Recommended: `ceil((tSU;DAT + t_r) / T)`. |
| [15:0] | THD_DAT | RW | `0x001E` | Data hold time (tHD;DAT): cycles from the observed SCL falling edge until the IP (controller or target) changes SDA. Actual tHD;DAT ≈ (LAT + `THD_DAT` + 1) × T, so the value to program is `ceil(tHD;DAT / T)` − LAT (section 2.17.2). |

<a id="reg-hs-tim-scl"></a>
### 3.3.21 Hs SCL Timing Register, HS_TIM_SCL

The HS_TIM_SCL characteristics are:

- **Purpose**

  Sets the SCL low and high times generated by the controller in Hs-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  The IP uses this register instead of `TIM_SCL` while the bus is in Hs-mode (`STATUS.HS_ACTIVE` = 1). Meaning and formulas as for `TIM_SCL`, with LAT = `FILTER.SPKLEN_HS` + `SYNC_STAGES` + 1.

  Unit: `I2C_CLK` cycles. `SCL_LOW` = 0 is used as 1; `SCL_HIGH` = 0 and 1 are used as 2. `SCL_LOW` should be ≥ `HS_TIM_DAT.THD_DAT` + 2; if it is smaller, the hardware uses `THD_DAT` + 2. The I2C specification recommends a high:low ratio of 1:2 in Hs-mode.

- **Attributes**

  HS_TIM_SCL is a 32-bit read/write register at offset 0x050 from the apb_i2c base address. The reset value is `0x00050011`.

  Reset values in decimal: `SCL_HIGH` = 5, `SCL_LOW` = 17. These values suit Hs-mode with `I2C_CLK` = 100 MHz: f_SCL is at most 3.33 MHz.

Figure 3-24 shows the HS_TIM_SCL bit assignments.

<p align="center"><img src="figures/HS_TIM_SCL.svg" alt="Figure 3-24 HS_TIM_SCL bit assignments"></p>
<p align="center"><em>Figure 3-24 HS_TIM_SCL bit assignments</em></p>

Table 3-22 shows the HS_TIM_SCL bit assignments.

*Table 3-22 HS_TIM_SCL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | SCL_HIGH | RW | `0x0005` | SCL high time in Hs-mode. |
| [15:0] | SCL_LOW | RW | `0x0011` | SCL low time in Hs-mode. |

<a id="reg-hs-tim-sta"></a>
### 3.3.22 Hs START Timing Register, HS_TIM_STA

The HS_TIM_STA characteristics are:

- **Purpose**

  Sets the START hold time and the Repeated START setup time in Hs-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  Meaning as for `TIM_STA`. Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  HS_TIM_STA is a 32-bit read/write register at offset 0x054 from the apb_i2c base address. The reset value is `0x00100010`.

  Reset values in decimal: `TSU_STA` = 16, `THD_STA` = 16. These values suit Hs-mode with `I2C_CLK` = 100 MHz.

Figure 3-25 shows the HS_TIM_STA bit assignments.

<p align="center"><img src="figures/HS_TIM_STA.svg" alt="Figure 3-25 HS_TIM_STA bit assignments"></p>
<p align="center"><em>Figure 3-25 HS_TIM_STA bit assignments</em></p>

Table 3-23 shows the HS_TIM_STA bit assignments.

*Table 3-23 HS_TIM_STA bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | TSU_STA | RW | `0x0010` | Repeated START setup time in Hs-mode. |
| [15:0] | THD_STA | RW | `0x0010` | Repeated START hold time in Hs-mode. |

<a id="reg-hs-tim-sto"></a>
### 3.3.23 Hs STOP Timing Register, HS_TIM_STO

The HS_TIM_STO characteristics are:

- **Purpose**

  Sets the STOP setup time in Hs-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  Meaning as for `TIM_STO.TSU_STO`. There is no tBUF field: the bus always returns to F/S-mode after a STOP, so tBUF always comes from `TIM_STO.TBUF`. Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  HS_TIM_STO is a 32-bit read/write register at offset 0x058 from the apb_i2c base address. The reset value is `0x00000010`.

  Reset value in decimal: `TSU_STO` = 16. This value suits Hs-mode with `I2C_CLK` = 100 MHz.

Figure 3-26 shows the HS_TIM_STO bit assignments.

<p align="center"><img src="figures/HS_TIM_STO.svg" alt="Figure 3-26 HS_TIM_STO bit assignments"></p>
<p align="center"><em>Figure 3-26 HS_TIM_STO bit assignments</em></p>

Table 3-24 shows the HS_TIM_STO bit assignments.

*Table 3-24 HS_TIM_STO bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:0] | TSU_STO | RW | `0x0010` | STOP setup time in Hs-mode. |

<a id="reg-hs-tim-dat"></a>
### 3.3.24 Hs Data Timing Register, HS_TIM_DAT

The HS_TIM_DAT characteristics are:

- **Purpose**

  Sets the data hold time and the data setup time after clock stretching, in Hs-mode.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  Meaning as for `TIM_DAT`. In Hs-mode, the actual tHD;DAT must be ≤ 70 ns with a bus load up to 100 pF (3.4 MHz) and ≤ 150 ns with 400 pF (1.7 MHz). Unit: `I2C_CLK` cycles. A value of 0 is used as 1.

- **Attributes**

  HS_TIM_DAT is a 32-bit read/write register at offset 0x05C from the apb_i2c base address. The reset value is `0x00090001`.

  Reset values in decimal: `TSU_DAT` = 9, `THD_DAT` = 1. These values suit Hs-mode with `I2C_CLK` = 100 MHz.

Figure 3-27 shows the HS_TIM_DAT bit assignments.

<p align="center"><img src="figures/HS_TIM_DAT.svg" alt="Figure 3-27 HS_TIM_DAT bit assignments"></p>
<p align="center"><em>Figure 3-27 HS_TIM_DAT bit assignments</em></p>

Table 3-25 shows the HS_TIM_DAT bit assignments.

*Table 3-25 HS_TIM_DAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | TSU_DAT | RW | `0x0009` | Data setup time after stretching in Hs-mode. |
| [15:0] | THD_DAT | RW | `0x0001` | Data hold time in Hs-mode. |

<a id="reg-filter"></a>
### 3.3.25 Spike Filter Register, FILTER

The FILTER characteristics are:

- **Purpose**

  Sets the maximum width of the spikes removed by the input filter, separately for F/S-mode and Hs-mode (section 2.6).

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  The input path latency is LAT = `SPKLEN` + `SYNC_STAGES` + 1 `I2C_CLK` cycles, where `SPKLEN` is the field in use and `SYNC_STAGES` is 2, or 3 when `PARAM.SYNC3` = 1. All timing formulas depend on this value, so recompute the timing registers after changing `FILTER`.

  While `CTRL.EN` = 0, the filter still runs with `SPKLEN_FS` so that `BUSMON.SCL_F` and `BUSMON.SDA_F` always reflect the bus levels.

  A new value takes effect from the next level change of SCL or SDA; a count in progress uses the old value.

  Although locked while `CTRL.EN` = 1, this register still uses the `CFG_BUSY` handshake, because the filter also runs while `CTRL.EN` = 0.

- **Attributes**

  FILTER is a 32-bit read/write register at offset 0x060 from the apb_i2c base address. The reset value is `0x00000105`.

Figure 3-28 shows the FILTER bit assignments.

<p align="center"><img src="figures/FILTER.svg" alt="Figure 3-28 FILTER bit assignments"></p>
<p align="center"><em>Figure 3-28 FILTER bit assignments</em></p>

Table 3-26 shows the FILTER bit assignments.

*Table 3-26 FILTER bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:8] | SPKLEN_HS | RW | `0x01` | Hs-mode spike width, in `I2C_CLK` cycles. Pulses of ≤ `SPKLEN_HS` cycles are removed. Recommended: `ceil(10 ns / T)`. A value of 0 disables the filter. |
| [7:0] | SPKLEN_FS | RW | `0x05` | F/S-mode spike width, in `I2C_CLK` cycles. Recommended: `ceil(50 ns / T)`. A value of 0 disables the filter. |

<a id="reg-timeout"></a>
### 3.3.26 SCL Low Timeout Register, TIMEOUT

The TIMEOUT characteristics are:

- **Purpose**

  Enables detection of SCL held low for too long, and sets its threshold (section 2.7.5).

- **Usage constraints**

  Can be written at any time; the register is not locked.

  `TOUT_VAL` must be longer than the longest legal SCL-low interval on the bus, including intervals in which the IP holds SCL while waiting for software.

  When the timeout occurs, the target returns to idle and releases SCL and SDA. A controller that owns the bus aborts the transfer: without a STOP when `RECOV.TOUT_STOP` = 0, with a STOP when `TOUT_STOP` = 1 (section 2.26).

  The unit is one `I2C_CLK` cycle. In an IP with `ASYNC_CLK` = 0, `I2C_CLK` is `PCLK`. This rule applies to every timing register of the IP.

  The threshold is read only when a count starts. A write to `TOUT_VAL` while SCL is low takes effect from the next time SCL goes low.

- **Attributes**

  TIMEOUT is a 32-bit read/write register at offset 0x064 from the apb_i2c base address. The reset value is `0x003567E0`.

- **Recommendation**

  Enable the timeout in every application, with a threshold of 25 to 35 ms, so that the IP cannot hang forever when a faulty device holds SCL low.

Figure 3-29 shows the TIMEOUT bit assignments.

<p align="center"><img src="figures/TIMEOUT.svg" alt="Figure 3-29 TIMEOUT bit assignments"></p>
<p align="center"><em>Figure 3-29 TIMEOUT bit assignments</em></p>

Table 3-27 shows the TIMEOUT bit assignments.

*Table 3-27 TIMEOUT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | TOUT_EN | RW | `0b0` | SCL timeout detection enable. Does not affect `RECOV.SDA_TOUT_EN` and `RECOV.BFT`.<br><br>`0b0` Disabled.<br>`0b1` Enabled. |
| [30:24] | - | RES0 | - | Reserved, RES0. |
| [23:0] | TOUT_VAL | RW | `0x3567E0` | Timeout threshold: number of consecutive SCL-low cycles that sets `INTR_STAT.SCL_TOUT`; also the threshold of `RECOV.SDA_TOUT_EN` and the unit of `RECOV.BFT`, even when `TOUT_EN` = 0. The reset value 3 500 000 corresponds to 35 ms at 100 MHz. For SMBus, 30 ms is recommended (`0x2DC6C0` at 100 MHz). |

<a id="reg-busidle"></a>
### 3.3.27 Bus Idle Threshold Register, BUSIDLE

The BUSIDLE characteristics are:

- **Purpose**

  Sets how long SCL = SDA = 1 must last for the IP to treat the bus as free when it has not seen a STOP, for example just after the IP is enabled.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  Must exceed the longest tHIGH on the bus, including that of other controllers, in `I2C_CLK` cycles, plus a margin. A smaller value can make the IP mistake an SCL high phase for a free bus and send a START into another controller's transaction.

  Has an effect only while `STATUS.BUS_BUSY` = 1. After a STOP, `TIM_STO.TBUF` alone sets the wait before the next START, even when `IDLE_VAL` is smaller.

  When the threshold is reached, the IP also returns the bus to F/S-mode and restarts the bit count, so the next START is handled as after a STOP.

- **Attributes**

  BUSIDLE is a 32-bit read/write register at offset 0x068 from the apb_i2c base address. The reset value is `0x0000157C`.

Figure 3-30 shows the BUSIDLE bit assignments.

<p align="center"><img src="figures/BUSIDLE.svg" alt="Figure 3-30 BUSIDLE bit assignments"></p>
<p align="center"><em>Figure 3-30 BUSIDLE bit assignments</em></p>

Table 3-28 shows the BUSIDLE bit assignments.

*Table 3-28 BUSIDLE bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:0] | IDLE_VAL | RW | `0x157C` | Bus idle threshold, in `I2C_CLK` cycles. The reset value 5500 (`0x157C`) is 55 µs at `I2C_CLK` = 100 MHz: the SMBus tHIGH limit of 50 µs plus 10 %. It covers every speed from Standard-mode up. |

<a id="reg-devid"></a>
### 3.3.28 Device ID Register, DEVID

The DEVID characteristics are:

- **Purpose**

  Holds the 24-bit value that the target returns in the Device ID sequence (section 2.9.7).

- **Usage constraints**

  Do not write while `TSTAT.DEVID_ACTIVE` = 1. Each Device ID byte is taken from the register when the target loads that byte, so a write during the sequence can make the controller read three bytes from two different values.

- **Configurations**

  The reset value is set by parameter `DEVID_RST` at integration (section 1.4).

- **Attributes**

  DEVID is a 32-bit read/write register at offset 0x06C from the apb_i2c base address. The reset value is `DEVID_RST`.

Figure 3-31 shows the DEVID bit assignments.

<p align="center"><img src="figures/DEVID.svg" alt="Figure 3-31 DEVID bit assignments"></p>
<p align="center"><em>Figure 3-31 DEVID bit assignments</em></p>

Table 3-29 shows the DEVID bit assignments.

*Table 3-29 DEVID bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:24] | - | RES0 | - | Reserved, RES0. |
| [23:12] | MANUF | RW | `DEVID_RST[23:12]` | Manufacturer ID, 12 bits. Sent in the first byte and the upper half of the second byte. |
| [11:3] | PART | RW | `DEVID_RST[11:3]` | Part ID, 9 bits. |
| [2:0] | REV | RW | `DEVID_RST[2:0]` | Die revision, 3 bits. |

<a id="reg-busmon"></a>
### 3.3.29 Bus Monitor and Override Register, BUSMON

The BUSMON characteristics are:

- **Purpose**

  Reports the actual SCL and SDA levels and the IP output state, and lets software drive the two lines directly while the IP is disabled (section 2.14).

- **Usage constraints**

  The override is active when `CTRL.EN` = 0 and `OVRD_EN` = 1: then `scl_oe_o` = NOT `SCL_OVRD` and `sda_oe_o` = NOT `SDA_OVRD`. While `CTRL.EN` = 1, the override is ignored.

  When disabling the override, keep `SCL_OVRD` = `SDA_OVRD` = 1 so that the next enable does not pull a line unintentionally.

  Change only one of the bits `SCL_OVRD` and `SDA_OVRD` per write. The two bits cross the clock boundary separately, without the `CFG_BUSY` handshake; if one write changes both, the order in which the two lines change is not guaranteed. Between two writes, wait at least (`SYNC_STAGES` + 2) `I2C_CLK` cycles (section 2.14).

- **Attributes**

  BUSMON is a 32-bit read/write register at offset 0x070 from the apb_i2c base address. The reset value is `0x00000603`.

  The reset value assumes both lines are high. `SCL_F` and `SDA_F` always reflect the actual bus levels.

Figure 3-32 shows the BUSMON bit assignments.

<p align="center"><img src="figures/BUSMON.svg" alt="Figure 3-32 BUSMON bit assignments"></p>
<p align="center"><em>Figure 3-32 BUSMON bit assignments</em></p>

Table 3-30 shows the BUSMON bit assignments.

*Table 3-30 BUSMON bit assignments*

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
### 3.3.30 DMA Control Register, DMA_CTRL

The DMA_CTRL characteristics are:

- **Purpose**

  Enables the DMA channel, selects the FIFO it serves, the flow-control mode and the handling of DMAC end events, and withdraws a pending request (section 2.13).

- **Usage constraints**

  The register is updated only when `PSTRB[0]` = 1.

  `SEL`, `PFC` and `END_EN` are locked: they are updated only if, at the time of the write, `EN` = 0 and `DMA_STAT.BUSY` = 0. Otherwise the write to these three fields is ignored, while `EN` and `CLR` still take effect. With the channel disabled, `SEL`, `PFC`, `END_EN` and `EN` = 1 can be written in one access.

  Sequence for changing the served FIFO: section 4.17.7.

  The two channels must not serve the same FIFO: writing `EN` = 1 is ignored when `SEL` after this write equals `DMA1_CTRL.SEL`, and channel 1 is enabled or still busy (`DMA1_CTRL.EN` = 1 or `DMA1_STAT.BUSY` = 1). When the `SEL` values differ, the state of channel 1 has no influence (section 2.30).

- **Attributes**

  DMA_CTRL is a 32-bit read/write register at offset 0x074 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-33 shows the DMA_CTRL bit assignments.

<p align="center"><img src="figures/DMA_CTRL.svg" alt="Figure 3-33 DMA_CTRL bit assignments"></p>
<p align="center"><em>Figure 3-33 DMA_CTRL bit assignments</em></p>

Table 3-31 shows the DMA_CTRL bit assignments.

*Table 3-31 DMA_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:6] | - | RES0 | - | Reserved, RES0. |
| [5:4] | SEL | RW | `0b00` | FIFO served by the DMA channel. Clear `DMA_STAT.DONE` before changing this field.<br><br>`0b00` CMD FIFO. The DMAC writes `CMD` (`0x01C`).<br>`0b01` CRX FIFO. The DMAC reads `CRXDATA` (`0x020`).<br>`0b10` TTX FIFO. The DMAC writes `TTXDATA` (`0x024`).<br>`0b11` TRX FIFO. The DMAC reads `TRXDATA` (`0x028`). |
| [3] | CLR | WO | `0b0` | Withdraw DMA request. Write 1 while a request awaits its ack: `dma_req_o` falls in the next cycle and the channel returns to idle without setting `DONE` or `DENY` (section 2.13.6). No effect when no request is pending, or when the DMAC acks in the same cycle. Reads as 0. |
| [2] | END_EN | RW | `0b0` | Handling of DMAC end events (section 2.13.5).<br><br>`0b0` An end event is only recorded in `DMA_STAT.END`.<br>`0b1` An end event completes the channel when `EN` = 1, like `LAST_OKAY`. |
| [1] | PFC | RW | `0b0` | Peripheral flow control. Effective only when `SEL` selects CRX or TRX; when `SEL` selects CMD or TTX, the channel works as with `PFC` = 0.<br><br>`0b0` The DMAC is the flow controller: it knows the total element count and signals the last transfer with `LAST_OKAY`.<br>`0b1` The IP is the flow controller: it signals the last element with `LAST_SINGLE` or `LAST_BLOCK`, at the byte with `CRXDATA.LAST` = 1 or at the TRX end entry. |
| [0] | EN | RW | `0b0` | DMA channel enable. Hardware clears this bit when the channel completes, on a soft reset, and when the controller aborts a transfer while `SEL` = CMD.<br><br>`0b0` The channel issues no new request. A pending request, if any, is kept until the DMAC acks it or software writes `CLR`.<br>`0b1` The channel issues requests according to the state of the selected FIFO. |

<a id="reg-dma-blk"></a>
### 3.3.31 DMA Block Size Register, DMA_BLK

The DMA_BLK characteristics are:

- **Purpose**

  Sets the number of elements in a `BLOCK` request.

- **Usage constraints**

  Same lock condition as `DMA_CTRL.SEL`: updated only while `DMA_CTRL.EN` = 0 and `DMA_STAT.BUSY` = 0. The register is updated only when `PSTRB[0]` = 1.

  Must equal the block size configured in the DMAC.

  When `DMA_CTRL.SEL` = TRX, the value must be ≤ `TFIFO_DEPTH − 1`, preferably ≤ `TFIFO_DEPTH` / 2. The TRX FIFO holds at most `TFIFO_DEPTH − 1` entries before the transaction ends, so a block of `TFIFO_DEPTH` elements never becomes available (section 2.13.3).

- **Attributes**

  DMA_BLK is a 32-bit read/write register at offset 0x078 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-34 shows the DMA_BLK bit assignments.

<p align="center"><img src="figures/DMA_BLK.svg" alt="Figure 3-34 DMA_BLK bit assignments"></p>
<p align="center"><em>Figure 3-34 DMA_BLK bit assignments</em></p>

Table 3-32 shows the DMA_BLK bit assignments.

*Table 3-32 DMA_BLK bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:6] | - | RES0 | - | Reserved, RES0. |
| [5:0] | BLK | RW | `0x00` | Block size. 0: the channel uses only `SINGLE` and `LAST_SINGLE`. A value larger than the depth of the selected FIFO (`FIFO_DEPTH` for CMD and CRX, `TFIFO_DEPTH` for TTX and TRX) is used as that depth; the register still reads back the value written. |

<a id="reg-dma-stat"></a>
### 3.3.32 DMA Status Register, DMA_STAT

The DMA_STAT characteristics are:

- **Purpose**

  Reports the handshake state of the DMA channel and the events that have occurred.

- **Usage constraints**

  Clear `DONE`, `DENY` and `END` by writing 1. A hardware set wins over a software clear in the same cycle.

  A soft reset clears `DONE`, `DENY` and `END` but does not affect `BUSY` and `REQ`, because a handshake in progress continues.

- **Attributes**

  DMA_STAT is a 32-bit read/write register at offset 0x07C from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-35 shows the DMA_STAT bit assignments.

<p align="center"><img src="figures/DMA_STAT.svg" alt="Figure 3-35 DMA_STAT bit assignments"></p>
<p align="center"><em>Figure 3-35 DMA_STAT bit assignments</em></p>

Table 3-33 shows the DMA_STAT bit assignments.

*Table 3-33 DMA_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:25] | - | RES0 | - | Reserved, RES0. |
| [24] | END | W1C | `0b0` | End event received. Set on every DMAC end event (`dma_end_req_i`), whatever the value of `DMA_CTRL.END_EN`. Informational; does not generate an interrupt. |
| [23:17] | - | RES0 | - | Reserved, RES0. |
| [16] | DENY | W1C | `0b0` | `DENY` received. Set when the DMAC returns `ack_type` = `DENY` for at least one request. Informational; does not generate an interrupt. |
| [15:9] | - | RES0 | - | Reserved, RES0. |
| [8] | DONE | W1C | `0b0` | Channel done. Set together with `INTR_STAT.DMA_DONE` when the DMA operation ends (section 2.13.4); `DMA_CTRL.EN` is cleared at the same time. `SEL` of the channel decides whether `DMA_DONE` drives `irq_ctrl_o` or `irq_tgt_o`, so clear this bit before changing `SEL`. |
| [7:2] | - | RES0 | - | Reserved, RES0. |
| [1] | BUSY | RO | `0b0` | Handshake in progress.<br><br>`0b0` Handshake idle. The channel configuration is writable while `DMA_CTRL.EN` = 0.<br>`0b1` The channel is waiting for the DMAC ack, or for the DMAC to drop the ack. |
| [0] | REQ | RO | `0b0` | Request awaiting ack. Current value of `dma_req_o`. |

<a id="reg-taddr2"></a>
### 3.3.33 Target Address Register 2, TADDR2

The TADDR2 characteristics are:

- **Purpose**

  Sets the third and fourth 7-bit addresses the target answers.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  Matching rules and reserved ranges as for `TADDR` (section 2.25).

- **Attributes**

  TADDR2 is a 32-bit read/write register at offset 0x080 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-36 shows the TADDR2 bit assignments.

<p align="center"><img src="figures/TADDR2.svg" alt="Figure 3-36 TADDR2 bit assignments"></p>
<p align="center"><em>Figure 3-36 TADDR2 bit assignments</em></p>

Table 3-34 shows the TADDR2 bit assignments.

*Table 3-34 TADDR2 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15] | ADDR3_EN | RW | `0b0` | Enables `ADDR3`. |
| [14:8] | ADDR3 | RW | `0x00` | Fourth 7-bit address. |
| [7] | ADDR2_EN | RW | `0b0` | Enables `ADDR2`. |
| [6:0] | ADDR2 | RW | `0x00` | Third 7-bit address. |

<a id="reg-tmask"></a>
### 3.3.34 Target Address Mask Register, TMASK

The TMASK characteristics are:

- **Purpose**

  Sets the masks of the four 7-bit addresses, so that one address matches a set of related addresses.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  Mask bit 1: the corresponding address bit is not compared. Reserved addresses `0x00`–`0x07` and `0x78`–`0x7F` never match, not even through a mask.

  The address actually received is in `TSTAT.MATCH_ADDR` and in the TRX address entry.

- **Attributes**

  TMASK is a 32-bit read/write register at offset 0x084 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-37 shows the TMASK bit assignments.

<p align="center"><img src="figures/TMASK.svg" alt="Figure 3-37 TMASK bit assignments"></p>
<p align="center"><em>Figure 3-37 TMASK bit assignments</em></p>

Table 3-35 shows the TMASK bit assignments.

*Table 3-35 TMASK bit assignments*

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
### 3.3.35 Target 10-bit Address Register, TADDR10

The TADDR10 characteristics are:

- **Purpose**

  Sets one 10-bit address the target answers (section 2.25.3).

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

- **Attributes**

  TADDR10 is a 32-bit read/write register at offset 0x088 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-38 shows the TADDR10 bit assignments.

<p align="center"><img src="figures/TADDR10.svg" alt="Figure 3-38 TADDR10 bit assignments"></p>
<p align="center"><em>Figure 3-38 TADDR10 bit assignments</em></p>

Table 3-36 shows the TADDR10 bit assignments.

*Table 3-36 TADDR10 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15] | EN | RW | `0b0` | Enables the 10-bit address.<br><br>`0b0` The target NACKs every `1111_0xx` byte.<br>`0b1` The target answers the 10-bit address `ADDR`. |
| [14:10] | - | RES0 | - | Reserved, RES0. |
| [9:0] | ADDR | RW | `0x000` | 10-bit address. |

<a id="reg-tack"></a>
### 3.3.36 Target Acknowledge Control Register, TACK

The TACK characteristics are:

- **Purpose**

  Lets software inspect the held byte and decide between ACK and NACK (section 2.23).

- **Usage constraints**

  A write takes effect only when `HOLD` = 1 and `PSTRB[0]` = 1. `HOLD` is examined when the write is applied in the `I2C_CLK` domain, not when software reads it. `HOLD` returns to 0 right after an accepted write. A byte lane whose strobe is 0 is taken as 0: a write with only `PSTRB[0]` = 1 gives `CNT` = 0. A write without `PSTRB[0]` is ignored. A soft reset releases SCL and returns `HOLD` to 0.

  A late write, when `HOLD` = 0 (for example after `TEXT_TOUT`), is dropped: no error, no event, no effect on later bytes. If the target holds another byte at that moment, even one of a new frame, the write decides for that byte (section 2.23).

  Bits `NACK`, `PEC`, `LAST` and field `CNT` are commands for the held byte and the bytes after it, up to the next S/Sr/P or the next hold. They read as 0.

- **Attributes**

  TACK is a 32-bit read/write register at offset 0x08C from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-39 shows the TACK bit assignments.

<p align="center"><img src="figures/TACK.svg" alt="Figure 3-39 TACK bit assignments"></p>
<p align="center"><em>Figure 3-39 TACK bit assignments</em></p>

Table 3-37 shows the TACK bit assignments.

*Table 3-37 TACK bit assignments*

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
### 3.3.37 SMBus Control Register, SMB_CTRL

The SMB_CTRL characteristics are:

- **Purpose**

  Enables the SMBus functions and selects their behaviour (section 2.20).

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  When `SMBUS` = 0 the other bits have no effect.

- **Configurations**

  Present when parameter `SMBUS_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  SMB_CTRL is a 32-bit read/write register at offset 0x090 from the apb_i2c base address. The reset value is `0x00FF0000`.

Figure 3-40 shows the SMB_CTRL bit assignments.

<p align="center"><img src="figures/SMB_CTRL.svg" alt="Figure 3-40 SMB_CTRL bit assignments"></p>
<p align="center"><em>Figure 3-40 SMB_CTRL bit assignments</em></p>

Table 3-38 shows the SMB_CTRL bit assignments.

*Table 3-38 SMB_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:24] | - | RES0 | - | Reserved, RES0. |
| [23:16] | BLK_MAX | RW | `0xFF` | Largest block length accepted in a block read. SMBus 2.0: 32; SMBus 3.x: 255. A value of 0 accepts only an empty block (byte count 0). |
| [15:8] | - | RES0 | - | Reserved, RES0. |
| [7] | ALERT_OE | RW | `0b0` | Allows the IP to pull the SMBALERT# pin low (section 2.35).<br><br>`0b0` `smbalert_oe_o` is always 0.<br>`0b1` `smbalert_oe_o` = 1 when `SMB_ALERT.REQ` = 1 and `CTRL.EN` = `TGT_EN` = 1. |
| [6] | ZONE_PEC | RW | `0b0` | PMBus Zone Read: restart the PEC at every address byte `{0x28, R}`. |
| [5] | ARA_PEC | RW | `0b0` | Append a PEC to the ARA response when the controller ACKs the address byte. |
| [4] | ARA_EN | RW | `0b0` | Hardware answers the Alert Response Address when `SMB_ALERT.REQ` = 1 and `TADDR.ADDR0_EN` = 1 (section 2.28). |
| [3] | - | RES0 | - | Reserved, RES0. |
| [2] | CEXT_EN | RW | `0b0` | Enables the tLOW:CEXT counter (controller). |
| [1] | TEXT_EN | RW | `0b0` | Enables the tLOW:TEXT counter. It works in both roles: when the IP is the target, it measures the time the IP itself stretches; when the IP is the controller, it measures the time an external target stretches (section 2.26). |
| [0] | SMBUS | RW | `0b0` | Enables the SMBus functions.<br><br>`0b0` Off. The IP works as a plain I2C interface; a command with `CMD.PEC` or `CMD.BLK` causes `CMD_ERR`.<br>`0b1` On. PEC, block transfers, extended timeouts and ARA are available. |

<a id="reg-smb-alert"></a>
### 3.3.38 SMBus Alert Register, SMB_ALERT

The SMB_ALERT characteristics are:

- **Purpose**

  Marks the device as needing service, so that the target answers the Alert Response Address (section 2.28) and pulls the SMBALERT# pin low (section 2.35).

- **Usage constraints**

  Hardware clears `REQ` when the IP has answered the ARA. Software can withdraw the request by writing 0. If both happen in the same cycle the result is 0.

- **Configurations**

  Present when parameter `SMBUS_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  SMB_ALERT is a 32-bit read/write register at offset 0x094 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-41 shows the SMB_ALERT bit assignments.

<p align="center"><img src="figures/SMB_ALERT.svg" alt="Figure 3-41 SMB_ALERT bit assignments"></p>
<p align="center"><em>Figure 3-41 SMB_ALERT bit assignments</em></p>

Table 3-39 shows the SMB_ALERT bit assignments.

*Table 3-39 SMB_ALERT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:1] | - | RES0 | - | Reserved, RES0. |
| [0] | REQ | RW | `0b0` | Service request. Effective only when `CTRL.EN` = `TGT_EN` = 1. While this bit and `SMB_CTRL.ARA_EN` are 1, the target ACKs a read of the Alert Response Address and sends `TADDR.ADDR0`. When `ADDR0_EN` = 0, the target NACKs that read and the bit stays 1. When `SMB_CTRL.ALERT_OE` = 1, the SMBALERT# pin is pulled low as long as the bit is 1. |

<a id="reg-smb-tlow"></a>
### 3.3.39 SMBus Clock Low Extend Register, SMB_TLOW

The SMB_TLOW characteristics are:

- **Purpose**

  Sets the cumulative clock-low extension limits of SMBus (section 2.26).

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  The unit is 256 `I2C_CLK` cycles. A value of 0 is used as 1.

- **Configurations**

  Present when parameter `SMBUS_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  SMB_TLOW is a 32-bit read/write register at offset 0x098 from the apb_i2c base address. The reset value is `0x0DBB249F`.

Figure 3-42 shows the SMB_TLOW bit assignments.

<p align="center"><img src="figures/SMB_TLOW.svg" alt="Figure 3-42 SMB_TLOW bit assignments"></p>
<p align="center"><em>Figure 3-42 SMB_TLOW bit assignments</em></p>

Table 3-40 shows the SMB_TLOW bit assignments.

*Table 3-40 SMB_TLOW bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | CEXT | RW | `0x0DBB` | tLOW:CEXT limit, per byte. The reset value corresponds to 9 ms at 100 MHz; the standard allows at most 10 ms. |
| [15:0] | TEXT | RW | `0x249F` | tLOW:TEXT limit, from START to STOP. The reset value corresponds to 24 ms at 100 MHz; the standard allows at most 25 ms. This value is meant for the target role; the controller role may need a higher limit (section 2.26). |

<a id="reg-recov"></a>
### 3.3.40 Bus Recovery Configuration Register, RECOV

The RECOV characteristics are:

- **Purpose**

  Selects how the controller behaves after it aborts a transfer, how a stuck bus is detected and how it is recovered (sections 2.8.5, 2.8.11, 2.26 and 2.27).

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

- **Configurations**

  Present in every configuration, also when `SMBUS_EN` = 0. All fields then still work, but `TOUT_STOP` applies to `SCL_TOUT` only, because `TEXT_TOUT` and `CEXT_TOUT` do not exist.

- **Attributes**

  RECOV is a 32-bit read/write register at offset 0x09C from the apb_i2c base address. The reset value is `0x36EF0000`.

Figure 3-43 shows the RECOV bit assignments.

<p align="center"><img src="figures/RECOV.svg" alt="Figure 3-43 RECOV bit assignments"></p>
<p align="center"><em>Figure 3-43 RECOV bit assignments</em></p>

Table 3-41 shows the RECOV bit assignments.

*Table 3-41 RECOV bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | RSTLOW | RW | `0x36EF` | SCL low time of an SMBus reset, in units of 256 cycles. The reset value corresponds to 36 ms at 100 MHz (standard: at least 35 ms). |
| [15:7] | - | RES0 | - | Reserved, RES0. |
| [6:5] | BFT | RW | `0b00` | Limit on how long the controller waits for a free bus before it sends a START, as a multiple of `TIMEOUT.TOUT_VAL` (section 2.8.5). When the limit passes, the CMD FIFO is flushed and `CSTAT.BUS_TOUT` and `INTR_STAT.CMPL` are set. Needs no SMBus function and does not depend on `TIMEOUT.TOUT_EN`.<br><br>`0b00` No limit.<br>`0b01` 1 × `TOUT_VAL`.<br>`0b10` 4 × `TOUT_VAL`.<br>`0b11` 16 × `TOUT_VAL`. |
| [4] | SDA_TOUT_EN | RW | `0b0` | Detects SDA low for too long while SCL is high, with threshold `TIMEOUT.TOUT_VAL` (section 2.26). When this happens, only `INTR_STAT.SDA_TOUT` is set. Needs no SMBus function and does not depend on `TIMEOUT.TOUT_EN`. |
| [3] | CMD_LOCK | RW | `0b0` | Locks the CMD FIFO after the hardware aborts a transfer (section 2.8.11). Set it to 1.<br><br>`0b0` The CMD FIFO is flushed once and accepts commands again at once. Commands of the old transfer that software or the DMA writes late can be executed.<br>`0b1` After the flush, the CMD FIFO discards every entry written until software writes `CTRL.CMD_FLUSH` = 1. The lock state is in `STATUS.CMD_LOCKED`. |
| [2] | BC_RST | RW | `0b0` | Automatically perform an SMBus reset when a bus clear fails to free SDA. `CSTAT.BC_FAIL` then gives the result after the SMBus reset. Applies to both values of `BC_EARLY`. |
| [1] | BC_EARLY | RW | `0b0` | Bus clear method.<br><br>`0b0` Always send nine SCL pulses and then a STOP, one round.<br>`0b1` Round one sends the STOP as soon as SDA goes high. If the bus is still not free, round two sends all nine pulses and then a STOP. |
| [0] | TOUT_STOP | RW | `0b0` | Controller reaction to `SCL_TOUT`, `TEXT_TOUT` or `CEXT_TOUT`.<br><br>`0b0` `SCL_TOUT`: release the bus immediately, no STOP. `TEXT_TOUT`, `CEXT_TOUT`: report the event only.<br>`0b1` End the current byte and send a STOP. |

<a id="reg-pec-stat"></a>
### 3.3.41 PEC Status Register, PEC_STAT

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

Figure 3-44 shows the PEC_STAT bit assignments.

<p align="center"><img src="figures/PEC_STAT.svg" alt="Figure 3-44 PEC_STAT bit assignments"></p>
<p align="center"><em>Figure 3-44 PEC_STAT bit assignments</em></p>

Table 3-42 shows the PEC_STAT bit assignments.

*Table 3-42 PEC_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:17] | - | RES0 | - | Reserved, RES0. |
| [16] | SRC | RO | `0b0` | Role that received the wrong PEC.<br><br>`0b0` Controller.<br>`0b1` Target. |
| [15:8] | RECV | RO | `0x00` | PEC byte received. |
| [7:0] | CALC | RO | `0x00` | PEC computed by hardware. |

<a id="reg-arp-ctrl"></a>
### 3.3.42 ARP Control Register, ARP_CTRL

The ARP_CTRL characteristics are:

- **Purpose**

  Selects the ARP device type presented by the target (section 2.29).

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  Requires `SMB_CTRL.SMBUS` = 1. Set `TADDR.ADDR0`, `ADDR0_EN` and `UDID0`–`UDID3` before setting `CTRL.EN`.

- **Configurations**

  Present when parameter `ARP_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  ARP_CTRL is a 32-bit read/write register at offset 0x0A4 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-45 shows the ARP_CTRL bit assignments.

<p align="center"><img src="figures/ARP_CTRL.svg" alt="Figure 3-45 ARP_CTRL bit assignments"></p>
<p align="center"><em>Figure 3-45 ARP_CTRL bit assignments</em></p>

Table 3-43 shows the ARP_CTRL bit assignments.

*Table 3-43 ARP_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:15] | - | RES0 | - | Reserved, RES0. |
| [14:8] | DEF_ADDR | RW | `0x00` | Default address to which the device returns after a Reset device command when `DEF_EN` = 1. |
| [7:4] | - | RES0 | - | Reserved, RES0. |
| [3] | DEF_EN | RW | `0b0` | A default address exists.<br><br>`0b0` After Reset device, `ADDR0_EN` = 0 (the device has no address).<br>`0b1` After Reset device, `ADDR0` = `DEF_ADDR` and `ADDR0_EN` = 1. |
| [2] | PTA | RW | `0b0` | Persistent Target Address: the Reset device command does not remove the assigned address. |
| [1:0] | MODE | RW | `0b00` | ARP device type.<br><br>`0b00` Off. Address `0x61` is not answered.<br>`0b01` Answers only the directed Get UDID command; fixed address.<br>`0b10` Full ARP with a fixed, discoverable address. An Assign address command is ACKed and sets `AR`, but the address does not change.<br>`0b11` Full ARP with an assignable address. |

<a id="reg-arp-stat"></a>
### 3.3.43 ARP Status Register, ARP_STAT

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

Figure 3-46 shows the ARP_STAT bit assignments.

<p align="center"><img src="figures/ARP_STAT.svg" alt="Figure 3-46 ARP_STAT bit assignments"></p>
<p align="center"><em>Figure 3-46 ARP_STAT bit assignments</em></p>

Table 3-44 shows the ARP_STAT bit assignments.

*Table 3-44 ARP_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:23] | - | RES0 | - | Reserved, RES0. |
| [22:16] | ADDR | RO | `0x00` | Current address of the device. Equals `TADDR.ADDR0`. |
| [15:13] | - | RES0 | - | Reserved, RES0. |
| [12] | REJ | W1C | `0b0` | An ARP command was rejected: wrong or missing PEC, wrong byte count, or an address that must not be assigned (section 2.29). A UDID mismatch does not set this bit, because that command is meant for another device. |
| [11] | ASSIGN | W1C | `0b0` | An Assign address command was accepted. The address changes only when `ARP_CTRL.MODE` = 3. |
| [10] | UDID | W1C | `0b0` | The UDID was sent completely. |
| [9] | RST | W1C | `0b0` | A Reset device command was executed. |
| [8] | PREP | W1C | `0b0` | A Prepare to ARP command was executed. |
| [7:2] | - | RES0 | - | Reserved, RES0. |
| [1] | AR | RO | `0b0` | Address Resolved flag. |
| [0] | AV | RO | `0b0` | Address Valid flag. Equals `TADDR.ADDR0_EN`. |

<a id="reg-cxfer"></a>
### 3.3.44 Controller Transfer Count Register, CXFER

The CXFER characteristics are:

- **Purpose**

  Reports the number of bytes transferred in the last part of the transfer (section 2.21.4).

- **Usage constraints**

  Updated when the controller leaves the bus: together with `CMPL`, `ARB_LOST`, `SCL_TOUT` or `BUS_ERR`. The value is held until the next update. A transfer that ends before the controller owns the bus (`CSTAT.BUS_TOUT`, or an abort while waiting for the bus) does not change this value. A soft reset clears it.

  Writes are ignored.

- **Attributes**

  CXFER is a 32-bit read-only register at offset 0x0AC from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-47 shows the CXFER bit assignments.

<p align="center"><img src="figures/CXFER.svg" alt="Figure 3-47 CXFER bit assignments"></p>
<p align="center"><em>Figure 3-47 CXFER bit assignments</em></p>

Table 3-45 shows the CXFER bit assignments.

*Table 3-45 CXFER bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:24] | - | RES0 | - | Reserved, RES0. |
| [23:16] | BLKLEN | RO | `0x00` | Byte count of the last block read. |
| [15:0] | BYTES | RO | `0x0000` | Number of data bytes ACKed (write) or received (read) since the last address byte. Includes the block count byte; excludes the address and the PEC. Saturates at `0xFFFF`. |

<a id="reg-udid0"></a>
### 3.3.45 ARP UDID Register 0, UDID0

The UDID0 characteristics are:

- **Purpose**

  Holds bits [31:0] of the 128-bit UDID returned in ARP.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

- **Configurations**

  Present when parameter `ARP_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`. The reset value comes from parameter `UDID_RST`.

- **Attributes**

  UDID0 is a 32-bit read/write register at offset 0x0B0 from the apb_i2c base address. The reset value is `UDID_RST[31:0]`.

Figure 3-48 shows the UDID0 bit assignments.

<p align="center"><img src="figures/UDID0.svg" alt="Figure 3-48 UDID0 bit assignments"></p>
<p align="center"><em>Figure 3-48 UDID0 bit assignments</em></p>

Table 3-46 shows the UDID0 bit assignments.

*Table 3-46 UDID0 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:0] | UDID | RW | `UDID_RST[31:0]` | `UDID[31:0]`. |

<a id="reg-udid1"></a>
### 3.3.46 ARP UDID Register 1, UDID1

The UDID1 characteristics are:

- **Purpose**

  Holds bits [63:32] of the 128-bit UDID returned in ARP.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

- **Configurations**

  Present when parameter `ARP_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`. The reset value comes from parameter `UDID_RST`.

- **Attributes**

  UDID1 is a 32-bit read/write register at offset 0x0B4 from the apb_i2c base address. The reset value is `UDID_RST[63:32]`.

Figure 3-49 shows the UDID1 bit assignments.

<p align="center"><img src="figures/UDID1.svg" alt="Figure 3-49 UDID1 bit assignments"></p>
<p align="center"><em>Figure 3-49 UDID1 bit assignments</em></p>

Table 3-47 shows the UDID1 bit assignments.

*Table 3-47 UDID1 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:0] | UDID | RW | `UDID_RST[63:32]` | `UDID[63:32]`. |

<a id="reg-udid2"></a>
### 3.3.47 ARP UDID Register 2, UDID2

The UDID2 characteristics are:

- **Purpose**

  Holds bits [95:64] of the 128-bit UDID returned in ARP.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

- **Configurations**

  Present when parameter `ARP_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`. The reset value comes from parameter `UDID_RST`.

- **Attributes**

  UDID2 is a 32-bit read/write register at offset 0x0B8 from the apb_i2c base address. The reset value is `UDID_RST[95:64]`.

Figure 3-50 shows the UDID2 bit assignments.

<p align="center"><img src="figures/UDID2.svg" alt="Figure 3-50 UDID2 bit assignments"></p>
<p align="center"><em>Figure 3-50 UDID2 bit assignments</em></p>

Table 3-48 shows the UDID2 bit assignments.

*Table 3-48 UDID2 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:0] | UDID | RW | `UDID_RST[95:64]` | `UDID[95:64]`. |

<a id="reg-udid3"></a>
### 3.3.48 ARP UDID Register 3, UDID3

The UDID3 characteristics are:

- **Purpose**

  Holds bits [127:96] of the 128-bit UDID returned in ARP. The first byte sent is `UDID[127:120]`.

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

- **Configurations**

  Present when parameter `ARP_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`. The reset value comes from parameter `UDID_RST`.

- **Attributes**

  UDID3 is a 32-bit read/write register at offset 0x0BC from the apb_i2c base address. The reset value is `UDID_RST[127:96]`.

Figure 3-51 shows the UDID3 bit assignments.

<p align="center"><img src="figures/UDID3.svg" alt="Figure 3-51 UDID3 bit assignments"></p>
<p align="center"><em>Figure 3-51 UDID3 bit assignments</em></p>

Table 3-49 shows the UDID3 bit assignments.

*Table 3-49 UDID3 bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:0] | UDID | RW | `UDID_RST[127:96]` | `UDID[127:96]`. |

<a id="reg-dma1-ctrl"></a>
### 3.3.49 DMA Channel 1 Control Register, DMA1_CTRL

The DMA1_CTRL characteristics are:

- **Purpose**

  Controls the second DMA channel. Same layout and meaning as `DMA_CTRL` (section 2.30).

- **Usage constraints**

  Same lock rules as `DMA_CTRL`, applied to channel 1.

  Writing `EN` = 1 is ignored when `SEL` after this write equals `DMA_CTRL.SEL`, and channel 0 is enabled or still busy (`DMA_CTRL.EN` = 1 or `DMA_STAT.BUSY` = 1). When the `SEL` values differ, the state of channel 0 has no influence.

- **Configurations**

  Present when parameter `DMA_CH` = 2. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  DMA1_CTRL is a 32-bit read/write register at offset 0x0C0 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-52 shows the DMA1_CTRL bit assignments.

<p align="center"><img src="figures/DMA1_CTRL.svg" alt="Figure 3-52 DMA1_CTRL bit assignments"></p>
<p align="center"><em>Figure 3-52 DMA1_CTRL bit assignments</em></p>

Table 3-50 shows the DMA1_CTRL bit assignments.

*Table 3-50 DMA1_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:6] | - | RES0 | - | Reserved, RES0. |
| [5:4] | SEL | RW | `0b00` | FIFO served by channel 1. Encoded as `DMA_CTRL.SEL`. Clear `DMA1_STAT.DONE` before changing this field. |
| [3] | CLR | WO | `0b0` | Withdraws the pending request of channel 1. |
| [2] | END_EN | RW | `0b0` | As `DMA_CTRL.END_EN`. |
| [1] | PFC | RW | `0b0` | As `DMA_CTRL.PFC`. |
| [0] | EN | RW | `0b0` | Enables channel 1. Cleared by hardware as for `DMA_CTRL.EN`. |

<a id="reg-dma1-blk"></a>
### 3.3.50 DMA Channel 1 Block Size Register, DMA1_BLK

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

Figure 3-53 shows the DMA1_BLK bit assignments.

<p align="center"><img src="figures/DMA1_BLK.svg" alt="Figure 3-53 DMA1_BLK bit assignments"></p>
<p align="center"><em>Figure 3-53 DMA1_BLK bit assignments</em></p>

Table 3-51 shows the DMA1_BLK bit assignments.

*Table 3-51 DMA1_BLK bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:6] | - | RES0 | - | Reserved, RES0. |
| [5:0] | BLK | RW | `0x00` | Block size, as `DMA_BLK.BLK`. |

<a id="reg-dma1-stat"></a>
### 3.3.51 DMA Channel 1 Status Register, DMA1_STAT

The DMA1_STAT characteristics are:

- **Purpose**

  Reports the state of the second DMA channel. Same meaning as `DMA_STAT`.

- **Usage constraints**

  Clear bits by writing 1. A hardware set wins over a software clear in the same cycle.

- **Configurations**

  Present when parameter `DMA_CH` = 2. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  DMA1_STAT is a 32-bit read/write register at offset 0x0C8 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-54 shows the DMA1_STAT bit assignments.

<p align="center"><img src="figures/DMA1_STAT.svg" alt="Figure 3-54 DMA1_STAT bit assignments"></p>
<p align="center"><em>Figure 3-54 DMA1_STAT bit assignments</em></p>

Table 3-52 shows the DMA1_STAT bit assignments.

*Table 3-52 DMA1_STAT bit assignments*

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
### 3.3.52 Wake-up Control Register, WAKE_CTRL

The WAKE_CTRL characteristics are:

- **Purpose**

  Selects the events that raise `wakeup_o` (section 2.31).

- **Usage constraints**

  Writable at any time, also while the configuration lock is closed (section 2.34.8). Select the wake-up sources before the SoC stops the clocks.

- **Configurations**

  When `SMBUS_EN` = 0, bits `SMB` and `ALERT` have no effect.

- **Attributes**

  WAKE_CTRL is a 32-bit read/write register at offset 0x0CC from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-55 shows the WAKE_CTRL bit assignments.

<p align="center"><img src="figures/WAKE_CTRL.svg" alt="Figure 3-55 WAKE_CTRL bit assignments"></p>
<p align="center"><em>Figure 3-55 WAKE_CTRL bit assignments</em></p>

Table 3-53 shows the WAKE_CTRL bit assignments.

*Table 3-53 WAKE_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:5] | - | RES0 | - | Reserved, RES0. |
| [4] | ALERT | RW | `0b0` | Wake up when: SMBALERT# goes low because another device pulls it. |
| [3] | SMB | RW | `0b0` | Wake up when: the target ACKed a shared SMBus address: the Alert Response Address `0x0C` or the ARP address `0x61`. |
| [2] | START | RW | `0b0` | Wake up when: a START was seen on a free bus. A Repeated START does not count. |
| [1] | GC | RW | `0b0` | Wake up when: The target ACKed the general call address. |
| [0] | ADDR | RW | `0b0` | Wake up when: the target ACKed one of its own addresses: 7-bit or 10-bit. |

<a id="reg-wake-stat"></a>
### 3.3.53 Wake-up Status Register, WAKE_STAT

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

Figure 3-56 shows the WAKE_STAT bit assignments.

<p align="center"><img src="figures/WAKE_STAT.svg" alt="Figure 3-56 WAKE_STAT bit assignments"></p>
<p align="center"><em>Figure 3-56 WAKE_STAT bit assignments</em></p>

Table 3-54 shows the WAKE_STAT bit assignments.

*Table 3-54 WAKE_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:5] | - | RES0 | - | Reserved, RES0. |
| [4] | ALERT | W1C | `0b0` | SMBALERT# went low because another device pulled it. |
| [3] | SMB | W1C | `0b0` | The target ACKed a shared SMBus address: the Alert Response Address `0x0C` or the ARP address `0x61`. |
| [2] | START | W1C | `0b0` | A START was seen on a free bus. A Repeated START does not count. |
| [1] | GC | W1C | `0b0` | The target ACKed the general call address. |
| [0] | ADDR | W1C | `0b0` | The target ACKed one of its own addresses: 7-bit or 10-bit. |

<a id="reg-clkgate"></a>
### 3.3.54 Clock Gating Control Register, CLKGATE

The CLKGATE characteristics are:

- **Purpose**

  Disables the internal clock gating for debug (section 2.32).

- **Usage constraints**

  Writable at any time. The load enables of the registers are unaffected, so the function does not change, only the power.

- **Attributes**

  CLKGATE is a 32-bit read/write register at offset 0x0D4 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-57 shows the CLKGATE bit assignments.

<p align="center"><img src="figures/CLKGATE.svg" alt="Figure 3-57 CLKGATE bit assignments"></p>
<p align="center"><em>Figure 3-57 CLKGATE bit assignments</em></p>

Table 3-55 shows the CLKGATE bit assignments.

*Table 3-55 CLKGATE bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:1] | - | RES0 | - | Reserved, RES0. |
| [0] | CG_DIS | RW | `0b0` | Forces every explicit clock-gating cell open. No effect when `PARAM.CG_MODE` = 0.<br><br>`0b0` Clock gating active.<br>`0b1` Every cell stays open. |

<a id="reg-clkmon"></a>
### 3.3.55 I2C Clock Monitor Register, CLKMON

The CLKMON characteristics are:

- **Purpose**

  Limits how long an APB write waits for the `I2C_CLK` domain, and reports that `I2C_CLK` is not running (section 2.19.5).

- **Usage constraints**

  Writable at any time, also while `STATUS.CFG_BUSY` = 1 or while `I2C_CLK` is not running. `CTRL.SWRST` does not affect this register.

  `LIM` × 16 `PCLK` cycles must be longer than (`FIFO_DEPTH` + `TFIFO_DEPTH` + 24) `I2C_CLK` cycles plus 16 `PCLK` cycles; formula in section 4.28. If it is shorter, `CLK_LOST` can be reported while the clock is running. The reset value is sufficient while f_PCLK is at most 72 times f_I2C_CLK with two FIFOs of depth 16, or 46 times with two FIFOs of depth 32.

  Clear bits by writing 1. A hardware set wins over a software clear in the same cycle.

  While the configuration lock is closed (`SF_CTRL.CFG_LOCK` = 1, section 2.34.8), `LIM` and `BG_EN` cannot be written. `LOST` can still be cleared: write the byte `0x01` to offset `0x0DB`, or write a word with `PSTRB` = `4'b1000`. A write that touches bytes 0–2 is refused as a whole.

- **Configurations**

  Present when parameter `ASYNC_CLK` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  CLKMON is a 32-bit read/write register at offset 0x0D8 from the apb_i2c base address. The reset value is `0x00010100`.

Figure 3-58 shows the CLKMON bit assignments.

<p align="center"><img src="figures/CLKMON.svg" alt="Figure 3-58 CLKMON bit assignments"></p>
<p align="center"><em>Figure 3-58 CLKMON bit assignments</em></p>

Table 3-56 shows the CLKMON bit assignments.

*Table 3-56 CLKMON bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:26] | - | RES0 | - | Reserved, RES0. |
| [25] | STALL | RO | `0b0` | `I2C_CLK` is not running: a handshake or a background check with this domain has exceeded the limit. While this bit is 1, every write that needs the `I2C_CLK` domain returns `PSLVERR` at once and has no effect. Clears itself when `I2C_CLK` runs again and answers. |
| [24] | LOST | W1C | `0b0` | At least one handshake or background check has exceeded the limit. `INTR_STAT.CLK_LOST` is set at the same time; the two bits are cleared separately. |
| [23:17] | - | RES0 | - | Reserved, RES0. |
| [16] | BG_EN | RW | `0b1` | Background check. Does not set `STATUS.CFG_BUSY` and does not delay any write.<br><br>`0b0` Only a write that crosses the clock boundary can detect a lost `I2C_CLK`.<br>`0b1` While `CTRL.EN` = 1, the IP checks the `I2C_CLK` domain every 16 × `LIM` `PCLK` cycles; a lost clock is detected within 32 × `LIM` cycles (82 µs with the reset value at 100 MHz). |
| [15:0] | LIM | RW | `0x0100` | Limit of one handshake, in units of 16 `PCLK` cycles. A value of 0 is used as 1. The reset value is 4096 cycles, which is 41 µs at 100 MHz. |

<a id="reg-txfer"></a>
### 3.3.56 Target Transmit Byte Count Register, TXFER

The TXFER characteristics are:

- **Purpose**

  Reports the number of bytes the target has sent completely in the last finished read (section 2.9.5).

- **Usage constraints**

  Updated when a transmission ends: together with `TTX_DONE`, or when the transmission is cut by a STOP, Sr, `TARB_LOST`, `TEXT_TOUT` or `SCL_TOUT`. The value is held until the next update. When the transmission is cut by `CTRL.EN` = 0, the value is undefined.

  Software reads this value before it loads data for the next read. Because the target holds SCL at `TX_REQ` until data is available, the value cannot be overwritten before that, except when `TCFG.NOSTRETCH` = 1 or `TCFG.QUICK_RD` = 1: a read can then end without the target holding SCL.

  `CTRL.SWRST` clears the register to 0. Writes are ignored.

- **Attributes**

  TXFER is a 32-bit read-only register at offset 0x0DC from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-59 shows the TXFER bit assignments.

<p align="center"><img src="figures/TXFER.svg" alt="Figure 3-59 TXFER bit assignments"></p>
<p align="center"><em>Figure 3-59 TXFER bit assignments</em></p>

Table 3-57 shows the TXFER bit assignments.

*Table 3-57 TXFER bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:0] | BYTES | RO | `0x0000` | Number of bytes taken from the TTX FIFO for which the external controller read all 8 bits and sent the ACK or NACK bit. Includes the last, NACKed byte; excludes the PEC and the `0xFF` bytes inserted by the hardware. Saturates at `0xFFFF`. |

<a id="reg-ufmcfg"></a>
### 3.3.57 Ultra Fast-mode Configuration Register, UFMCFG

The UFMCFG characteristics are:

- **Purpose**

  Selects Ultra Fast-mode for the bus (section 2.36).

- **Usage constraints**

  Writable only while `CTRL.EN` = 0 (section 3.1.4).

  When `UFM_EN` = 1, a `CMD` entry with `START` = 1 and `DATA[0]` = 1 causes `CMD_ERR`; `CTRL.HS_EN`, `BUSCLR` and `SMBRST` have no effect.

- **Attributes**

  UFMCFG is a 32-bit read/write register at offset 0x0E0 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-60 shows the UFMCFG bit assignments.

<p align="center"><img src="figures/UFMCFG.svg" alt="Figure 3-60 UFMCFG bit assignments"></p>
<p align="center"><em>Figure 3-60 UFMCFG bit assignments</em></p>

Table 3-58 shows the UFMCFG bit assignments.

*Table 3-58 UFMCFG bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:1] | - | RES0 | - | Reserved, RES0. |
| [0] | UFM_EN | RW | `0b0` | Selects the mode of the bus.<br><br>`0b0` Bidirectional I2C bus (Sm, Fm, Fm+, Hs-mode).<br>`0b1` Ultra Fast-mode. When `CTRL.CTRL_EN` = 1, the IP is the controller and drives SCL and SDA push-pull (`ufm_pp_en_o` = 1). When only `CTRL.TGT_EN` = 1, the IP only receives and never drives a line. |

<a id="reg-smb-apin"></a>
### 3.3.58 SMBus Alert Pin Register, SMB_APIN

The SMB_APIN characteristics are:

- **Purpose**

  Shows whether another device pulls the SMBALERT# pin low, and enables its interrupt (section 2.35).

- **Usage constraints**

  Writable at any time. To clear the flag and keep the interrupt enabled, write `0x0000_0101`.

  Clear `ALERT` before reading the ARA, then repeat the ARA read until `LINE` = 0 (section 4.23).

  If hardware sets `ALERT` in the same cycle in which software clears it, the set wins. `CTRL.SWRST` clears `ALERT` and keeps `IE`.

- **Configurations**

  Present when parameter `SMBUS_EN` = 1. Otherwise the register reads 0 and ignores writes, without `PSLVERR`.

- **Attributes**

  SMB_APIN is a 32-bit read/write register at offset 0x0E4 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-61 shows the SMB_APIN bit assignments.

<p align="center"><img src="figures/SMB_APIN.svg" alt="Figure 3-61 SMB_APIN bit assignments"></p>
<p align="center"><em>Figure 3-61 SMB_APIN bit assignments</em></p>

Table 3-59 shows the SMB_APIN bit assignments.

*Table 3-59 SMB_APIN bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:9] | - | RES0 | - | Reserved, RES0. |
| [8] | IE | RW | `0b0` | Interrupt enable.<br><br>`0b0` `ALERT` does not act on any interrupt line.<br>`0b1` `irq_o` = `irq_ctrl_o` = 1 while `ALERT` = 1. |
| [7:2] | - | RES0 | - | Reserved, RES0. |
| [1] | LINE | RO | `0b0` | Level of the pin after the filter.<br><br>`0b0` The line is high, or the IP itself pulls it, or `CTRL.EN` = 0, or `SMB_CTRL.SMBUS` = 0.<br>`0b1` Another device pulls SMBALERT# low. |
| [0] | ALERT | W1C | `0b0` | `LINE` has changed from 0 to 1 since the last clear. |

<a id="reg-param"></a>
### 3.3.59 Parameter Register, PARAM

The PARAM characteristics are:

- **Purpose**

  Tells software the hardware configuration of the IP: FIFO depth and the feature blocks present.

- **Usage constraints**

  Fixed after synthesis. Drivers use `FIFO_DEPTH` (CMD, CRX) and `TFIFO_DEPTH` (TTX, TRX) to compute free space and choose FIFO thresholds.

- **Configurations**

  The value depends on the integration parameters (section 1.4). With the default parameters the register reads `0x1011_FF10`.

- **Attributes**

  PARAM is a 32-bit read-only register at offset 0x0F8 from the apb_i2c base address. The reset value is `0x0011FF00` + `FIFO_DEPTH` + (`TFIFO_DEPTH` << 24) + (`SAFETY_LVL` << 17).

Figure 3-62 shows the PARAM bit assignments.

<p align="center"><img src="figures/PARAM.svg" alt="Figure 3-62 PARAM bit assignments"></p>
<p align="center"><em>Figure 3-62 PARAM bit assignments</em></p>

Table 3-60 shows the PARAM bit assignments.

*Table 3-60 PARAM bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:24] | TFIFO_DEPTH | RO | `TFIFO_DEPTH` | Entries of the TTX FIFO and of the TRX FIFO: 4, 8, 16 or 32. |
| [23:22] | - | RES0 | - | Reserved, RES0. |
| [21:20] | CG_MODE | RO | `0b01` | Value of parameter `CG_MODE`: level of explicit clock-gating cells in the IP (section 2.32).<br><br>`0b00` No explicit cell; the synthesis tool infers both levels (L1 + L2).<br>`0b01` Block-level (L1) cells.<br>`0b10` Block-level and register-group cells (L1 + L2). |
| [19] | SYNC3 | RO | `0b0` | Number of synchronizer stages (parameter `SYNC_STAGES`). Needed to compute LAT (section 2.6.2).<br><br>`0b0` 2 stages.<br>`0b1` 3 stages. |
| [18:17] | SAFETY_LVL | RO | `0b00` | Value of the parameter `SAFETY_LVL`: the level of functional safety mechanisms in the IP (section 2.34).<br><br>`0b00` None. The `SF_*` registers read 0.<br>`0b01` Detection mechanisms, for targets up to ASIL B.<br>`0b10` As level 1, plus lockstep, for targets up to ASIL D. |
| [16] | DMA2_SUP | RO | `0b1` | Second DMA channel present (parameter `DMA_CH` = 2). |
| [15] | ASYNC_SUP | RO | `0b1` | I2C clock independent of `PCLK` (parameter `ASYNC_CLK` = 1). |
| [14] | ARP_SUP | RO | `0b1` | ARP block present (parameter `ARP_EN` = 1). |
| [13] | SMBUS_SUP | RO | `0b1` | SMBus functions present (parameter `SMBUS_EN` = 1). Behavior when 0: section 1.4.1. |
| [12] | UFM_SUP | RO | `0b1` | Ultra Fast-mode present (`UFMCFG`, `ufm_pp_en_o`). Always 1. |
| [11] | DMA_END_SUP | RO | `0b1` | DMA end handshake present (`dma_end_req_i`, `dma_end_ack_o`), with `DMA_CTRL.END_EN`, `DMA_CTRL.CLR`, `DMA_STAT.BUSY` and `DMA_STAT.END`. Equals `DMA_SUP`. |
| [10] | DMA_SUP | RO | `0b1` | DMA channel present (parameter `DMA_CH` ≥ 1). |
| [9] | DEVID_SUP | RO | `0b1` | Device ID present. Always 1. |
| [8] | HS_SUP | RO | `0b1` | Hs-mode present. Always 1. |
| [7:0] | FIFO_DEPTH | RO | `FIFO_DEPTH` | Entries of the CMD FIFO and of the CRX FIFO: 4, 8, 16 or 32. |

<a id="reg-version"></a>
### 3.3.60 Version Register, VERSION

The VERSION characteristics are:

- **Purpose**

  Reports the IP version.

- **Usage constraints**

  Drivers should check `MAJOR` before using the other registers (section 4.2). A driver that uses `STATUS.CTRL_WAIT`, or uses `CTRL.CMD_FLUSH` to drop a START command that waits for the bus, needs `MINOR` ≥ 2.

- **Configurations**

  Taken from parameter `VERSION`, which must not be changed at integration.

- **Attributes**

  VERSION is a 32-bit read-only register at offset 0x0FC from the apb_i2c base address. The reset value is `0x00030600`.

Figure 3-63 shows the VERSION bit assignments.

<p align="center"><img src="figures/VERSION.svg" alt="Figure 3-63 VERSION bit assignments"></p>
<p align="center"><em>Figure 3-63 VERSION bit assignments</em></p>

Table 3-61 shows the VERSION bit assignments.

*Table 3-61 VERSION bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | MAJOR | RO | `0x0003` | Major version. Changes when the register layout is no longer compatible. |
| [15:8] | MINOR | RO | `0x06` | Minor version. Incremented at every update of the specification. Older drivers keep working as long as `MAJOR` does not change. |
| [7:0] | PATCH | RO | `0x00` | Patch level. Reserved for a correction between two updates of the specification. |

<a id="reg-sf-cap"></a>
### 3.3.61 Safety Capability Register, SF_CAP

The SF_CAP characteristics are:

- **Purpose**

  Tells software the safety level the IP was synthesized with.

- **Usage constraints**

  The value is fixed after synthesis. The reset value is `0x0000_0001` with `SAFETY_LVL` = 1 and `0x0000_0212` with `SAFETY_LVL` = 2.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_CAP is a 32-bit read-only register at offset 0x100 from the apb_i2c base address. The reset value is `0x0000_0001` / `0x0000_0212`.

Figure 3-64 shows the SF_CAP bit assignments.

<p align="center"><img src="figures/SF_CAP.svg" alt="Figure 3-64 SF_CAP bit assignments"></p>
<p align="center"><em>Figure 3-64 SF_CAP bit assignments</em></p>

Table 3-62 shows the SF_CAP bit assignments.

*Table 3-62 SF_CAP bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:12] | - | RES0 | - | Reserved, RES0. |
| [11:8] | LS_DLY | RO | `0b0010` | Number of clock cycles by which the shadow copy runs behind the main copy. 0 without lockstep. |
| [7:5] | - | RES0 | - | Reserved, RES0. |
| [4] | LS | RO | `SAFETY_LVL` = 2 | Lockstep is present. |
| [3:2] | - | RES0 | - | Reserved, RES0. |
| [1:0] | LVL | RO | `SAFETY_LVL` | Safety level: 1 or 2. Same value as `PARAM.SAFETY_LVL`. |

<a id="reg-sf-key"></a>
### 3.3.62 Safety Lock Register, SF_KEY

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

Figure 3-65 shows the SF_KEY bit assignments.

<p align="center"><img src="figures/SF_KEY.svg" alt="Figure 3-65 SF_KEY bit assignments"></p>
<p align="center"><em>Figure 3-65 SF_KEY bit assignments</em></p>

Table 3-63 shows the SF_KEY bit assignments.

*Table 3-63 SF_KEY bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:1] | KEY | WO | `0x00000000` | Write: bits 31 to 1 of the key value. Reads as 0. |
| [0] | OPEN | WO/RO | `0b0` | Read: 1 while the lock is open. Write: bit 0 of the key value; the key value `0x5AFE_12C0` has this bit 0. |

<a id="reg-sf-ctrl"></a>
### 3.3.63 Safety Control Register, SF_CTRL

The SF_CTRL characteristics are:

- **Purpose**

  Enables the safety mechanisms that must be configured first, or that need the cooperation of an external device. Mechanisms without a bit here are always active.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR` (section 2.34.8).

  Can be written while `CTRL.EN` = 1. The write crosses the clock boundary like `CTRL` (`STATUS.CFG_BUSY`).

  `CTRL.SWRST` does not affect this register.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_CTRL is a 32-bit read/write register at offset 0x108 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-66 shows the SF_CTRL bit assignments.

<p align="center"><img src="figures/SF_CTRL.svg" alt="Figure 3-66 SF_CTRL bit assignments"></p>
<p align="center"><em>Figure 3-66 SF_CTRL bit assignments</em></p>

Table 3-64 shows the SF_CTRL bit assignments.

*Table 3-64 SF_CTRL bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:9] | - | RES0 | - | Reserved, RES0. |
| [8] | CFG_LOCK | RW | `0b0` | Locks the configuration with `SF_KEY` (section 2.34.8).<br><br>`0b0` `SF_KEY` protects only the `SF_*` registers.<br>`0b1` `SF_KEY` also protects the configuration registers listed in section 2.34.8. `CTRL`, `WAKE_CTRL` and the W1C bits are never locked. |
| [7:6] | - | RES0 | - | Reserved, RES0. |
| [5] | CLK_EN | RW | `0b0` | Enables the frequency ratio check with `SF_CLK` and `SF_CLKLIM` (section 2.34.5). While the bit is 1, `PCLK` must have a constant frequency and must not stop: clear the bit before the SoC stops `PCLK` on purpose or changes its frequency. No effect when `ASYNC_CLK` = 0. |
| [4] | WDG_EN | RW | `0b0` | Enables the progress watchdog with the `SF_WDG` limit (section 2.34.4). |
| [3] | PAD_EN | RW | `0b0` | Enables the SCL and SDA pad monitor with the `SF_PAD` limits (section 2.34.4). |
| [2] | BUS_EN | RW | `0b0` | Enables the bus checker: transmitted byte, received byte, pulse count and drive permission; second PEC calculation; second measurement of the SCL phases (section 2.34.4). |
| [1] | DMACHK_EN | RW | `0b0` | Checks the parity of the DMA handshake inputs. Enable only if the DMAC or glue logic drives `dma_chk_i`. |
| [0] | APBCHK_EN | RW | `0b0` | Checks the parity of the APB request signals (section 2.34.3). Enable only if the APB of the SoC drives the `*CHK` signals. |

<a id="reg-sf-fstat"></a>
### 3.3.64 Safety Fault Status Register, SF_FSTAT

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

Figure 3-67 shows the SF_FSTAT bit assignments.

<p align="center"><img src="figures/SF_FSTAT.svg" alt="Figure 3-67 SF_FSTAT bit assignments"></p>
<p align="center"><em>Figure 3-67 SF_FSTAT bit assignments</em></p>

Table 3-65 shows the SF_FSTAT bit assignments.

*Table 3-65 SF_FSTAT bit assignments*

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
| [5] | FSM_PE | W1C | `0b0` | Parity error in one group of control-state flops. `SF_FFI.INFO` gives the group (section 2.34.7). |
| [4] | CDC_ERR | W1C | `0b0` | Payload parity error, or a mismatched handshake pair, at the clock boundary. |
| [3] | FIFO_UE | W1C | `0b0` | Uncorrectable error when a FIFO entry is read, or a FIFO pointer parity error. |
| [2] | CFGI_PE | W1C | `0b0` | Parity error in the effective configuration copy in the `I2C_CLK` domain. |
| [1] | CFG_PE | W1C | `0b0` | Parity error in a configuration register or a status register in the `PCLK` domain. |
| [0] | APB_PE | W1C | `0b0` | Parity error on an APB request signal. |

<a id="reg-sf-ffi"></a>
### 3.3.65 Safety First Fault Information Register, SF_FFI

The SF_FFI characteristics are:

- **Purpose**

  Records the first fault since the last clear, so that the cause can be told apart from consequential faults.

- **Usage constraints**

  Loaded when `SF_FSTAT` changes from 0 to non-zero. Cleared when `SF_FSTAT` returns to 0. If several bits are set in the same cycle, `ID` is the lowest one.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_FFI is a 32-bit read-only register at offset 0x110 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-68 shows the SF_FFI bit assignments.

<p align="center"><img src="figures/SF_FFI.svg" alt="Figure 3-68 SF_FFI bit assignments"></p>
<p align="center"><em>Figure 3-68 SF_FFI bit assignments</em></p>

Table 3-66 shows the SF_FFI bit assignments.

*Table 3-66 SF_FFI bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:8] | INFO | RO | `0x00` | Location of the fault, depending on `ID` (section 2.34.7). |
| [7] | VALID | RO | `0b0` | `ID` and `INFO` are valid. |
| [6:5] | - | RES0 | - | Reserved, RES0. |
| [4:0] | ID | RO | `0x00` | Bit number of the fault in `SF_FSTAT`. |

<a id="reg-sf-fen"></a>
### 3.3.66 Safety Fault Output Enable Register, SF_FEN

The SF_FEN characteristics are:

- **Purpose**

  Selects which faults are reported on the two ports `sf_fault_p_o` and `sf_fault_i_o`.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR` (section 2.34.8).

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

  `CTRL.SWRST` does not affect this register.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_FEN is a 32-bit read/write register at offset 0x114 from the apb_i2c base address. The reset value is `0x0003FFFF`.

Figure 3-69 shows the SF_FEN bit assignments.

<p align="center"><img src="figures/SF_FEN.svg" alt="Figure 3-69 SF_FEN bit assignments"></p>
<p align="center"><em>Figure 3-69 SF_FEN bit assignments</em></p>

Table 3-67 shows the SF_FEN bit assignments.

*Table 3-67 SF_FEN bit assignments*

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
### 3.3.67 Safety Safe State Enable Register, SF_SEN

The SF_SEN characteristics are:

- **Purpose**

  Selects which faults put the IP into the safe state: SCL and SDA are released and both engines stop (section 2.34.7).

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR` (section 2.34.8).

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

  `CTRL.SWRST` does not affect this register.

  The reset value selects the faults located inside the IP. Bus data errors, pad errors and time-outs can be caused by another device, so by default they are only reported.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_SEN is a 32-bit read/write register at offset 0x118 from the apb_i2c base address. The reset value is `0x0003D0BE`.

Figure 3-70 shows the SF_SEN bit assignments.

<p align="center"><img src="figures/SF_SEN.svg" alt="Figure 3-70 SF_SEN bit assignments"></p>
<p align="center"><em>Figure 3-70 SF_SEN bit assignments</em></p>

Table 3-68 shows the SF_SEN bit assignments.

*Table 3-68 SF_SEN bit assignments*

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
### 3.3.68 Safety Interrupt Enable Register, SF_IEN

The SF_IEN characteristics are:

- **Purpose**

  Selects which faults drive the interrupt line `sf_irq_o`.

- **Usage constraints**

  Can be written at any time; no key is needed. `CTRL.SWRST` does not affect this register.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_IEN is a 32-bit read/write register at offset 0x11C from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-71 shows the SF_IEN bit assignments.

<p align="center"><img src="figures/SF_IEN.svg" alt="Figure 3-71 SF_IEN bit assignments"></p>
<p align="center"><em>Figure 3-71 SF_IEN bit assignments</em></p>

Table 3-69 shows the SF_IEN bit assignments.

*Table 3-69 SF_IEN bit assignments*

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
### 3.3.69 Safety Corrected Error Counter Register, SF_CECNT

The SF_CECNT characteristics are:

- **Purpose**

  Counts the single-bit errors corrected when a FIFO is read, and sets the reporting threshold. A growing count at the same location indicates a permanent fault.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR` (section 2.34.8).

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_CECNT is a 32-bit read/write register at offset 0x120 from the apb_i2c base address. The reset value is `0x00000800`.

Figure 3-72 shows the SF_CECNT bit assignments.

<p align="center"><img src="figures/SF_CECNT.svg" alt="Figure 3-72 SF_CECNT bit assignments"></p>
<p align="center"><em>Figure 3-72 SF_CECNT bit assignments</em></p>

Table 3-70 shows the SF_CECNT bit assignments.

*Table 3-70 SF_CECNT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:17] | - | RES0 | - | Reserved, RES0. |
| [16] | CLR | WO | — | Writing 1 clears `CNT`. |
| [15:8] | THR | RW | `0x08` | Threshold. `SF_FSTAT.CE_THR` is set when `CNT` reaches this value. 0: never. |
| [7:0] | CNT | RO | `0x00` | Number of corrected errors. Stops at 255. |

<a id="reg-sf-wdg"></a>
### 3.3.70 Safety Progress Watchdog Register, SF_WDG

The SF_WDG characteristics are:

- **Purpose**

  Sets the longest time without bus activity while the IP takes part in a transfer (section 2.34.4).

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR` (section 2.34.8).

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_WDG is a 32-bit read/write register at offset 0x124 from the apb_i2c base address. The reset value is `0x00003568`.

Figure 3-73 shows the SF_WDG bit assignments.

<p align="center"><img src="figures/SF_WDG.svg" alt="Figure 3-73 SF_WDG bit assignments"></p>
<p align="center"><em>Figure 3-73 SF_WDG bit assignments</em></p>

Table 3-71 shows the SF_WDG bit assignments.

*Table 3-71 SF_WDG bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:0] | VAL | RW | `0x3568` | Limit in units of 256 `I2C_CLK` cycles. 0 is used as 1. The reset value is 35 ms at 100 MHz. |

<a id="reg-sf-pad"></a>
### 3.3.71 Safety Pad Monitor Register, SF_PAD

The SF_PAD characteristics are:

- **Purpose**

  Sets the maximum time from the IP pulling a line low until the low level is seen again through the input filter (section 2.34.4).

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR` (section 2.34.8).

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

  Each limit must be longer than LAT + 2 cycles plus the fall time of the line and the pad delays, and shorter than the shortest SCL low period.

  The reset value 64 of `LIM_FS` suits Standard-mode and Fast-mode at `I2C_CLK` = 100 MHz. In Fast-mode Plus the SCL low period can be as short as 50 cycles, so a limit of 64 is never reached and the monitor detects nothing: software must write a smaller value, 24 to 49 in the example of section 2.34.4.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_PAD is a 32-bit read/write register at offset 0x128 from the apb_i2c base address. The reset value is `0x00000C40`.

Figure 3-74 shows the SF_PAD bit assignments.

<p align="center"><img src="figures/SF_PAD.svg" alt="Figure 3-74 SF_PAD bit assignments"></p>
<p align="center"><em>Figure 3-74 SF_PAD bit assignments</em></p>

Table 3-72 shows the SF_PAD bit assignments.

*Table 3-72 SF_PAD bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:8] | LIM_HS | RW | `0x0C` | Limit in Hs-mode, `I2C_CLK` cycles. 0 is used as 1. |
| [7:0] | LIM_FS | RW | `0x40` | Limit in F/S-mode, `I2C_CLK` cycles. 0 is used as 1. |

<a id="reg-sf-clk"></a>
### 3.3.72 Safety Clock Window Register, SF_CLK

The SF_CLK characteristics are:

- **Purpose**

  Sets the length of the window that measures the frequency ratio of `I2C_CLK` and `PCLK` (section 2.34.5).

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR` (section 2.34.8).

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_CLK is a 32-bit read/write register at offset 0x12C from the apb_i2c base address. The reset value is `0x00000400`.

Figure 3-75 shows the SF_CLK bit assignments.

<p align="center"><img src="figures/SF_CLK.svg" alt="Figure 3-75 SF_CLK bit assignments"></p>
<p align="center"><em>Figure 3-75 SF_CLK bit assignments</em></p>

Table 3-73 shows the SF_CLK bit assignments.

*Table 3-73 SF_CLK bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | - | RES0 | - | Reserved, RES0. |
| [15:0] | WIN | RW | `0x0400` | Window length in `PCLK` cycles. Must be longer than 8 `I2C_CLK` cycles. 0 is used as 1. |

<a id="reg-sf-clklim"></a>
### 3.3.73 Safety Clock Limit Register, SF_CLKLIM

The SF_CLKLIM characteristics are:

- **Purpose**

  Sets the minimum and maximum number of `I2C_CLK` cycles in one `SF_CLK.WIN` window.

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR` (section 2.34.8).

  Writable only when `CTRL.EN` = 0. A write while `EN` = 1 is ignored.

  The reset value is for two clocks of the same frequency with `WIN` = 1024 (deviation ± 6 %). Formula in section 2.34.5.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_CLKLIM is a 32-bit read/write register at offset 0x130 from the apb_i2c base address. The reset value is `0x044003C0`.

Figure 3-76 shows the SF_CLKLIM bit assignments.

<p align="center"><img src="figures/SF_CLKLIM.svg" alt="Figure 3-76 SF_CLKLIM bit assignments"></p>
<p align="center"><em>Figure 3-76 SF_CLKLIM bit assignments</em></p>

Table 3-74 shows the SF_CLKLIM bit assignments.

*Table 3-74 SF_CLKLIM bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:16] | MAX | RW | `0x0440` | Maximum number of cycles. Must be greater than `MIN`. |
| [15:0] | MIN | RW | `0x03C0` | Minimum number of cycles. |

<a id="reg-sf-inj"></a>
### 3.3.74 Safety Fault Injection Register, SF_INJ

The SF_INJ characteristics are:

- **Purpose**

  Creates an artificial fault at the input of a detection mechanism, to check that the mechanism and the reporting path still work (section 2.34.9).

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR` (section 2.34.8).

  One write with `GO` = 1 creates exactly one fault, the next time the selected mechanism is used. The reaction is real: disable the corresponding bit in `SF_SEN` and inform the fault collector of the SoC beforehand.

  Closing the lock cancels a pending injection.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. Otherwise the register reads 0 and writes are ignored without `PSLVERR`.

- **Attributes**

  SF_INJ is a 32-bit read/write register at offset 0x134 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-77 shows the SF_INJ bit assignments.

<p align="center"><img src="figures/SF_INJ.svg" alt="Figure 3-77 SF_INJ bit assignments"></p>
<p align="center"><em>Figure 3-77 SF_INJ bit assignments</em></p>

Table 3-75 shows the SF_INJ bit assignments.

*Table 3-75 SF_INJ bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31] | GO | W1SC | `0b0` | Write 1 to request the injection. Reads 1 while the injection is pending. |
| [30:16] | - | RES0 | - | Reserved, RES0. |
| [15:8] | ARG | RW | `0x00` | Parameter: the selected FIFO, bit or group, depending on `ID` (section 2.34.9). |
| [7:5] | - | RES0 | - | Reserved, RES0. |
| [4:0] | ID | RW | `0x00` | Fault to create: bit number in `SF_FSTAT`. For an `ID` or `ARG` that matches no fault, or belongs to a part that is absent from this configuration, `GO` reads 0 at once and no bit is set. |

<a id="reg-sf-test"></a>
### 3.3.75 Safety Self-test Register, SF_TEST

The SF_TEST characteristics are:

- **Purpose**

  Starts the self-test of the lockstep comparator and enables internal loopback (section 2.34.9).

- **Usage constraints**

  Writable only while the lock is open (`SF_KEY.OPEN` = 1). A write while the lock is closed is ignored, returns `PSLVERR` and sets `SF_FSTAT.LOCK_ERR` (section 2.34.8).

  `LPBK` can be changed only when `CTRL.EN` = 0. `CMP_GO` can be written at any time.

- **Configurations**

  Present when the parameter `SAFETY_LVL` ≥ 1. The lockstep comparator exists only when `SAFETY_LVL` = 2; with `SAFETY_LVL` = 1 the `CMP_*` fields read 0 and writes to them have no effect.

- **Attributes**

  SF_TEST is a 32-bit read/write register at offset 0x138 from the apb_i2c base address. The reset value is `0x00000000`.

Figure 3-78 shows the SF_TEST bit assignments.

<p align="center"><img src="figures/SF_TEST.svg" alt="Figure 3-78 SF_TEST bit assignments"></p>
<p align="center"><em>Figure 3-78 SF_TEST bit assignments</em></p>

Table 3-76 shows the SF_TEST bit assignments.

*Table 3-76 SF_TEST bit assignments*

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
### 3.3.76 Safety Status Register, SF_STAT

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

Figure 3-79 shows the SF_STAT bit assignments.

<p align="center"><img src="figures/SF_STAT.svg" alt="Figure 3-79 SF_STAT bit assignments"></p>
<p align="center"><em>Figure 3-79 SF_STAT bit assignments</em></p>

Table 3-77 shows the SF_STAT bit assignments.

*Table 3-77 SF_STAT bit assignments*

| Bits | Name | Type | Reset | Function |
| --- | --- | --- | --- | --- |
| [31:4] | - | RES0 | - | Reserved, RES0. |
| [3] | RSTF | W1C | `0b1` | A hardware reset has occurred since the last clear. Software clears it during initialization; if it later reads 1, the IP was reset unexpectedly. |
| [2] | FLT_I | W1C | `0b0` | `sf_fault_i_o` reports a fault. This path is independent of `SF_FSTAT`. |
| [1] | FLT_P | RO | `0b0` | `sf_fault_p_o` reports a fault. Returns to 0 when all selected `SF_FSTAT` bits are cleared. |
| [0] | SAFE | W1C | `0b0` | The IP is in the safe state: SCL and SDA are released and both engines are stopped. Same level as `sf_safe_o`. |


<div style="page-break-after: always;"></div>

<a id="ch4"></a>

# Chapter 4 — Software Programming Sequences

This chapter describes the steps by which software configures and controls the IP. Each sequence comes with a register operation table (address, value, reason) and example C code. Unless stated otherwise, the examples assume `I2C_CLK` = 100 MHz (*T* = 10 ns) and `FIFO_DEPTH` = 16.

Suggested reading order for newcomers: 4.1 (definitions) → 4.4 (initialization) → 4.5 – 4.7 (the three basic transfer types) → 4.8 (complete driver) → 4.14 (interrupts). The remaining sections apply when the corresponding feature is used.

<a id="s4-1"></a>

## 4.1 Conventions and C definitions

All C code in this chapter uses the following definitions, which can serve as a driver header file.

```c
#include <stdint.h>
#include <stdbool.h>

#define I2C_BASE          0x40010000u              /* example: assigned by the SoC */
#define I2C_REG(off)      (*(volatile uint32_t *)(I2C_BASE + (off)))
#define RD(off)           (I2C_REG(off))
#define WR(off, v)        (I2C_REG(off) = (uint32_t)(v))
#define WR8(off, v)       (*(volatile uint8_t *)(I2C_BASE + (off)) = (uint8_t)(v))   /* one byte: PSTRB has one bit set */

/* ---- Register offsets ---- */
#define I2C_CTRL        0x000u
#define I2C_STATUS      0x004u
#define I2C_INTR_STAT   0x008u
#define I2C_INTR_EN     0x00Cu
#define I2C_INTR_TEST   0x010u
#define I2C_FIFO_CTRL   0x014u
#define I2C_FIFO_STAT   0x018u
#define I2C_CMD         0x01Cu
#define I2C_CRXDATA     0x020u
#define I2C_TTXDATA     0x024u
#define I2C_TRXDATA     0x028u
#define I2C_TADDR       0x02Cu
#define I2C_TCFG        0x030u
#define I2C_HSCFG       0x034u
#define I2C_CSTAT       0x038u
#define I2C_TSTAT       0x03Cu
#define I2C_TIM_SCL     0x040u
#define I2C_TIM_STA     0x044u
#define I2C_TIM_STO     0x048u
#define I2C_TIM_DAT     0x04Cu
#define I2C_HS_TIM_SCL  0x050u
#define I2C_HS_TIM_STA  0x054u
#define I2C_HS_TIM_STO  0x058u
#define I2C_HS_TIM_DAT  0x05Cu
#define I2C_FILTER      0x060u
#define I2C_TIMEOUT     0x064u
#define I2C_BUSIDLE     0x068u
#define I2C_DEVID       0x06Cu
#define I2C_BUSMON      0x070u
#define I2C_DMA_CTRL    0x074u
#define I2C_DMA_BLK     0x078u
#define I2C_DMA_STAT    0x07Cu
#define I2C_TADDR2      0x080u
#define I2C_TMASK       0x084u
#define I2C_TADDR10     0x088u
#define I2C_TACK        0x08Cu
#define I2C_SMB_CTRL    0x090u
#define I2C_SMB_ALERT   0x094u
#define I2C_SMB_TLOW    0x098u
#define I2C_RECOV       0x09Cu
#define I2C_PEC_STAT    0x0A0u
#define I2C_ARP_CTRL    0x0A4u
#define I2C_ARP_STAT    0x0A8u
#define I2C_CXFER       0x0ACu
#define I2C_UDID0       0x0B0u
#define I2C_UDID1       0x0B4u
#define I2C_UDID2       0x0B8u
#define I2C_UDID3       0x0BCu
#define I2C_DMA1_CTRL   0x0C0u
#define I2C_DMA1_BLK    0x0C4u
#define I2C_DMA1_STAT   0x0C8u
#define I2C_WAKE_CTRL   0x0CCu
#define I2C_WAKE_STAT   0x0D0u
#define I2C_CLKGATE     0x0D4u
#define I2C_CLKMON      0x0D8u
#define I2C_TXFER       0x0DCu
#define I2C_UFMCFG      0x0E0u
#define I2C_SMB_APIN    0x0E4u
#define I2C_PARAM       0x0F8u
#define I2C_VERSION     0x0FCu

/* ---- CTRL ---- */
#define CTRL_EN            (1u << 0)
#define CTRL_CTRL_EN       (1u << 1)
#define CTRL_TGT_EN        (1u << 2)
#define CTRL_HS_EN         (1u << 3)
#define CTRL_STARTBYTE_EN  (1u << 4)
#define CTRL_CMD_FLUSH     (1u << 8)
#define CTRL_CRX_FLUSH     (1u << 9)
#define CTRL_TTX_FLUSH     (1u << 10)
#define CTRL_TRX_FLUSH     (1u << 11)
#define CTRL_ABORT         (1u << 16)
#define CTRL_BUSCLR        (1u << 17)
#define CTRL_SMBRST        (1u << 18)
#define CTRL_SWRST         (1u << 31)

/* ---- STATUS ---- */
#define ST_BUS_BUSY     (1u << 0)
#define ST_CTRL_ACTIVE  (1u << 1)
#define ST_CTRL_HOLD    (1u << 2)
#define ST_TGT_ACTIVE   (1u << 3)
#define ST_TGT_RW       (1u << 4)
#define ST_TGT_HOLD     (1u << 5)
#define ST_HS_ACTIVE    (1u << 6)
#define ST_BUSCLR_ACT   (1u << 7)
#define ST_CMD_FULL     (1u << 8)
#define ST_CMD_EMPTY    (1u << 9)
#define ST_CRX_FULL     (1u << 10)
#define ST_CRX_EMPTY    (1u << 11)
#define ST_TTX_FULL     (1u << 12)
#define ST_TTX_EMPTY    (1u << 13)
#define ST_TRX_FULL     (1u << 14)
#define ST_TRX_EMPTY    (1u << 15)
#define ST_SMBRST_ACT   (1u << 17)
#define ST_CFG_BUSY     (1u << 18)
#define ST_CMD_LOCKED   (1u << 19)
#define ST_CTRL_WAIT    (1u << 20)

/* ---- INTR_STAT / INTR_EN / INTR_TEST ---- */
#define I2C_INTR_CMD_THR      (1u << 0)
#define I2C_INTR_CRX_THR      (1u << 1)
#define I2C_INTR_CMPL         (1u << 2)
#define I2C_INTR_NACK         (1u << 3)
#define I2C_INTR_ARB_LOST     (1u << 4)
#define I2C_INTR_CMD_ERR      (1u << 5)
#define I2C_INTR_CMD_STALL    (1u << 6)
#define I2C_INTR_BUSCLR_DONE  (1u << 7)
#define I2C_INTR_TRX_THR      (1u << 8)
#define I2C_INTR_TTX_THR      (1u << 9)
#define I2C_INTR_TX_REQ       (1u << 10)
#define I2C_INTR_TADDR        (1u << 11)
#define I2C_INTR_TSTOP        (1u << 12)
#define I2C_INTR_TTX_DONE     (1u << 13)
#define I2C_INTR_GC_SWRST     (1u << 14)
#define I2C_INTR_HS_DET       (1u << 15)
#define I2C_INTR_TRX_OVF      (1u << 16)
#define I2C_INTR_TTX_UNF      (1u << 17)
#define I2C_INTR_SCL_TOUT     (1u << 18)
#define I2C_INTR_BUS_ERR      (1u << 19)
#define I2C_INTR_FIFO_ERR     (1u << 20)
#define I2C_INTR_DMA_DONE     (1u << 21)
#define I2C_INTR_TACK_REQ     (1u << 22)
#define I2C_INTR_TARB_LOST    (1u << 23)
#define I2C_INTR_PEC_ERR      (1u << 24)
#define I2C_INTR_CLK_LOST     (1u << 25)
#define I2C_INTR_ARA_DONE     (1u << 26)
#define I2C_INTR_ARP          (1u << 27)
#define I2C_INTR_TEXT_TOUT    (1u << 28)
#define I2C_INTR_CEXT_TOUT    (1u << 29)
#define I2C_INTR_SDA_TOUT     (1u << 30)
#define I2C_INTR_QUICK        (1u << 31)
#define I2C_INTR_EVENT_MASK   0xFFFFFCFCu      /* all event bits */

/* ---- CMD ---- */
#define CMD_START   (1u << 8)
#define CMD_STOP    (1u << 9)
#define CMD_READ    (1u << 10)
#define CMD_NACK    (1u << 11)
#define CMD_NAKOK   (1u << 12)
#define CMD_PEC     (1u << 13)
#define CMD_CNT     (1u << 14)
#define CMD_BLK     (1u << 15)
#define CMD_QUICK   (1u << 16)
#define CMD_ADDR_W(a)  (CMD_START | ((uint32_t)(a) << 1))        /* S/Sr + address, write */
#define CMD_ADDR_R(a)  (CMD_START | ((uint32_t)(a) << 1) | 1u)   /* S/Sr + address, read */

/* ---- TRXDATA TAG ---- */
#define TAG_DATA    0u
#define TAG_START   1u
#define TAG_STOP    2u
#define TAG_RSTART  3u
#define TRX_PEC     (1u << 10)
#define TRX_END_LOST (1u << 7)                 /* TAG_STOP: the frame has lost at least one byte */
#define CRX_LAST    (1u << 8)
#define CRX_PEC     (1u << 9)
#define TTX_LAST    (1u << 8)                  /* same positions as in CRXDATA */
#define TTX_PEC     (1u << 9)

/* ---- CSTAT ---- */
#define CSTAT_ALL       0x00003FFFu
#define CSTAT_ARB_LOST  (1u << 2)
#define CSTAT_SCL_TOUT  (1u << 5)
#define CSTAT_BUS_ERR   (1u << 6)
#define CSTAT_BC_FAIL   (1u << 12)                /* belongs to a bus clear, not to a transfer */
#define CSTAT_BUS_TOUT  (1u << 13)
#define CSTAT_XFER      (CSTAT_ALL & ~CSTAT_BC_FAIL)

/* ---- TCFG / TACK ---- */
#define TCFG_GC_EN       (1u << 0)
#define TCFG_AACK        (1u << 4)
#define TCFG_ACKCTL      (1u << 5)
#define TCFG_QUICK_RD    (1u << 6)
#define TCFG_TTX_ACLR    (1u << 7)
#define TCFG_ACKCNT(n)   ((uint32_t)(n) << 8)
#define TACK_NACK        (1u << 0)
#define TACK_PEC         (1u << 1)
#define TACK_LAST        (1u << 2)
#define TACK_CNT(n)      ((uint32_t)(n) << 8)
#define TACK_HOLD        (1u << 31)

/* ---- SMB_CTRL / SMB_ALERT / SMB_APIN / RECOV / CLKGATE / CLKMON / UFMCFG ---- */
#define SMB_SMBUS        (1u << 0)
#define SMB_TEXT_EN      (1u << 1)
#define SMB_CEXT_EN      (1u << 2)
#define SMB_ARA_EN       (1u << 4)
#define SMB_ARA_PEC      (1u << 5)
#define SMB_ZONE_PEC     (1u << 6)
#define SMB_ALERT_OE     (1u << 7)
#define SMB_BLK_MAX(n)   ((uint32_t)(n) << 16)
#define SMB_ALERT_REQ    (1u << 0)
#define APIN_ALERT       (1u << 0)      /* SMB_APIN */
#define APIN_LINE        (1u << 1)
#define APIN_IE          (1u << 8)
#define WAKE_ADDR        (1u << 0)      /* WAKE_CTRL, WAKE_STAT */
#define WAKE_GC          (1u << 1)
#define WAKE_START       (1u << 2)
#define WAKE_SMB         (1u << 3)
#define WAKE_ALERT       (1u << 4)
#define WAKE_ALL         0x1Fu
#define RECOV_TOUT_STOP  (1u << 0)
#define RECOV_BC_EARLY   (1u << 1)
#define RECOV_BC_RST     (1u << 2)
#define RECOV_CMD_LOCK   (1u << 3)
#define RECOV_SDA_TOUT_EN (1u << 4)
#define RECOV_BFT(n)     ((uint32_t)(n) << 5)   /* 0 off, 1: 1x, 2: 4x, 3: 16x TOUT_VAL */
#define CLKGATE_CG_DIS   (1u << 0)
#define CLKMON_LIM(n)    ((uint32_t)(n))          /* unit: 16 PCLK cycles */
#define CLKMON_BG_EN     (1u << 16)
#define CLKMON_LOST      (1u << 24)
#define CLKMON_STALL     (1u << 25)
#define UFMCFG_UFM_EN    (1u << 0)

/* ---- PARAM ---- */
#define PARAM_FIFO_DEPTH(p)  ((p) & 0xFFu)
#define PARAM_TFIFO_DEPTH(p) (((p) >> 24) & 0xFFu)
#define PARAM_DMA_SUP    (1u << 10)
#define PARAM_UFM_SUP    (1u << 12)
#define PARAM_SMBUS_SUP  (1u << 13)
#define PARAM_ARP_SUP    (1u << 14)
#define PARAM_ASYNC_SUP  (1u << 15)
#define PARAM_DMA2_SUP   (1u << 16)
#define PARAM_SYNC3      (1u << 19)

/* ---- Functional safety (PARAM.SAFETY_LVL >= 1) ---- */
#define I2C_SF_CAP       0x100u
#define I2C_SF_KEY       0x104u
#define I2C_SF_CTRL      0x108u
#define I2C_SF_FSTAT     0x10Cu
#define I2C_SF_FFI       0x110u
#define I2C_SF_FEN       0x114u
#define I2C_SF_SEN       0x118u
#define I2C_SF_IEN       0x11Cu
#define I2C_SF_CECNT     0x120u
#define I2C_SF_WDG       0x124u
#define I2C_SF_PAD       0x128u
#define I2C_SF_CLK       0x12Cu
#define I2C_SF_CLKLIM    0x130u
#define I2C_SF_INJ       0x134u
#define I2C_SF_TEST      0x138u
#define I2C_SF_STAT      0x13Cu
#define PARAM_SAFETY_LVL(p)  (((p) >> 17) & 3u)
#define SF_KEY_OPEN      0x5AFE12C0u
#define SF_CTRL_APBCHK_EN (1u << 0)
#define SF_CTRL_DMACHK_EN (1u << 1)
#define SF_CTRL_BUS_EN   (1u << 2)
#define SF_CTRL_PAD_EN   (1u << 3)
#define SF_CTRL_WDG_EN   (1u << 4)
#define SF_CTRL_CLK_EN   (1u << 5)
#define SF_CTRL_CFG_LOCK (1u << 8)
#define SF_ID_APB_PE     0u                       /* bit number in SF_FSTAT, FEN, SEN, IEN; ID in SF_FFI, SF_INJ */
#define SF_ID_CFG_PE     1u
#define SF_ID_CFGI_PE    2u
#define SF_ID_FIFO_UE    3u
#define SF_ID_CDC_ERR    4u
#define SF_ID_FSM_PE     5u
#define SF_ID_BUS_DAT    6u
#define SF_ID_BUS_DRV    7u
#define SF_ID_PAD_SCL    8u
#define SF_ID_PAD_SDA    9u
#define SF_ID_WDG_TO     10u
#define SF_ID_CLK_LOST   11u
#define SF_ID_CLK_RATIO  12u
#define SF_ID_DMA_PE     13u
#define SF_ID_LS_P       14u
#define SF_ID_LS_I       15u
#define SF_ID_LS_CMP     16u
#define SF_ID_RST_ERR    17u
#define SF_ID_LOCK_ERR   18u
#define SF_ID_FIFO_CE    24u
#define SF_ID_CE_THR     25u
#define SF_FLT_ANY       0x0007FFFFu              /* all faults except corrected errors (bits 24, 25) */
#define SF_FLT_HW_RESET  0x0003C000u              /* LS_P, LS_I, LS_CMP, RST_ERR */
#define SF_INJ(id, arg)  ((1u << 31) | ((uint32_t)(arg) << 8) | (uint32_t)(id))
#define SF_INJ_GO        (1u << 31)
#define SF_CECNT_THR(n)  ((uint32_t)(n) << 8)
#define SF_CECNT_CLR     (1u << 16)
#define SF_TEST_CMP_GO   (1u << 0)
#define SF_TEST_LPBK     (1u << 1)
#define SF_TEST_CMP_DONE (1u << 9)
#define SF_TEST_CMP_OK   (1u << 10)
#define SF_STAT_SAFE     (1u << 0)
#define SF_STAT_FLT_P    (1u << 1)
#define SF_STAT_FLT_I    (1u << 2)
#define SF_STAT_RSTF     (1u << 3)
#define SF_STAT_ALL      0xFu

/* ---- BUSMON ---- */
#define BUSMON_SCL_F     (1u << 0)
#define BUSMON_SDA_F     (1u << 1)
#define BUSMON_OVRD_EN   (1u << 8)
#define BUSMON_SCL_OVRD  (1u << 9)
#define BUSMON_SDA_OVRD  (1u << 10)

/* ---- DMA ---- */
#define DMA_EN          (1u << 0)
#define DMA_PFC         (1u << 1)
#define DMA_END_EN      (1u << 2)
#define DMA_CLR         (1u << 3)
#define DMA_SEL(n)      ((uint32_t)(n) << 4)    /* 0 CMD, 1 CRX, 2 TTX, 3 TRX */
#define DMA_ST_REQ      (1u << 0)
#define DMA_ST_BUSY     (1u << 1)
#define DMA_ST_DONE     (1u << 8)
#define DMA_ST_DENY     (1u << 16)
#define DMA_ST_END      (1u << 24)

/* Software copy of the CTRL[4:0] configuration bits (see 3.1.3) */
static uint32_t g_ctrl_cfg;
static inline void ctrl_set_cfg(uint32_t cfg) { g_ctrl_cfg = cfg; WR(I2C_CTRL, cfg); }
static inline void ctrl_cmd(uint32_t cmd_bits) { WR(I2C_CTRL, g_ctrl_cfg | cmd_bits); }

/* Software copy of INTR_EN. Every change goes through this function, so the ISR always uses the right value */
static uint32_t g_intr_en;
static inline void intr_set_en(uint32_t mask) { g_intr_en = mask; WR(I2C_INTR_EN, mask); }

/* Disable the CPU interrupts around a short section, and restore them. Supplied by the system; can be nested */
uint32_t cpu_irq_save(void);
void     cpu_irq_restore(uint32_t state);

/* Disable some bits of INTR_EN. Returns the bits that were enabled, for intr_unmask() */
static inline uint32_t intr_mask(uint32_t mask)
{
    uint32_t s = cpu_irq_save(), on = g_intr_en & mask;
    intr_set_en(g_intr_en & ~mask);
    cpu_irq_restore(s);
    return on;
}
static inline void intr_unmask(uint32_t on)
{
    uint32_t s = cpu_irq_save();
    intr_set_en(g_intr_en | on);
    cpu_irq_restore(s);
}

/* true: the controller has an owner, either the interrupt API (4.9) or a polling function (4.8) */
static volatile bool g_ctrl_busy;

/* true: the controller is completely idle: it does not use the bus, no START command waits for the bus,
 * the CMD FIFO is empty. For a safe conclusion, use the value of the second of two reads (4.27) */
static inline bool ctrl_is_idle(uint32_t st)
{
    return (st & (ST_CTRL_ACTIVE | ST_CTRL_WAIT | ST_CMD_EMPTY)) == ST_CMD_EMPTY;
}

/* Drops the transfer that waits for the bus (2.8.5). Before the call, stop the writer of the commands:
 * CMD_THR and the DMA channel with SEL = CMD.
 * 1: nothing was sent, the controller is idle, no event will come.
 * 0: the transfer is on the bus or ended before; wait for the result and handle it as usual:
 *    CMPL, or CSTAT not 0 together with CTRL_ACTIVE = 0.
 * -1: not possible now: a bus clear or an SMBus reset is running, or I2C_CLK has stopped */
int ctrl_drop_wait(void)
{
    uint32_t s = cpu_irq_save(), st;
    int rc = 1;

    if (RD(I2C_CTRL) & (CTRL_BUSCLR | CTRL_SMBRST)) {
        rc = -1;
    } else if (g_ctrl_busy) {
        ctrl_cmd(CTRL_CMD_FLUSH);
        while (RD(I2C_STATUS) & ST_CFG_BUSY)
            if (RD(I2C_CLKMON) & CLKMON_STALL) { cpu_irq_restore(s); return -1; }
        st = RD(I2C_STATUS);                        /* one more read after CFG_BUSY = 0 */
        if ((RD(I2C_INTR_STAT) & I2C_INTR_CMPL) || (RD(I2C_CSTAT) & CSTAT_XFER)) {
            rc = 0;                                 /* ended before the flush */
        } else if (st & ST_CTRL_ACTIVE) {
            ctrl_cmd(CTRL_ABORT);                   /* START was sent: end with a STOP */
            rc = 0;
        } else {
            g_ctrl_busy = false;                    /* no event will come */
        }
    }
    cpu_irq_restore(s);
    return rc;
}
```

The functions `ctrl_set_cfg()` and `ctrl_cmd()` implement the rule of section 3.1.3: every command issued through `CTRL` carries the current configuration, taken from the variable `g_ctrl_cfg`, instead of a value read back from `CTRL`. `intr_set_en()` does the same for `INTR_EN`: the example ISR (section 4.14.3) filters interrupts with `g_intr_en`, so if software writes `INTR_EN` directly and leaves this variable unchanged, the ISR ignores the interrupt that was just enabled. Outside the ISR, use `intr_mask()` and `intr_unmask()` to change part of the mask: the ISR also changes `g_intr_en`, so the read-modify-write must run with the CPU interrupts disabled.

`CTRL_ACTIVE = 0` is not enough to treat the controller as idle: a START command that waits for the bus shows only in `CTRL_WAIT`, and a command that has not been taken out yet shows only in `CMD_EMPTY`. `ctrl_is_idle()` looks at all three bits. `ctrl_drop_wait()` performs steps 2 and 3 of the sequence in section 2.8.5.

In the tables of this chapter, `WR(off, val)` means writing `val` to `I2C_BASE + off`.

<a id="s4-2"></a>

## 4.2 IP identification after reset

The first step of a driver is to verify the IP and read the hardware configuration.

| Step | Operation | Address | Value / check | Reason |
|---|---|---|---|---|
| 1 | Read `VERSION` | `0x0FC` | `[31:16]` = 3 | Correct IP and the register generation the driver was written for |
| 2 | Read `PARAM` | `0x0F8` | `[7:0]` = FIFO depth; bits 8–21 = features, of which bit 19 (`SYNC3`) = number of synchronizer stages | The driver uses `FIFO_DEPTH` to split transfers into batches, and `SYNC3` to compute the timing (section 4.3). `SAFETY_LVL` is in bits [18:17]: see section 4.29.1 |

```c
static unsigned g_fifo_depth;
static unsigned g_sync = 2u;                /* synchronizer stages: 2 or 3 */

int i2c_probe(void)
{
    uint32_t ver = RD(I2C_VERSION);
    if ((ver >> 16) != 3u)
        return -1;                          /* not this IP */
    uint32_t par = RD(I2C_PARAM);
    g_fifo_depth = par & 0xFFu;             /* 4, 8, 16 or 32 */
    g_sync       = (par & PARAM_SYNC3) ? 3u : 2u;
    return 0;
}
```

<a id="s4-3"></a>

## 4.3 Timing values

The I2C bus speed is determined by the four `TIM_*` registers (and `HS_TIM_*` for Hs-mode). This section describes how to compute their values from the `I2C_CLK` frequency and the required mode.

### 4.3.1 Procedure

Given the `I2C_CLK` period *T* and the required mode (minimum values from the table in section 2.17.1):

1. `SPKLEN_FS = ceil(50 ns / T)`, `SPKLEN_HS = ceil(10 ns / T)`; LAT = `SPKLEN` + number of synchronizer stages + 1, that is `SPKLEN + 3` when `PARAM.SYNC3 = 0` and `SPKLEN + 4` when it is 1.
2. `SCL_LOW = ceil(1.1 · tLOW_min / T) − LAT`. The 10 % margin covers a large t_r and the sampling uncertainty of one cycle (section 2.17.4). Without this margin, add at least 1.
3. `SCL_HIGH = ceil(SCL period / T) − SCL_LOW − 2·LAT`, but not less than `ceil(tHIGH_min / T) − LAT + 1`.
4. `THD_STA = ceil(tHD;STA / T)`, `TSU_STA = ceil(tSU;STA / T)`, `TSU_STO = ceil(tSU;STO / T)`, `TBUF = ceil(tBUF / T)`.
5. `THD_DAT = ceil(t_hold / T) − LAT`, with t_hold = 300 ns in Sm and Fm and 180 ns in Fm+ (reason in section 2.17.4). The minimum hold time is (LAT + `THD_DAT`)·T; the one cycle of sampling uncertainty is on top of it. Check that the maximum, (LAT + `THD_DAT` + 1)·T, does not exceed tVD;DAT(max) − t_f. In Hs-mode the maximum is 70 ns, or 150 ns at 400 pF.
6. `TSU_DAT = ceil((tSU;DAT + t_r(max)) / T)`.
7. Check that `SCL_LOW ≥ THD_DAT + 2`.
8. `BUSIDLE.IDLE_VAL`: longer than the longest tHIGH of any controller on the bus. 55 µs (the SMBus limit of 50 µs and a margin) suits every bus; a smaller value shortens the wait after `CTRL.EN` is set.
9. `TIMEOUT.TOUT_VAL`: for example 25 – 35 ms.

The SCL frequency measured on the bus is slightly lower than computed, because each period also includes the t_r + t_f of the line.

### 4.3.2 F/S timing function

The following function implements steps 1 – 7 for F/S-mode. It computes internally in picoseconds to avoid rounding errors.

```c
#define CEIL_DIV(a, b)  (((a) + (b) - 1u) / (b))

typedef struct {                 /* minimum mode parameters, in ns */
    uint32_t f_scl_khz;
    uint32_t tlow, thigh, thd_sta, tsu_sta, tsu_sto, tbuf;
    uint32_t tsu_dat, tr_max, tf_max, tvd_dat;
    uint32_t hold;               /* required SDA hold after SCL falls: 300 ns, Fm+: 180 ns */
} i2c_mode_t;

static const i2c_mode_t I2C_SM  = {  100, 4700, 4000, 4000, 4700, 4000, 4700, 250, 1000, 300, 3450, 300 };
static const i2c_mode_t I2C_FM  = {  400, 1300,  600,  600,  600,  600, 1300, 100,  300, 300,  900, 300 };
static const i2c_mode_t I2C_FMP = { 1000,  500,  260,  260,  260,  260,  500,  50,  120, 120,  450, 180 };

typedef struct { uint32_t tim_scl, tim_sta, tim_sto, tim_dat, spklen_fs; } i2c_fs_timing_t;

int i2c_calc_fs_timing(uint32_t f_i2c_hz, const i2c_mode_t *m, i2c_fs_timing_t *t)
{
    uint32_t T_ps   = (uint32_t)(1000000000000ull / f_i2c_hz);      /* I2C_CLK period, ps */
    uint32_t spk    = CEIL_DIV(50u * 1000u, T_ps);                    /* 50 ns filter */
    uint32_t lat    = spk + g_sync + 1u;                              /* g_sync: 4.2 */
    uint32_t period = CEIL_DIV((1000000u / m->f_scl_khz) * 1000u, T_ps);
    uint32_t low    = CEIL_DIV(m->tlow * 1100u, T_ps) - lat;          /* +10 % margin */
    uint32_t hmin   = CEIL_DIV(m->thigh * 1000u, T_ps) - lat + 1u;    /* +1: sampling uncertainty */
    uint32_t high   = (period > low + 2u * lat + hmin) ? period - low - 2u * lat : hmin;
    int32_t  thd    = (int32_t)CEIL_DIV(m->hold * 1000u, T_ps) - (int32_t)lat;   /* minimum hold = (lat + thd) * T */
    uint32_t tsu    = CEIL_DIV((m->tsu_dat + m->tr_max) * 1000u, T_ps);

    if (thd < 1) thd = 1;
    if ((lat + (uint32_t)thd + 1u) * T_ps > (m->tvd_dat - m->tf_max) * 1000u)
        return -1;                                     /* I2C_CLK too slow for this mode */
    if (low < (uint32_t)thd + 2u) low = (uint32_t)thd + 2u;

    t->tim_scl   = (high << 16) | low;
    t->tim_sta   = (CEIL_DIV(m->tsu_sta * 1000u, T_ps) << 16) | CEIL_DIV(m->thd_sta * 1000u, T_ps);
    t->tim_sto   = (CEIL_DIV(m->tbuf    * 1000u, T_ps) << 16) | CEIL_DIV(m->tsu_sto * 1000u, T_ps);
    t->tim_dat   = (tsu << 16) | (uint32_t)thd;
    t->spklen_fs = spk;
    return 0;
}
```

The function returns −1 when `I2C_CLK` is too slow to meet a valid data hold time in the selected mode (see the table in section 2.3.1).

### 4.3.3 Recommended values at `I2C_CLK` = 100 MHz

*T* = 10 ns; `SPKLEN_FS` = 5, so LAT = 8 in F/S-mode; `SPKLEN_HS` = 1, so LAT = 4 in Hs-mode. The values are for `SYNC_STAGES = 2`; with `PARAM.SYNC3 = 1`, reduce `SCL_LOW`, `SCL_HIGH` and `THD_DAT` by 1 to keep the same waveform. In the Hs row, `THD_DAT` cannot be reduced further and `I2C_CLK` must be at least 115 MHz (section 2.3.1). The values below have been checked against every requirement in section 2.17.1. `i2c_calc_fs_timing()` returns the smallest values that meet the requirements, so they differ from the table, which contains extra margin: in Sm and Fm it returns `THD_DAT` = 22 instead of 30. Both are valid. In Fm+ it returns 10, as in the table.

| Mode | SCL_LOW | SCL_HIGH | THD_STA | TSU_STA | TSU_STO | TBUF | THD_DAT | TSU_DAT | f_SCL (t_r + t_f ≈ 0) | Actual tLOW / tHIGH |
|---|---|---|---|---|---|---|---|---|---|---|
| Sm | 500 | 490 | 400 | 470 | 400 | 470 | 30 | 125 | 99.4 kHz | 5.08 / 4.98 µs |
| Fm | 135 | 100 | 60 | 60 | 60 | 130 | 30 | 40 | 398 kHz | 1.43 / 1.08 µs |
| Fm+ | 50 | 34 | 26 | 26 | 26 | 50 | 10 | 17 | 1.0 MHz | 0.58 / 0.42 µs |
| Hs | 17 | 5 | 16 | 16 | 16 | — | 1 | 9 | 3.33 MHz | 210 / 90 ns |

Ultra Fast-mode uses its own set of values with `SPKLEN_FS` = 1; the table is in section 2.36.4 and the sequence in section 4.30. Do not use `i2c_calc_fs_timing()` for UFm.

The corresponding register values are:

| Register | Sm | Fm | Fm+ | Hs register | Hs |
|---|---|---|---|---|---|
| `TIM_SCL` | `0x01EA_01F4` | `0x0064_0087` | `0x0022_0032` | `HS_TIM_SCL` | `0x0005_0011` |
| `TIM_STA` | `0x01D6_0190` | `0x003C_003C` | `0x001A_001A` | `HS_TIM_STA` | `0x0010_0010` |
| `TIM_STO` | `0x01D6_0190` | `0x0082_003C` | `0x0032_001A` | `HS_TIM_STO` | `0x0000_0010` |
| `TIM_DAT` | `0x007D_001E` | `0x0028_001E` | `0x0011_000A` | `HS_TIM_DAT` | `0x0009_0001` |
| `FILTER` | `0x0000_0105` | `0x0000_0105` | `0x0000_0105` | | |

### 4.3.4 Worked example: Fast-mode at `I2C_CLK` = 50 MHz

*T* = 20 ns, `SYNC_STAGES = 2`.

| Step | Computation | Result |
|---|---|---|
| `SPKLEN_FS` | ceil(50 / 20) | 3 → LAT = 6 |
| `SPKLEN_HS` | ceil(10 / 20) | 1 |
| `SCL_LOW` | ceil(1300 · 1.1 / 20) − 6 = 72 − 6 | 66 → tLOW = (66 + 6) · 20 = 1.44 µs |
| `SCL_HIGH` | period 2.5 µs = 125 cycles; 125 − 66 − 12 | 47 → tHIGH = (47 + 6) · 20 = 1.06 µs ≥ 0.6 µs |
| `THD_STA`, `TSU_STA`, `TSU_STO` | ceil(600 / 20) | 30 |
| `TBUF` | ceil(1300 / 20) | 65 |
| `THD_DAT` | ceil(300 / 20) − 6 | 9 → hold time (6 + 9) · 20 = 300 ns to 320 ns ≤ 0.9 − 0.3 µs |
| `TSU_DAT` | ceil((100 + 300) / 20) | 20 |
| Check | 66 ≥ 9 + 2 | Pass |

Result: `TIM_SCL = 0x002F_0042`, `TIM_STA = 0x001E_001E`, `TIM_STO = 0x0041_001E`, `TIM_DAT = 0x0014_0009`, `FILTER = 0x0000_0103`, `BUSIDLE = 0x0000_0ABE` (55 µs), `TIMEOUT = 0x801A_B3F0` (enabled, 35 ms).

<a id="s4-4"></a>

## 4.4 Initialization

Initialization takes the IP from its reset state to a state in which it is ready to transfer data. General principle: **configure everything while the IP is disabled (`CTRL.EN = 0`), and enable the IP last.**

<p align="center"><img src="figures/fig_flow_init.svg" alt="Figure 4-1 Initialization flow"></p>
<p align="center"><em>Figure 4-1 Initialization flow</em></p>

Example: Fast-mode at 400 kHz; the IP is both a controller and a target at address `0x3A`, and responds to the general call.

| Step | Operation | Address | Value | Reason |
|---|---|---|---|---|
| 0 | Read `VERSION` and `PARAM` | `0x0FC`, `0x0F8` | section 4.2 | Once per boot: `i2c_probe()` checks that this is the right IP and reads the FIFO depth |
| 1 | Make sure the IP is disabled | `0x000` | `0x0000_0000` | The timing registers are writable only while `EN = 0` |
| 2 | `TIM_SCL` | `0x040` | `0x0064_0087` | `SCL_HIGH` = 100, `SCL_LOW` = 135 |
| 3 | `TIM_STA` | `0x044` | `0x003C_003C` | `TSU_STA` = 60, `THD_STA` = 60 |
| 4 | `TIM_STO` | `0x048` | `0x0082_003C` | `TBUF` = 130, `TSU_STO` = 60 |
| 5 | `TIM_DAT` | `0x04C` | `0x0028_001E` | `TSU_DAT` = 40, `THD_DAT` = 30 |
| 6 | `FILTER` | `0x060` | `0x0000_0105` | `SPKLEN_HS` = 1, `SPKLEN_FS` = 5 |
| 7 | `BUSIDLE` | `0x068` | `0x0000_157C` | 55 µs |
| 8 | `TIMEOUT` | `0x064` | `0x8035_67E0` | Enabled, 35 ms. Recommended so that the IP never hangs indefinitely |
| 9 | `TADDR` | `0x02C` | `0x0000_00BA` | `ADDR0` = `0x3A`, `ADDR0_EN` = 1 |
| 10 | `TCFG` | `0x030` | `0x0000_0081` | `GC_EN` = 1; `TTX_ACLR` = 1: hardware drops surplus data in TTX (section 2.9.5) |
| 10a | `RECOV` | `0x09C` | `0x36EF_0058` | `CMD_LOCK` = 1: old commands do not run after an abort (section 2.8.11). `SDA_TOUT_EN` = 1: report a stuck SDA. `BFT` = 2: give up after waiting 4 × `TOUT_VAL` = 140 ms for a free bus (section 2.8.5). `RSTLOW` keeps its reset value |
| 11 | `FIFO_CTRL` | `0x014` | `0x0700_0700` | `TRX_THR` = 7, `TTX_THR` = 0, `CRX_THR` = 7, `CMD_THR` = 0 |
| 12 | Clear stale events | `0x008` | `0xFFFF_FCFC` | W1C of all event bits, so that the first interrupt reflects a real event |
| 13 | `INTR_EN` | `0x00C` | see 4.14.1 | Enable the required interrupts |
| 14 | Enable the IP | `0x000` | `0x0000_0007` | `EN` = `CTRL_EN` = `TGT_EN` = 1 |
| 15 | (Optional) wait for a free bus | `0x004` | wait for `BUS_BUSY` = 0, with a timeout | At most about `IDLE_VAL` cycles if the bus is free; a stuck bus never becomes free, so the wait needs a timeout. Not required: the controller waits for a free bus before it sends a START |

```c
#define INIT_INTR_EN (I2C_INTR_CMPL | I2C_INTR_NACK | I2C_INTR_ARB_LOST | I2C_INTR_CMD_ERR | \
                      I2C_INTR_SCL_TOUT | I2C_INTR_SDA_TOUT | I2C_INTR_BUS_ERR | \
                      I2C_INTR_TRX_THR | I2C_INTR_TX_REQ | I2C_INTR_TADDR | I2C_INTR_TSTOP | \
                      I2C_INTR_TTX_DONE | I2C_INTR_GC_SWRST)

void i2c_init(void)                           /* step 0: call i2c_probe() first (4.2) */
{
    ctrl_set_cfg(0);                          /* EN = 0: unlock timing registers */
    WR(I2C_TIM_SCL, 0x00640087u);             /* Fm, I2C_CLK 100 MHz (4.3.3)     */
    WR(I2C_TIM_STA, 0x003C003Cu);
    WR(I2C_TIM_STO, 0x0082003Cu);
    WR(I2C_TIM_DAT, 0x0028001Eu);
    WR(I2C_FILTER,  0x00000105u);
    WR(I2C_BUSIDLE, 5500u);                   /* 55 us */
    WR(I2C_TIMEOUT, (1u << 31) | 3500000u);   /* enabled, 35 ms */
    WR(I2C_TADDR,   (1u << 7) | 0x3Au);       /* ADDR0 = 0x3A */
    WR(I2C_TCFG,    TCFG_TTX_ACLR | TCFG_GC_EN);
    WR(I2C_RECOV,   (0x36EFu << 16) | RECOV_BFT(2) | RECOV_SDA_TOUT_EN | RECOV_CMD_LOCK);
    WR(I2C_FIFO_CTRL, (7u << 24) | (0u << 16) | (7u << 8) | 0u);
    WR(I2C_INTR_STAT, I2C_INTR_EVENT_MASK);   /* clear stale events */
    intr_set_en(INIT_INTR_EN);                /* for the example ISR of 4.14.3 */
    ctrl_set_cfg(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);
}
```

`CMD_LOCK` and `TTX_ACLR` are 0 after reset. A driver should set both; the examples in this chapter assume so. The controller interrupts enabled here are for the ISR of section 4.14.3; the polling functions of this chapter disable them while they run (section 4.8). An IP with safety mechanisms needs the additional steps of section 4.29.1.

**Changing the timing configuration at run time** (for example from Sm to Fm): stop writing commands, wait until the controller is completely idle (`CTRL_ACTIVE = 0`, `CTRL_WAIT = 0`, `CMD_EMPTY = 1`) and the target is idle (`TGT_ACTIVE = 0`), write `CTRL = 0`, write the timing registers, then re-enable `CTRL`. After re-enabling, the IP treats the bus as busy until it detects a free bus.

<a id="s4-5"></a>

## 4.5 Controller write

Example: write three bytes `0x10, 0xAA, 0xBB` to target `0x50`. On the bus: `S 0xA0 A 0x10 A 0xAA A 0xBB A P`. In many devices (EEPROMs, for example), the first byte is a memory index and the following bytes are data.

| Step | Operation | Address | Value | Reason |
|---|---|---|---|---|
| 1 | Clear stale controller events | `0x008` | `0x000C_003C` | `CMPL`, `NACK`, `ARB_LOST`, `CMD_ERR`, `SCL_TOUT` and `BUS_ERR` of the previous transfer must not corrupt the result of this one |
| 2 | Clear `CSTAT` | `0x038` | `0x0000_3FFF` | As above. All 14 bits; if the upper bits are left out, an old `CSTAT` bit makes this transfer look failed |
| 3 | Enable interrupts (if used) | `0x00C` | `0x000C_003C` | Signal completion or error. Without `SCL_TOUT` and `BUS_ERR`, software would wait forever after an abort that has no `CMPL` |
| 4 | START + write address | `0x01C` | `0x0000_01A0` | `0x100 + (0x50 << 1)` |
| 5 | Data byte | `0x01C` | `0x0000_0010` | |
| 6 | Data byte | `0x01C` | `0x0000_00AA` | |
| 7 | Last byte + STOP | `0x01C` | `0x0000_02BB` | `0x200 + 0xBB` |
| 8 | Wait for `CMPL`, or for `CSTAT` ≠ 0 | `0x008`, `0x038` | interrupt; or poll while the controller interrupts are disabled (section 4.8) | `CMPL`: the controller has sent the STOP, or has given up waiting for the bus. `ARB_LOST`, `SCL_TOUT` and `BUS_ERR` end the transfer without `CMPL` |
| 9 | Read `CSTAT` | `0x038` | `0` = success | Non-zero: error handling (section 4.15), then write `CTRL.CMD_FLUSH` before the next transfer |
| 10 | Clear `CMPL` | `0x008` | `0x0000_0004` | Ready for the next transfer |

If no device responds at address `0x50`, the byte `0xA0` is NACKed. The IP sets `CSTAT.NACK_ADDR` and the `NACK` event, flushes the remaining commands from the CMD FIFO, sends a STOP and then sets `CMPL`. Software waits for `CMPL` as usual and then reads `CSTAT` to identify the error. The driver therefore has the same completion point (`CMPL`) for success and for NACK errors. The other end points are listed in the last column of the table in section 2.8.11.

Software can write commands to `CMD` before the bus is free: the controller waits by itself. If the number of commands exceeds `FIFO_DEPTH`, see sections 4.8 and 4.9.

<a id="s4-6"></a>

## 4.6 Controller read

Example: read four bytes from target `0x50`. On the bus: `S 0xA1 A D0 A D1 A D2 A D3 Ā P`.

| Step | Operation | Address | Value | Reason |
|---|---|---|---|---|
| 1 | Prepare as in steps 1–3 of section 4.5 | `0x008`, `0x038`, `0x00C` | | |
| 2 | START + read address | `0x01C` | `0x0000_01A1` | `0x101 + (0x50 << 1)` |
| 3–5 | Read with ACK (three times) | `0x01C` | `0x0000_0400` | ACK = "send more" |
| 6 | Read, NACK, STOP | `0x01C` | `0x0000_0E00` | The last byte must be NACKed so that the target stops sending |
| 7 | Wait for `CMPL` | | | |
| 8 | Read `CSTAT` | `0x038` | 0 = success | |
| 9 | Read `CRXDATA` four times | `0x020` | D0 … D3 | D3 has `LAST = 1` |

If CRX becomes full during the read (a transfer longer than `FIFO_DEPTH`), the controller holds SCL until software reads from it. No byte is lost, but software must read CRX **while** the transfer is in progress rather than waiting for `CMPL` (see section 4.8).

<a id="s4-7"></a>

## 4.7 Write-then-read (reading a device register)

This is the most common operation with sensors and EEPROMs: write the index of the register to read, then read its value. Example: read two bytes from register `0x10` of target `0x50`: `S 0xA0 A 0x10 A Sr 0xA1 A D0 A D1 Ā P` (Figure 2-5).

```c
WR(I2C_CMD, CMD_ADDR_W(0x50));               /* 0x1A0: S + 0x50 W            */
WR(I2C_CMD, 0x10);                           /* register index               */
WR(I2C_CMD, CMD_ADDR_R(0x50));               /* 0x1A1: Sr + 0x50 R           */
WR(I2C_CMD, CMD_READ);                       /* 0x400: read, ACK             */
WR(I2C_CMD, CMD_READ | CMD_NACK | CMD_STOP); /* 0xE00: read, NACK, STOP      */
/* wait for CMPL, check CSTAT, read CRXDATA twice */
```

The second `START` command executes while the controller owns the bus and therefore automatically becomes a Repeated START. There is no STOP between the write and read parts, so no other controller can intervene between them.

<a id="s4-8"></a>

## 4.8 Complete polling driver

The function below performs every controller transfer type (write, read, write-then-read) of any length, using polling only. It queues commands into the CMD FIFO and drains data from CRX **concurrently**, so it is not limited by `FIFO_DEPTH`. Figure 4-2 summarizes the flow.

<p align="center"><img src="figures/fig_flow_xfer.svg" alt="Figure 4-2 Polling transfer flow"></p>
<p align="center"><em>Figure 4-2 Polling transfer flow</em></p>

```c
/* Build command k of the transfer: [S+addrW, data...][S/Sr+addrR, READ...] */
static uint32_t make_cmd(unsigned k, uint8_t addr, const uint8_t *wr, unsigned nwr, unsigned nrd)
{
    if (nwr) {
        if (k == 0)    return CMD_ADDR_W(addr);
        if (k <= nwr)  return wr[k - 1] | ((k == nwr && nrd == 0) ? CMD_STOP : 0u);
        k -= nwr + 1u;
    }
    if (k == 0)        return CMD_ADDR_R(addr);
    return CMD_READ | ((k == nrd) ? (CMD_NACK | CMD_STOP) : 0u);
}

/* Events that belong only to the transfer: the polling function reads and clears them */
#define XFER_EVT  (I2C_INTR_CMPL | I2C_INTR_NACK | I2C_INTR_ARB_LOST | I2C_INTR_CMD_ERR | \
                   I2C_INTR_CMD_STALL)

/* Every source that makes the ISR of 4.14.3 read or clear CMPL, CSTAT or CRX. They must be disabled while
 * polling; otherwise the ISR clears CMPL and CSTAT first, and the polling function waits forever */
#define POLL_MASK (XFER_EVT | I2C_INTR_SCL_TOUT | I2C_INTR_BUS_ERR | I2C_INTR_PEC_ERR | \
                   I2C_INTR_TEXT_TOUT | I2C_INTR_CEXT_TOUT | I2C_INTR_CMD_THR | I2C_INTR_CRX_THR)

/* Take the controller for a polling function. false: it has another owner and must not be touched */
static bool poll_begin(uint32_t *ien)
{
    uint32_t s = cpu_irq_save();
    bool ok = !g_ctrl_busy;
    if (ok) {
        g_ctrl_busy = true;
        *ien = intr_mask(POLL_MASK);
    }
    cpu_irq_restore(s);
    return ok;
}

/* Give the controller back. Call it after XFER_EVT and CSTAT have been cleared */
static void poll_end(uint32_t ien)
{
    uint32_t s = cpu_irq_save();
    g_ctrl_busy = false;
    intr_unmask(ien);
    cpu_irq_restore(s);
}

/* State of the transfer in progress: 0 = running, 1 = CMPL, 2 = aborted without CMPL.
 * SCL_TOUT and BUS_ERR in INTR_STAT are not used here: the bus monitor also sets them for
 * transactions of other controllers while this transfer is still waiting for the bus.
 * CSTAT, except BC_FAIL, is set only when this transfer is affected. */
static int xfer_poll(void)
{
    if (RD(I2C_INTR_STAT) & I2C_INTR_CMPL) return 1;
    if ((RD(I2C_CSTAT) & CSTAT_XFER) == 0) return 0;
    if (RD(I2C_STATUS) & ST_CTRL_ACTIVE)   return 0;       /* the STOP is still being sent; CMPL follows */
    return (RD(I2C_INTR_STAT) & I2C_INTR_CMPL) ? 1 : 2;    /* CMPL may have come in between */
}

/* Returns 0 on success; otherwise the CSTAT value (positive) or -1. */
int i2c_xfer(uint8_t addr, const uint8_t *wr, unsigned nwr, uint8_t *rd, unsigned nrd)
{
    unsigned ncmd = (nwr ? nwr + 1u : 0u) + (nrd ? nrd + 1u : 0u);
    unsigned k = 0, got = 0;
    uint32_t cs, ien;
    int st;

    if (ncmd == 0 || !poll_begin(&ien)) return -1;         /* also -1 when the controller has another owner */
    ctrl_cmd(CTRL_CMD_FLUSH | CTRL_CRX_FLUSH);             /* unlock CMD, drop stale bytes (controller idle) */
    WR(I2C_INTR_STAT, XFER_EVT);
    WR(I2C_CSTAT, CSTAT_ALL);

    while ((st = xfer_poll()) == 0) {                      /* BFT and TOUT_EN bound this loop (4.4) */
        /* queue commands while there is room and the transfer is not aborted */
        if (k < ncmd && (RD(I2C_CSTAT) & CSTAT_XFER) == 0 && !(RD(I2C_STATUS) & ST_CMD_FULL))
            WR(I2C_CMD, make_cmd(k++, addr, wr, nwr, nrd));
        /* drain CRX so that the controller does not wait */
        while (got < nrd && !(RD(I2C_STATUS) & ST_CRX_EMPTY))
            rd[got++] = (uint8_t)RD(I2C_CRXDATA);
    }
    while (got < nrd && !(RD(I2C_STATUS) & ST_CRX_EMPTY))  /* last bytes */
        rd[got++] = (uint8_t)RD(I2C_CRXDATA);

    cs = RD(I2C_CSTAT) & CSTAT_XFER;
    WR(I2C_CSTAT, cs);
    WR(I2C_INTR_STAT, XFER_EVT);
    if (cs)
        ctrl_cmd(CTRL_CMD_FLUSH);                          /* unlock CMD, drop commands written late */
    poll_end(ien);                                         /* the ISR handles controller events again */
    if (cs) return (int)cs;                                /* NACK_ADDR, ARB_LOST, BUS_TOUT, ... */
    return (st == 1 && k == ncmd && got == nrd) ? 0 : -1;
}
```

Usage:

```c
uint8_t reg = 0x10, buf[2];
i2c_xfer(0x50, &reg, 1, buf, 2);       /* write index 0x10, then read 2 bytes */
uint8_t data[3] = { 0x10, 0xAA, 0xBB };
i2c_xfer(0x50, data, 3, NULL, 0);      /* write 3 bytes */
```

Notes:

- **A polling function and the ISR must not handle the same transfer.** The ISR of section 4.14.3 clears `CMPL` and `CSTAT` as soon as it is entered. If it runs while `i2c_xfer()` is waiting, `xfer_poll()` never sees the result. `poll_begin()` therefore disables all controller interrupts; the target interrupts stay enabled, so the IP still answers when it is addressed. `poll_end()` enables exactly the interrupts that were disabled.
- **Do not mix the two driver styles.** At any time the controller belongs either to the interrupt API (section 4.9) or to one polling function; `g_ctrl_busy` enforces this rule. Never call a polling function from the ISR.
- `SCL_TOUT`, `BUS_ERR`, `PEC_ERR`, `TEXT_TOUT` and `CEXT_TOUT` are shared with the target role, so the function does not clear them in `INTR_STAT`. The ISR handles them right after `poll_end()`; `CSTAT` is 0 by then, so no transfer is reported as failed by mistake.
- The loop ends on `CMPL` (success, or an abort with a STOP, or `BUS_TOUT`), or when `CSTAT` is not 0 and the controller has left the bus (`ARB_LOST`, `SCL_TOUT`, `BUS_ERR`).
- **Never treat `SCL_TOUT` or `BUS_ERR` alone as the end of the transfer.** While the controller waits for the bus, another controller can cause these events. The commands are then still in the CMD FIFO and nothing has been sent; `CSTAT` = 0 shows this.
- Once a bit of `CSTAT` is set, the function stops queuing commands. A software check alone is not sufficient: the transfer can be aborted between the read of `CSTAT` and the write to `CMD`. `RECOV.CMD_LOCK = 1` (section 4.4) closes this gap: hardware discards a command written after the abort.
- `CMD_FLUSH` at the start of the function unlocks the CMD FIFO if the previous transfer was aborted. Write `CMD_FLUSH` only after the controller has left the bus; `xfer_poll()` reports the end only at that point.
- All 14 bits of `CSTAT` are cleared. Otherwise a PEC error or timeout of the previous transfer would be attributed to this one.
- If the transfer is aborted, the contents of `rd` are not valid.
- `TIMEOUT.TOUT_EN = 1` ends the loop when SCL is stuck, and `RECOV.BFT` ≠ 0 ends it when the bus never becomes free (`CSTAT.BUS_TOUT`). If either is not used, add a software time limit: write `CTRL.ABORT`, wait for `CTRL.ABORT = 0`, and return an error. Both limits count `I2C_CLK` cycles; if this clock can stop, also test `CLKMON.LOST` and `STALL` in the loop (section 4.28). Every exit path that you add must call `poll_end()`.

<a id="s4-9"></a>

## 4.9 Long transfers with FIFO threshold interrupts

For long transfers, polling as in section 4.8 occupies the CPU for the whole transfer. A more efficient method uses the threshold interrupts, so that the CPU is invoked only when a FIFO needs service.

**Long write (N bytes > `FIFO_DEPTH`)**

1. Set `FIFO_CTRL.CMD_THR` = 4 (signal when CMD holds ≤ 4 commands).
2. Write the `START` command and the first bytes until `STATUS.CMD_FULL = 1`.
3. Enable `INTR_EN.CMD_THR` (together with `CMPL`, `NACK`, `ARB_LOST`, `CMD_ERR`, `SCL_TOUT`, `BUS_ERR`).
4. In the ISR, on `CMD_THR`: write further commands until `CMD_FULL` or until the data runs out. After the last command (with `STOP`) has been written, clear `INTR_EN.CMD_THR`. `CMD_THR` is a level bit; if it stays enabled, it interrupts continuously once the FIFO drains and nothing remains to be queued. **Also disable it at once on an error event** and drop the commands not yet queued: the CMD FIFO has just been flushed, so `CMD_THR` is 1.
5. Finish on `CMPL`.

**Long read**

1. Set `FIFO_CTRL.CRX_THR` = 7 (signal when CRX holds > 7 bytes) and enable `INTR_EN.CRX_THR`.
2. Queue the `START` + `READ` commands as for a long write (using `CMD_THR` if the number of commands exceeds `FIFO_DEPTH`).
3. In the ISR, on `CRX_THR`: read `CRXDATA` until `CRX_EMPTY`.
4. On `CMPL`: read the remaining bytes.

```c
/* State of the transfer in progress (shared by the API and the ISR) */
static const uint8_t *tx_p;  static unsigned tx_left;   /* bytes still to send    */
static uint8_t       *rx_p;  static unsigned rx_left;   /* bytes still to receive */
static unsigned       rd_cmd_left;                      /* READ commands to queue */

/* Queue commands until CMD is full; returns true if commands remain */
static bool ctrl_refill_cmd(void)
{
    while (!(RD(I2C_STATUS) & ST_CMD_FULL)) {
        if (tx_left) {
            uint32_t c = *tx_p++;
            if (--tx_left == 0 && rd_cmd_left == 0) c |= CMD_STOP;
            WR(I2C_CMD, c);
        } else if (rd_cmd_left) {
            WR(I2C_CMD, (--rd_cmd_left == 0) ? (CMD_READ | CMD_NACK | CMD_STOP) : CMD_READ);
        } else {
            return false;
        }
    }
    return tx_left || rd_cmd_left;
}

/* The transfer was aborted: drop the commands not yet queued, disable the CMD_THR interrupt */
static void ctrl_stop_refill(void)
{
    tx_left = 0;
    rd_cmd_left = 0;
    intr_set_en(g_intr_en & ~I2C_INTR_CMD_THR);
}

static void ctrl_drain_crx(void)
{
    while (rx_left && !(RD(I2C_STATUS) & ST_CRX_EMPTY)) {
        *rx_p++ = (uint8_t)RD(I2C_CRXDATA);
        rx_left--;
    }
}
```

Before each transfer, the API takes the controller: with the CPU interrupts disabled, it checks that `g_ctrl_busy` is `false` and sets it to `true`; if it is already `true`, the API refuses the transfer. The API then clears `CSTAT`, sets the error variables of the ISR (`g_ctrl_err`, `g_tout_n`, section 4.14.3) to 0, writes the first `START` command directly and calls `ctrl_refill_cmd()`. Without the clear, a `CSTAT.BC_FAIL` left by an earlier bus clear would be taken as an error of the new transfer. For a write-then-read transfer, the `CMD_ADDR_R` command is inserted between the write and read parts, with the same logic as `make_cmd()` in section 4.8. The complete ISR is in section 4.14.3.

If the ISR is late and the CMD FIFO drains in the middle of a transfer, the controller holds SCL low and sets `CMD_STALL`. This is safe; the transfer is only slightly slower.

<a id="s4-10"></a>

## 4.10 Hs-mode transfers

| Step | Operation | Address | Value | Reason |
|---|---|---|---|---|
| 1 | With `EN = 0`: write `HS_TIM_SCL`, `HS_TIM_STA`, `HS_TIM_STO`, `HS_TIM_DAT`, `FILTER.SPKLEN_HS` | `0x050` – `0x060` | see 4.3.3 | Timing set used after the switch to Hs |
| 2 | Controller code `0000_1011` | `0x034` | `0x0000_0003` | `MCODE` = 3; each Hs controller on the bus has its own code |
| 3 | Enable the IP with `HS_EN` | `0x000` | `0x0000_000B` | `EN`, `CTRL_EN`, `HS_EN` (add `0x4` if the target role is needed) |
| 4 | Write commands as in sections 4.5 – 4.7 | `0x01C` | | The IP inserts the controller code and the Sr |

On the bus: `S 0x0B Ā` (F/S) → `Sr ADDR …` (Hs) → `P` (back to F/S). `STATUS.HS_ACTIVE = 1` and `hs_mode_o = 1` from the NACK of the controller code until the STOP. To return to F/S for subsequent transfers, write `CTRL` with `HS_EN = 0` while the controller is idle.

Each Hs transaction costs one extra controller-code byte at F/S speed. To keep the bus in Hs-mode across several consecutive transfers, chain them in a single transaction with Repeated STARTs (no STOP in between): the controller code is then sent only once.

<a id="s4-11"></a>

## 4.11 START byte, general call and Device ID

### 4.11.1 START byte

Use the START byte when the bus has devices that sample slowly (section 2.8.10). A single bit enables it; the IP then inserts the START byte before every transaction:

```c
ctrl_set_cfg(g_ctrl_cfg | CTRL_STARTBYTE_EN);   /* while the controller is idle */
WR(I2C_CMD, CMD_ADDR_W(0x50));                  /* IP inserts S 0x01 Ā Sr before the address */
/* ... other commands as usual ... */
```

### 4.11.2 General call reset

`S 0x00 A 0x06 A P` requests every supporting device to reset and reload its address:

```c
WR(I2C_CMD, CMD_START | CMD_NAKOK | 0x00);       /* 0x1100: S + 0x00; no abort if nobody ACKs */
WR(I2C_CMD, CMD_STOP  | CMD_NAKOK | 0x06);       /* 0x1206: 0x06 + STOP                       */
/* wait for CMPL */
```

`NAKOK` is required because possibly no device responds to the general call. The transfer then runs to completion instead of being aborted at the first byte.

The target side of IPs of the same type (with `GC_EN = 1`) receives the entries `{01, 0x00}`, `{00, 0x06}` and `{10, 0x00}` and the `GC_SWRST` event.

### 4.11.3 Reading the Device ID of target `0x50`

On the bus: `S 0xF8 A 0xA0 A Sr 0xF9 A ID2 A ID1 A ID0 Ā P` (Figure 2-19).

```c
WR(I2C_CMD, CMD_START | 0xF8);                   /* 0x1F8: S + Device ID (W)              */
WR(I2C_CMD, 0x50u << 1);                         /* 0x0A0: address of the target queried  */
WR(I2C_CMD, CMD_START | 0xF9);                   /* 0x1F9: Sr + Device ID (R)             */
WR(I2C_CMD, CMD_READ);                           /* byte 1                                */
WR(I2C_CMD, CMD_READ);                           /* byte 2                                */
WR(I2C_CMD, CMD_READ | CMD_NACK | CMD_STOP);     /* byte 3, NACK, STOP                    */
/* wait for CMPL; CSTAT.NACK_ADDR or NACK_DATA = 1 → no target 0x50 with Device ID support */
uint32_t b1 = RD(I2C_CRXDATA) & 0xFF, b2 = RD(I2C_CRXDATA) & 0xFF, b3 = RD(I2C_CRXDATA) & 0xFF;
uint32_t devid = (b1 << 16) | (b2 << 8) | b3;
/* manufacturer = devid >> 12; part = (devid >> 3) & 0x1FF; rev = devid & 7 */
```

For the IP to **respond** to Device ID queries as a target: write the 24-bit value to `DEVID`, set `TCFG.DEVID_EN = 1`, and enable at least one of the four address slots (section 2.25.1). Every enabled slot answers Device ID queries.

<a id="s4-12"></a>

## 4.12 Target receive

When an external controller writes to the IP, everything received is stored in the TRX FIFO in bus order. Software only needs to read TRX and separate the transactions ("frames") by `TAG`.

Configuration (after section 4.4): enable `INTR_EN` for `TRX_THR`, `TADDR`, `TSTOP`, `SCL_TOUT` and `GC_SWRST`. On each interrupt, software drains TRX:

```c
static uint8_t  rx_frame[64];
static unsigned rx_idx;
static uint8_t  rx_addr, rx_rw;
static bool     rx_gc, rx_own;               /* inside a general call; the IP was called by its own address */

void tgt_drain_trx(void)
{
    while (!(RD(I2C_STATUS) & ST_TRX_EMPTY)) {
        uint32_t e   = RD(I2C_TRXDATA);
        uint32_t tag = (e >> 8) & 3u;
        uint8_t  d   = (uint8_t)e;
        switch (tag) {
        case TAG_START:                      /* new frame                          */
        case TAG_RSTART:                     /* direction/address change in frame  */
            if (tag == TAG_START) { rx_idx = 0;  rx_own = false; }
            rx_gc = (d == 0x00);             /* general call: address 0x00         */
            if (!rx_gc) { rx_addr = d >> 1;  rx_rw = d & 1u;  rx_own = true; }
            break;
        case TAG_DATA:                       /* bytes of a general call: drop, see below */
            if (!rx_gc && rx_idx < sizeof rx_frame) rx_frame[rx_idx++] = d;
            break;
        case TAG_STOP:                       /* end of transaction                 */
            if (d == 0 && rx_own)            /* with a STOP: complete frame        */
                app_process_frame(rx_addr, rx_frame, rx_idx);
            /* d = 0x01: SCL timeout; d = 0x02: bus free without a STOP;
             * bit 7 (TRX_END_LOST): the frame lost a byte, TRX was full. Discard  */
            rx_idx = 0;  rx_own = false;
            break;
        }
    }
}
```

- **A general call is not a write to this device.** With `TCFG.GC_EN = 1`, the bytes of a general call enter TRX like all other bytes; only the address entry differs: `DATA = 0x00`. The reset command `0x06` already has its own event, `GC_SWRST` (section 2.9). If the application defines other general call commands, handle them in the `rx_gc` branch, separate from normal data.
- If software reads slowly, the target stretches SCL after the ACK bit when TRX is almost full (`NOSTRETCH = 0`), so no data is lost.
- To refuse further data (for example, when the application buffer is full), set `TCFG.TNACK = 1`; every subsequent data byte is NACKed. Clear the bit when ready.
- A threshold of `TRX_THR` = 7 interrupts when TRX holds 8 or more entries. Because the `TSTOP` event also interrupts, short frames are processed as soon as they end.
- When the target releases the bus because of `SCL_TOUT`, there is no `TSTOP`. The incomplete frame is closed by the entry `{10, 0x01}` (`0x81` if a byte was lost), so TRX must also be read on `SCL_TOUT`; otherwise the first part of this frame would be joined to the next frame (section 2.9.9).

<a id="s4-13"></a>

## 4.13 Target transmit

Typical case: the IP emulates a register set `regfile[]`, and an external controller reads the IP "registers" with a write-then-read sequence (`S W reg Sr R …`). The sequence of events is:

1. The external controller sends `S 0x74 A reg A`: TRX receives `{01, 0x74}`, `{00, reg}`.
2. The controller sends `Sr 0x75 A`: TRX receives `{11, 0x75}`. TTX is empty, so the target **stretches** SCL and sets `TX_REQ` (Figure 2-17).
3. ISR (`TX_REQ`): read TRX to obtain the register index, then write the data to `TTXDATA`. As soon as TTX holds data, the target loads the byte, waits `TSU_DAT` and releases SCL.
4. If the controller reads more bytes than were loaded, `TX_REQ` occurs again; the ISR loads more (or uses the `TTX_THR` interrupt).
5. The controller NACKs the last byte: `TTX_DONE`. Hardware has already flushed the bytes that were loaded but not sent (`TTX_ACLR = 1`). The ISR advances the pointer by `TXFER.BYTES`, the number of bytes that the controller actually read.
6. STOP: entry `{10, 0x00}` and `TSTOP`.

```c
static uint8_t  regfile[256];
static uint8_t  reg_ptr;            /* current register pointer */
static bool     ptr_pending;        /* next data byte is a register index */
static bool     in_gc;              /* inside a general call */
static unsigned tx_loaded;          /* bytes loaded into TTX during this read */

static void tgt_handle_trx(void)    /* replaces tgt_drain_trx() of 4.12 */
{
    while (!(RD(I2C_STATUS) & ST_TRX_EMPTY)) {
        uint32_t e = RD(I2C_TRXDATA), tag = (e >> 8) & 3u;
        uint8_t  d = (uint8_t)e;
        if (tag == TAG_START || tag == TAG_RSTART) {
            in_gc       = (d == 0x00);              /* address 0x00: general call */
            ptr_pending = !in_gc && (d & 1u) == 0;  /* write to the IP: first byte is the index */
            if (d & 1u) tx_loaded = 0;              /* new read: load again from reg_ptr */
        }
        else if (tag == TAG_DATA && !in_gc) {       /* bytes of a general call do not enter regfile */
            if (ptr_pending) { reg_ptr = d; ptr_pending = false; }
            else             regfile[reg_ptr++] = d; /* register write, auto-increment */
        }
    }
}

static void tgt_fill_ttx(void)
{
    while (!(RD(I2C_STATUS) & ST_TTX_FULL)) {
        WR(I2C_TTXDATA, regfile[(uint8_t)(reg_ptr + tx_loaded)]);
        tx_loaded++;
    }
}

/* Called on TTX_DONE, before TX_REQ is handled. Needs TCFG.TTX_ACLR = 1. */
static void tgt_read_done(void)
{
    reg_ptr  += (uint8_t)(RD(I2C_TXFER) & 0xFFFFu);       /* bytes the controller actually read */
    tx_loaded = 0;
}
```

Rules:

- **Drop the data of a frame with address `0x00`.** The initialization in section 4.4 sets `GC_EN`. Without a check of the address, the reset sequence `S 0x00 0x06 P` changes the register pointer to 6, and a longer general call overwrites `regfile`. The reaction to the reset command belongs to the `GC_SWRST` event (section 4.14.4).
- **Keep TTX empty outside read transactions**, so that data is always loaded *after* software knows the address and the register index.
- **Always read TRX before filling TTX** within the same interrupt handling pass.
- **Handle `TTX_DONE` before `TX_REQ`.** When both are set in one read of `INTR_STAT`, `TTX_DONE` belongs to the previous read and `TX_REQ` to the new one. In the reverse order, the data loaded comes from the wrong register address.
- **Use `TTX_ACLR = 1`.** If software flushes TTX itself, there is a race: the controller can read again right after its NACK, before `TTX_FLUSH` arrives, and receive surplus bytes of the previous read. Hardware flushes at the NACK bit itself, so there is no gap.
- `TX_REQ` is set only once each time the target starts stretching. If software clears `TX_REQ` without filling TTX, the target keeps holding SCL until data arrives or the SCL timeout expires.
- Preloading several bytes makes the transfer faster (the target does not stretch at every byte), hardware flushes the surplus, and `TXFER` tells how far the pointer must advance.

<a id="s4-14"></a>

## 4.14 Interrupt handling

### 4.14.1 Selecting interrupt sources

| Application | `INTR_EN` |
|---|---|
| Controller, transfers that fit in the FIFO | `CMPL`, `NACK`, `ARB_LOST`, `CMD_ERR`, `SCL_TOUT`, `BUS_ERR` → `0x000C_003C` |
| Controller, long transfers | Add `CMD_THR` (only while commands remain to be queued) and `CRX_THR` |
| SMBus | Add `TACK_REQ`, `PEC_ERR`, `QUICK`, `TEXT_TOUT`, `CEXT_TOUT`, `SDA_TOUT`, and `ARP`, `ARA_DONE` when used |
| SMBALERT# pin, controller role | Not in `INTR_EN`: set `SMB_APIN.IE` = 1, and call `smb_alert_isr()` in the ISR (section 4.23) |
| Loss of `I2C_CLK` | Add `CLK_LOST` |
| Target | `TRX_THR`, `TX_REQ`, `TADDR`, `TSTOP`, `TTX_DONE`, `GC_SWRST`, `TRX_OVF`, `TTX_UNF`, `SCL_TOUT`, `BUS_ERR` → `0x000F_7D00` |
| DMA | Add `DMA_DONE` |
| Software error detection | Add `FIFO_ERR` |

### 4.14.2 Interrupt handling sequence

<p align="center"><img src="figures/fig_flow_isr.svg" alt="Figure 4-3 ISR flow"></p>
<p align="center"><em>Figure 4-3 ISR flow</em></p>

| Step | Operation | Address | Notes |
|---|---|---|---|
| 1 | Read `INTR_STAT` | `0x008` | Obtain all raw flags |
| 2 | Compute `pend = INTR_STAT & INTR_EN` | (`0x00C`) | Handle only enabled sources; `INTR_EN` can be shadowed in RAM |
| 3 | Write `INTR_STAT = pend & 0xFFFF_FCFC` | `0x008` | **Clear immediately** the event bits just read. Level bits are excluded from the written value |
| 4 | For controller events: read `CSTAT`, then write the same value back | `0x038` | Record the error cause of the current transfer |
| 5 | Handle each event bit in `pend` (section 4.14.4) | | An event of the same kind arriving during handling sets the bit again and is not lost |
| 6 | Handle level bits: service the FIFO until the condition ends, or clear the bit in `INTR_EN` | `0x01C` – `0x028`, `0x00C` | Level bits cannot be cleared by W1C |
| 7 | Read `INTR_STAT & INTR_EN` again; if ≠ 0, return to step 3 | `0x008` | Also ensures that the preceding writes have reached the IP |
| 8 | Exit the ISR | | `irq_*` is already 0 |

**Why clear event bits *before* handling them?** If they were cleared afterwards, an event of the same kind that occurred *during* handling would be cleared without being handled — for example, the `TADDR` of the next transaction arriving while software reads TRX. Clearing immediately after the read preserves every event that arrives after the clear, and that event raises the interrupt again.

**Why read again in step 7?** APB writes can be buffered in the bus fabric. A read of the IP completes only after the preceding writes have completed; because `irq_*` falls one cycle after the clear, `irq_*` is already 0 when the read in step 7 returns. Omitting this step can make the CPU re-enter the ISR spuriously.

**When enabling an additional interrupt source**, first clear the bit (`WR(INTR_STAT, bit)`), then enable it in `INTR_EN`. Otherwise a stale flag (set while the source was masked) raises an interrupt immediately.

### 4.14.3 Example ISR

```c
/* g_intr_en, g_ctrl_busy: see 4.1 */
static uint32_t g_ctrl_err;        /* CSTAT accumulated over the current transfer */
static unsigned g_tout_n;          /* SCL_TOUT seen by the current transfer */

/* Has the current transfer ended? Covers every final event in the table of 2.8.11. */
static bool ctrl_ended(uint32_t pend)
{
    if (!g_ctrl_busy)                                       return false;
    if (pend & I2C_INTR_CMPL)                               return true;
    if (!g_ctrl_err)                                        return false;  /* bus event of another controller */
    if (g_ctrl_err & (CSTAT_ARB_LOST | CSTAT_BUS_ERR))      return true;   /* no STOP, no CMPL */
    if (g_tout_n >= ((RD(I2C_RECOV) & RECOV_TOUT_STOP) ? 2u : 1u)) return true;
    return !(RD(I2C_STATUS) & ST_CTRL_ACTIVE);              /* CMD_ERR without owning the bus (E1) */
}

/* The single end point of a transfer, for success and for every kind of abort. */
static void ctrl_finish(void)
{
    uint32_t err = g_ctrl_err;

    ctrl_stop_refill();                                     /* no more commands of this transfer */
    if (err) {
        ctrl_cmd(CTRL_CMD_FLUSH);                           /* drop late commands, unlock the CMD FIFO */
        ctrl_discard_crx();
    } else {
        ctrl_drain_crx();
    }
    WR(I2C_INTR_STAT, I2C_INTR_CMPL);                       /* CMPL that arrived after pend was read */
    g_ctrl_err  = 0;
    g_tout_n    = 0;
    g_ctrl_busy = false;
    if (err & CSTAT_ARB_LOST) ctrl_retry_later();
    else                      ctrl_complete(err);           /* 0 = success, else CSTAT */
}

void i2c_isr(void)
{
    uint32_t pend;

    while ((pend = RD(I2C_INTR_STAT) & g_intr_en) != 0) {           /* steps 1, 2, 7 */
        WR(I2C_INTR_STAT, pend & I2C_INTR_EVENT_MASK);               /* step 3        */

        if (pend & I2C_INTR_CLK_LOST) { handle_clk_lost(); return; } /* 4.28 */

        /* ---- step 4: controller, cause of an abort ---- */
        if (pend & (I2C_INTR_CMPL | I2C_INTR_NACK | I2C_INTR_ARB_LOST | I2C_INTR_CMD_ERR |
                    I2C_INTR_PEC_ERR | I2C_INTR_SCL_TOUT | I2C_INTR_TEXT_TOUT |
                    I2C_INTR_CEXT_TOUT | I2C_INTR_BUS_ERR)) {
            uint32_t cs = RD(I2C_CSTAT) & CSTAT_XFER;                /* BC_FAIL: see 4.16 */
            WR(I2C_CSTAT, cs);
            if (g_ctrl_busy && cs) {                                 /* no transfer: ignore */
                g_ctrl_err |= cs;
                if (cs & CSTAT_SCL_TOUT) g_tout_n++;
                ctrl_stop_refill();                                  /* stop queuing commands at once */
            }
        }

        /* ---- step 5: events ---- */
        if (pend & I2C_INTR_FIFO_ERR)    log_sw_bug();
        if (pend & I2C_INTR_DMA_DONE) {
            uint32_t d0 = RD(I2C_DMA_STAT), d1 = RD(I2C_DMA1_STAT);   /* both channels share one bit */
            WR(I2C_DMA_STAT,  d0 & (DMA_ST_DONE | DMA_ST_DENY | DMA_ST_END));
            WR(I2C_DMA1_STAT, d1 & (DMA_ST_DONE | DMA_ST_DENY | DMA_ST_END));
            if (d0 & DMA_ST_DONE) dma_done((RD(I2C_DMA_CTRL)  >> 4) & 3u);
            if (d1 & DMA_ST_DONE) dma_done((RD(I2C_DMA1_CTRL) >> 4) & 3u);
        }
        if (ctrl_ended(pend))
            ctrl_finish();
        else if ((pend & I2C_INTR_CMD_STALL) && !g_ctrl_err)
            ctrl_refill_cmd();

        if (pend & I2C_INTR_TACK_REQ)    tgt_ack_decision();          /* 4.22: SCL is held until TACK is written */
        if (pend & I2C_INTR_TTX_DONE)    tgt_read_done();             /* previous read: before TX_REQ */
        if (pend & (I2C_INTR_TADDR | I2C_INTR_TSTOP | I2C_INTR_TX_REQ | I2C_INTR_SCL_TOUT))
            tgt_handle_trx();                                         /* read TRX before filling TTX */
        if (pend & I2C_INTR_TX_REQ)      tgt_fill_ttx();
        if (pend & I2C_INTR_QUICK)       app_quick_command((RD(I2C_TSTAT) >> 7) & 1u);  /* TSTAT.RW */
        if (pend & I2C_INTR_GC_SWRST)    app_soft_reset_request();
        if (pend & (I2C_INTR_TRX_OVF | I2C_INTR_TTX_UNF)) log_overrun();

        /* bus faults: record them here, run a bus clear outside the ISR (4.15, 4.16, 4.25) */
        if (pend & (I2C_INTR_SCL_TOUT | I2C_INTR_SDA_TOUT | I2C_INTR_TEXT_TOUT |
                    I2C_INTR_CEXT_TOUT | I2C_INTR_BUS_ERR | I2C_INTR_PEC_ERR))
            log_bus_fault(pend);

        /* ---- step 6: levels ---- */
        if (pend & I2C_INTR_CRX_THR)     ctrl_drain_crx();
        if (pend & I2C_INTR_TRX_THR)     tgt_handle_trx();
        if ((pend & g_intr_en & I2C_INTR_CMD_THR) && !ctrl_refill_cmd())
            intr_set_en(g_intr_en & ~I2C_INTR_CMD_THR);
        if (pend & I2C_INTR_TTX_THR)     tgt_fill_ttx();   /* enable TTX_THR only while a controller reads */
    }
    /* the final INTR_STAT read of the while loop guarantees that the writes have completed */
}
```

**This ISR as printed is for a target without a PEC.** `tgt_handle_trx()` and `tgt_fill_ttx()` of section 4.13 write each byte to `regfile` as soon as it arrives and never send or check a PEC. For an SMBus or PMBus target, replace them with `smb_tgt_handle_trx()` and `smb_tgt_fill_ttx()` of section 4.22, and drop the call of `tgt_read_done()`: these functions load the PEC entry and execute a command only at the end of the packet, when its PEC is correct.

Points of this function that are easy to get wrong:

- **No polling function may run at the same time.** This ISR clears `CMPL` and `CSTAT` as soon as it is entered. The polling functions of this chapter (`i2c_xfer()`, `smb_block_read()` and the functions that call them) disable the controller interrupts before they wait (section 4.8). A waiting function that you add must do the same.
- **One end point for every kind of end.** `CMPL` does not follow `ARB_LOST`, `BUS_ERR`, `SCL_TOUT` with `TOUT_STOP = 0`, or a `CMD_ERR` without owning the bus (E1). If any of these paths does not clear `g_ctrl_err`, the next transfer is reported as failed.
- **An event is not an abort.** `SCL_TOUT` and `BUS_ERR` with `CSTAT` = 0 belong to a transaction of another controller. The transfer of the IP still waits for the bus and must not be ended.
- **Stop queuing commands as soon as an error occurs.** `CMD_THR` is 1 after the FIFO has been flushed. If the ISR keeps refilling, the rest of the failed transfer enters the FIFO.
- **`TTX_DONE` before `TX_REQ`** (section 4.13).
- **Handle every event that holds SCL.** An enabled `TACK_REQ` that is cleared but not answered leaves SCL held until the timeout.
- **Unlock the CMD FIFO** after the final event of the failed transfer, not earlier (section 2.8.11).

The functions `handle_clk_lost`, `log_*`, `dma_done`, `ctrl_discard_crx`, `ctrl_retry_later`, `ctrl_complete`, `app_quick_command` and `app_soft_reset_request` belong to the application layer. The other functions are defined in sections 4.9, 4.12, 4.13 and 4.22.

### 4.14.4 Handling each event

| Event | Clear value (`0x008`) | Handling | Notes |
|---|---|---|---|
| `CMPL` | `0x0000_0004` | Read and clear `CSTAT` → drain CRX → on an error, `CTRL.CMD_FLUSH` → report the end of the transfer (success if `CSTAT` = 0) | `CSTAT.BUS_TOUT`: the bus never became free and nothing was sent |
| `NACK` | `0x0000_0008` | Record the error (`CSTAT.NACK_ADDR` / `NACK_DATA`); stop queuing commands, disable `INTR_EN.CMD_THR` | The IP is sending or has sent a STOP; `CMPL` follows. End the transfer on `CMPL` |
| `ARB_LOST` | `0x0000_0010` | Read and clear `CSTAT`; if the transfer included reads, discard the CRX data (section 4.15); `CTRL.CMD_FLUSH`; schedule a retry | No `CMPL` follows |
| `CMD_ERR` | `0x0000_0020` | Record a driver error | If the bus is owned, `CMPL` follows. Otherwise this is the final event |
| `CMD_STALL` | `0x0000_0040` | Write more commands, or `CTRL.ABORT` | Set only once when the wait begins; without new commands, SCL is held until commands arrive or the timeout expires |
| `BUSCLR_DONE` | `0x0000_0080` | Read `CSTAT.BC_FAIL`, then W1C that bit | Section 4.16 |
| `TX_REQ` | `0x0000_0400` | Read TRX → fill `TTXDATA` | Set only once per stretch |
| `TADDR` | `0x0000_0800` | Read `TSTAT` if needed; read TRX | |
| `TSTOP` | `0x0000_1000` | Read TRX up to the end entry (`TAG = 10`), process the frame if its `DATA` is `0x00` | `DATA = 0x02`: the controller left without a STOP. Bit 7 = 1: the frame has lost a byte (section 2.9.2) |
| `TTX_DONE` | `0x0000_2000` | Read `TXFER`, advance the pointer. With `TTX_ACLR = 0`: also `CTRL.TTX_FLUSH` if `TTX_LVL` ≠ 0 | Handle before `TX_REQ` |
| `GC_SWRST` | `0x0000_4000` | Application-level reset action (if any) | The IP does not reset itself |
| `HS_DET` | `0x0000_8000` | Informational; usually not enabled | |
| `TRX_OVF` | `0x0001_0000` | Log; lower `TRX_THR` or clear `NOSTRETCH` | Together with `SCL_TOUT`/`TEXT_TOUT`: an ACKed byte was discarded. The frame that lost a byte: its end entry has bit 7 = 1 (section 2.9.2) |
| `TTX_UNF` | `0x0002_0000` | Log; fill TTX earlier | |
| `SCL_TOUT` | `0x0004_0000` | Read and clear `CSTAT`; if it is 0, the controller of the IP is not affected; read TRX up to the end entry (`DATA` = `0x01` or `0x81`) and discard the frame; recover (section 4.15) | Target role: no `TSTOP` follows |
| `BUS_ERR` | `0x0008_0000` | Read and clear `CSTAT`; if it is 0, the controller of the IP is not affected; recover (section 4.15) | |
| `FIFO_ERR` | `0x0010_0000` | Software error: write to a full FIFO / read from an empty FIFO | |
| `DMA_DONE` | `0x0020_0000` | Read `DMA_STAT` and `DMA1_STAT`, clear `DONE`/`DENY`/`END` with the values read; complete the buffer of the selected FIFO | Hardware has already cleared `DMA_CTRL.EN` |
| `TACK_REQ` | `0x0040_0000` | Read `TACK`, decide, write `TACK` (section 4.22) | SCL is held until `TACK` is written. A write after a timeout is dropped (section 2.23) |
| `TARB_LOST` | `0x0080_0000` | Reload TTX if a response is still needed | TTX has been flushed if data from TTX was being sent |
| `PEC_ERR` | `0x0100_0000` | Controller: see `CSTAT.PEC_ERR` on `CMPL`. Target: discard the command just received | Details in `PEC_STAT` |
| `CLK_LOST` | `0x0200_0000` | Section 4.28 | Clear `CLKMON.LOST` as well |
| `ARA_DONE` | `0x0400_0000` | The controller has received the service request | `SMB_ALERT.REQ` is back to 0 |
| `ARP` | `0x0800_0000` | Read and clear `ARP_STAT` (section 4.24) | |
| `TEXT_TOUT` | `0x1000_0000` | Recover (section 4.25) | |
| `CEXT_TOUT` | `0x2000_0000` | Recover (section 4.25); supply commands faster | |
| `SDA_TOUT` | `0x4000_0000` | Bus clear (sections 4.16 and 4.25) | |
| `QUICK` | `0x8000_0000` | Execute the Quick Command; the direction is in `TSTAT.RW` | |

Level bits (not clearable by W1C):

| Bit | How to end the condition |
|---|---|
| `CMD_THR` | Write commands until CMD level > `CMD_THR`; when no commands remain, clear `INTR_EN[0]` |
| `CRX_THR` | Read `CRXDATA` until CRX level ≤ `CRX_THR` |
| `TRX_THR` | Read `TRXDATA` until TRX level ≤ `TRX_THR` |
| `TTX_THR` | Write `TTXDATA` until TTX level > `TTX_THR`; when no data remains, clear `INTR_EN[9]` |

### 4.14.5 Example: APB access sequence for a write to an absent address

The controller writes to target `0x50`, which is not on the bus. `INTR_EN = 0x000C_003C`. The table lists every APB access performed by the ISR.

| # | Access | Value | Meaning |
|---|---|---|---|
| 1 | Read `0x008` | `0x0000_0209` | Bits 0 and 9 (level, not enabled), bit 3 (`NACK`) |
| 2 | Write `0x008` | `0x0000_0008` | `pend` = `0x209 & 0xC_003C` = `0x08`; clear `NACK` → `irq_ctrl_o` falls |
| 3 | Read `0x038` | `0x0000_0001` | `CSTAT.NACK_ADDR` |
| 4 | Write `0x038` | `0x0000_0001` | Clear `CSTAT` (error kept in a software variable) |
| 5 | Read `0x008` | `0x0000_0201` | No new event (STOP not yet complete) → exit the ISR |
| — | The IP completes the STOP | | `CMPL` = 1 → `irq_ctrl_o` = 1 |
| 6 | Read `0x008` | `0x0000_0205` | `pend` = `0x04` |
| 7 | Write `0x008` | `0x0000_0004` | Clear `CMPL` |
| 8 | Read `0x038` | `0x0000_0000` | (cleared in step 4) |
| 9 | Report the transfer failed with `NACK_ADDR` (recorded in step 3) | | |
| 10 | Read `0x008` | `0x0000_0201` | `pend` = 0 → exit the ISR |

<a id="s4-15"></a>

## 4.15 Error handling and recovery

General rule for the controller: wait for the **final event** of the abort (table in section 2.8.11), write `CTRL.CMD_FLUSH`, and only then queue a new transfer.

| Situation | Hardware state after the event | Software action |
|---|---|---|
| `NACK` + `CSTAT.NACK_ADDR` | CMD flushed; `EN = 0` in the DMA channel with `SEL` = CMD; the IP is sending or has sent a STOP; `CMPL` follows | Wait for `CMPL`; report "no device" or retry later |
| `NACK` + `CSTAT.NACK_DATA` | As above | The target refused the data; report the error to the upper layer |
| `ARB_LOST` | CMD flushed; `EN = 0` in the DMA channel with `SEL` = CMD; controller idle; no `CMPL`. CRX is **not** flushed and can still hold bytes of the lost transfer (including a byte with `LAST = 1`) | If `TGT_EN`: handle the target role if addressed. If the transfer included reads: read `CRXDATA` until `CRX_EMPTY` and **discard** everything, including the `LAST = 1` byte (or use `CTRL.CRX_FLUSH` when no byte needs to be kept). Then write `CTRL.CMD_FLUSH` and queue the whole transfer again from its START command; the IP waits for a free bus. Limit the number of retries: `ARB_LOST` that repeats while `BUSMON` shows both lines high and there is no other controller is a pad or line fault (section 2.8.5) |
| `CMD_ERR` | CMD flushed; abort with STOP if the bus was owned | Correct the command sequence (driver bug) |
| `SCL_TOUT` (with `RECOV.TOUT_STOP = 0`; for SMBus see section 4.25) | If the controller owned the bus: bus released, CMD flushed, `CSTAT.SCL_TOUT` = 1. If it was only waiting for the bus: nothing changes, `CSTAT` = 0. An addressed target releases the bus | If `BUSMON.SCL_F = 0` (SCL still held): reset or power-cycle the external device. If SCL is high but SDA is low: bus clear (section 4.16) |
| `BUS_ERR` | A controller that owned the bus aborts without STOP (`CSTAT.BUS_ERR` = 1); a waiting controller is not affected; target releases the bus (misplaced START → new address reception, misplaced STOP → idle) | Log. If the target was active: read TRX up to the end entry / next address, discard the incomplete frame, `CTRL.TTX_FLUSH` if the target was transmitting. If the bus is stuck: bus clear |
| `SCL_TOUT` while the target is addressed | The target returns to idle; TRX holds the end entry `0x01` or `0x81`; no `TSTOP` (section 2.9.9) | Read TRX, discard the frame. DMA with `SEL` = TRX ends normally (`DMA_DONE`); check the last word of the buffer |
| `CMPL` + `CSTAT.BUS_TOUT` | The bus stayed busy longer than `RECOV.BFT`; nothing was sent; CMD flushed | Read `BUSMON`. SDA low: bus clear. SCL low: a device is holding the clock and a bus clear does not help; wait, or reset that device. Both lines high or changing: another controller uses the bus; try again later |
| `SDA_TOUT`, or SDA stuck low (`SDA_F = 0`, `SCL_F = 1`, bus busy for a long time) | Nothing changes | Bus clear (section 4.16) |
| `TSTOP` with end entry `0x02` | The external controller left without a STOP; the target is idle | Discard the frame |
| DMA transfer aborted (channel 0 or 1; `DMA_CTRL` or `DMA1_CTRL`) | `SEL` = CMD: `EN = 0`, a pending request (if any) is kept. `SEL` = CRX: `EN` unchanged; the channel can wait for data that never arrives | Stop the DMAC channel; cancel the pending request (DMAC `DENY`, or `WR(0x074, 0x08)`); wait for `DMA_STAT.BUSY = 0`; `CTRL.CMD_FLUSH` (drop DMAC commands possibly written after the abort); flush CRX if needed; reconfigure |
| `sf_irq_o`, or `SF_FSTAT` not 0 (`SAFETY_LVL` ≥ 1) | The IP may be in the safe state: `SF_STAT.SAFE` | Section 4.29.3 |
| IP in an unknown state | — | Soft reset (section 4.18.1), then re-initialize from step 14 of section 4.4 |

**Aborting a running transfer:**

```c
ctrl_cmd(CTRL_ABORT);
/* wait for CMPL (if the controller owns the bus), or for CTRL.ABORT = 0 */
/* CSTAT.USER_ABORT = 1 */
```

<a id="s4-16"></a>

## 4.16 Bus clear

| Step | Operation | Address | Value | Reason |
|---|---|---|---|---|
| 0 | Make sure the bus is stuck: `SDA_TOUT`, `SCL_TOUT` or `BUS_TOUT` was reported, or SDA stays low with SCL high | `0x070` | | A bus clear destroys a running transaction of another controller (section 2.8.12) |
| 1 | Ensure `EN = CTRL_EN = 1` and `STATUS.CTRL_ACTIVE = 0` | `0x004` | | The bus clear runs only while the controller does not own the bus |
| 1a | (Optional) drop a transfer that waits for the bus: stop the writer of the commands, write `CTRL.CMD_FLUSH`, evaluate the result (section 2.8.5; `ctrl_drop_wait()`) | `0x000` | current configuration + `0x0000_0100` | There is no event for the dropped transfer. Otherwise it is sent as soon as the bus is free (section 2.8.12) |
| 2 | (Optional) enable the `BUSCLR_DONE` interrupt | `0x00C` | add `0x80` | |
| 2a | Clear `CSTAT.BC_FAIL` | `0x038` | `0x0000_1000` | An old bit must not distort the result |
| 3 | Start the bus clear | `0x000` | current configuration + `0x0002_0000` | Nine SCL pulses + STOP |
| 4 | Wait for `CTRL.BUSCLR = 0` | `0x000` | | The bit always returns to 0, even if the command is rejected. Waiting only for `BUSCLR_DONE` can last forever |
| 4a | Read `INTR_STAT.BUSCLR_DONE` | `0x008` | 1 = the bus clear ran; 0 = rejected | Rejected: check step 1 again |
| 5 | Read `CSTAT.BC_FAIL` | `0x038` | 0 → success | Do not use `BUSMON`: the START of a waiting transfer can already have pulled SDA low |
| 6 | If `BC_FAIL = 1`: repeat steps 2a – 5 once | | | The target can be stuck exactly in the ACK slot when the first STOP is sent (section 2.8.12) |
| 7 | Still failing: reset or power-cycle the external device | | | |

```c
/* SDA low and SCL high in every sample: no controller is using the bus.
 * Sample for longer than the longest SCL high phase on the bus. */
static bool bus_is_stuck(void)
{
    for (unsigned i = 0; i < STUCK_SAMPLES; i++) {          /* for example 1 ms */
        uint32_t bm = RD(I2C_BUSMON);
        if (!(bm & BUSMON_SCL_F) || (bm & BUSMON_SDA_F))
            return false;
    }
    return true;
}

/* Returns true if the bus was stuck and is now free. false: the bus was not stuck, the
 * command was rejected, or the bus could not be freed. A transfer that waits for the bus
 * is kept and then runs; to drop it, stop the writer and call ctrl_drop_wait() first. */
bool i2c_bus_clear(void)
{
    uint32_t ien;
    bool ok = false;

    if (!bus_is_stuck())
        return false;                                  /* not stuck, or SCL held: a bus clear does not help */
    ien = intr_mask(I2C_INTR_BUSCLR_DONE);             /* the ISR must not clear this event */
    for (int attempt = 0; attempt < 2 && !ok; attempt++) {
        if ((g_ctrl_cfg & (CTRL_EN | CTRL_CTRL_EN)) != (CTRL_EN | CTRL_CTRL_EN) ||
            (RD(I2C_STATUS) & ST_CTRL_ACTIVE))
            break;                                     /* conditions not met: the IP would reject it */
        WR(I2C_INTR_STAT, I2C_INTR_BUSCLR_DONE);
        WR(I2C_CSTAT, CSTAT_BC_FAIL);
        ctrl_cmd(CTRL_BUSCLR);
        while (RD(I2C_CTRL) & CTRL_BUSCLR)
            ;                                          /* bounded by TIMEOUT.TOUT_EN = 1, see below */
        if (!(RD(I2C_INTR_STAT) & I2C_INTR_BUSCLR_DONE))
            break;                                     /* rejected: the controller has just taken the bus */
        ok = !(RD(I2C_CSTAT) & CSTAT_BC_FAIL);         /* not BUSMON: a waiting START may already run */
        WR(I2C_CSTAT, CSTAT_BC_FAIL);
    }
    WR(I2C_INTR_STAT, I2C_INTR_BUSCLR_DONE);
    intr_unmask(ien);
    return ok;                                         /* false: the external device needs a reset */
}
```

With `TIMEOUT.TOUT_EN = 0`, the wait for `CTRL.BUSCLR = 0` never ends if a device holds SCL low. In that case add a software time limit and write `CTRL.ABORT`, which ends the bus clear and releases the lines (section 2.8.12).

Call this function outside the ISR. It does not have to take the controller as `i2c_xfer()` does: a transfer that waits for the bus is kept, and the ISR of section 4.14.3 does not read `BC_FAIL`. Only the event `BUSCLR_DONE` must be disabled in `INTR_EN` while the function waits.

**Fallback (direct control).** When pulses must be generated by software, for example for board testing:

```c
static void half_period_delay(void);   /* ≥ 5 µs for Standard-mode */

void i2c_bitbang_recover(void)
{
    const uint32_t REL = BUSMON_OVRD_EN | BUSMON_SCL_OVRD | BUSMON_SDA_OVRD;  /* release both */
    ctrl_set_cfg(0);                                      /* override is effective only with EN = 0 */
    WR(I2C_BUSMON, REL);
    for (int i = 0; i < 9 && !(RD(I2C_BUSMON) & BUSMON_SDA_F); i++) {
        WR(I2C_BUSMON, BUSMON_OVRD_EN | BUSMON_SDA_OVRD);  half_period_delay();   /* SCL = 0 */
        WR(I2C_BUSMON, REL);                               half_period_delay();   /* SCL released */
    }
    /* change one line per write (2.14) */
    WR(I2C_BUSMON, BUSMON_OVRD_EN | BUSMON_SDA_OVRD);      half_period_delay();   /* SCL = 0 */
    WR(I2C_BUSMON, BUSMON_OVRD_EN);                        half_period_delay();   /* SDA = 0 */
    WR(I2C_BUSMON, BUSMON_OVRD_EN | BUSMON_SCL_OVRD);      half_period_delay();   /* SCL released, SDA = 0 */
    WR(I2C_BUSMON, REL);                                   half_period_delay();   /* SDA released: STOP */
    WR(I2C_BUSMON, BUSMON_SCL_OVRD | BUSMON_SDA_OVRD);     /* override off (keep "release" values) */
}
```

<a id="s4-17"></a>

## 4.17 Using DMA

### 4.17.1 General rules

- The DMAC channel connects to `dma_req_o`, `dma_req_type_o`, `dma_ack_i` and `dma_ack_type_i` (and `dma_end_*` if the DMAC has an end signal, Appendix B). The transfer width is 32 bits and the peripheral address is fixed.
- Each DMA operation serves **one** FIFO (`DMA_CTRL.SEL`). The other FIFO of the transfer, if any, is serviced by the CPU.
- Before changing `SEL`/`PFC`/`END_EN`/`DMA_BLK`: `DMA_CTRL.EN = 0` and `DMA_STAT.BUSY = 0`.
- Enable order: configure and enable the DMAC channel **first**, then enable the IP channel (`DMA_CTRL.EN = 1`). In the reverse order, the IP can issue a request before the DMAC is ready.
- The CPU does not access the data register of the FIFO served by DMA.
- **Wait for the transfer first, then for the DMA.** When a transfer is aborted, `DMA_DONE` might never come: the CRX channel waits for data that will not arrive. Wait for `DMA_DONE` only after `CMPL` with `CSTAT` = 0.
- `DMA_BLK` must not exceed the depth of the selected FIFO; for TRX it must be ≤ `TFIFO_DEPTH − 1`. Half the depth is recommended. The examples below use `BLK` = 4 and need a depth of at least 8; with a depth of 4, use `BLK` = 2.

The examples in sections 4.17.2 – 4.17.5 use a DMAC of the Arm DMA-350 type (with `LAST_OKAY` and `DENY`; `END_EN = 0`). Section 4.17.6 covers DMACs without `LAST_OKAY`/`DENY`.

Common `DMA_CTRL` values:

| Purpose | `DMA_CTRL` |
|---|---|
| CMD, DMAC flow control | `0x01` |
| CMD, end signaled by a separate DMAC signal | `0x05` |
| CRX, DMAC flow control | `0x11` |
| CRX, IP flow control | `0x13` |
| TTX | `0x21` |
| TRX, IP flow control | `0x33` |
| Stop the channel and withdraw the request | `0x08` |

### 4.17.2 Controller write of N bytes through DMA (`SEL` = CMD)

The DMAC reads a buffer of 32-bit commands in RAM and writes them to `CMD` one by one.

| Step | Operation | Address | Value / notes |
|---|---|---|---|
| 1 | Prepare a 32-bit command buffer in RAM | — | `cmd[0] = 0x100 + (a << 1)`, `cmd[1..N−1] = data[0..N−2]`, `cmd[N] = 0x200 + data[N−1]` |
| 2 | Block size | `0x078` | `WR(0x078, 4)` (`BLK` = 4) |
| 3 | Configure the DMAC channel | — | Memory → peripheral; destination `I2C_BASE + 0x01C` (fixed); source = buffer (incrementing); block size 4; N + 1 elements |
| 4 | Interrupts | `0x00C` | `0x002C_003C`: `CMPL`, `NACK`, `ARB_LOST`, `CMD_ERR`, `SCL_TOUT`, `BUS_ERR`, `DMA_DONE` |
| 5 | Enable the DMAC channel, then the IP channel | `0x074` | `WR(0x074, 0x01)` |
| 6 | Wait for `CMPL`, or for `CSTAT` ≠ 0 with `STATUS.CTRL_ACTIVE` = 0 | `0x008`, `0x038` | As `xfer_poll()` in section 4.8 |
| 6a | `CSTAT` = 0: wait for `DMA_STAT.DONE` | `0x07C` | Success. `EN` has been cleared by hardware |
| 7 | On error (`NACK`, `ARB_LOST`, …) | — | Hardware has cleared `EN`; proceed as in section 4.15 (stop the DMAC, cancel the pending request, wait for `BUSY` = 0, `CTRL.CMD_FLUSH`) |

### 4.17.3 Controller read of N bytes through DMA (`SEL` = CRX, IP flow control)

The CPU writes the (short) command sequence, and the DMAC moves the (long) received data to memory.

| Step | Operation | Address | Value / notes |
|---|---|---|---|
| 1 | Block size | `0x078` | `WR(0x078, 4)` |
| 2 | Configure the DMAC channel | — | Peripheral → memory; source `I2C_BASE + 0x020` (fixed); block size 4; maximum element count ≥ N; end on `LAST_*` |
| 3 | Enable the IP channel | `0x074` | `WR(0x074, 0x13)` (`SEL` = CRX, `PFC`, `EN`) |
| 4 | The CPU writes the commands | `0x01C` | `0x101 + (a << 1)`, (N − 1) × `0x400`, `0xE00`; the last byte has `LAST` = 1. If the number of commands exceeds `FIFO_DEPTH`, queue the rest on the `CMD_THR` interrupt |
| 5 | Wait for `CMPL`, or for `CSTAT` ≠ 0 with `STATUS.CTRL_ACTIVE` = 0 | `0x008`, `0x038` | If `CSTAT` is not 0: stop the DMAC channel, `WR(0x074, 0x08)`, wait for `BUSY` = 0, `CTRL.CMD_FLUSH` and `CRX_FLUSH` |
| 6 | `CSTAT` = 0: wait for `DMA_STAT.DONE` | `0x07C` | Each buffer word holds the byte in `[7:0]` and `LAST` in `[8]` (last word) |

With `PFC = 0` (`WR(0x074, 0x11)`, the DMAC counts N elements), the IP issues `BLOCK` when CRX holds ≥ 4 bytes and `SINGLE` when it holds fewer. The DMAC returns `DENY` to a `SINGLE` while ≥ 4 elements remain, accepts `SINGLE` for the remainder, and returns `LAST_OKAY` for the last transfer.

Write-then-read: the write part (address + register index) is short, so the CPU writes it directly to `CMD` together with the Sr command and the read commands; DMA is used only for the read data.

### 4.17.4 Target receive through DMA (`SEL` = TRX, IP flow control)

1. `WR(0x078, 4)`; configure the DMAC channel: source `I2C_BASE + 0x028`, block size 4, buffer large enough for the longest frame (including the address and end entries).
2. `WR(0x074, 0x33)`.
3. On each `DMA_DONE`, the buffer holds exactly one transaction: an address entry (`TAG` = 01, or 11 when the controller addressed another device first), data (`TAG` = 00), possibly further address entries (`TAG` = 11), and a final entry with `TAG` = 10. If `DATA` of the last entry is `0x00`, the frame is complete; otherwise the transaction was cut and the frame is discarded (section 2.9.9). Data after an address entry with `DATA` = `0x00` belongs to a general call and is not data written to this device (section 4.13). Process the frame, reconfigure the DMAC, and write `WR(0x074, 0x33)` again.

The DMAC must accept both `SINGLE` and `BLOCK` at any time (section 2.13.3).

**Write-then-read frame** (`S A+W index Sr A+R`). The CPU fills TTX. It does not read TRX while the DMA channel serves it, so it takes the index from the buffer in memory:

| Step | On `TX_REQ` | Reason |
|---|---|---|
| 1 | Wait until `STATUS.TRX_EMPTY = 1` and `DMA_STAT.BUSY = 0`, with a time limit | The target holds SCL, so the channel drains the remainder of TRX by itself |
| 2 | Make sure the data has reached memory: read the write position of the DMAC, and invalidate the cache of the buffer if there is one | The DMAC can acknowledge as soon as it has read `TRXDATA`, before the memory write |
| 3 | Read the index from the buffer | The last entry written is the read address (`TAG` = 11). The index is the entry just before it |
| 4 | Load TTX, clear `TX_REQ` | `DMA_DONE` arrives when the frame ends, as above |

If the DMAC does not report its write position, or does not accept `SINGLE` before the end of a frame, let the CPU read TRX (section 4.13) and use DMA only for TTX (section 4.17.5).

### 4.17.5 Target transmit through DMA (`SEL` = TTX)

Set `TCFG.TTX_ACLR = 1`. **On `TX_REQ`**: read TRX, `WR(0x078, 4)`; DMAC: memory → `I2C_BASE + 0x024`, element count = number of bytes to send; `WR(0x074, 0x21)`. If the channel is enabled before `TX_REQ`, the bytes loaded early are dropped, although the DMAC has already counted them as transferred. Meanwhile the CPU reads TRX (address/STOP entries). If the controller NACKs early (`TTX_DONE`) before the DMAC has finished: stop the DMAC channel, cancel the pending request (`DENY` or `CLR`), set `DMA_CTRL.EN = 0`, wait for `DMA_STAT.BUSY = 0`, then `CTRL.TTX_FLUSH` to drop the bytes that the DMAC wrote after the automatic flush.

### 4.17.6 DMAC without `LAST_OKAY` / `DENY`

Example: controller write of N bytes (`SEL` = CMD). The DMAC counts N + 1 elements, returns `OKAY` to every request and signals the end when the count completes:

| Step | Operation | Notes |
|---|---|---|
| 1 | As steps 1 – 4 of section 4.17.2 | |
| 2 | `WR(0x074, 0x05)` | `SEL` = CMD, `END_EN` = 1, `EN` = 1 |
| 3 | Wait for `DMA_DONE` or an error event | Caused by the DMAC end event; `DMA_STAT.END` = 1, `EN` already cleared |
| 4 | Read `DMA_STAT` | If `REQ` = 1 (the IP issued another request before the end signal arrived): `WR(0x074, 0x08)`, wait for `BUSY` = 0 |
| 5 | Wait for `CMPL` | Success if `CSTAT` = 0 |

To stop early or on an error: stop the DMAC channel, `WR(0x074, 0x08)` (`EN` = 0, `CLR`), wait for `DMA_STAT.BUSY = 0`, then proceed as in section 4.15.

### 4.17.7 Changing the FIFO served by DMA

```c
void i2c_dma_reselect(uint32_t new_ctrl)          /* new_ctrl: new SEL/PFC/END_EN, with or without EN */
{
    WR(I2C_DMA_CTRL, 0);                          /* EN = 0: no new requests                     */
    if (RD(I2C_DMA_STAT) & DMA_ST_REQ) {
        dmac_stop_channel();
#if DMAC_HAS_DENY
        dmac_clear_trigger_request();              /* DMA-350: the DMAC answers DENY. Do not use CLR (B.1) */
#else
        WR(I2C_DMA_CTRL, DMA_CLR);                 /* DMAC without DENY: withdraw the request      */
#endif
    }
    while (RD(I2C_DMA_STAT) & DMA_ST_BUSY)
        ;
    WR(I2C_DMA_STAT, DMA_ST_DONE | DMA_ST_DENY | DMA_ST_END);  /* before SEL changes (2.12.2) */
    WR(I2C_DMA_CTRL, new_ctrl);                   /* locked fields now writable: new configuration */
}
```

<a id="s4-18"></a>

## 4.18 Soft reset, disable and clock stop

### 4.18.1 Soft reset

| Step | Operation | Notes |
|---|---|---|
| 0 | If DMA is used: stop the DMAC channel; cancel the pending request (DMAC `DENY`, or `CLR`: `WR(0x074, 0x08)`, `WR(0x0C0, 0x08)`); wait for `BUSY = 0` in `DMA_STAT` and `DMA1_STAT` | The soft reset does not affect the DMA handshake |
| 0a | Read `CLKMON.STALL`. If it is 1, `I2C_CLK` is not running: do not write `SWRST`, go to section 4.28 | The `SWRST` write would be dropped with `PSLVERR`, and `SWRST` would read as 0 as if it had completed |
| 1 | `WR(0x000, 0x8000_0000 \| (cfg & 0x18))` | Keeps `HS_EN` and `STARTBYTE_EN`: these two bits take the value carried by the write itself (section 2.3.3). `SWRST`: FSMs, FIFOs and status return to reset; `EN`, `CTRL_EN`, `TGT_EN`, `DMA_CTRL.EN`, `DMA1_CTRL.EN` = 0 |
| 2 | Wait until `CTRL.SWRST` reads as 0 | A few cycles of each clock (section 2.19.4); with `ASYNC_CLK = 0` it reads as 0 immediately. Then read `CLKMON.STALL` again: 1 means that the reset did not happen or is incomplete, see section 4.28 |
| 3 | Re-enable the IP as in step 14 of section 4.4 | The configuration registers are retained (section 2.3.3) |

```c
/* Returns 0 when complete, -1 if I2C_CLK is not running (4.28) */
int i2c_soft_reset(void)
{
    if (RD(I2C_CLKMON) & CLKMON_STALL) return -1;          /* the SWRST write would be dropped, with a bus error */
    g_ctrl_cfg &= CTRL_HS_EN | CTRL_STARTBYTE_EN;          /* EN, CTRL_EN, TGT_EN return to 0 */
    WR(I2C_CTRL, CTRL_SWRST | g_ctrl_cfg);
    while (RD(I2C_CTRL) & CTRL_SWRST)
        if (RD(I2C_CLKMON) & CLKMON_STALL) return -1;
    return (RD(I2C_CLKMON) & CLKMON_STALL) ? -1 : 0;       /* an earlier write hung: SWRST was dropped */
}
```

### 4.18.2 Disabling the IP

1. Target: write `CTRL` with `TGT_EN = 0` and `EN`, `CTRL_EN` unchanged. This single bit stops the response to **every** address: the four slots, the 10-bit address, the general call, the Device ID, ARA and ARP. The target samples it at each START and still completes the transaction in progress. (Clearing `TADDR` is not enough: it affects only slots 0 and 1, and not even slot 0 while ARP manages the address.)
2. Controller: stop writing commands, also from the DMA channel with `SEL` = CMD; wait for the `CMPL` of the last transfer, or write `CTRL.ABORT`. `ABORT` also drops a START command that waits for the bus and flushes the CMD FIFO.
3. Wait until the controller is completely idle (`CTRL_ACTIVE = 0`, `CTRL_WAIT = 0`, `CMD_EMPTY = 1`) and `STATUS.TGT_ACTIVE = 0`. `CTRL_ACTIVE` is still 0 while a START command waits for the bus. The wait is bounded when `TIMEOUT.TOUT_EN = 1`: a transaction ends with a STOP, with the SCL timeout, or when the bus stays free for `BUSIDLE.IDLE_VAL` (section 2.9.9). Keep a software time limit for the remaining case, SDA held low with SCL high; when it expires, go to step 4.
4. `INTR_EN = 0`, `DMA_CTRL = 0`, `DMA1_CTRL = 0`; stop both DMAC channels, cancel the pending requests and wait for `BUSY = 0` in `DMA_STAT` and `DMA1_STAT`.
5. `CTRL = 0` (`EN` = 0): SCL/SDA are released.
6. (Optional) stop the clocks according to section 4.18.3.

Clearing `CTRL.EN` while a transfer is in progress releases the bus immediately (no STOP). Do this only for error recovery.

### 4.18.3 Stopping the clocks

Section 2.16 gives the complete conditions. To stop `PCLK` while the target remains addressable, use the sleep sequence of section 4.27. The table below is for stopping both clocks, or for an IP with a single clock.

| Step | Operation | Notes |
|---|---|---|
| 1 | Disable the IP: section 4.18.2, steps 1–5 | Includes stopping the DMA |
| 2 | Wait until `STATUS.CFG_BUSY = 0`, then wait 8 more `I2C_CLK` cycles | SCL and SDA are released |
| 3 | The SoC stops `I2C_CLK` and `PCLK`, in any order | No access to the IP from this point |
| 4 | The SoC restarts both clocks | The configuration is retained |
| 5 | `WR(0x008, 0xFFFF_FCFC)`, `WR(0x038, 0x0000_3FFF)` | Clears old events and `CSTAT` |
| 6 | Write `DMA_CTRL`, `DMA1_CTRL`, `INTR_EN` and `CTRL` again | The IP waits for a free bus before it transmits |

<a id="s4-19"></a>

## 4.19 Initialization for SMBus and PMBus

Sections 4.19 onwards use functions that are disabled after reset. A driver that does not use them needs no extra steps.

SMBus initialization consists of the steps of section 4.4 with 100 kHz, 400 kHz or 1 MHz timing (the Sm, Fm or Fm+ column of section 4.3.3), using the values below for steps 7 and 8, plus the following steps while `CTRL.EN = 0`. The values are for a 100 MHz clock.

| Step | Operation | Address | Value | Reason |
|---|---|---|---|---|
| 1 | `TIMEOUT` | `0x064` | `0x802D_C6C0` | Enabled, 30 ms (standard: 25–35 ms) |
| 2 | `BUSIDLE` | `0x068` | `0x0000_157C` | 55 µs: SMBus limits the SCL high time to 50 µs, so a bus that is high for longer is free; 5 µs are the margin |
| 3 | `SMB_TLOW` | `0x098` | `0x0DBB_249F` | `CEXT` 9 ms, `TEXT` 24 ms |
| 4 | `RECOV` | `0x09C` | `0x36EF_005F` | `RSTLOW` 36 ms; `TOUT_STOP`, `BC_EARLY`, `BC_RST`, `CMD_LOCK`, `SDA_TOUT_EN` = 1; `BFT` = 2 (120 ms) |
| 5 | `SMB_CTRL` | `0x090` | `0x00FF_0017` | `SMBUS`, `TEXT_EN`, `CEXT_EN`, `ARA_EN` = 1; `BLK_MAX` = 255 |
| 6 | `TADDR` | `0x02C` | `0x0000_00DA` | Target: `ADDR0` = `0x5A` |
| 7 | `TCFG` | `0x030` | `0x0000_00E0` | Target: `ACKCTL` = 1, `QUICK_RD` = 1, `TTX_ACLR` = 1 |
| 8 | Clear stale events, enable interrupts, enable the IP | | as steps 12–14 of section 4.4 | |

```c
void smb_init(uint8_t my_addr)
{
    ctrl_set_cfg(0);
    /* ... TIM_*, FILTER, FIFO_CTRL as in section 4.4 ... */
    WR(I2C_TIMEOUT,  (1u << 31) | 3000000u);                    /* 30 ms */
    WR(I2C_BUSIDLE,  5500u);                                    /* 55 us */
    WR(I2C_SMB_TLOW, (3515u << 16) | 9375u);                    /* 9 ms, 24 ms */
    WR(I2C_RECOV,    (14063u << 16) | RECOV_BFT(2) | RECOV_SDA_TOUT_EN | RECOV_CMD_LOCK |
                     RECOV_BC_RST | RECOV_BC_EARLY | RECOV_TOUT_STOP);
    WR(I2C_SMB_CTRL, SMB_BLK_MAX(255) | SMB_ARA_EN | SMB_CEXT_EN |
                     SMB_TEXT_EN | SMB_SMBUS);
    WR(I2C_TADDR,    (1u << 7) | my_addr);
    WR(I2C_TCFG,     TCFG_TTX_ACLR | TCFG_ACKCTL | TCFG_QUICK_RD);
    WR(I2C_INTR_STAT, I2C_INTR_EVENT_MASK);
    intr_set_en(I2C_INTR_CMPL | I2C_INTR_NACK | I2C_INTR_ARB_LOST | I2C_INTR_CMD_ERR |
                I2C_INTR_SCL_TOUT | I2C_INTR_TEXT_TOUT | I2C_INTR_CEXT_TOUT |
                I2C_INTR_SDA_TOUT | I2C_INTR_BUS_ERR | I2C_INTR_PEC_ERR |
                I2C_INTR_TACK_REQ | I2C_INTR_TX_REQ | I2C_INTR_TTX_DONE |
                I2C_INTR_TRX_THR | I2C_INTR_TADDR | I2C_INTR_TSTOP | I2C_INTR_QUICK);
    ctrl_set_cfg(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);
}
```

Every interrupt enabled here must have a branch in the ISR; the example in section 4.14.3 has them all, but its target functions must be replaced by those of section 4.22, which handle the PEC.

If the target needs only the PEC and the time limits, without seeing each byte: leave `ACKCTL = 0` and check `TRXDATA.PEC` of the end entry.

<a id="s4-20"></a>

## 4.20 SMBus protocols in the controller role

The table uses target `0x5A`: write address byte `0xB4`, read address byte `0xB5`. `C` is the command code; `D0`, `D1`, … are data. Each value is one write to `CMD`.

| Protocol | `CMD` write sequence (with PEC) |
|---|---|
| Quick Command write | `0x003B4` |
| Quick Command read | `0x103B5` |
| Send Byte | `0x001B4`, `C`, `0x02200` |
| Receive Byte | `0x001B5`, `0x00400`, `0x02E00` |
| Write Byte | `0x001B4`, `C`, `D0`, `0x02200` |
| Write Word | `0x001B4`, `C`, `D0`, `D1`, `0x02200` |
| Write 32 | `0x001B4`, `C`, `D0` … `D3`, `0x02200` |
| Write 64 | `0x001B4`, `C`, `D0` … `D7`, `0x02200` |
| Read Byte | `0x001B4`, `C`, `0x001B5`, `0x00400`, `0x02E00` |
| Read Word | `0x001B4`, `C`, `0x001B5`, `0x06E02` |
| Read 32 | `0x001B4`, `C`, `0x001B5`, `0x06E04` |
| Read 64 | `0x001B4`, `C`, `0x001B5`, `0x06E08` |
| Process Call | `0x001B4`, `C`, `D0`, `D1`, `0x001B5`, `0x06E02` |
| Block Write of N bytes | `0x001B4`, `C`, `0x0A200 + N`, `D0` … `D(N−1)` |
| Block Read | `0x001B4`, `C`, `0x001B5`, `0x0AE00` |
| Block Process Call | `0x001B4`, `C`, `0x08000 + N`, `D0` … `D(N−1)`, `0x001B5`, `0x0AE00` |
| Host Notify (device `0x5A` notifies the host) | `0x00110`, `0x000B4`, `D0`, `0x00200 + D1` |

A read of N bytes with a PEC can also be written as two commands, `0x04400 + N` and then `0x02E00`; the bus sequence is the same as with `0x06E00 + N`. Group Command, Zone Read and Zone Write are in section 4.21.

Without PEC: drop the PEC entry and move `STOP` (and `NACK` for a read) to the preceding command. For a `CNT` or `BLK` command, simply clear bit 13; for example, Block Read without PEC is `0x08E00`.

```c
/* Block Read with PEC. Returns the number of bytes, or < 0 on an error. */
int smb_block_read(uint8_t addr, uint8_t cmd, uint8_t *buf, unsigned max)
{
    uint32_t ien;

    if (!poll_begin(&ien)) return -1;           /* 4.8: controller interrupts are off while waiting */
    ctrl_cmd(CTRL_CMD_FLUSH | CTRL_CRX_FLUSH);
    WR(I2C_INTR_STAT, XFER_EVT);                /* defined in 4.8 */
    WR(I2C_CSTAT, CSTAT_ALL);
    WR(I2C_CMD, CMD_ADDR_W(addr));
    WR(I2C_CMD, cmd);
    WR(I2C_CMD, CMD_ADDR_R(addr));
    WR(I2C_CMD, CMD_BLK | CMD_PEC | CMD_READ | CMD_NACK | CMD_STOP);

    unsigned k = 0, n = 0;                      /* k: bytes read from CRX so far */
    int st;
    do {
        st = xfer_poll();                       /* first the state, then CRX: nothing is left behind */
        while (!(RD(I2C_STATUS) & ST_CRX_EMPTY)) {
            uint32_t d = RD(I2C_CRXDATA);
            if (k == 0)                              n = d & 0xFFu;      /* byte count */
            else if (!(d & CRX_PEC) && k <= max)     buf[k - 1] = (uint8_t)d;
            k++;
        }
    } while (st == 0);

    uint32_t cs = RD(I2C_CSTAT) & CSTAT_XFER;   /* PEC_ERR, BLK_ERR, NACK, ARB_LOST, BUS_TOUT, timeout */
    WR(I2C_CSTAT, cs);
    WR(I2C_INTR_STAT, XFER_EVT);
    if (cs)
        ctrl_cmd(CTRL_CMD_FLUSH);               /* unlock the CMD FIFO */
    poll_end(ien);
    if (cs || st != 1 || k != n + 2u || n > max)
        return -1;                              /* k = byte count + n data bytes + PEC */
    return (int)n;
}
```

`xfer_poll()` ends the loop on every kind of abort and does not mistake an event of another controller for the end of this transfer (section 4.8). The loop is bounded when `TIMEOUT.TOUT_EN = 1` and `RECOV.BFT` ≠ 0.

Check the result on `CMPL`:

| `CSTAT` | Meaning |
|---|---|
| 0 | Success |
| `PEC_ERR` | The received data is corrupted. Discard it and read again |
| `NACK_DATA` on the last byte of a write with PEC | The target detected a wrong PEC or refused the data |
| `NACK_DATA` on another byte | The command code or the data is not supported. `CXFER.BYTES` = number of bytes accepted |
| `BLK_ERR` | Byte count larger than `BLK_MAX` |
| `TEXT_TOUT`, `CEXT_TOUT`, `SCL_TOUT` | Time limit exceeded (section 4.25) |

<a id="s4-21"></a>

## 4.21 PMBus Group Command, Zone Read and Zone Write

A **Group Command** sends commands to several devices in one transaction, so that all of them execute at the same STOP. Example: devices `0x5A` and `0x5B`, command `0x01` (OPERATION), data `0x80`.

```text
0x001B4  0x00001  0x00080  0x02000     packet 1, PEC = 0xDD, no STOP
0x001B6  0x00001  0x00080  0x02200     packet 2 after Sr, PEC = 0x0B, STOP
```

Hardware restarts the PEC at each write address (section 2.22.2). A target that is an `apb_i2c` with `ACKCTL = 0` checks `TRXDATA.PEC` of the end entry, which holds the result of its own packet and not of the last packet on the bus (section 2.22.4).

A **Zone Read** queries several devices at once and receives the responses in arbitration order. Set `SMB_CTRL.ZONE_PEC = 1` if the devices send a PEC with each response.

```text
0x00150  <control code>  <command code>  0x02000     S 0x28 W ... PEC
0x00151  0x00400 ...  0x02C00                        Sr 0x28 R, data, PEC, NACK, no STOP
0x00151  ...                                         next response
```

A byte of `0xFF` or a NACK on the address means that no response is left.

A **Zone Write** is an ordinary write command to the common address `0x37`. Every device in the selected zone ACKs and executes it, so an ACK only shows that at least one device has accepted the byte.

```text
0x0016E  <command code>  D0 ...  0x02200             S 0x37 W ... PEC P
```

On the target side: set slot 2 to `0x28` and slot 3 to `0x37`. `TARB_LOST` means that another device won this round; reload TTX and wait for the next read.

<a id="s4-22"></a>

## 4.22 SMBus target with per-byte ACK

The configuration is that of section 4.19 (`ACKCTL = 1`, `ACKCNT = 0`). Software decides once per command, normally on the command code byte.

| Step | Event | Software |
|---|---|---|
| 1 | Write address ACKed by hardware, `TADDR` | — |
| 2 | Command code received, `TACK_REQ` | Look up the command table, write `TACK` |
| 3a | Write command | `CNT` bytes are ACKed and the PEC is checked by hardware |
| 3b | Block write command: second `TACK_REQ` on the byte count N | N valid: `TACK = (N << 8) \| 2`. Not valid: `TACK = 1` |
| 3c | Read command: the command code is followed by an Sr and the read address, `TX_REQ` | Load TTX: data, then `0x200` (PEC) |
| 4 | `TSTOP` | Read TRX. Execute the command if there is no `PEC_ERR` and the end entry has `DATA = 0x00` and `PEC = 1` |

```c
static bool g_pec_on;                                          /* the bus uses the PEC; set by the application */

/* call on TACK_REQ: the target is holding SCL before the ACK bit */
void tgt_ack_decision(void)
{
    uint32_t t = RD(I2C_TACK);
    if (!(t & TACK_HOLD))
        return;
    const cmd_desc *c = find_cmd((t >> 16) & 0xFFu);
    if (!c)                                                    /* command not supported */
        WR(I2C_TACK, TACK_NACK);
    else if (c->is_block_wr)                                   /* also inspect the byte count */
        WR(I2C_TACK, 0);
    else
        WR(I2C_TACK, TACK_CNT(c->wr_bytes) | (g_pec_on ? TACK_PEC : TACK_LAST));
}
```

- The example handles only the command code byte. A production driver keeps a state variable to tell the command code from the byte count of a block write (step 3b).
- With N = 0 and PEC, write `TACK = 0x0002`: the next byte is the PEC.
- A read command has no further written byte after the command code: `wr_bytes = 0` and the controller sends the Sr immediately. Declaring `PEC` then has no effect.
- PMBus requires commands to be executed at the STOP (Group Command), so step 4 applies to every write command.
- The time from `TACK_REQ` to the write of `TACK` counts towards the 25 ms limit of tLOW:TEXT.
- The function above reads `TACK`, decides and writes in one go, so the decision is always based on the byte that is held. If the command table lookup is moved out of the ISR, check again before the write as described in section 2.23.

The two functions below carry out steps 3c and 4. They replace `tgt_handle_trx()` and `tgt_fill_ttx()` in the ISR of section 4.14.3; `tgt_read_done()` is not needed, because hardware drops the surplus bytes of TTX (`TTX_ACLR = 1`).

```c
static uint8_t  smb_rx[1 + 1 + 255];        /* command code, byte count, data */
static unsigned smb_rx_n;                   /* bytes received in this packet, without the PEC */
static bool     smb_rx_wr;                  /* the open packet is a write to the IP */
static uint8_t  smb_tx[1 + 255];            /* answer: byte count, data */
static unsigned smb_tx_n, smb_tx_i;         /* length of the answer; entries already loaded into TTX */

/* Application layer. smb_build_answer: fill tx for this command and return the number of bytes, without the PEC.
 * smb_execute: check the length, then execute the write command. */
unsigned smb_build_answer(const uint8_t *rx, unsigned n, uint8_t *tx);
void     smb_execute(const uint8_t *rx, unsigned n);

static void smb_tgt_handle_trx(void)
{
    while (!(RD(I2C_STATUS) & ST_TRX_EMPTY)) {
        uint32_t e = RD(I2C_TRXDATA), tag = (e >> 8) & 3u;
        uint8_t  d = (uint8_t)e;

        if (tag == TAG_START || tag == TAG_RSTART) {
            if (d & 1u) {                                       /* read: the answer depends on the command code */
                smb_tx_n  = smb_build_answer(smb_rx, smb_rx_n, smb_tx);
                smb_tx_i  = 0;
                smb_rx_wr = false;                              /* nothing to execute at the STOP */
            } else {                                            /* new packet, also after an Sr (Group Command) */
                smb_rx_n  = 0;
                smb_rx_wr = (d != 0x00);                        /* 0x00: general call, not a command for the IP */
            }
        } else if (tag == TAG_DATA) {
            if (smb_rx_wr && !(e & TRX_PEC) && smb_rx_n < sizeof smb_rx)
                smb_rx[smb_rx_n++] = d;                         /* only store; TRX_PEC marks the PEC byte */
        } else {                                                /* end entry */
            if (smb_rx_wr && d == 0x00 && smb_rx_n != 0 && (!g_pec_on || (e & TRX_PEC)))
                smb_execute(smb_rx, smb_rx_n);                  /* STOP received and PEC correct */
            smb_rx_wr = false;                                  /* every other packet is dropped */
            smb_rx_n  = 0;
        }
    }
}

/* Load the answer. With a PEC, its entry comes after the last data byte; without a PEC, the last byte has LAST. */
static void smb_tgt_fill_ttx(void)
{
    unsigned total = smb_tx_n + (g_pec_on ? 1u : 0u);

    while (smb_tx_i < total && !(RD(I2C_STATUS) & ST_TTX_FULL)) {
        if (smb_tx_i == smb_tx_n)
            WR(I2C_TTXDATA, TTX_PEC);                           /* 0x200: hardware sends the PEC */
        else
            WR(I2C_TTXDATA, smb_tx[smb_tx_i] | (smb_tx_i + 1u == total ? TTX_LAST : 0u));
        smb_tx_i++;
    }
}
```

- A packet with a wrong PEC is never executed: the target NACKs the PEC byte, `PEC_ERR` is set, and the end entry has `PEC = 0`.
- An answer longer than the TTX FIFO is loaded in several rounds: the target sets `TX_REQ` again when TTX is empty.
- `smb_build_answer()` must return at least 1 byte. For a direct read without a command code (Receive Byte), `n` is 0.
- If the device has several addresses and one Group Command can contain a packet for each of them, use one buffer per address and execute all commands at the STOP. The PEC result of the earlier packet is in the `TAG = 11` entry (section 2.22.4).

<a id="s4-23"></a>

## 4.23 Alert Response Address

**Target requesting service:** write `SMB_ALERT = 1` and wait for `ARA_DONE`. To withdraw the request, write `SMB_ALERT = 0`.

**Controller servicing the requests:**

```c
/* Call periodically, or when the SMBALERT# pin reports a request (below).
 * Do not call it from an ISR: it polls (4.8). */
void smb_alert_service(void)
{
    uint8_t b;
    for (int i = 0; i < 128; i++) {                 /* SMBus has at most 128 addresses */
        if (i2c_xfer(0x0C, NULL, 0, &b, 1) != 0)    /* section 4.8; CMD = 0x119, 0xE00 */
            break;                                  /* NACK: no request left; -1: controller in use */
        device_service(b >> 1);                     /* remove the cause in the device */
    }
}
```

For devices that support a PEC with the ARA, the command sequence is `0x00119`, `0x00400`, `0x02E00`.

**Using the SMBALERT# pin** (section 2.35):

| Role | Operation |
|---|---|
| Target | At initialization: add `SMB_ALERT_OE` to the value written to `SMB_CTRL` in section 4.19. For each request: write `SMB_ALERT = 1`. Hardware pulls the line, answers the ARA, releases the line and then reports `ARA_DONE` |
| Controller | At initialization: call `smb_alert_init()` before setting `CTRL.EN = 1`. In the ISR: call `smb_alert_isr()`. In a task: call `smb_alert_task()` |

```c
static volatile bool g_alert_req;                   /* a request has not been served yet */

/* Call while CTRL.EN = 0: if the line is already low, the flag is set as soon as the IP is enabled */
void smb_alert_init(void)
{
    if (RD(I2C_PARAM) & PARAM_SMBUS_SUP)
        WR(I2C_SMB_APIN, APIN_IE | APIN_ALERT);     /* 0x101: clear the old flag, enable the interrupt */
}

/* Call in the ISR of irq_o or irq_ctrl_o (4.14.3): this source is not in INTR_STAT */
void smb_alert_isr(void)
{
    uint32_t a = RD(I2C_SMB_APIN);
    if ((a & APIN_IE) && (a & APIN_ALERT)) {
        WR(I2C_SMB_APIN, APIN_IE | APIN_ALERT);     /* clear the flag before reading the ARA */
        g_alert_req = true;
    }
}

/* Call periodically from a task, or when smb_alert_isr() wakes it */
void smb_alert_task(void)
{
    if (!g_alert_req) return;
    g_alert_req = false;
    smb_alert_service();
    if (RD(I2C_SMB_APIN) & APIN_LINE)               /* a request is left, or the controller is in use */
        g_alert_req = true;
}
```

- The flag `ALERT` is cleared **before** the ARA is read. A device that pulls the line while the controller reads the ARA is therefore not missed.
- After a target has released the line, the pull-up needs some time to raise it. During that time `LINE` is still 1 and the next ARA read receives a NACK; this is normal.
- If `LINE` stays 1 and the ARA is always NACKed, a device pulls the line but does not respond. After a few attempts, write `SMB_APIN = 0` to disable the interrupt and report the error.
- In Ultra Fast-mode there is no ARA. The controller software itself knows what to do on `ALERT`, and the target software writes `SMB_ALERT = 0` when the request has been served.
- Wake-up on SMBALERT#: section 4.27.

<a id="s4-24"></a>

## 4.24 ARP in the target role

1. While `EN = 0`: write `UDID0`–`UDID3`, `SMB_CTRL.SMBUS = 1`, `ARP_CTRL` (for example `0x3`: assignable address), and `TADDR` = the stored address (PTA device) or 0. Once `EN = 1`, hardware owns `ADDR0`; to set the address by software, disable the IP first (section 2.29.3).
2. Set `EN` and `TGT_EN`, and enable `INTR_EN.ARP`.
3. On each `ARP` event: read `ARP_STAT`, then write back the bits [12:8] just read to clear them. `ASSIGN = 1`: the new address is in `ARP_STAT.ADDR`; store it for a PTA device. `RST = 1` with `AV = 0`: the device no longer has an address.
4. (Optional) After power-up, send a Host Notify to `0x08` to tell the ARP controller that a new device is present.

Software does not handle the individual bytes of ARP commands. ARP transactions write nothing to TRX and do not set `TADDR`.

<a id="s4-25"></a>

## 4.25 Recovery after an SMBus timeout

```text
SCL_TOUT / TEXT_TOUT / CEXT_TOUT  (TOUT_STOP = 1)
    -> wait for CMPL, or for a second SCL_TOUT
    -> ctrl_cmd(CTRL_CMD_FLUSH)        (unlocks the CMD FIFO)
SDA_TOUT, or SDA low without a transaction
    -> to drop a transfer that waits for the bus: stop the writer (CMD_THR, DMA), then ctrl_drop_wait()
       (otherwise it is sent as soon as the bus is free, 2.8.12)
    -> clear CSTAT.BC_FAIL and INTR_STAT.BUSCLR_DONE
    -> ctrl_cmd(CTRL_BUSCLR)           (BC_RST = 1: continues with an SMBus reset on failure)
    -> wait for CTRL.BUSCLR = 0        (stays 1 until the SMBus reset has ended as well)
    -> check BUSCLR_DONE = 1           (0: the command was refused)
    -> CSTAT.BC_FAIL = 1: the bus clear and the SMBus reset have both failed, the bus is still
       stuck; power-cycle or reset the external device
SCL low forever  (SCL_TOUT twice)
    -> BUSMON.SCL_OE = 0 means that the IP is not holding SCL: only the external device can free it
```

A bus clear with `BC_EARLY = 1` already includes a second round with all nine pulses (section 2.27.1), so software does not repeat it as in section 4.16. `BC_FAIL` gives the result of the whole command: nine pulses that fail are not reported when the SMBus reset that follows frees the bus.

<a id="s4-26"></a>

## 4.26 Long read with two DMA channels

Example: read 200 bytes from target `0x5A`, starting at register `0x10`. `BLK` = 8 needs `FIFO_DEPTH` ≥ 8. `0x4E00 + N` is valid for N = 1 to 255; for 256 bytes write `0x4E00`.

| Step | Operation | Address | Value | Reason |
|---|---|---|---|---|
| 1 | `DMA_BLK`, `DMA_CTRL` | `0x078`, `0x074` | `0`, `0x01` | Channel 0: `SEL` = CMD |
| 2 | `DMA1_BLK`, `DMA1_CTRL` | `0x0C4`, `0x0C0` | `8`, `0x13` | Channel 1: `SEL` = CRX, `PFC` = 1, BLOCK of 8 |
| 3 | DMAC channel B: `CRXDATA` → memory, at most 200 elements | | | The IP signals the last element |
| 4 | DMAC channel A: memory → `CMD`, 4 words | `0x01C` | `0x1B4`, `0x010`, `0x1B5`, `0x4EC8` | `0x4E00 + 200`: `CNT`, `READ`, `NACK`, `STOP` |
| 5 | Wait for `CMPL`, or for `CSTAT` ≠ 0 with `STATUS.CTRL_ACTIVE` = 0 | `0x008`, `0x038` | | If the target does not answer its address, channel 1 never reaches `DONE`; for this reason, do not wait for the DMA first |
| 6 | Read `CSTAT` | `0x038` | 0 = success | |
| 7a | `CSTAT` = 0: wait for `DMA1_STAT.DONE` | `0x0C8` | | The last elements can still be moving. `CXFER.BYTES` = 200 |
| 7b | `CSTAT` ≠ 0: stop both DMAC channels, `CLR` both channels, wait for `BUSY` = 0 | `0x074`, `0x0C0` | `0x08`, `0x08` | Withdraws pending requests |
| 7c | `CSTAT` ≠ 0, then: `CTRL` = configuration + `0x300` | `0x000` | `CRX_FLUSH`, `CMD_FLUSH` | Drops the partial data, unlocks the CMD FIFO |

For a long write with `CNT`, the DMAC copies the commands with 32-bit accesses and then the raw data with **8-bit** accesses from a byte buffer. Memory does not need one word per byte as in section 4.17.2. The change of access width needs **two DMAC descriptors** (linked commands):

| Descriptor | Copies | Last response to the IP |
|---|---|---|
| 1 | The commands, 32-bit | `OKAY`. It must **not** be `LAST_OKAY`: that response ends the IP channel (`EN` = 0, `DONE` = 1) before the data has moved |
| 2 | The raw data, 8-bit | `LAST_OKAY` |

If the DMAC always answers `LAST_OKAY` at the end of a descriptor, let the CPU write the few commands and use DMA only for the raw data.

<a id="s4-27"></a>

## 4.27 Sleep and wake-up

In this sequence `PCLK` stops, `I2C_CLK` runs, and the IP wakes the system when it is addressed. It requires an IP with two clocks (`PARAM.ASYNC_SUP = 1`) and an SCL period of at least 8 `PCLK` cycles, that is `PCLK` ≥ 8 MHz in Fm+ and ≥ 3.2 MHz in Fm (section 2.19.1).

```c
/* Value of SF_CTRL in use, set by sf_setup() of 4.29.1. Not read back from the IP */
static uint32_t g_sf_ctrl;

/* Switch the clock ratio monitor on or off around a PCLK stop. Only with SAFETY_LVL >= 1. */
void sf_clk_mon(int on)
{
    WR(I2C_SF_KEY, SF_KEY_OPEN);
    WR(I2C_SF_CTRL, on ? g_sf_ctrl : (g_sf_ctrl & ~SF_CTRL_CLK_EN));
    WR(I2C_SF_KEY, 0u);
}

/* Returns 0 if the system can sleep, -1 if there is still work to do. SAFETY_LVL >= 1: call
 * sf_clk_mon(1) after a return value of -1 and after wake-up. */
int i2c_prepare_sleep(void)
{
    uint32_t st;

    if (!ctrl_is_idle(RD(I2C_STATUS))) return -1;
    if (PARAM_SAFETY_LVL(RD(I2C_PARAM)) != 0u) sf_clk_mon(0);   /* step 1 */
    WR(I2C_WAKE_CTRL, WAKE_ADDR);                               /* step 2 */
    WR(I2C_WAKE_STAT, WAKE_ALL);                                /* step 3 */
    while (RD(I2C_STATUS) & ST_CFG_BUSY)                        /* step 4 */
        if (RD(I2C_CLKMON) & CLKMON_STALL) return -1;
    (void)RD(I2C_STATUS);                                       /* step 5 */
    st = RD(I2C_STATUS);
    if ((st & ST_TGT_ACTIVE) || !ctrl_is_idle(st)) return -1;
    if (RD(I2C_INTR_STAT) & g_intr_en & I2C_INTR_EVENT_MASK) return -1;   /* step 6 */
    return 0;
}
```

| Step | Operation | Reason |
|---|---|---|
| 1 | Wait until the controller is completely idle: `CTRL_ACTIVE = 0`, `CTRL_WAIT = 0`, `CMD_EMPTY = 1`. Drop commands that need not be sent any more according to section 2.8.5. Empty TRX. Disable both DMA channels and wait until `BUSY = 0`. Enable `INTR_EN.TADDR`. `SAFETY_LVL` ≥ 1: open the lock, clear `SF_CTRL.CLK_EN`, close the lock | Conditions of section 2.16.1. A `PCLK` that stops while `CLK_EN = 1` would be reported as `CLK_RATIO` and put the IP in the safe state (section 2.34.5) |
| 2 | Write `WAKE_CTRL = 0x1` (`ADDR`) | Set first, so that there is no gap. Add `0x8` (`SMB`) only when the CPU must also wake up for ARA or ARP traffic. If the IP is the controller and must wake up on SMBALERT#, add `0x10` (`ALERT`) together with `SMB_APIN.IE = 1` |
| 3 | Write `WAKE_STAT = 0x1F` | Clears old causes |
| 4 | Wait until `STATUS.CFG_BUSY = 0` | The clear has taken effect on the I2C side. From here on, every new address match raises `wakeup_o` |
| 5 | Read `STATUS` twice and use the second value. If `TGT_ACTIVE = 1`, `CTRL_ACTIVE = 1`, `CTRL_WAIT = 1` or `CMD_EMPTY = 0`, do not sleep | Step 3 may have cleared a match that happened just before it. A command that has just left the FIFO can make a single read wrongly show an idle controller; the second read does not |
| 6 | Read `INTR_STAT` and look only at the events enabled in `INTR_EN`. With source `ALERT`, read `SMB_APIN` too. If an event is set or `LINE = 1`, let the ISR handle it and start again from step 1 | A short transaction may have ended before step 5. Nothing clears an event whose interrupt is disabled, such as `HS_DET`; if those events counted, the system would never sleep |
| 7 | The SoC stops `PCLK` **only when** `wakeup_o = 0` | `wakeup_o` is a level, so a match that occurs while the clock is being stopped is not missed either |
| 8 | Address match → `wakeup_o = 1` → the SoC restarts `PCLK` → `TADDR` interrupt | The target stretches SCL while it waits for software |
| 9 | The ISR reads `WAKE_STAT`, handles the transaction and writes `WAKE_STAT = 0x1F`. `SAFETY_LVL` ≥ 1: when `PCLK` is back at its normal frequency, set `SF_CTRL.CLK_EN` again | `WAKE_STAT` must be clear before the next sleep. The clock window is correct only with the `PCLK` frequency for which `SF_CLKLIM` was computed |

Steps 4, 5 and 6 are all necessary; without one of them, the system can sometimes miss a transaction and stay asleep.

While the CPU wakes up, the target stretches SCL whenever it needs software (TTX empty or TRX full). The total wake-up time must be below the SMBus limit of 25 ms.

<a id="s4-28"></a>

## 4.28 When `I2C_CLK` is not running

This applies when `PARAM.ASYNC_SUP = 1`. Program it once after reset: a time limit longer than one normal handshake, the background check, and the interrupt enable. While `CTRL.EN = 1`, the hardware then finds a lost clock within `32 × LIM` `PCLK` cycles by itself (section 2.19.5); software does not need to poll.

```c
/* f_pclk_max_hz: highest frequency at which PCLK can run.
 * LIM = ceil((FIFO_DEPTH + TFIFO_DEPTH + 24) * f_pclk / f_i2c / 16) + 1
 * FIFO depths: a write may have to wait until hardware has flushed both CMD and TTX,
 * one entry per I2C_CLK cycle (2.19.2). */
uint32_t i2c_clkmon_value(uint32_t f_pclk_max_hz, uint32_t f_i2c_hz)
{
    uint32_t p   = RD(I2C_PARAM);
    uint64_t n   = PARAM_FIFO_DEPTH(p) + PARAM_TFIFO_DEPTH(p) + 24u;
    uint64_t d   = 16ull * f_i2c_hz;
    uint64_t lim = (n * f_pclk_max_hz + d - 1u) / d + 1u;
    if (lim > 0xFFFFu) lim = 0xFFFFu;
    return CLKMON_BG_EN | CLKMON_LIM(lim);
}

void i2c_clkmon_init(uint32_t f_pclk_max_hz, uint32_t f_i2c_hz)
{
    WR(I2C_CLKMON, i2c_clkmon_value(f_pclk_max_hz, f_i2c_hz));
    intr_unmask(I2C_INTR_CLK_LOST);
}

/* Test the clock at one point in time, for example while EN = 0, when the background check is off.
 * Returns 0 if the clock runs. */
int i2c_clk_check(void)
{
    if (RD(I2C_CLKMON) & (CLKMON_LOST | CLKMON_STALL)) return -1;   /* the write below would fault */
    WR(I2C_WAKE_STAT, 0u);                        /* clears nothing, never locked, only creates a handshake */
    while (RD(I2C_STATUS) & ST_CFG_BUSY)
        if (RD(I2C_CLKMON) & (CLKMON_LOST | CLKMON_STALL)) return -1;   /* the ISR may have cleared LOST */
    return 0;
}

/* Clear LOST. Writes only byte 3, so it is accepted while the configuration lock is closed (2.34.8). */
void i2c_clkmon_clear(void)
{
    WR8(I2C_CLKMON + 3u, CLKMON_LOST >> 24);
    WR(I2C_INTR_STAT, I2C_INTR_CLK_LOST);
}
```

Example: `PCLK` up to 200 MHz, `I2C_CLK` = 50 MHz, two FIFOs of depth 16 → `LIM` = 15, write `CLKMON = 0x0001_000F`; two FIFOs of depth 32 → `LIM` = 23, write `0x0001_0017`. With a `LIM` smaller than the formula, the IP can report a lost clock although the clock is running. The reset value `0x0100` is sufficient while f_PCLK is at most 72 times (FIFOs of depth 16) or 46 times (depth 32) f_I2C_CLK. Software always restarts `I2C_CLK` before it writes registers (section 2.16.3), so `LIM` does not include the clock start-up time.

On `INTR_STAT.CLK_LOST`, or on a bus error when the CPU writes an IP register and `CLKMON.LOST = 1`:

| Step | Operation |
|---|---|
| 1 | Read `CLKMON`. `STALL = 1`: the clock is still not running. `STALL = 0`: the clock was lost for a while and runs again |
| 2 | Ask the SoC clock controller to restore `I2C_CLK`; wait for `STALL = 0` |
| 3 | Clock restored: clear `CLKMON.LOST` and `INTR_STAT.CLK_LOST` (`i2c_clkmon_clear()`), perform a soft reset (section 4.18.1) and initialize the IP again (section 4.4). Writes that received `PSLVERR` had no effect and must be repeated |
| 4 | Clock not restored: hardware reset of both `PRESETn` and `I2C_RSTn`. The asynchronous reset releases SCL and SDA without a clock |

<a id="s4-29"></a>

## 4.29 Using the safety functions

This section applies when `PARAM.SAFETY_LVL` is at least 1. Section 2.34 describes how each mechanism works; Appendix E.7 lists what software and the SoC must do.

### 4.29.1 Initialization

| Step | Operation | Address | Value | Reason |
|---|---|---|---|---|
| 1 | Check `PARAM.SAFETY_LVL` | `0x0F8` | `[18:17]` ≥ required level | An IP without safety mechanisms runs normally, so only a check reveals it |
| 2 | Configure the IP as in section 4.4, steps 1 – 13. Also write the configuration registers that section 4.4 does not change, with their reset values | | Table `I2C_CFG_TAB` below | Before the lock is closed. `EN` stays 0. The same table serves start-up, recovery and the periodic comparison |
| 3 | Open the lock: `SF_KEY` | `0x104` | `0x5AFE_12C0` | Section 2.34.8 |
| 4 | `SF_WDG`, `SF_PAD`, `SF_CLK`, `SF_CLKLIM` | `0x124`–`0x130` | See the table below | The limits must match the real clocks and bus |
| 5 | `SF_FEN`, `SF_SEN`, `SF_IEN` | `0x114`–`0x11C` | System dependent | The reset values of the first two registers suit most systems |
| 6 | Clear `SF_FSTAT` and `SF_STAT` | `0x10C`, `0x13C` | `0xFFFF_FFFF`, `0x0000_000D` | Also clears `RSTF`: from here on, `RSTF = 1` means that the IP has been reset |
| 7 | `CLKMON` | `0x0D8` | `0x0001_0000` + `LIM` | `BG_EN = 1`; `LIM` is calculated as in section 4.28 and is a constant of the software. Do not read, modify and write it back: if `LIM` is wrong, the write keeps the wrong value and gives it correct parity. Skip when `ASYNC_CLK = 0` |
| 8 | Self-test | | | Section 4.29.2. The lock is still open after the test; **repeat steps 2 and 4–7**. The test leaves `SF_SEN = 0` (the IP would never enter the safe state) leaves the IP in the safe state, and has changed `INTR_EN`, `TADDR`, `TCFG`, `SMB_CTRL`, `SF_CECNT` and `SF_WDG` |
| 9 | `SF_CTRL` | `0x108` | `0x0000_013C` | Enables the bus checker, pin monitor, watchdog and clock monitor, and locks the configuration. Add `0x1` if the APB has check signals and `0x2` if the DMA has them |
| 10 | Close the lock: `SF_KEY` | `0x104` | 0 | |
| 11 | Read back and compare all configuration registers | | | Detects a lost write |
| 12 | Enable the IP | `0x000` | `EN = 1` | `CTRL` is not locked |

**Computing the limits.** Example: `I2C_CLK` = 100 MHz, `PCLK` = 200 MHz, Fast-mode Plus, LAT = 8, SCL can be held for at most 25 ms on the bus, allowed clock deviation 2 %:

| Field | Formula | Example |
|---|---|---|
| `SF_WDG.VAL` | ⌈t × f_I2C_CLK / 256⌉, with t longer than the longest SCL hold | t = 30 ms: 11719 = `0x2DC7` |
| `SF_PAD.LIM_FS` | Section 2.34.4 | 24 to 49: use 36 |
| `SF_CLK.WIN` | Any value; longer is more accurate | 2048 |
| `SF_CLKLIM` | Section 2.34.5, N = 1024 | `MIN` = 1000, `MAX` = 1048: `0x0418_03E8` |

```c
typedef struct {
    uint32_t wdg;                    /* SF_WDG.VAL, in units of 256 I2C_CLK cycles */
    uint8_t  pad_fs, pad_hs;         /* SF_PAD, in I2C_CLK cycles */
    uint8_t  ce_thr;                 /* SF_CECNT.THR */
    uint16_t win, clk_min, clk_max;  /* SF_CLK, SF_CLKLIM */
    uint32_t fen, sen, ien;          /* same bits as SF_FSTAT */
    uint32_t ctrl;                   /* SF_CTRL, for example 0x13C */
} sf_cfg_t;

typedef struct {
    uint16_t off;
    uint16_t dyn;                    /* 1: changed by the driver at run time; compare only after writing */
    uint32_t need;                   /* PARAM bit of the block that holds the register; 0: always present */
    uint32_t mask;                   /* read/write bits */
    uint32_t val;                    /* value used in operation */
} sf_item_t;

/* EVERY configuration register, including those of unused functions (written with the reset value).
 * Example: as in 4.4, I2C_CLK = 100 MHz, PCLK = 200 MHz, two FIFOs of depth 16. */
#define ALL 0xFFFFFFFFu
static const sf_item_t I2C_CFG_TAB[] = {
    { I2C_TIM_SCL,    0, 0,               ALL,         0x00640087u },
    { I2C_TIM_STA,    0, 0,               ALL,         0x003C003Cu },
    { I2C_TIM_STO,    0, 0,               ALL,         0x0082003Cu },
    { I2C_TIM_DAT,    0, 0,               ALL,         0x0028001Eu },
    { I2C_HS_TIM_SCL, 0, 0,               ALL,         0x00050011u },
    { I2C_HS_TIM_STA, 0, 0,               ALL,         0x00100010u },
    { I2C_HS_TIM_STO, 0, 0,               0x0000FFFFu, 0x00000010u },
    { I2C_HS_TIM_DAT, 0, 0,               ALL,         0x00090001u },
    { I2C_FILTER,     0, 0,               0x0000FFFFu, 0x00000105u },
    { I2C_TIMEOUT,    0, 0,               0x80FFFFFFu, 0x803567E0u },
    { I2C_BUSIDLE,    0, 0,               0x0000FFFFu, 0x0000157Cu },
    { I2C_RECOV,      0, 0,               0xFFFF007Fu, 0x36EF0058u },
    { I2C_FIFO_CTRL,  0, 0,               0x3F3F3F3Fu, 0x07000700u },
    { I2C_TADDR,      0, 0,               0x0000FFFFu, 0x000000BAu },
    { I2C_TADDR2,     0, 0,               0x0000FFFFu, 0x00000000u },
    { I2C_TMASK,      0, 0,               0x7F7F7F7Fu, 0x00000000u },
    { I2C_TADDR10,    0, 0,               0x000083FFu, 0x00000000u },
    { I2C_TCFG,       0, 0,               0x0000FFFFu, 0x00000081u },
    { I2C_HSCFG,      0, 0,               0x00000007u, 0x00000001u },
    { I2C_DEVID,      0, 0,               0x00FFFFFFu, 0x00000000u },
    { I2C_BUSMON,     0, 0,               0x00000700u, 0x00000600u },
    { I2C_CLKGATE,    0, 0,               0x00000001u, 0x00000000u },
    { I2C_CLKMON,     0, PARAM_ASYNC_SUP, 0x0001FFFFu, CLKMON_BG_EN | CLKMON_LIM(8) },
    { I2C_SMB_CTRL,   0, PARAM_SMBUS_SUP, 0x00FF00F7u, 0x00FF0000u },
    { I2C_SMB_TLOW,   0, PARAM_SMBUS_SUP, ALL,         0x0DBB249Fu },
    { I2C_SMB_ALERT,  1, PARAM_SMBUS_SUP, 0x00000001u, 0x00000000u },
    { I2C_SMB_APIN,   1, PARAM_SMBUS_SUP, 0x00000100u, 0x00000000u },
    { I2C_ARP_CTRL,   0, PARAM_ARP_SUP,   0x00007F0Fu, 0x00000000u },
    { I2C_UDID0,      0, PARAM_ARP_SUP,   ALL,         0x00000000u },
    { I2C_UDID1,      0, PARAM_ARP_SUP,   ALL,         0x00000000u },
    { I2C_UDID2,      0, PARAM_ARP_SUP,   ALL,         0x00000000u },
    { I2C_UDID3,      0, PARAM_ARP_SUP,   ALL,         0x00000000u },
    { I2C_DMA_CTRL,   1, PARAM_DMA_SUP,   0x00000037u, 0x00000000u },
    { I2C_DMA_BLK,    1, PARAM_DMA_SUP,   0x0000003Fu, 0x00000000u },
    { I2C_DMA1_CTRL,  1, PARAM_DMA2_SUP,  0x00000037u, 0x00000000u },
    { I2C_DMA1_BLK,   1, PARAM_DMA2_SUP,  0x0000003Fu, 0x00000000u },
    { I2C_WAKE_CTRL,  1, 0,               0x0000001Fu, 0x00000000u },
    { I2C_UFMCFG,     0, 0,               0x00000001u, 0x00000000u },
};
#define CFG_N (sizeof I2C_CFG_TAB / sizeof I2C_CFG_TAB[0])

/* Steps 2 and 7. Call with CTRL.EN = 0 and the lock open.
 * A write to an absent block is ignored without an error (1.4.1). */
void i2c_config(void)
{
    for (unsigned i = 0; i < CFG_N; i++)
        WR(I2C_CFG_TAB[i].off, I2C_CFG_TAB[i].val);
    WR(I2C_CSTAT, CSTAT_ALL);
    WR(I2C_INTR_STAT, I2C_INTR_EVENT_MASK);
    intr_set_en(INIT_INTR_EN | I2C_INTR_CLK_LOST);
}

/* Steps 4 and 5; the lock is open */
static void sf_write(const sf_cfg_t *c)
{
    WR(I2C_SF_WDG, c->wdg);
    WR(I2C_SF_PAD, ((uint32_t)c->pad_hs << 8) | c->pad_fs);
    WR(I2C_SF_CLK, c->win);
    WR(I2C_SF_CLKLIM, ((uint32_t)c->clk_max << 16) | c->clk_min);
    WR(I2C_SF_CECNT, (uint32_t)c->ce_thr << 8);
    WR(I2C_SF_FEN, c->fen);
    WR(I2C_SF_SEN, c->sen);
    WR(I2C_SF_IEN, c->ien);
}

/* Steps 3-6, 9 and 10. Call with CTRL.EN = 0, right after i2c_config().
 * Used at start-up and during recovery. 0 = done. */
int sf_setup(const sf_cfg_t *c, unsigned need_lvl)
{
    if (PARAM_SAFETY_LVL(RD(I2C_PARAM)) < need_lvl) return -1;
    WR(I2C_SF_KEY, SF_KEY_OPEN);
    sf_write(c);

    /* Clear after writing the configuration: a register parity fault ends only when the register is rewritten.
     * SAFE can be cleared only after the clear of SF_FSTAT has reached the I2C_CLK side, so try a few times. */
    WR(I2C_SF_FSTAT, 0xFFFFFFFFu);
    for (int i = 0; i < 4; i++) {
        WR(I2C_SF_STAT, SF_STAT_SAFE | SF_STAT_FLT_I | SF_STAT_RSTF);
        while (RD(I2C_STATUS) & ST_CFG_BUSY)
            if (RD(I2C_CLKMON) & CLKMON_STALL) return -1;
        if ((RD(I2C_SF_STAT) & SF_STAT_ALL) == 0) break;
    }
    if (RD(I2C_SF_STAT) & SF_STAT_ALL) return -1;          /* fault still present: 4.29.3 */

    g_sf_ctrl = c->ctrl;                                   /* 4.27 */
    WR(I2C_SF_CTRL, c->ctrl);
    WR(I2C_SF_KEY, 0u);
    return 0;
}

/* Step 11 (running = false); repeat periodically during operation (running = true).
 * 0 = all registers correct. */
int sf_verify(const sf_cfg_t *c, bool running)
{
    const uint32_t sf[][3] = {
        { I2C_SF_CTRL,   0x0000013Fu, c->ctrl },
        { I2C_SF_FEN,    0x0003FFFFu, c->fen },
        { I2C_SF_SEN,    0x0003FFFFu, c->sen },
        { I2C_SF_IEN,    0x0307FFFFu, c->ien },
        { I2C_SF_CECNT,  0x0000FF00u, (uint32_t)c->ce_thr << 8 },
        { I2C_SF_WDG,    0x0000FFFFu, c->wdg },
        { I2C_SF_PAD,    0x0000FFFFu, ((uint32_t)c->pad_hs << 8) | c->pad_fs },
        { I2C_SF_CLK,    0x0000FFFFu, c->win },
        { I2C_SF_CLKLIM, ALL,         ((uint32_t)c->clk_max << 16) | c->clk_min },
        { I2C_SF_TEST,   0x00000002u, 0u },
    };
    uint32_t p = RD(I2C_PARAM), s;
    int rc = 0;

    for (unsigned i = 0; i < CFG_N; i++) {
        const sf_item_t *t = &I2C_CFG_TAB[i];
        if ((running && t->dyn) || (t->need && !(p & t->need))) continue;
        if ((RD(t->off) & t->mask) != t->val) rc = -1;
    }
    for (unsigned i = 0; i < sizeof sf / sizeof sf[0]; i++)
        if ((RD(sf[i][0]) & sf[i][1]) != sf[i][2]) rc = -1;

    s = cpu_irq_save();                                    /* the ISR also changes these two variables */
    if (RD(I2C_INTR_EN) != g_intr_en || (RD(I2C_CTRL) & 0x1Fu) != g_ctrl_cfg) rc = -1;
    cpu_irq_restore(s);
    return rc;
}

int  sf_self_test(void);                                   /* 4.29.2 */
/* Application layer: stop the DMAC, set g_ctrl_busy = false, return all driver variables to their initial values */
void i2c_drv_reset(void);

/* Steps 1-11. Returns 0: call ctrl_set_cfg() to enable the IP (step 12).
 * Not 0: do not use the IP for safety-related data. */
int sf_start(const sf_cfg_t *c, unsigned lvl)
{
    if (PARAM_SAFETY_LVL(RD(I2C_PARAM)) < lvl) return -1;
    ctrl_set_cfg(0);
    i2c_drv_reset();
    WR(I2C_SF_KEY, SF_KEY_OPEN);
    i2c_config();
    sf_write(c);
    if (sf_self_test() != 0) return -1;
    i2c_config();                                          /* the test has changed TADDR, TCFG, SMB_CTRL, INTR_EN */
    if (sf_setup(c, lvl) != 0) return -1;                  /* writes all SF_* again, leaves the safe state, locks */
    return sf_verify(c, false);
}
```

- **The table must be complete.** A register that is not in the table is not rewritten during recovery (section 4.29.3) and not compared at run time. If one of its bits has flipped, `CFG_PE` never ends.
- **Use constants only.** Do not write back a value that was read from a register: it may already be wrong, and the write would give it correct parity.
- Column `dyn` = 1 is for registers that the driver changes at run time. With ARP, set `dyn` = 1 for `TADDR`, and after a recovery write the assigned address again from a software variable (section 4.24).
- Replace the example values of `DEVID`, `UDID0`–`UDID3`, `CLKMON.LIM` and the timing registers with the real values of the system.
- To repeat the self-test periodically (AoU-S4), stop all transfers and DMA, then call `sf_start()` again. `sf_start()` alone does not satisfy AoU-S4: the tests listed at the end of section 4.29.2 must be added.

### 4.29.2 Self-test

Run the self-test after reset, before the bus is used, and repeat it as required by Appendix E.7. It uses loopback, so external devices see nothing.

| Step | Operation |
|---|---|
| 1 | Tell the fault collector of the SoC that the next faults are intentional, or use this run to test the path to the collector |
| 2 | `CTRL.EN = 0`, open the lock, `SF_SEN = 0` so that an intentional fault does not stop the test. Enable the mechanisms under test in `SF_CTRL` |
| 3 | Level 2: comparator self-test |
| 4 | Inject the faults that need no bus activity, including **every** group of `FSM_PE`: each group has its own checker. Each fault must set the right bit in `SF_FSTAT` and give the right `SF_FFI.ID` and `INFO` |
| 5 | Loopback: transfer a pattern in both directions and compare the contents |
| 6 | Inject the remaining faults, including the four comparisons of `BUS_DAT` and both `ARG` values of `BUS_DRV`, each with one loopback transfer (table in section 2.34.9). Set `SF_WDG.VAL` to a small value, for example 64, to test `WDG_TO` quickly, and leave a transfer unfinished until the watchdog expires |
| 7 | Test the safe state once: restore `SF_SEN`, inject `FSM_PE`; `SF_STAT.SAFE` must be 1 |
| 8 | `CTRL.EN = 0`, `SF_TEST = 0`. Write **every** configuration register again: steps 2 and 4–7 of section 4.29.1, including `SF_SEN` and `SF_WDG`. Read back and compare |

```c
/* Limit of every wait for a report, in reads of a register. It must last longer than 256 x 64 I2C_CLK cycles
 * (WDG_TO), 32 x LIM and 3 x WIN PCLK cycles (CLK_LOST, CLK_RATIO) */
#define SF_WAIT  200000u

/* Wait for the report of fault id, compare SF_FFI with the expected ID and INFO (only the bits in mask),
 * then clear the report. 0 = correct. */
static int sf_check(unsigned id, unsigned info, unsigned mask)
{
    for (uint32_t i = 0; i < SF_WAIT; i++) {
        if (RD(I2C_SF_FSTAT) & (1u << id)) {
            uint32_t f = RD(I2C_SF_FFI);
            int ok = (f & 0x1Fu) == id && (((f >> 8) ^ info) & mask) == 0u;
            WR(I2C_SF_FSTAT, 1u << id);
            WR(I2C_SF_STAT, SF_STAT_FLT_I);
            return ok ? 0 : -1;
        }
    }
    return -1;                                             /* the mechanism did not react */
}

/* Inject a fault that needs no bus activity and check its report. 0 = passed. */
static int sf_inject(unsigned id, unsigned arg, unsigned info)
{
    WR(I2C_SF_INJ, SF_INJ(id, arg));
    return sf_check(id, info, 0xFFu);
}

/* Read TRX up to the end entry and compare the data bytes. 0 = exactly these n bytes. */
static int sf_trx_check(const uint8_t *pat, unsigned n)
{
    unsigned k = 0;
    int rc = 0;

    for (uint32_t i = 0; i < SF_WAIT; i++) {
        if (RD(I2C_STATUS) & ST_TRX_EMPTY) continue;
        uint32_t e = RD(I2C_TRXDATA), tag = (e >> 8) & 3u;
        if (tag == TAG_STOP) return (rc || k != n) ? -1 : 0;
        if (tag != TAG_DATA) continue;
        if (k >= n || (uint8_t)e != pat[k]) rc = -1;
        k++;
    }
    return -1;
}

/* The controller writes two bytes to the target of the same IP and reads two bytes from it.
 * Two bytes, because TRX may have only 4 entries. 0 = all data correct. */
static int sf_lpbk_xfer(void)
{
    static const uint8_t pat[2] = { 0xA5, 0x5A };
    uint8_t buf[2] = { 0, 0 };
    int rc = 0;

    if (i2c_xfer(0x2A, pat, 2, 0, 0) != 0) rc = -1;        /* CMD -> bus -> TRX */
    rc |= sf_trx_check(pat, 2);
    WR(I2C_TTXDATA, pat[0]);
    WR(I2C_TTXDATA, pat[1]);
    if (i2c_xfer(0x2A, 0, 0, buf, 2) != 0) rc = -1;        /* TTX -> bus -> CRX */
    rc |= sf_trx_check(pat, 0);
    if (buf[0] != pat[0] || buf[1] != pat[1]) rc = -1;
    return rc;
}

/* Inject a fault that needs bus activity. The fault is only reported, so the data must still be correct. */
static int sf_inject_xfer(unsigned id, unsigned arg, unsigned info, unsigned mask)
{
    WR(I2C_SF_INJ, SF_INJ(id, arg));
    int rc = sf_lpbk_xfer();
    return rc | sf_check(id, info, mask);
}

/* Steps 5 and 6: everything that needs loopback. p: value of PARAM. Call with CTRL.EN = 0. 0 = passed. */
static int sf_test_loopback(uint32_t p)
{
    int async = (p & PARAM_ASYNC_SUP) != 0u, smbus = (p & PARAM_SMBUS_SUP) != 0u;
    int rc;

    WR(I2C_SF_TEST, SF_TEST_LPBK);
    WR(I2C_TADDR, (1u << 7) | 0x2Au);
    WR(I2C_TCFG, 0u);                                      /* TTX_ACLR = 0: TTX can be loaded before the target is addressed */
    if (smbus) WR(I2C_SMB_CTRL, SMB_SMBUS);                /* both PEC calculations run */
    WR(I2C_SF_CECNT, SF_CECNT_CLR);                        /* THR = 0: no CE_THR while FIFO_CE is tested */
    ctrl_set_cfg(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);

    rc = sf_lpbk_xfer();                                   /* without a fault: correct data, no report */
    if (RD(I2C_SF_FSTAT) & SF_FLT_ANY) rc = -1;

    for (unsigned c = 0; c < (smbus ? 4u : 3u); c++)       /* BUS_DAT: sent, received, clock count, PEC */
        for (unsigned bit = 0; bit < (c == 2u ? 1u : 8u); bit++)
            rc |= sf_inject_xfer(SF_ID_BUS_DAT, (c << 3) | bit, 1u << c, 0x0Fu);
    rc |= sf_inject_xfer(SF_ID_BUS_DRV, 0, 0u, 0x04u);     /* no right to drive: INFO[0] or INFO[1] */
    rc |= sf_inject_xfer(SF_ID_BUS_DRV, 1, 4u, 0x04u);     /* SCL phase too short: INFO[2] */
    rc |= sf_inject_xfer(SF_ID_PAD_SCL, 0, 0u, 0xFFu);
    rc |= sf_inject_xfer(SF_ID_PAD_SDA, 0, 0u, 0xFFu);

    for (unsigned a = 0; a < 128u; a++) {                  /* FIFO_CE: every bit of the four FIFOs */
        WR(I2C_SF_INJ, SF_INJ(SF_ID_FIFO_CE, a));
        if (!(RD(I2C_SF_INJ) & SF_INJ_GO)) continue;       /* this FIFO has no such bit */
        rc |= sf_lpbk_xfer();
        rc |= sf_check(SF_ID_FIFO_CE, a & 3u, 0x07u);
    }
    WR(I2C_SF_CECNT, SF_CECNT_CLR | SF_CECNT_THR(1));      /* the next corrected error reaches the threshold */
    rc |= sf_inject_xfer(SF_ID_FIFO_CE, 0, 0u, 0x07u);
    if (!(RD(I2C_SF_FSTAT) & (1u << SF_ID_CE_THR))) rc = -1;
    WR(I2C_SF_FSTAT, 1u << SF_ID_CE_THR);

    if (async) {
        WR(I2C_SF_INJ, SF_INJ(SF_ID_CDC_ERR, 0));
        WR(I2C_WAKE_STAT, 0u);                             /* a configuration write that changes nothing */
        rc |= sf_check(SF_ID_CDC_ERR, 0u, 0xFFu);
        WR(I2C_SF_INJ, SF_INJ(SF_ID_CDC_ERR, 1));
        (void)sf_lpbk_xfer();                              /* one event is lost: ignore the result */
        rc |= sf_check(SF_ID_CDC_ERR, 1u, 0xFFu);
        rc |= sf_inject(SF_ID_CLK_RATIO, 0, 1);            /* window without an end: count reaches MAX */
        rc |= sf_inject(SF_ID_CLK_RATIO, 1, 0);            /* window too short: count below MIN */
        rc |= sf_inject(SF_ID_CLK_LOST, 0, 0);
        for (uint32_t i = 0; i < SF_WAIT && (RD(I2C_CLKMON) & CLKMON_STALL); i++)
            ;
        i2c_clkmon_clear();                                /* 4.28 */
    }

    ctrl_set_cfg(0);                                       /* SF_WDG can be written only while EN = 0 */
    WR(I2C_SF_WDG, 64u);                                   /* longer than BUSIDLE.IDLE_VAL */
    ctrl_set_cfg(CTRL_EN | CTRL_CTRL_EN | CTRL_TGT_EN);
    WR(I2C_SF_INJ, SF_INJ(SF_ID_WDG_TO, 0));
    WR(I2C_CMD, CMD_ADDR_W(0x2A));                         /* no STOP: the transfer stays unfinished */
    rc |= sf_check(SF_ID_WDG_TO, 0u, 0xFFu);

    ctrl_set_cfg(0);
    ctrl_cmd(CTRL_CMD_FLUSH | CTRL_CRX_FLUSH | CTRL_TTX_FLUSH | CTRL_TRX_FLUSH);
    WR(I2C_SF_TEST, 0u);
    return (rc || (RD(I2C_SF_FSTAT) & SF_FLT_ANY)) ? -1 : 0;
}

/* Step 7: a selected fault must put the IP in the safe state. CTRL.EN = 0 here.
 * SAFE stays 1 until sf_setup() (4.29.1) clears it. */
static int sf_test_safe(void)
{
    int rc;

    WR(I2C_SF_SEN, 1u << SF_ID_FSM_PE);
    rc = sf_inject(SF_ID_FSM_PE, 0, 0);
    for (uint32_t i = 0; !(RD(I2C_SF_STAT) & SF_STAT_SAFE); i++)
        if (i >= SF_WAIT) return -1;
    WR(I2C_SF_SEN, 0u);
    return rc;
}

/* Steps 2-7. Call after the timing (4.4) and the SF_* limits (4.29.1) have been written. 0 = passed.
 * On return SF_SEN = 0, SF_STAT.SAFE = 1 and the lock is open: always continue as sf_start() does (4.29.1). */
int sf_self_test(void)
{
    uint32_t p   = RD(I2C_PARAM);
    uint32_t grp = 0x801FFFFFu;                            /* FSM_PE: groups 0-20 and 31 (2.34.7) */
    int async = (p & PARAM_ASYNC_SUP) != 0u;
    int rc = 0;

    if (!(p & PARAM_SMBUS_SUP)) grp &= ~((1u << 11) | (1u << 19));
    if (!(p & PARAM_DMA_SUP))   grp &= ~(3u << 12);
    if (!(p & PARAM_DMA2_SUP))  grp &= ~(3u << 14);
    if (!async)                 grp &= ~(1u << 20);

    ctrl_set_cfg(0);
    intr_set_en(0u);                                       /* intentional faults must not cause interrupts */
    WR(I2C_SF_KEY, SF_KEY_OPEN);
    WR(I2C_SF_IEN, 0u);
    WR(I2C_SF_SEN, 0u);
    WR(I2C_SF_FSTAT, 0xFFFFFFFFu);
    WR(I2C_SF_CTRL, SF_CTRL_BUS_EN | SF_CTRL_PAD_EN | SF_CTRL_WDG_EN | (async ? SF_CTRL_CLK_EN : 0u));
    if (PARAM_SAFETY_LVL(p) >= 2u) {
        WR(I2C_SF_TEST, SF_TEST_CMP_GO);
        while (!(RD(I2C_SF_TEST) & SF_TEST_CMP_DONE))      /* < 200 cycles */
            if (RD(I2C_CLKMON) & CLKMON_STALL) return -1;
        if (!(RD(I2C_SF_TEST) & SF_TEST_CMP_OK)) rc = -1;
        WR(I2C_SF_TEST, SF_TEST_CMP_DONE);
        rc |= sf_inject(SF_ID_LS_P, 0, 0);
        rc |= sf_inject(SF_ID_LS_CMP, 0, 0);
        if (async) {
            rc |= sf_inject(SF_ID_LS_I, 0, 0);
            rc |= sf_inject(SF_ID_LS_CMP, 1, 0);
        }
    }
    rc |= sf_inject(SF_ID_CFG_PE, I2C_TIM_SCL / 4u, I2C_TIM_SCL / 4u);
    rc |= sf_inject(SF_ID_CFGI_PE, 0, 0);
    for (unsigned g = 0; g < 32u; g++)                     /* each group has its own checker */
        if (grp & (1u << g)) rc |= sf_inject(SF_ID_FSM_PE, g, g);
    for (unsigned a = 0; a < 8u; a++) {                    /* write and read pointers of the four FIFOs */
        WR(I2C_SF_INJ, SF_INJ(SF_ID_FIFO_UE, 0x80u | a));
        rc |= sf_check(SF_ID_FIFO_UE, 4u | (a & 3u), 0x07u);
    }
    if (async) {
        for (unsigned a = 2; a < 6u; a++)                  /* the four handshake signals */
            rc |= sf_inject(SF_ID_CDC_ERR, a, a);
        rc |= sf_inject(SF_ID_RST_ERR, 0, 0);
        rc |= sf_inject(SF_ID_RST_ERR, 1, 1);
    }
    rc |= sf_test_loopback(p);
    rc |= sf_test_safe();
    return rc ? -1 : 0;
}
```

With Fast-mode timing the example takes about 20 ms, most of it for `FIFO_CE`. `sf_inject(SF_ID_LS_P, …)` and `sf_inject(SF_ID_LS_I, …)` test one bit; the comparator self-test (`CMP_GO`) covers all the others.

**The example is not complete.** It leaves out the tests below, because they need functions of the system. AoU-S4 is met only when the application adds the ones that exist in its configuration.

| Fault | Test to add | Why it is not in the example |
|---|---|---|
| `APB_PE` (only with `APBCHK_EN = 1`) | Inject, then make one access to any register except `SF_INJ` | The access returns `PSLVERR`, which most CPUs take as a bus fault: the fault handler must expect it |
| `FIFO_UE` with `ARG[7] = 0`, CRX and TRX | Inject, run one loopback transfer, read the FIFO | As above: the read returns `PSLVERR` |
| `FIFO_UE` with `ARG[7] = 0`, CMD and TTX | Inject, write one entry, wait for the report, then `CTRL.EN = 0` and flush the FIFO | The transfer never ends, because the entry is not used: `i2c_xfer()` cannot be called |
| `LOCK_ERR` | Close the lock and write `SF_WDG` | As for `APB_PE` |
| `DMA_PE` (only with `DMACHK_EN = 1`) | Inject, then run one DMA transfer on each channel | Needs the DMAC driver |
| `sf_fault_p_o`, `sf_fault_i_o`, `sf_irq_o`, `sf_ce_o` | Check that one injected fault arrives at the fault collector and at the interrupt controller | These blocks are outside the IP |

A failed self-test is a permanent fault: do not use the IP for safety-related data, and report the fault to the system.

### 4.29.3 Fault handling

| Step | Operation |
|---|---|
| 1 | Read and save `SF_FFI`, `SF_FSTAT` and `SF_STAT`. Discard the data of the current transfer, and of the previous one if it has not been checked yet (section 4.29.4) |
| 2 | `CTRL.EN = 0` |
| 3 | Recover according to the table below |
| 4 | Clear `SF_FSTAT`, then `SF_STAT.SAFE` and `FLT_I`. Read back: `SAFE`, `FLT_P` and `FLT_I` must all be 0 |
| 5 | Compare the complete configuration, set `EN` and repeat the transfer |
| 6 | If the same fault returns after a recovery, treat it as permanent: keep `EN = 0` and report it to the system |

| First fault (`SF_FFI.ID`) | Usual cause | Recovery |
|---|---|---|
| `LS_P`, `LS_I`, `LS_CMP`, `RST_ERR` | Fault in the logic or the comparator, or an unintended reset | Request a hardware reset of **both** domains from the SoC, then initialize again |
| `CFG_PE`, `CFGI_PE`, `FSM_PE`, `CDC_ERR`, `FIFO_UE` | Flipped bit | Soft reset (section 4.18.1), then open the lock and rewrite **all** configuration registers, including `CLKMON` and `SF_*`, from the table of constants in section 4.29.1 |
| `BUS_DRV` | Fault in the bus driving logic or in the SCL phase counter | As in the previous row |
| `BUS_DAT` | Noise on the wires, a data path fault, or a fault in the PEC block (`INFO[3]`) | Repeat the transfer; if it occurs repeatedly, run section 4.29.2 |
| `PAD_SCL`, `PAD_SDA` | Broken pad, shorted line, `SF_PAD` too small | `EN = 0`, open the lock if `CFG_LOCK = 1`, check the lines with direct control (section 4.16), close the lock |
| `WDG_TO` | CPU or DMA does not supply commands; stuck bus; stuck IP | Bus clear (section 4.16); soft reset if the bus is not stuck |
| `CLK_LOST`, `CLK_RATIO` | Clocks of the SoC | Section 4.28. If `I2C_CLK` does not return, the SoC asserts both `PRESETn` and `I2C_RSTn` to release the bus |
| `APB_PE`, `DMA_PE` | Connection inside the SoC | Repeat the access; report to the system if it occurs again |
| `LOCK_ERR` | Unintended software write | Find the software at fault. The configuration has not changed |
| `CE_THR` | A FIFO bit is wearing out | No immediate recovery; schedule section 4.29.2 |

```c
/* 0: done, every register has been rewritten and compared; call ctrl_set_cfg() to enable the IP.
 * 1: hardware reset of both domains required, then call sf_start() (4.29.1). */
int sf_recover(const sf_cfg_t *c, unsigned lvl)
{
    uint32_t flt = RD(I2C_SF_FSTAT);

    ctrl_set_cfg(0);
    i2c_drv_reset();
    if (flt & SF_FLT_HW_RESET) return 1;
    if (i2c_soft_reset() != 0) return 1;                   /* I2C_CLK is not running */
    WR(I2C_SF_KEY, SF_KEY_OPEN);
    i2c_config();                                          /* the whole table, including CLKMON.LIM */
    if (sf_setup(c, lvl) != 0) return 1;                   /* all SF_*, clear faults, lock */
    return sf_verify(c, false) == 0 ? 0 : 1;
}
```

A soft reset does not change the configuration registers (section 2.3.3), so a wrong value disappears only when it is rewritten. `sf_recover()` therefore writes the whole table `I2C_CFG_TAB`, not only the registers that section 4.4 changes.

If software cannot complete these steps within the time allowed by the system, the fault collector of the SoC must reset the IP itself.

### 4.29.4 Transfers with end-to-end protection

The SCL and SDA wires and the external device are outside the IP, so no mechanism inside the IP can cover them. **End-to-end protection** (E2E) closes this gap: the device sends a counter and a CRC with the data, and software checks both.

```c
#define SF_MAX_LEN 32u

static uint16_t crc16(uint16_t crc, const uint8_t *p, unsigned n)      /* polynomial 0x1021 */
{
    while (n--) {
        crc ^= (uint16_t)((uint16_t)*p++ << 8);
        for (int i = 0; i < 8; i++)
            crc = (uint16_t)((crc << 1) ^ ((crc & 0x8000u) ? 0x1021u : 0u));
    }
    return crc;
}

/* Read n bytes from register reg. The device returns n data bytes, a counter and a CRC (high byte first).
 * id: unique code of this message. cnt: counter of the previous read. 0 = data can be used. */
int sf_read(uint8_t addr, uint8_t reg, uint16_t id, uint8_t *data, unsigned n, uint8_t *cnt)
{
    uint8_t  buf[SF_MAX_LEN + 3u];
    uint8_t  hdr[4] = { (uint8_t)(id >> 8), (uint8_t)id, addr, reg };
    uint16_t crc;

    if (n > SF_MAX_LEN) return -1;
    if (i2c_xfer(addr, &reg, 1, buf, n + 3u) != 0) return -1;          /* bus error, or controller in use */
    if ((RD(I2C_SF_FSTAT) & SF_FLT_ANY) || (RD(I2C_SF_STAT) & SF_STAT_RSTF))
        return -2;                                                     /* fault in the IP: 4.29.3 */
    crc = crc16(crc16(0xFFFFu, hdr, 4), buf, n + 1u);
    if (crc != (uint16_t)(((uint16_t)buf[n + 1u] << 8) | buf[n + 2u])) return -3;
    if (buf[n] != (uint8_t)(*cnt + 1u)) return -4;                     /* lost or repeated message */
    *cnt = buf[n];
    for (unsigned i = 0; i < n; i++) data[i] = buf[i];
    return 0;
}
```

- `sf_read()` uses `i2c_xfer()`, so the rules of section 4.8 apply: do not call it from an ISR or at the same time as the interrupt API.
- `id`, the device address and the register address are part of the CRC calculation but are not sent on the bus. A read from the wrong device or the wrong register is therefore detected too.
- The whole function needs a time limit from a timer that is **not** part of the IP, and all retries must complete within the time allowed by the system.
- The SMBus PEC only covers the path from the pins of the IP to the device: a byte that is wrong before it reaches the PEC block still gets a correct PEC. The PEC polynomial detects all errors of up to 3 bits in messages of at most 14 bytes, including the address bytes. Longer data needs a 16-bit CRC.
- For a device without a CRC or counter, read twice and compare. For a write, read back from the device and compare.

<a id="s4-30"></a>

## 4.30 Ultra Fast-mode

Example: `I2C_CLK` = 100 MHz, `SYNC_STAGES` = 2, f_SCL = 5 MHz. Values for other frequencies are in section 2.36.4. Section 2.36 describes the mode.

| Step | Operation | Address | Value | Note |
|---|---|---|---|---|
| 1 | Check that the IP has UFm | `0x0F8` | read, `PARAM.UFM_SUP = 1` | |
| 2 | The IP is disabled | `0x000` | `0x0000_0000` | `UFMCFG` and `TIM_*` can be written only while `EN = 0` |
| 3 | `UFMCFG` | `0x0E0` | `0x0000_0001` | Every device on the bus must be in UFm |
| 4 | `FILTER` | `0x060` | `0x0000_0101` | SPKLEN_FS = 1 |
| 5 | `TIM_SCL` | `0x040` | `0x0002_000A` | SCL_HIGH = 2, SCL_LOW = 10. Only the controller role needs steps 5–8 |
| 6 | `TIM_STA` | `0x044` | `0x0005_0005` | TSU_STA = 5, THD_STA = 5 |
| 7 | `TIM_STO` | `0x048` | `0x0008_0005` | TBUF = 8, TSU_STO = 5 |
| 8 | `TIM_DAT` | `0x04C` | `0x0001_0001` | THD_DAT = 1. TSU_DAT is not used |
| 9 | `BUSIDLE`, `TIMEOUT`, target address, FIFO thresholds, interrupts | | as in section 4.4 | Do not enable `NACK`: it does not occur |
| 10 | Enable | `0x000` | `0x0000_0003` or `0x0000_0005` | Controller, or target. Do not enable both |

```c
/* I2C_CLK = 100 MHz, f_SCL = 5 MHz. controller = false: the IP is a target at address my_addr. 0 = done */
int i2c_ufm_init(bool controller, uint8_t my_addr)
{
    if (!(RD(I2C_PARAM) & PARAM_UFM_SUP)) return -1;
    ctrl_set_cfg(0);
    WR(I2C_UFMCFG,  UFMCFG_UFM_EN);
    WR(I2C_FILTER,  0x0101u);                       /* SPKLEN_FS = 1: 10 ns */
    WR(I2C_TIM_SCL, (2u << 16) | 10u);              /* SCL_HIGH, SCL_LOW */
    WR(I2C_TIM_STA, (5u << 16) | 5u);               /* TSU_STA, THD_STA */
    WR(I2C_TIM_STO, (8u << 16) | 5u);               /* TBUF, TSU_STO */
    WR(I2C_TIM_DAT, (1u << 16) | 1u);               /* THD_DAT; TSU_DAT is not used */
    WR(I2C_BUSIDLE, 5500u);
    if (!controller)
        WR(I2C_TADDR, (1u << 7) | my_addr);
    WR(I2C_INTR_STAT, I2C_INTR_EVENT_MASK);
    ctrl_set_cfg(CTRL_EN | (controller ? CTRL_CTRL_EN : CTRL_TGT_EN));
    return 0;
}
```

**The controller writes 2 bytes `0x12`, `0x34` to address `0x50`:** `CMD = 0x001A0`, `0x00012`, `0x00234` → `CMPL`. `CMPL` does not tell whether the target has received them. The function `i2c_xfer()` of section 4.8 can be used for write-only transfers.

**The target receives:** as in section 4.12, with one difference: there is no option to answer NACK, so a byte is lost when TRX has no room. A frame that has lost a byte has an end entry with bit 7 = 1 (section 2.36.3). `tgt_drain_trx()` already discards exactly that frame, because it processes only frames with `DATA = 0x00`; the other frames in TRX are still processed. `TRX_OVF` only needs to be logged.

**Leaving UFm:** wait for `CTRL_ACTIVE = 0`, `CTRL_WAIT = 0` and `CMD_EMPTY = 1`, write `CTRL.EN = 0`, clear `UFMCFG`, load `FILTER` and `TIM_*` again.

<div style="page-break-after: always;"></div>

<a id="appA"></a>

# Appendix A — Signal Descriptions

All outputs are driven from flops and are glitch-free, except `PREADY`, `PRDATA`, `PSLVERR` and their three check signals, which are combinational and follow the APB rules. The five outputs `scl_oe_o`, `sda_oe_o`, `scl_cs_en_o`, `ufm_pp_en_o` and `smbalert_oe_o` have an AND gate after the flop with the condition "not in the safe state" when `SAFETY_LVL` ≥ 1, and with `~dft_test_en_i` in the netlist after DFT insertion.

### A.1 Clock and reset

| Signal | Direction | Width | Description |
|---|---|---|---|
| `PCLK` | Input | 1 | APB clock (apb_clk). Also the clock of the I2C part when `ASYNC_CLK = 0` |
| `PRESETn` | Input | 1 | Asynchronous active-low reset; deasserted synchronously to `PCLK` |
| `I2C_CLK` | Input | 1 | Clock of the I2C part (i2c_clk), constant while `CTRL.EN = 1`. When `ASYNC_CLK = 0`: not used, tie to 0 |
| `I2C_RSTn` | Input | 1 | Asynchronous active-low reset of the `I2C_CLK` domain; deasserted synchronously to `I2C_CLK`. When `ASYNC_CLK = 0`: not used, tie to 1 |

### A.2 APB4 slave

| Signal | Direction | Width | Description |
|---|---|---|---|
| `PSEL` | Input | 1 | IP select |
| `PENABLE` | Input | 1 | ACCESS phase |
| `PWRITE` | Input | 1 | 1 = write, 0 = read |
| `PADDR` | Input | 12 | Byte address; `PADDR[1:0]` is ignored |
| `PWDATA` | Input | 32 | Write data |
| `PSTRB` | Input | 4 | Write byte strobes |
| `PPROT` | Input | 3 | Not used |
| `PRDATA` | Output | 32 | Read data |
| `PREADY` | Output | 1 | 1: the access completes. 0 while a **write** waits for the clock boundary (sections 2.19.2–2.19.4). A read never waits. Constant 1 when `ASYNC_CLK = 0` |
| `PSLVERR` | Output | 1 | Access error (section 2.5.3) |

**Check signals** (effective with `SAFETY_LVL` ≥ 1). Odd parity according to AMBA APB5, `Check_Type = Odd_Parity_Byte_All`: the number of ones in the group plus the check bit is odd. Section 2.34.3 describes the behavior on an error.

| Signal | Direction | Width | Covers |
|---|---|---|---|
| `PSELCHK` | Input | 1 | `PSEL` |
| `PENABLECHK` | Input | 1 | `PENABLE` |
| `PCTRLCHK` | Input | 1 | `PPROT`, `PWRITE` |
| `PADDRCHK` | Input | 2 | [0]: `PADDR[7:0]`; [1]: `PADDR[11:8]`, with bits [15:12] taken as 0 |
| `PWDATACHK` | Input | 4 | One bit for each byte of `PWDATA` |
| `PSTRBCHK` | Input | 1 | `PSTRB` |
| `PRDATACHK` | Output | 4 | One bit for each byte of `PRDATA`; valid when the read completes |
| `PREADYCHK` | Output | 1 | `PREADY` |
| `PSLVERRCHK` | Output | 1 | `PSLVERR` |

On an SoC without APB5: tie the check inputs to 0, leave the outputs open, and keep `SF_CTRL.APBCHK_EN = 0`.

### A.3 I2C pads

| Signal | Direction | Reset | Description |
|---|---|---|---|
| `scl_i` | Input | — | SCL level from the pad (asynchronous) |
| `scl_oe_o` | Output | 0 | 1 = pull SCL to 0; 0 = release |
| `sda_i` | Input | — | SDA level from the pad (asynchronous) |
| `sda_oe_o` | Output | 0 | 1 = pull SDA to 0; 0 = release |
| `scl_cs_en_o` | Output | 0 | Enables the SCL current-source pull-up in Hs-mode (only when the IP is the controller). Never 1 at the same time as `scl_oe_o` |
| `hs_mode_o` | Output | 0 | 1 = the bus is in Hs-mode |
| `ufm_pp_en_o` | Output | 0 | 1 = the SCL and SDA pads are in push-pull mode: when `scl_oe_o` or `sda_oe_o` is 0, the pad drives the high level. It is 1 only while the IP is the controller in UFm (section 2.36.1), and never at the same time as `scl_cs_en_o`. If UFm is not used, leave it open |
| `smbalert_i` | Input | — | Level of the SMBALERT# line from the pad (asynchronous). If it is not used, tie it to 1 |
| `smbalert_oe_o` | Output | 0 | 1 = pull SMBALERT# to 0; 0 = release (section 2.35) |

### A.4 Interrupts

| Signal | Direction | Reset | Description |
|---|---|---|---|
| `irq_o` | Output | 0 | OR of all bits of `INTR_STAT & INTR_EN`, and of `SMB_APIN.ALERT & SMB_APIN.IE`. Active-high level |
| `irq_ctrl_o` | Output | 0 | OR of the controller group (mask `0x0000_00FF`), and `DMA_DONE` of a channel that serves CMD or CRX (section 2.12.2), and `SMB_APIN.ALERT & SMB_APIN.IE` |
| `irq_tgt_o` | Output | 0 | OR of the target group (mask `0x8CC0_FF00`), and `DMA_DONE` of a channel that serves TTX or TRX |
| `irq_err_o` | Output | 0 | OR of the error group (mask `0x731F_0000`) |

### A.5 DMA

| Signal | Direction | Width | Reset | Description |
|---|---|---|---|---|
| `dma_req_o` | Output | 1 | 0 | The IP requests a data transfer |
| `dma_req_type_o` | Output | 2 | 0 | Request type (section 2.13.2); stable while `dma_req_o = 1` |
| `dma_ack_i` | Input | 1 | — | The DMAC has completed the request |
| `dma_ack_type_i` | Input | 2 | — | Response (section 2.13.2); valid while `dma_ack_i = 1` |
| `dma_end_req_i` | Input | 1 | — | The DMAC signals the end of the DMA operation (four-phase or pulse) |
| `dma_end_ack_o` | Output | 1 | 0 | = `dma_end_req_i` delayed by one cycle |

Channel 1 has an identical set of signals with the prefix `dma1_`: `dma1_req_o`, `dma1_req_type_o`, `dma1_ack_i`, `dma1_ack_type_i`, `dma1_end_req_i`, `dma1_end_ack_o`. When `DMA_CH` ≤ 1, these outputs are 0; when `DMA_CH = 0`, the outputs of channel 0 are 0 as well.

All DMA signals are synchronous to `PCLK`. If the DMAC is in another clock domain, synchronization is outside the IP; because both handshakes are four-phase, two-flop synchronizers are sufficient. Without DMA: tie `dma_ack_i = 0`, `dma_ack_type_i = 0` and `dma_end_req_i = 0`, and keep `DMA_CTRL = 0`; the same applies to channel 1.

### A.6 Status

| Signal | Width | Reset | Description |
|---|---|---|---|
| `status_intr_stat_o` | 32 | 0 | Raw `INTR_STAT` |
| `status_bus_busy_o` | 1 | 0 | `STATUS.BUS_BUSY` |
| `status_ctrl_active_o` | 1 | 0 | `STATUS.CTRL_ACTIVE` |
| `status_ctrl_wait_o` | 1 | 0 | `STATUS.CTRL_WAIT` |
| `status_ctrl_hold_o` | 1 | 0 | `STATUS.CTRL_HOLD` |
| `status_tgt_active_o` | 1 | 0 | `STATUS.TGT_ACTIVE` |
| `status_tgt_hold_o` | 1 | 0 | `STATUS.TGT_HOLD` |
| `status_dma_sel_o` | 2 | 0 | `DMA_CTRL.SEL` |
| `status_dma1_sel_o` | 2 | 0 | `DMA1_CTRL.SEL` |

Each signal is a registered copy of the corresponding bit, one `PCLK` cycle later. These are functional outputs: constrain their timing as for any other output. Unused outputs can be left unconnected.

### A.7 Wake-up, DFT and functional safety

| Signal | Direction | Reset | Description |
|---|---|---|---|
| `wakeup_o` | Output | 0 | System wake-up request, active-high level (section 2.31). Belongs to the I2C-side clock domain |
| `dft_clk` | Input | — | Test clock (section 2.33). Normal operation: 0 |
| `dft_rst_n` | Input | — | Test reset, active low. Normal operation: hold at a constant level |
| `dft_scan_en_i` | Input | — | Scan enable: 1 during shift, 0 during capture. Normal operation: 0 |
| `dft_test_en_i` | Input | — | Test enable: 1 throughout every test mode. Normal operation: 0 |

In the RTL, the four `dft_*` ports are connected to no logic; the test logic is inserted into the netlist after synthesis. An "unused input port" warning for these four ports is expected.

The following signals are effective with `SAFETY_LVL` ≥ 1 (section 2.34). With `SAFETY_LVL = 0`, every output of the table, and every APB check output (`PRDATACHK`, `PREADYCHK`, `PSLVERRCHK`, section A.2), is constant 0. A receiver that checks these outputs would take this as a fault: `2'b00` means a broken reporting path, and a parity of 0 is wrong for idle signals. Leave them unconnected at this level.

| Signal | Direction | Width | Reset | Clock | Description |
|---|---|---|---|---|---|
| `sf_fault_p_o` | Output | 2 | `2'b01` | `PCLK` | Reports every fault selected in `SF_FEN`. `2'b01`: normal; `2'b10`: fault; `2'b00`, `2'b11`: the reporting path is broken, treat as a fault |
| `sf_fault_i_o` | Output | 2 | `2'b01` | `I2C_CLK` | As above, for the faults detected on the `I2C_CLK` side. Works even when `PCLK` is stopped |
| `sf_safe_o` | Output | 1 | 0 | `I2C_CLK` | The IP is in the safe state |
| `sf_ce_o` | Output | 1 | 0 | `PCLK` | Equal to `SF_FSTAT.CE_THR`: the number of corrected errors has reached the threshold |
| `sf_irq_o` | Output | 1 | 0 | `PCLK` | Level interrupt: `SF_FSTAT & SF_IEN` is not 0 |
| `irq_chk_o` | Output | 5 | `5'b11111` | `PCLK` | Inverse of {`sf_irq_o`, `irq_err_o`, `irq_tgt_o`, `irq_ctrl_o`, `irq_o`} |
| `dma_chk_o`, `dma1_chk_o` | Output | 1 | 1 | `PCLK` | Odd parity of {`req_o`, `req_type_o`, `end_ack_o`} of channel 0 and channel 1 |
| `dma_chk_i`, `dma1_chk_i` | Input | 1 | — | `PCLK` | Odd parity of {`ack_i`, `ack_type_i`, `end_req_i`} of channel 0 and channel 1. Not used: tie to 0 and keep `SF_CTRL.DMACHK_EN = 0` |

With `SAFETY_LVL` ≥ 1, the SoC connects **both** `sf_fault_p_o` and `sf_fault_i_o` to its fault collector.

### A.8 Integration constraints

- `scl_i`, `sda_i` and `smbalert_i` are asynchronous to every clock: declare a false path to the first synchronizer flop. They are the only asynchronous inputs apart from the resets.
- Between `PCLK` and `I2C_CLK`: limit the data delay to one cycle of the receiving clock, computed at the highest frequency of each clock, and remove the hold checks. The Gray pointers of the FIFOs need one cycle of the faster clock, so that at most one bit is changing whenever a pointer is sampled. The complete commands (`$TP` and `$TI` are the periods of `PCLK` and `I2C_CLK`):

```tcl
create_clock -name PCLK    -period $TP [get_ports PCLK]
create_clock -name I2C_CLK -period $TI [get_ports I2C_CLK]
set TM [expr {min($TP, $TI)}]

# 1. Every path across the boundary
set_max_delay  $TI -ignore_clock_latency -from [get_clocks PCLK]    -to [get_clocks I2C_CLK]
set_max_delay  $TP -ignore_clock_latency -from [get_clocks I2C_CLK] -to [get_clocks PCLK]
set_false_path -hold -from [get_clocks PCLK]    -to [get_clocks I2C_CLK]
set_false_path -hold -from [get_clocks I2C_CLK] -to [get_clocks PCLK]

# 2. Gray pointers of the four FIFOs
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

# 4. Asynchronous signals from the pads
set_false_path -from [get_ports {scl_i sda_i smbalert_i}]

# 5. Functional mode
set_case_analysis 0 dft_test_en_i ; set_case_analysis 0 dft_scan_en_i
```

  Vivado: replace `-ignore_clock_latency` with `-datapath_only`. The pin names in groups 2 and 3 are RTL names; check them after synthesis. After STA, every path between the two clocks must have a `max_delay`, and none may be reported as a false path or an asynchronous group.
- **Do not leave out group 3 when `SAFETY_LVL` ≥ 1.** A handshake pair is taken as faulty when its two wires are not complementary for two cycles in a row. The limit of one cycle in group 1 allows the two wires to arrive up to one cycle apart, which is enough to report `CDC_ERR` without a fault, and with the reset value of `SF_SEN` this puts the IP in the safe state. With `SAFETY_LVL = 0` these flops do not exist; remove the group.
- With `SAFETY_LVL` ≥ 1, the synthesis tool must not merge or remove the redundant logic (parity, the second wire of each handshake, the two comparator branches, the lockstep copy). With `SAFETY_LVL = 2`, place the two lockstep copies in separate layout areas.
- `scl_oe_o` and `sda_oe_o` to the pads: the skew between the two paths must not exceed one `I2C_CLK` cycle, which preserves the tHD;DAT and tSU;DAT computed in section 2.17. In UFm, the delays of the two pads must also be nearly equal, because tSU;DAT is only 30 ns.
- Do **not** declare the two clocks as asynchronous groups (`set_clock_groups -asynchronous`): that command silently removes every limit above.
- Do not access the IP while its `PCLK` is stopped, and stop the clocks only according to section 2.16.
- The only latch in the IP is inside the ICG cell (section 2.32), which is replaced by a library cell at synthesis. With `CG_MODE = 0`, the IP contains no explicit ICG.
- Synthesis with `CG_MODE = 0` in Design Compiler: enable two-stage clock gating (`set_clock_gating_style` with `-num_stages 2`; the default value 1 gives only leaf ICGs), allow enables to be shared through the hierarchy (`compile_clock_gating_through_hierarchy`), select an ICG cell with a test pin, then use `compile_ultra -gate_clock`. Check with `report_clock_gating -multi_stage` that each block has one parent ICG; if not, use `CG_MODE = 1`. Check the command names against the manual of the tool version in use.

### A.9 Area, power and frequency

> **The numbers in this section are estimates** from the specification. The IP has no synthesis result on any library. Use the numbers for planning, not for sign-off.

**Area.** Flop count from the specification, `FIFO_DEPTH = TFIFO_DEPTH = 16`:

| Configuration | Flops | Of which FIFO storage |
|---|---|---|
| `ASYNC_CLK = 1` (default) | ≈ 3030 | 768 |
| `ASYNC_CLK = 0` | ≈ 2350 | 768 |
| Default plus `SAFETY_LVL = 1` | ≈ 4130 (× 1.36) | 768, plus 384 ECC bits |
| Default plus `SAFETY_LVL = 2` | ≈ 7270 (× 2.4) | As above; the FIFO storage is not duplicated |
| Reduction with `SMBUS_EN = 0` | ≈ −325 | — |
| Change of `FIFO_DEPTH`, per entry added or removed | ± 27 | ± 27 |
| Change of `TFIFO_DEPTH`, per entry added or removed | ± 21 | ± 21 |

The FIFO storage has no reset, so it can be replaced by a latch array or a register file from the library. On an FPGA it is placed in LUTRAM and uses no flops.

**Frequency.** Design targets, to be checked by timing analysis on the target library:

| Clock | Target | Reason |
|---|---|---|
| `I2C_CLK` | 100 MHz; 134 MHz for Hs-mode with `SYNC_STAGES = 3` | Hs-mode at a load up to 100 pF leaves 10 ns for the pads at these two frequencies (section 2.17.4). Avoid 101 – 116 MHz in Hs-mode. Without Hs-mode a faster clock only costs power |
| `PCLK` | The APB clock of the SoC | The IP requires nothing above the two conditions of section 2.19.1. `PREADY`, `PRDATA` and `PSLVERR` are combinational, so they are usually on the longest path of the `PCLK` side |

**Power.** There is no measurement yet. Most of the dynamic power is in the clock tree and depends on how long the bus is idle (section 2.32). To measure it once the RTL and a library are available:

1. Record the activity (SAIF or VCD) for four scenarios: IP disabled; enabled with an idle bus; continuous writes in Fm+; target asleep with `PCLK` stopped.
2. Run a power analysis tool on the netlist with clock gating inserted, at typical conditions.
3. Compare the idle-bus scenario with `CG_DIS = 0` and `CG_DIS = 1`; the difference is the saving of the L1 and explicit L2 gating. This step needs `CG_MODE` = 1 or 2.

**Pad delay in Hs-mode.** The sum of the input and output delays of the pad affects tHD;DAT directly: at 100 MHz with `SYNC_STAGES = 2` and a bus load up to 100 pF, only 10 ns are left for both (90 ns at 400 pF). Take this number from the pad datasheet and check it with the inequality in section 2.17.4 before fixing the `I2C_CLK` frequency.

<a id="appB"></a>

# Appendix B — Integration with a DMA Controller

The six DMA signals carry all the information that both sides need. From the IP to the DMAC: data or space available, SINGLE/BLOCK size, and the last element when the IP is the flow controller. From the DMAC to the IP: transfer complete, denied, last transfer when the DMAC is the flow controller, and end of the DMA operation. In addition, software can withdraw a request with `DMA_CTRL.CLR` when the DMAC has no `DENY`.

### B.1 Arm DMA-350: direct connection

| IP | DMA-350 | Notes |
|---|---|---|
| `dma_req_o` | `trig_in_<TI>_req` | |
| `dma_req_type_o[1:0]` | `trig_in_<TI>_req_type[1:0]` | Same encoding |
| `dma_ack_i` | `trig_in_<TI>_ack` | |
| `dma_ack_type_i[1:0]` | `trig_in_<TI>_ack_type[1:0]` | Same encoding |
| `dma_end_req_i` | `trig_out_<TO>_req` | Optional |
| `dma_end_ack_o` | `trig_out_<TO>_ack` | The IP acknowledges immediately, so the DMA-350 channel never hangs |

DMA-350 channel configuration for the peripheral side (source side when `SEL` = CRX/TRX, destination side when `SEL` = CMD/TTX):

- Hardware trigger input, selecting the `TI` port connected to the IP.
- Trigger mode: *DMA-driven flow control* with `PFC = 0`; *peripheral-driven flow control* with `PFC = 1`. Do **not** use the *command trigger* mode, in which the DMAC acknowledges as soon as the whole command starts, contrary to rule 2 of section 2.13.4.
- Trigger block size = `BLK − 1` (the DMA-350 transfers the configured value + 1 elements per BLOCK trigger); 0 when `BLK = 0`.
- If the trigger output is connected: enable a hardware trigger output, selecting the `TO` port; on the IP side, set `DMA_CTRL.END_EN = 0` (the DMA-350 already signals the last transfer with `LAST_OKAY`).
- To cancel a pending request: stop the DMA-350 channel, then use the DMA-350 "trigger input request clear" function; the DMA-350 returns `DENY`. Do not use `DMA_CTRL.CLR` with the DMA-350.

Channel 1 is connected in the same way to another trigger pair (`dma1_*`, `DMA1_CTRL`).

### B.2 Other DMACs: through glue logic

The signal names below are examples only; check the detailed timing against the documentation of the specific DMAC.

| DMAC interface type | Request (IP → DMAC) | Completion (DMAC → IP) | End / cancel |
|---|---|---|---|
| Four request lines by type + clear pulse + terminal count pulse (for example `BREQ`, `SREQ`, `LBREQ`, `LSREQ`, `CLR`, `TC`) | Decode `dma_req_o` & `dma_req_type_o`: `SREQ` = 00, `LSREQ` = 01, `BREQ` = 10, `LBREQ` = 11 | Glue: a `dma_ack_i` flop set by the clear pulse and cleared when `dma_req_o = 0`; `ack_type = LAST_OKAY` if the terminal count accompanies the clear, otherwise `OKAY` | Terminal count without clear → `dma_end_req_i` (pulse), `END_EN = 1`. Cancel: `DMA_CTRL.CLR` |
| Burst/single request + last flag, four-phase acknowledge, finish signal | `dma_req = dma_req_o & type[1]`, `dma_single = dma_req_o & ~type[1]`, `dma_last = type[0]` | `dma_ack_i = dma_ack`, `dma_ack_type_i = {dma_finish, 0}` | Cancel: `DMA_CTRL.CLR` |
| Request + per-channel `active` status / `done` pulse | `dma_req = dma_req_o & type[1]`, `dma_sreq = dma_req_o & ~type[1]` | Glue: `dma_ack_i` set when `active` falls after having risen during a request, cleared when `dma_req_o = 0`; `ack_type = OKAY` | `done` → `dma_end_req_i` (pulse), `END_EN = 1`. Cancel: `DMA_CTRL.CLR` |
| Bidirectional valid/ready messages (request message / completion message) | The glue sends a request message (single/burst, last flag = `type[0]`) when `dma_req_o` rises | `dma_ack_i` on the completion message of that request, held until `dma_req_o = 0` | DMAC cancel message: the glue returns `DENY` for the pending request |

For a DMAC that uses separate request numbers for the transmit and receive directions of a peripheral: split `dma_req_o` with `status_dma_sel_o[0]` (0 = transmit: CMD/TTX; 1 = receive: CRX/TRX), and OR the acknowledges of the two directions into `dma_ack_i`.

### B.3 General DMAC requirements (after glue)

1. The acknowledge is asserted only after **all** elements of the request have completed on APB. If the DMAC issues its clear/done pulse during the transfer of the last element, the glue must delay the acknowledge until that APB access ends.
2. The acknowledge is held until `dma_req_o = 0` is seen.
3. An element is one 32-bit APB access to a fixed address (exception: raw data written to `CMD` can use 8-bit accesses, section 2.21.2); the DMAC block size equals `DMA_BLK.BLK`.
4. Last transfer when the DMAC is the flow controller: signaled with `ack_type = LAST_OKAY`, or with the end handshake and `END_EN = 1`.
5. Cancellation of a pending request: `DENY` (if the DMAC supports it), or `DMA_CTRL.CLR` after the DMAC channel has been stopped.

<a id="appC"></a>

# Appendix C — Quick Reference

### C.1 `CMD` commands

| Purpose | Value |
|---|---|
| START + address `a`, write | `0x100 + (a << 1)` |
| START + address `a`, read | `0x101 + (a << 1)` |
| Transmit byte `d` | `d` |
| Transmit byte `d`, then STOP | `0x200 + d` |
| Transmit byte `d`, ignore NACK | `0x1000 + d` |
| Read one byte, ACK | `0x400` |
| Read last byte, NACK, STOP | `0xE00` |
| Read last byte, NACK (followed by Sr) | `0xC00` |
| General call | `0x1100` |
| Device ID (W) / (R) | `0x1F8` / `0x1F9` |
| Send N raw bytes (N data entries follow), STOP; N = 1 – 255 | `0x4200 + N` (256 bytes: `0x4200`) |
| Read N bytes, NACK the last byte, STOP; N = 1 – 255 | `0x4E00 + N` (256 bytes: `0x4E00`) |
| Send PEC, STOP | `0x2200` |
| Read PEC, NACK, STOP | `0x2E00` |
| Block Write of N bytes, PEC, STOP | `0xA200 + N` |
| Block Read, PEC, STOP | `0xAE00` |
| Quick Command write / read | `0x300 + (a << 1)` / `0x10301 + (a << 1)` |
| Alert Response | `0x119`, `0xE00` |

### C.2 Example command sequences

| Transaction | Command sequence (target `0x50`) |
|---|---|
| Write two bytes `d0`, `d1` | `0x1A0`, `d0`, `0x200 + d1` |
| Read two bytes | `0x1A1`, `0x400`, `0xE00` |
| Read register `r`, two bytes | `0x1A0`, `r`, `0x1A1`, `0x400`, `0xE00` |
| Probe for a device (address only) | `0x3A0` (START + `0xA0` + STOP); `CSTAT.NACK_ADDR` = 1 if absent |

### C.3 Frequently used registers

| Task | Register |
|---|---|
| Enable / disable / select roles | `CTRL[2:0]` |
| Bus speed | `TIM_*`, `FILTER` (while `EN = 0`) |
| Issue commands | `CMD` |
| Read controller data | `CRXDATA` |
| Transfer completion and errors | `INTR_STAT.CMPL`, `CSTAT` |
| IP target address | `TADDR` |
| Target receive / transmit data | `TRXDATA` / `TTXDATA` |
| FIFO levels | `FIFO_STAT`, `STATUS[15:8]` |
| Bus hang check | `BUSMON.SCL_F`, `SDA_F`, `STATUS.BUS_BUSY` |
| Enable SMBus, PEC, timeouts | `SMB_CTRL`, `SMB_TLOW`, `TIMEOUT`, `RECOV` (while `EN = 0`) |
| ACK or NACK the byte being held | `TACK` |
| Number of bytes moved by the last transfer | `CXFER` |
| Number of bytes that the external controller read from the target | `TXFER` |
| Block old commands after an abort; unlock | `RECOV.CMD_LOCK`; `CTRL.CMD_FLUSH` |
| Limit the wait for a free bus; report a stuck SDA | `RECOV.BFT`; `RECOV.SDA_TOUT_EN` |
| Drop surplus TTX data automatically | `TCFG.TTX_ACLR` |
| Request service, respond to the ARA | `SMB_ALERT.REQ`, `SMB_CTRL.ARA_EN` |
| SMBALERT# pin: allow pulling; read the state, enable the interrupt | `SMB_CTRL.ALERT_OE`; `SMB_APIN` |
| Select Ultra Fast-mode | `UFMCFG.UFM_EN` (while `EN = 0`) |
| Enable the safety mechanisms; lock the configuration | `SF_CTRL`; `SF_CTRL.CFG_LOCK`, `SF_KEY` |
| Which safety faults are present; where the first one is | `SF_FSTAT`; `SF_FFI` |
| Leave the safe state | `SF_STAT.SAFE` (with `EN = 0`, after clearing `SF_FSTAT`) |
| Test a safety mechanism | `SF_INJ`, `SF_TEST` |

### C.4 Common event clear values

| Purpose | Write to `INTR_STAT` (`0x008`) |
|---|---|
| Clear all events | `0xFFFF_FCFC` |
| Clear controller events | `0x0000_00FC` |
| Clear target events | `0x8CC0_FC00` |
| Clear error events | `0x731F_0000` |
| Clear all abort causes (`CSTAT`, `0x038`) | `0x0000_3FFF` |
| Clear the SMBALERT# flag, keep the interrupt enabled (`SMB_APIN`, `0x0E4`) | `0x0000_0101` |

### C.5 Debugging checklist

| Symptom | Check |
|---|---|
| Nothing appears on the bus | `CTRL.EN` and `CTRL.CTRL_EN` = 1? `STATUS.CTRL_WAIT` = 1: a START command waits for the bus. `STATUS.BUS_BUSY` permanently 1 (bus held, or `BUSIDLE` too large)? Does the first command have `START`? (`CSTAT.CMD_ERR`). Set `RECOV.BFT` to get `CSTAT.BUS_TOUT` instead of an endless wait |
| A transfer is reported as failed although it appears correctly on the bus | Software took `SCL_TOUT` or `BUS_ERR` of another controller for its own; check `CSTAT` (section 4.8) |
| Always `NACK_ADDR` | Correct 7-bit address (not shifted twice)? Device powered? Pull-up resistors fitted? |
| SCL held low for a long time | `STATUS.CTRL_HOLD` (missing commands / CRX full) or `TGT_HOLD` (TRX full / TTX empty / waiting for a write to `TACK`) |
| Continuous interrupts | A level bit (`CMD_THR`, `TTX_THR`, …) is enabled but the FIFO is not serviced |
| Lost events | Software clears `INTR_STAT` after handling instead of before (section 4.14.2) |
| `FIFO_ERR` | Write to a full FIFO / read from an empty FIFO: check `STATUS` before the access |
| Writes have no effect, reads return wrong values | Is the `PCLK` of the IP stopped during the access? (section 2.16.2) |
| `CMD_ERR` on a PEC or block command | `SMB_CTRL.SMBUS` = 1? `START` must not be combined with `PEC`, `CNT` or `BLK` |
| Writes to SMBus registers have no effect | `CTRL.EN` = 1 during the write (section 3.1.4) |
| The controller waits forever after a `CNT`/`BLK` command | Raw data entries are missing: `STATUS.CTRL_HOLD` = 1, `CMD_STALL` |
| Continuous `PEC_ERR` | The target does not support PEC, or computes it without the address byte. Compare `PEC_STAT.CALC` and `RECV` |
| Writes to `CMD` produce no bus activity and no error | `STATUS.CMD_LOCKED` = 1: the previous transfer was aborted; write `CTRL.CMD_FLUSH` (section 2.8.11) |
| The target sends bytes of the previous read | `TCFG.TTX_ACLR` = 0 and software flushed TTX too late; set the bit to 1 (section 2.9.5) |
| DMA on TRX never completes | `DMA_BLK` > `TFIFO_DEPTH − 1`, or `PFC` = 0 (section 2.13.3) |
| `DMA_DONE` arrives on the wrong interrupt line | `SEL` was changed before `DONE` was cleared (section 2.12.2) |
| The target does not ACK in the middle of a transaction | The controller kept SCL high longer than `BUSIDLE.IDLE_VAL`; the target took the bus as free (section 2.9.9) |
| Wrong data in Hs-mode | `I2C_CLK` below the minimum for the bus load, or between 101 and 116 MHz, or a pad delay that is too large (sections 2.3.1 and 2.17.4) |
| A Quick Command read hangs the bus, or the controller reports `QUICK_ERR` | Target side: set `TCFG.QUICK_RD` = 1 and leave no byte with MSB = 0 in TTX (section 2.25.4) |
| `irq_ctrl_o` is high but no bit of `INTR_STAT` is set | The source is the SMBALERT# pin: read `SMB_APIN` (section 4.23) |
| `CMD_ERR` on a read command, `UFM_EN` = 1 | UFm has no read direction (section 2.36.2) |
| UFm: `CMPL`, but the target has no data | The bus has no ACK: check the address, `UFMCFG` and `FILTER` in the target; `TRX_OVF` in the target (section 2.36.3) |
| The IP does nothing, `EN` = 1, and `CSTAT` shows no error | `SF_STAT.SAFE` = 1: the IP is in the safe state (section 4.29.3) |
| A write to a configuration register returns `PSLVERR` and `SF_FSTAT.LOCK_ERR` = 1 | The lock is closed: write `SF_KEY` first (section 2.34.8) |
| `SF_STAT.SAFE` cannot be cleared | `CTRL.EN` is still 1, `SF_FSTAT` still has a bit selected in `SF_SEN`, or the cause of the fault is still present (`RST_ERR`, `CFG_PE`) |
| `CLK_RATIO` as soon as `CLK_EN` is set | `SF_CLK` and `SF_CLKLIM` do not match the real frequencies of the two clocks (section 2.34.5) |
| `PAD_SCL` or `PAD_SDA` although the bus works correctly | `SF_PAD` is smaller than LAT plus the fall time of the line (section 2.34.4) |

<div style="page-break-after: always;"></div>

<a id="appD"></a>

# Appendix D — Background

This appendix is for readers who have not worked with I2C, APB, FIFOs, interrupts or DMA. The other chapters assume that the reader knows these concepts.

<a id="sD-1"></a>

### D.1 I2C bus

This section summarizes the I2C concepts used in the rest of the document.

#### D.1.1 Two shared lines with open-drain outputs

The I2C bus consists of two lines shared by all devices on the bus:

- **SCL** (Serial Clock): the clock line. The controller generates the clock pulses on this line.
- **SDA** (Serial Data): the data line. Each SCL pulse transfers one bit on SDA.

A defining property of I2C is that **no device drives a line high**. Each device has only a switch (in practice a transistor) between the line and ground. A closed switch pulls the line to 0. When all switches are open, a pull-up resistor (`Rp`) returns the line to 1. This output type is called **open-drain**.

<p align="center"><img src="figures/fig_i2c_wired_and.svg" alt="Figure D-1 Open-drain bus"></p>
<p align="center"><em>Figure D-1 Open-drain bus</em></p>

As Figure D-1 shows, each device can only pull a line low or release it, and each device has an input buffer that reads the actual line level. The resulting behavior is called **wired-AND**: the line level is the logical AND of the levels requested by all devices. A single device pulling low forces the line to 0; the line is 1 only when every device releases it. As a consequence:

- Two devices driving the same line never short-circuit, because no device drives 1 while another drives 0.
- A device can hold a line low to slow down the other devices (clock stretching, section D.1.7).
- A device can always detect that another device is pulling a line by comparing the level it requests with the level it reads (arbitration, section D.1.8).

In `apb_i2c`, `scl_oe_o` controls the SCL switch (1 = closed = line pulled to 0), and `scl_i` returns the actual line level. The SDA equivalents are `sda_oe_o` and `sda_i`.

#### D.1.2 Controllers, targets and addresses

Every I2C transaction is initiated by a **controller**. The controller generates the clock on SCL and selects the device it addresses with a **7-bit address**. The device whose address matches is the **target**. The target responds; all other devices remain silent until the end of the transaction.

The first byte after a START is always the **address byte**: 7 address bits followed by an **R/W** bit that gives the transfer direction:

- R/W = 0 (**W**, write): the controller sends data to the target.
- R/W = 1 (**R**, read): the controller reads data from the target.

For a target at address `0x50`, the address byte is `(0x50 << 1) + 0 = 0xA0` for a write and `(0x50 << 1) + 1 = 0xA1` for a read. A common mistake is to shift the address twice, or not at all.

#### D.1.3 START, STOP and the data rule

During a data transfer, SDA may change only while SCL = 0. While SCL = 1, SDA must be stable so that the receiver can sample the bit. Two deliberate violations of this rule serve as control conditions:

- **START (S):** SDA falls from 1 to 0 while SCL = 1. A START marks the beginning of a transaction. After a START the bus is **busy**.
- **STOP (P):** SDA rises from 0 to 1 while SCL = 1. A STOP marks the end of a transaction. After a STOP the bus is **free**.
- **Repeated START (Sr):** a START sent while the bus is still busy (no STOP in between). An Sr changes the direction or the target without releasing the bus to another controller.

<p align="center"><img src="figures/fig_i2c_start_stop.svg" alt="Figure D-2 START and STOP conditions"></p>
<p align="center"><em>Figure D-2 START and STOP conditions</em></p>

Figure D-2 shows a START, two data bits (1, then 0) and a STOP. In the windows marked "may change", SCL is low and SDA may change; in the windows marked "stable", SCL is high and SDA must be stable. Because every device observes START and STOP, every device knows exactly when a transaction begins and ends, even a transaction addressed to another device.

#### D.1.4 Bytes and the ACK bit

Data is transferred in **8-bit bytes, most significant bit (MSB) first**. The 8 data bits are followed by a **ninth clock pulse**, during which the **receiver** responds:

- **ACK:** the receiver pulls SDA to 0, meaning "received, continue".
- **NACK** (written Ā): the receiver leaves SDA at 1, meaning "not accepted" or "no more data".

Figure D-3 shows a complete transaction in which the controller writes one byte to a target.

<p align="center"><img src="figures/fig_i2c_byte_frame.svg" alt="Figure D-3 One-byte write transaction"></p>
<p align="center"><em>Figure D-3 One-byte write transaction</em></p>

The transaction consists of the address byte (ACKed by the target), one data byte (ACKed by the target) and a STOP. The numbers at the top give the SCL pulse index within each byte. The "Driver" row shows which device drives SDA: white cells are driven by the controller, grey cells (T) by the target. The same SDA line is therefore driven by different devices from bit to bit: in the ninth pulse, the receiver drives SDA to respond. When the controller *reads*, the roles are reversed: the target drives the 8 data bits and the controller drives the ACK bit.

#### D.1.5 Transaction formats

Every I2C transaction is composed of the elements above. Figure D-4 shows the three most common formats; white cells are sent by the controller and grey cells by the target.

<p align="center"><img src="figures/fig_i2c_formats.svg" alt="Figure D-4 Transaction formats"></p>
<p align="center"><em>Figure D-4 Transaction formats</em></p>

- **(a) Write.** The controller sends the address with W, then one or more data bytes. The target ACKs each byte. The controller ends with a STOP.
- **(b) Read.** The controller sends the address with R. The target then sends data and the controller ACKs each byte. For the last byte the controller returns a **NACK** to tell the target to stop sending, then sends a STOP. If the controller ACKed the last byte, the target would drive bit 7 of a further byte onto SDA and could block the STOP.
- **(c) Write-then-read.** This is the most common format for reading a register of another device. The controller writes the index of the register to read, sends a **Repeated START** and then reads. The Repeated START keeps the bus owned by the controller between the two parts, so no other controller can intervene.

#### D.1.6 Speed modes

| Mode | Maximum rate | Notes |
|---|---|---|
| Standard-mode (Sm) | 100 kbit/s | |
| Fast-mode (Fm) | 400 kbit/s | |
| Fast-mode Plus (Fm+) | 1 Mbit/s | Requires pads with a higher sink current |
| High-speed mode (Hs) | 3.4 Mbit/s | Starts in F/S-mode with a special controller code, then switches to high speed until the STOP |
| Ultra Fast-mode (UFm) | 5 Mbit/s | Unidirectional bus with push-pull outputs: write only, no ACK, no clock stretching (section 2.36) |

The rate is not negotiated between devices. The controller sets it by the speed at which it generates SCL, and every device on the bus must support that speed. In `apb_i2c`, software sets the rate entirely through the timing registers (sections 2.17 and 4.3).

#### D.1.7 Clock stretching

A target is sometimes not ready, for example when it has no data to send yet. It then **holds SCL low** after the controller releases SCL. Because the line is wired-AND, SCL stays low; the controller sees that SCL has not risen and **waits**. When the target releases SCL, the line rises and the transfer continues normally. This mechanism is called **clock stretching**. It slows the transaction down but does not corrupt data.

#### D.1.8 Multiple controllers: clock synchronization and arbitration

A bus can have several controllers. If two controllers send a START at nearly the same time, both assume they own the bus. I2C resolves this with two mechanisms, both based on the wired-AND property:

- **Clock synchronization.** Both controllers generate SCL. SCL is low while *any* controller pulls it low and high only when *both* release it. The common low phase therefore follows the controller with the longest low phase, and the common high phase follows the controller with the shortest high phase. The two controllers automatically run at the same pace.
- **Arbitration.** Both controllers send bits on SDA and read them back. A controller that sends 1 but reads 0 knows that another controller is sending 0. That controller **loses** and releases the bus immediately. The winner is unaffected because its data is correct on the line, so no byte is corrupted.

Figure 2-9 (section 2.8.4) shows the detailed timing.

#### D.1.9 Reserved addresses

Some 7-bit addresses are reserved for special purposes and must not be used by ordinary targets.

| First byte | Name | Meaning |
|---|---|---|
| `0000_000` + W (`0x00`) | General call | Addresses all devices at once. The second byte gives the command, for example `0x06` = "reset and reload address" |
| `0000_000` + R (`0x01`) | START byte | Preamble for devices that sample the bus slowly; no device ACKs it |
| `0000_001x` | CBUS | Reserved for another bus standard |
| `0000_01xx` | Reserved | |
| `0000_1xxx` | Hs-mode controller code | Announces a switch to Hs-mode; no device ACKs it |
| `1111_0xx` + R/W | 10-bit address | First part of a 10-bit address |
| `1111_100` + W/R (`0xF8`/`0xF9`) | Device ID | Queries the identity of a target (manufacturer, part and revision) |
| Other `1111_1xx` | Reserved | |

In 7-bit terms, the ranges `0x00`–`0x07` and `0x78`–`0x7F` are reserved.

SMBus and PMBus also use the addresses `0x08` (Host), `0x0C` (Alert Response), `0x28` (Zone Read), `0x37` (Zone Write) and `0x61` (Device Default). On a plain I2C bus these are ordinary addresses.

#### D.1.10 Bus hang

If a target is reset or disturbed in the middle of a byte, it can remain in a state in which it believes it is still sending a 0 and holds SDA low indefinitely. With SDA stuck low, no controller can send a START, because a START requires a falling edge on SDA. The standard recovery procedure is the **bus clear**: the controller sends up to nine SCL pulses so that the target completes its byte and releases SDA, then sends a STOP. The IP implements this procedure in hardware (sections 2.8.12 and 4.16).

<a id="sD-2"></a>

### D.2 APB bus

**APB** (Advanced Peripheral Bus) is the bus that the CPU uses to access the registers of low-speed peripherals. On APB, the CPU (through the APB bridge) always initiates and the peripheral always responds. Each read or write of a 32-bit register is an **APB transfer** with two phases:

1. **SETUP phase** (exactly one `PCLK` cycle). The bridge drives the address on `PADDR`, the direction on `PWRITE` (1 = write) and the write data on `PWDATA`, and asserts `PSEL` to select the peripheral.
2. **ACCESS phase.** The bridge also asserts `PENABLE`. The peripheral returns `PREADY = 1` when it has completed the transfer; for a read, the data is on `PRDATA`. While the peripheral returns `PREADY = 0`, the ACCESS phase is extended by one cycle at a time (a *wait state*).

<p align="center"><img src="figures/fig_apb_transfer.svg" alt="Figure D-5 APB write and read"></p>
<p align="center"><em>Figure D-5 APB write and read</em></p>

Figure D-5 shows a write to `CMD` without wait states followed by a read of `STATUS` with one wait state. The dashed lines mark the `PCLK` edges at which the transfers complete.

The IP uses two additional APB4 signals:

- `PSTRB[3:0]` (*write strobe*): each bit indicates whether the corresponding byte of `PWDATA` is written.
- `PSLVERR`: the peripheral reports a failed transfer, for example a read of an empty FIFO.

`apb_i2c` normally completes every transfer in two cycles, without wait states. Wait states occur only when a **write** must wait for an operation that is crossing the clock boundary, usually the write just before it (sections 2.19.2–2.19.4). A read never has wait states; Figure D-5 only illustrates the protocol.

<a id="sD-3"></a>

### D.3 Other system concepts

#### D.3.1 FIFOs

The I2C bus is hundreds of times slower than the CPU. In Fast-mode one byte takes about 22 µs, enough time for a 100 MHz CPU to execute more than 2000 instructions. Waiting for each byte would waste most of that time. The IP therefore contains **FIFOs** (hardware queues). The CPU writes a batch of commands or bytes into a FIFO and continues with other work; the IP takes them out one by one and sends them on the bus. In the other direction, the IP puts received bytes into a FIFO and the CPU reads several of them later in one pass.

The IP has four FIFOs (Figure 2-22):

| FIFO | Contents | Direction |
|---|---|---|
| **CMD** | Controller commands | Software → controller |
| **CRX** | Bytes received by the controller | Controller → software |
| **TTX** | Bytes to be sent by the target | Software → target |
| **TRX** | Addresses, bytes and STOPs received by the target | Target → software |

#### D.3.2 Interrupts

Software can repeatedly read a status register to wait for an operation to complete, which is called *polling*. A more efficient method is to let the IP **raise an interrupt**: the IP asserts an `irq_*` line, and the CPU suspends its current work to run an interrupt service routine (ISR). The IP has 32 interrupt sources. Each source has a status bit in `INTR_STAT` and an enable bit in `INTR_EN`. There are two kinds of source:

- **Event** sources: hardware sets the bit when the event occurs, for example "transfer complete". The bit stays set until software **writes 1 to clear it** (W1C), so an event is not lost even if software responds late.
- **Level** sources: the bit directly reflects a condition, for example "CMD FIFO almost empty". The bit clears itself when the condition ends; software cannot clear it.

#### D.3.3 DMA

For long transfers, even the CPU accesses to the FIFOs take significant time. A **DMA controller (DMAC)** can perform these accesses on behalf of the CPU. The IP and the DMAC communicate through a handshake. The IP asserts `dma_req_o` when a FIFO has data (or free space). The DMAC performs the APB transfers to the FIFO, then asserts `dma_ack_i` to signal completion. The CPU configures the transfer once at the start and receives one interrupt when all data has been moved.

#### D.3.4 Stopping the clock while idle

Digital logic consumes power whenever its clock runs, even when it does no useful work. The IP has two clocks, so while the system sleeps the SoC can **stop `PCLK`** and the IP still monitors the bus with `I2C_CLK`. When another controller sends the address of the IP, the IP raises `wakeup_o` and the SoC restarts `PCLK`. Software decides when a clock can be stopped; the conditions are in section 2.16.

#### D.3.5 Functional safety

Hardware can fail unexpectedly: a radiation particle flips a memory bit (a **transient fault**), or a transistor breaks for good (a **permanent fault**). Functional safety does not require a circuit that never fails; it requires a circuit that **knows it has failed** and moves to a harmless state before it causes danger. The automotive standard ISO 26262 grades this requirement in four levels, from ASIL A to ASIL D.

Techniques used in the IP:

- **Parity**: one bit is added so that the total number of ones is always odd. A flipped bit makes the total even and is detected.
- **ECC**: more check bits are added, enough to tell which bit is wrong and to correct it.
- **Read-back**: what has just been sent is read again and compared.
- **Watchdog**: a fault is reported when an operation makes no progress within the allowed time.
- **Lockstep**: two identical copies of a circuit run, and their outputs are compared in every cycle.
- **End-to-end protection (E2E)**: software adds a CRC and a counter to the data and can therefore detect an error anywhere on the path, even outside the IP.

Two common metrics: **SPFM** is the share of faults that are not dangerous because a mechanism covers them; **LFM** is the share of latent faults (for example, a broken detector) that the self-test finds.

<div style="page-break-after: always;"></div>

<a id="appE"></a>

# Appendix E — Safety Manual

This appendix is for safety engineers and system architects: which failure modes the IP covers, what the SoC and software must do, what the estimated metrics are, and which ASIL targets the IP suits. Section 2.34 describes the behavior of each mechanism and section 4.29 the software sequences. Section D.3.5 explains the background concepts.

The contents apply when `SAFETY_LVL` is at least 1. The IP is specified as an SEooC (Safety Element out of Context, ISO 26262-10): the safety requirements below are assumptions, and the integrator must check them against the real system.

### E.1 Targets and ways to use the IP

Target values of ISO 26262-5:2018 for random hardware faults. They apply to the whole system; each IP is allocated only a part.

| Metric | ASIL B | ASIL D |
|---|---|---|
| SPFM (single-point fault metric) | ≥ 90 % | ≥ 99 % |
| LFM (latent-fault metric) | ≥ 60 % | ≥ 90 % |
| PMHF (average probability of a dangerous failure per hour) | < 100 FIT | < 10 FIT |

ASIL B allows 10 % of the faults to escape, ASIL D only 1 %. Parity, read-back and timeouts have a coverage of about 90 %, which is sufficient for ASIL B when **every** block is covered. ASIL D needs a coverage of about 99 % for **every** block, including control logic; for that kind of logic, the usual technique is duplication and comparison.

| Target | Use | When to choose it |
|---|---|---|
| ASIL B | `SAFETY_LVL = 1` plus configuration read-back, timeouts and end-to-end protection (E2E) in software | For an external device without a CRC: transfer twice or read back instead of E2E |
| ASIL D, option A | One IP with `SAFETY_LVL = 2` plus E2E | There is only one bus to the safety-related device |
| ASIL D, option B | Decomposition ASIL B(D) + ASIL B(D): two IPs with `SAFETY_LVL = 1`, two buses, two external devices; software compares the two results | The system already has redundant sensors. The two channels must be independent in clock, reset, supply and pins |
| ASIL D, option C | The IP is an untrusted channel with any `SAFETY_LVL`; all safety is in an E2E protection with high coverage | The external device has a sufficiently strong CRC and counter. The IP then only has to avoid disturbing other blocks |

Option A does not remove the need for E2E: the SCL and SDA wires and the external device are outside the IP.

Option B does not relax the target metrics. ASIL decomposition reduces the process requirements of each channel, while SPFM, LFM and PMHF still follow the ASIL D of the original safety goal (ISO 26262-9, clause 5). The pair of IPs reaches that level because software compares the two channels.

### E.2 Assumed safety requirements

| # | Requirement |
|---|---|
| SR1 | Data corrupted inside the IP, from the APB to the SCL and SDA pins and back, must be detected |
| SR2 | The IP must not send a transfer that software did not request, and must not answer an address that is not its own, without reporting a fault |
| SR3 | A transfer or notification that is lost, repeated or late must be detected |
| SR4 | The IP must not hold SCL or SDA low forever without reporting a fault |
| SR5 | The IP must not hang the APB |
| SR6 | When a fault inside the IP is detected, the IP must enter the safe state and report the fault on a path that does not depend on software |
| SR7 | Faults in the safety mechanisms themselves must be found by the self-test |

These requirements aim at ASIL B at level 1 and at ASIL D at level 2.

**Safe state**: SCL and SDA are released, the controller and target are stopped, and `sf_safe_o = 1` (section 2.34.7). The IP stops and reports; it does not try to continue. A system that must keep operating needs its own redundant path.

**Detection and reaction times** (both clocks at 100 MHz):

| Fault | Time |
|---|---|
| Logic fault, level 2: from a wrong output to the release of SCL and SDA | 4 cycles = 40 ns |
| Configuration register: from the bit flip to the report on `sf_fault_p_o` | 3 cycles = 30 ns |
| Control state on the I2C side, level 1: from the bit flip to the release of SCL and SDA | 5 cycles = 50 ns |
| Wrong data on the bus, level 1 | End of that byte: 90 µs at 100 kbit/s, 22.5 µs at 400 kbit/s |
| Wrong clock frequency | At most 2 × `WIN` cycles of `PCLK`: about 20 µs |
| Stuck IP | `SF_WDG`: 35 ms with the reset value |

The slowest element is `SF_WDG`. Software sets it according to the time allowed by the system.

### E.3 Safety mechanisms

The column "Technique" gives the corresponding technique in ISO 26262-5:2018, Annex D (`D.x`) or ISO 26262-11:2018 (`11: x`), and the coverage that the standard regards as typical: low 60 %, medium 90 %, high 99 %. The detection time ends when the IP records the fault; the `sf_fault_*_o` outputs report it one cycle later. `T` is one `I2C_CLK` cycle and `Tp` one `PCLK` cycle.

| # | Mechanism | Level | Technique and typical coverage | Detection time | `SF_FSTAT` bit | Tested by |
|---|---|---|---|---|---|---|
| SM1 | Parity on the APB (2.34.3) | 1, 2 | D.2.5.2, multi-bit redundancy: medium | Same access | `APB_PE` | `SF_INJ` 0 |
| SM2 | Parity of the configuration and status registers (2.34.2) | 1, 2 | 11: 5.1.13.6, parity: low for memories; here checked in every cycle, and combined with SW1 | 2 Tp or 2 T | `CFG_PE`, `CFGI_PE` | `SF_INJ` 1, 2 |
| SM3 | FIFO ECC and pointer check (2.34.2) | 1, 2 | 11: 5.1.13.1, ECC: high | When the entry is read; pointers: 2 cycles | `FIFO_UE`, `FIFO_CE`, `CE_THR` | `SF_INJ` 3, 24 |
| SM4 | Clock boundary protection (2.34.2) | 1, 2 | D.2.5.2: medium | Before the data is used | `CDC_ERR` | `SF_INJ` 4 |
| SM5 | Control logic parity (2.34.2) | 1, 2 | 11: 5.1.13.6; checked in every cycle | 2 T or 2 Tp | `FSM_PE` | `SF_INJ` 5 |
| SM6 | Bus checker (2.34.4) | 1, 2 | D.2.5.9, read-back of sent data: medium | End of the byte; right to drive: 2 T | `BUS_DAT`, `BUS_DRV` | `SF_INJ` 6, 7; loopback |
| SM7 | Pin monitor (2.34.4) | 1, 2 | D.2.4.4, monitored outputs: high | `SF_PAD` | `PAD_SCL`, `PAD_SDA` | `SF_INJ` 8, 9 |
| SM8 | Progress watchdog (2.34.4) | 1, 2 | D.2.5.8, timeout monitoring: medium | `256 × SF_WDG` T | `WDG_TO` | `SF_INJ` 10 |
| SM9 | Clock monitor (2.34.5) | 1, 2 | D.2.7.2, window monitoring with a different clock: medium | Loss of `I2C_CLK`: `32 × LIM` Tp; wrong frequency: 2 windows; `PCLK` stopped: `MAX` + 2 T | `CLK_LOST`, `CLK_RATIO` | `SF_INJ` 11, 12 |
| SM10 | Reset monitor (2.34.5) | 1, 2 | D.2.7.3, logical monitoring: medium | `SYNC_STAGES` + 2 cycles of the other domain | `RST_ERR` | `SF_INJ` 17 |
| SM11 | Check signals of interrupts and DMA (2.34.3) | 1, 2 | D.2.5.1: low; with a software timeout: medium | Same cycle, at the receiver | `DMA_PE` | `SF_INJ` 13 |
| SM12 | Lockstep with a 2-cycle delay (2.34.6) | 2 | Full hardware redundancy with comparison: high | 4 cycles after the wrong output | `LS_P`, `LS_I`, `LS_CMP` | `SF_INJ` 14–16; `SF_TEST.CMP_GO` |
| SM13 | Configuration lock (2.34.8) | 1, 2 | Avoids unintended writes by other software | Same write | `LOCK_ERR` | Write while the lock is closed |
| SM14 | Second PEC calculation (2.34.4) | 1, 2 | Hardware redundancy with comparison, only for the PEC block; counted as 90 % | End of the byte + 1 T | `BUS_DAT` | `SF_INJ` 6 |
| SM15 | SCL phase check (2.34.4) | 1, 2 | Second measurement with a separate counter; counted as 90 % | 2 T after SCL changes too early | `BUS_DRV` | `SF_INJ` 7 |

Mechanisms outside the IP that the numbers in section E.5 include:

| # | Mechanism | Technique | Provided by |
|---|---|---|---|
| SW1 | Periodic read-back and comparison of the configuration registers (4.29.1) | D.2.5.4: high for static configuration | Software |
| SW2 | E2E: CRC, counter and timeout in the application data (4.29.4) | D.2.5.6 + D.2.5.7 + D.2.5.8: high | Software and the external device |
| SW3 | Read-back from the device after a write, or repeated transfer | D.2.5.5, D.2.5.9: medium | Software |
| SW4 | Self-test at start-up and periodically (4.29.2) | — | Software |
| SYS1 | Monitoring of `PCLK`, `I2C_CLK`, supply and temperature with an independent reference | D.2.7 | SoC |
| SYS2 | LBIST at start-up | — | SoC |

**Coverage of each mechanism.** "Safe" in the last column means that the IP enters the safe state with the reset value of `SF_SEN`; "report" means that only the `sf_fault_*_o` outputs react, and the SoC or software decides.

| # | Covers | Does not cover, and what covers that part | Default reaction |
|---|---|---|---|
| SM1 | APB request wires from the sender to the IP; `PRDATA`, `PREADY` and `PSLVERR` to the SoC | Address decoding and read data selection inside the IP: SW1 at level 1, SM12 at level 2 | Access ignored, `PSLVERR`; report |
| SM2 | Every bit of the configuration registers, of the copy in effect and of the status registers | Register write logic: SW1, SM12 | Safe |
| SM3 | FIFO data, a read from the wrong row, the pointers | Three or more wrong bits in one entry: counter and CRC in E2E | Entry not used; safe |
| SM4 | Data and handshake signals between the two clocks | A handshake that stops completely: `CLKMON`, SM8. Synchronizers of the level bits in `STATUS` and `BUSMON`: no mechanism at either level; software timeout | Data not used; safe |
| SM5 | State bits of the 21 control groups | Next-state logic: SM6, SM8, E2E, SM12 | Safe |
| SM6 | Byte path from the FIFO to the wire and back; clock count; right to drive | Input filters, which are shared with both roles: E2E, SM12. Contents of the bytes that the IP generates itself: SM12 | Wrong byte: report. No right to drive: safe |
| SM7 | Open pull-down transistor, line shorted to the supply, input stuck at 1 | Line stuck at 0: `SCL_TOUT`, `SDA_TOUT`, SM8 | Report |
| SM8 | Every kind of hang during a transfer | Hang while idle: software timeout in the next transfer | Report |
| SM9 | Loss of one clock; wrong ratio of the two frequencies | Both clocks deviating by the same factor; short disturbances on a clock: SYS1, SM12 | Wrong ratio: safe. Loss of `I2C_CLK`: report, and the SoC asserts both `PRESETn` and `I2C_RSTn` to release the bus |
| SM10 | Reset of only one domain, however short | Reset of both domains: `SF_STAT.RSTF` | Safe |
| SM11 | Interrupt and DMA handshake wires between the IP and the SoC | Logic that generates interrupts and DMA requests: software timeout, SM12 | `ack` ignored; report |
| SM12 | All logic that exists in both copies | FIFO storage: SM3. Clocks, resets, pads: SM9, SM10, SM7. Common causes: E.6 | Safe |
| SM13 | Unintended writes to the configuration | A wrong value written while the lock is open: SW1 | Write ignored, `PSLVERR` |
| SM14 | PEC block | Shared input filters: E2E, SM12. The interval after a misplaced START, `SCL_TOUT` or a bus clear, up to the next address byte | Report |
| SM15 | SCL low phase, SCL high phase and hold time after START shorter than configured, in the controller role | Phases that are too long: SM8. tSU;STO, tBUF, hold and setup time of SDA: E2E, SM12 | Safe |

**False alarms.** The five usual causes are all in the configuration or the integration: `CLKMON.LIM` is smaller than the formula in section 4.28; `SF_PAD` is shorter than the real fall time of the bus; `SF_WDG` is shorter than the longest SCL hold; `SF_CLKLIM` is tighter than the real tolerance of the clocks, or `PCLK` changes its frequency while `CLK_EN = 1`; the APB bridge shortens the address without computing `PADDRCHK` again. `BUS_DAT` also occurs when there is real noise on the wires.

### E.4 Failure modes and detection

Fault model: permanent faults (stuck-at, open, short, delay) and transient faults (a flipped bit, a pulse in the logic), according to ISO 26262-11, clause 5.1.

| Failure mode | Cause inside the IP | Level 1 mechanisms | Added at level 2 |
|---|---|---|---|
| Wrong data | Flipped bit in a FIFO or the data path; error on the APB | SM1, SM3, SM6, E2E | SM12 |
| Wrong PEC result: a corrupted packet is accepted, or a wrong PEC is sent | PEC block | SM14, E2E | SM12 |
| Wrong target address or direction | Flipped bit in a command or in `TADDR` | SM2, SM3, SM5, SM6, E2E | SM12 |
| Lost byte or transfer | FIFO pointer, state machine, handshake between the clocks | SM3, SM4, SM5, SM8, E2E counter | SM12 |
| Repeated byte or transfer | FIFO pointer, handshake | SM3, SM4, E2E counter | SM12 |
| Unintended transfer | State machine, command bit in `CTRL` | SM2, SM5, SM6 | SM12 |
| Too slow or stuck | State machine, counter, clock | SM8, SM9, software timeout | SM12 |
| Wrong bus timing | `TIM_*` registers, counters, clock frequency | SM2, SM9, SM15 (SCL phases), SM6 (clock count) | SM12 |
| SCL or SDA held low forever | Output stage, state machine, pad | SM5, SM6, SM8, `SCL_TOUT`, `SDA_TOUT` | SM12 |
| SCL or SDA cannot be pulled low | Output stage, pad | SM7 | SM12 (logic part) |
| Lost or spurious interrupt or DMA request | Interrupt logic, interrupt lines | SM11, software timeout | SM12 |
| Missing or spurious wake-up | Wake-up block | SM5, software timeout | SM12 |
| APB hang | `I2C_CLK` stopped; fault in the logic that generates `PREADY` | `CLKMON` (2.19.5); bus timeout in the SoC (AoU-H11) | SM12 reports |
| Lost configuration | Unintended reset of one domain | SM10, `SF_STAT.RSTF` | — |

### E.5 Estimated metrics

> **This is not an FMEDA.** The numbers are computed from estimated flop counts, assumed gate counts and the typical coverage of the standard. Use them to select a configuration, not for sign-off.

| Configuration | SPFM, permanent faults | SPFM, transient faults | LFM, self-tests of the IP | LFM, with LBIST | PMHF, share of the IP |
|---|---|---|---|---|---|
| Level 1, hardware only | 74.9 % | 92.9 % | 92.9 % | 97.9 % | 0.628 FIT |
| Level 1 with SW1 and timeouts | 87.1 % | 96.1 % | 93.6 % | 98.1 % | 0.330 FIT |
| Level 1 with SW1, timeouts and SW3, no CRC | 95.8 % | 97.4 % | 94.1 % | 98.3 % | 0.146 FIT |
| Level 1 with SW1 and E2E | 97.8 % | 98.1 % | 94.1 % | 98.3 % | 0.093 FIT |
| Level 2, hardware only | 97.6 % | 96.9 % | 95.1 % | 98.6 % | 0.131 FIT |
| Level 2 with SW1 and E2E | 99.8 % | 99.7 % | 95.2 % | 98.6 % | 0.013 FIT |
| *ASIL B target* | *90 %* | *90 %* | *60 %* | *60 %* | *100 FIT for the whole system* |
| *ASIL D target* | *99 %* | *99 %* | *90 %* | *90 %* | *10 FIT for the whole system* |

The assumptions are chosen so that the results are lower than the real values:

- Every fault is regarded as dangerous. Only the observation outputs `status_*` are out of scope (AoU-H10).
- Parity is counted only for the storage bits, not for the logic that generates their value: broken logic gives wrong data with the correct parity of that wrong data.
- A part that is covered by several mechanisms gets only the coverage of the best one. No mechanism is counted with more than 99 %.
- Raw failure rates: 1000 FIT/Mbit for transient faults of flops (2.86 FIT for the IP) and 0.05 FIT per 1000 gates for permanent faults (1.69 FIT). Replace them with the numbers of the foundry.
- `FIFO_DEPTH = TFIFO_DEPTH = 16`, other parameters at their defaults. Section A.9 gives the area.

The synchronizers of the level bits in `STATUS` and `BUSMON` have no mechanism (section 2.34.2). They are counted with a coverage of 0 % and make up 44 % of the residual faults of level 2.

**Sensitivity**: SPFM when an assumption is wrong (permanent / transient, %).

| Assumption | Level 1, hardware | Level 1, SW1, timeouts, SW3 | Level 1, SW1 and E2E | Level 2, hardware | Level 2, SW1 and E2E |
|---|---|---|---|---|---|
| Original assumptions | 74.9 / 92.9 | 95.8 / 97.4 | 97.8 / 98.1 | 97.6 / 96.9 | 99.8 / 99.7 |
| Parity accepted with only 90 % | 71.9 / 88.1 | 94.2 / 94.9 | 97.7 / 98.0 | 97.6 / 96.9 | 99.8 / 99.7 |
| Parity accepted with only 60 % | 62.0 / 72.2 | 94.2 / 94.9 | 97.7 / 98.0 | 97.6 / 96.9 | 99.8 / 99.7 |

The conclusion for level 1 with software therefore does not depend on the coverage that the assessor accepts for parity. Level 2 in hardware alone does not reach 99 % with the assumptions of the table, not even with a coverage of 99.9 % for the lockstep and the ECC (98.4 / 97.7). It only just touches 99.0 % if every part that is not duplicated, that is, the synchronizers, the Gray pointers, the handshakes and the clock and reset trees, is also proven to have a coverage of 99 %; do not rely on this case. The residual faults are in the synchronizers, pointers and FIFO storage, which are not duplicated.

### E.6 Dependent failures

Lockstep is effective only if a common cause does not make both copies fail in the same way (ISO 26262-11, clause 4.7).

| Common cause | Measure in the IP | Task of the SoC |
|---|---|---|
| Wrong or lost clock | SM9; 2-cycle delay between the copies | Clock monitoring with an independent source |
| Spurious or stuck reset | SM10; `SF_STAT.RSTF` | Glitch filter on the reset lines |
| Voltage drop, supply noise | 2-cycle delay; ECC, parity | Voltage monitoring |
| Common inputs (APB, SCL, SDA, DMA) | SM1, SM11 | E2E |
| A local defect that touches both copies | The copies share no gates | Place the copies in separate areas; check the layout |
| SCL and SDA filters shared by both roles and the bus checker | Level 2: the filters are inside the lockstep | E2E at level 1 |
| Shared path to the safe state | Two flags with opposite levels, each able to block the outputs alone; `sf_fault_*_o` uses a two-wire code | AoU-H1, AoU-H2 |
| The same design error in both parts | The bus checker, the second PEC calculation and the SCL phase check use logic that differs from the part they check | — |
| Stuck DFT pin | No mechanism inside the IP. `dft_test_en_i` stuck at 1: both domains, including the checkers, lose their functional clock, and the bus is released; software detects it by timeout (AoU-S3) | Lock the DFT pins during operation (AoU-H7) |
| Wrong configuration by software | SM13, SW1 | MPU |
| Temperature, aging | — | Temperature sensor; periodic self-test |

For option B of section E.1, the table applies to the pair of IPs: they must not share an unmonitored clock, a reset or adjacent pins.

### E.7 Assumptions of use

The SoC and software **must** meet these conditions. If one of them is violated, the analysis in sections E.4 and E.5 is no longer valid.

**SoC hardware**

| # | Requirement | Level |
|---|---|---|
| AoU-H1 | Connect both `sf_fault_p_o` and `sf_fault_i_o` to the fault collector. Every code other than `2'b01` is a fault | 1, 2 |
| AoU-H2 | The fault collector has a reaction that needs no software (reset the IP, or bring the system to its safe state) when software does not respond within the allowed time | 1, 2 |
| AoU-H3 | Monitor `PCLK` and `I2C_CLK` with an independent reference. When `I2C_CLK` dies, assert both `PRESETn` and `I2C_RSTn` (AoU-H9): a reset is the only way to release SCL and SDA in that case | 1, 2 |
| AoU-H4 | Monitor the supply and temperature of the domain that contains the IP | 1, 2 |
| AoU-H5 | The APB supplies the `*CHK` signals and checks `PRDATACHK`, `PREADYCHK` and `PSLVERRCHK`; otherwise the APB path needs another measure | 1: recommended; 2: mandatory |
| AoU-H6 | The interrupt receiver checks `irq_chk_o`, or software has a timeout for every wait for an interrupt | 1, 2 |
| AoU-H7 | `dft_test_en_i`, `dft_scan_en_i` and `dft_clk` are tied or locked to 0, and `dft_rst_n` to a constant level, during operation | 1, 2 |
| AoU-H8 | LBIST at start-up with a stuck-at coverage ≥ 90 % | 2 |
| AoU-H9 | `PRESETn` and `I2C_RSTn` are filtered against glitches and are always asserted together | 1, 2 |
| AoU-H10 | The `status_*` outputs, including `status_intr_stat_o`, are used for observation only. No safety function depends on them | 1, 2 |
| AoU-H11 | The APB of the SoC has a timeout for `PREADY`. `CLKMON` ensures that the IP does not hang the bus when `I2C_CLK` is lost, but it cannot ensure this when the logic that generates `PREADY` is itself broken | 1, 2 |

**Software**

| # | Requirement | Level |
|---|---|---|
| AoU-S1 | Initialize as in section 4.29.1: write every configuration register from constants of the software, `CLKMON.LIM` as in section 4.28, enable all mechanisms, lock the configuration, read back and compare | 1, 2 |
| AoU-S2 | End-to-end protection for safety-related data: CRC, counter, timeout (section 4.29.4). For a device without support, read twice, or read back after a write | 1, 2 |
| AoU-S3 | Every wait for a transfer has a timeout from a timer that does not depend on the IP | 1, 2 |
| AoU-S4 | Run the complete self-test (section 4.29.2, including the tests that the example code leaves out) at every start-up, and at least once in every multiple-point fault detection interval of the system | 1, 2 |
| AoU-S5 | Compare the configuration registers periodically, within the time allowed by the system or before each group of safety-related transfers | 1: mandatory; 2: recommended |
| AoU-S6 | Check `SF_FSTAT[18:0] = 0` and `SF_STAT.RSTF = 0` before using the data of a safety-related transfer | 1, 2 |
| AoU-S7 | After `LS_P`, `LS_I`, `LS_CMP` or `RST_ERR`: hardware reset of both domains, not only `SWRST` | 1, 2 |
| AoU-S8 | Clear `SF_CTRL.CLK_EN` before intentionally stopping `PCLK` or changing its frequency, and set it again afterwards (section 4.27) | 1, 2 |

**System**

| # | Requirement |
|---|---|
| AoU-Y1 | The external device and the SCL and SDA wires are outside the scope of the IP. The safety analysis of the system must include them separately |
| AoU-Y2 | The system tolerates that I2C stops operating (the safe state of the IP), or has a redundant path |
| AoU-Y3 | The fault tolerant time interval (FTTI) is longer than the detection and reaction time of the slowest mechanism in use plus the processing time of the SoC and software |

### E.8 Assessment for ASIL B and ASIL D

An ASIL belongs to a safety goal of the system, so an IP does not "reach an ASIL" by itself. This section answers a narrower question: is the architecture of the IP capable of supporting that target, and under which conditions? Each criterion has one of three results:

- **Met**: the estimated metric or the structure satisfies the criterion.
- **Met with conditions**: satisfied only when the named assumptions are implemented, or when an assumed value is proven.
- **Open**: no evidence yet, independent of the architecture.

**Conclusion**

| | ASIL B with `SAFETY_LVL = 1` | ASIL D with `SAFETY_LVL = 2` |
|---|---|---|
| SPFM, hardware only | **Not met** for permanent faults: 74.9 % against 90 % | **Not met**: 97.6 % for permanent and 96.9 % for transient faults, against 99 % |
| SPFM, with software | Met with conditions: SW1, timeouts and E2E (97.8 %), or SW1, timeouts and SW3 (95.8 %). SW1 and timeouts alone do **not** meet it: 87.1 % | Met with conditions: E2E is **mandatory** (99.8 % and 99.7 %) |
| LFM | Met: 92.9 % against 60 % | Met: 95.1 % against 90 %; 98.6 % with LBIST |
| PMHF, share of the IP | Met: less than 1 % of 100 FIT | Met: about 0.1 % of 10 FIT with E2E; 1.3 % with hardware alone |
| Requirements SR1–SR7 | Met with conditions (table below) | Met with conditions (table below) |
| Timing | Met with conditions: `SF_WDG` is set according to the time really allowed | As level 1 |
| Dependent failures | Met with conditions: E.6 | Open: waiting for the layout |
| Systematic faults (process) | Open | Open |
| **Capability of the architecture** | **Suitable for targets up to ASIL B** when AoU-S1 to AoU-S6 are implemented | **Suitable for targets up to ASIL D** with option A, when E2E is present |
| **Can an ASIL be claimed already?** | **No** | **No** |

- **Level 1 is not an ASIL B solution in hardware alone.** It needs a periodic read-back of the configuration (AoU-S5), timeouts (AoU-S3), **and** a check of the data in software (AoU-S2): E2E, or transferring twice or reading back (SW3) when the external device has no CRC. A timeout does not see wrong data, so the first two are not enough.
- **With a complete E2E, level 1 adds only little to the SPFM**: SW1 and E2E on an IP with `SAFETY_LVL = 0` already give 97.7 % and 98.0 %; SW1, timeouts and SW3 give 92.2 %. The value of level 1 lies elsewhere: detection within a few cycles or one byte instead of after the whole message, immediate release of the bus so that other devices can still use it, protection when the external device has no CRC, and a fault report even when software is not running.

**By requirement of section E.2**

| Requirement | Level 1 for ASIL B | Level 2 for ASIL D |
|---|---|---|
| SR1, wrong data | Met with conditions: AoU-S2 | Met with conditions: AoU-S2, for the wires and the external device |
| SR2, unintended transfer, wrong address | Met with conditions: AoU-S1, AoU-S5 | Met |
| SR3, lost, repeated, late | Met with conditions: AoU-S2, AoU-S3 | Met with conditions: AoU-S3. Lockstep does not see a CPU or DMA that does not respond in time |
| SR4, line held forever | Met with conditions: AoU-H3. If `I2C_CLK` dies while the IP pulls a line, only a reset releases it | As level 1 |
| SR5, APB hang | Met with conditions: AoU-H11 | As level 1 |
| SR6, safe state and fault report | Met with conditions: AoU-H1, AoU-H2 | As level 1 |
| SR7, latent faults | Met with conditions: AoU-S4 | Met with conditions: AoU-S4, AoU-H8 |

**Time budget.** The detection time plus the reaction time must be shorter than the time allowed by the system (FTTI), after the time of the SoC and software has been subtracted (AoU-Y3). Every mechanism except the watchdog takes less than 0.1 ms at 100 MHz and 400 kbit/s. For an FTTI of 1 ms or more, the limits are therefore `SF_WDG`, the period of the configuration read-back and the software timeouts. Example with FTTI = 20 ms and an SoC that needs 2 ms to react: watchdog at most 18 ms, `VAL` = ⌊18 ms × 100 MHz / 256⌋ = 7031 = `0x1B77`, and every device on the bus must hold SCL for less than 18 ms. SMBus devices may hold it for up to 25 ms, so they cannot be used with this FTTI without an additional restriction.

**Recommended configurations**

| Case | Configuration |
|---|---|
| ASIL B, external device with a CRC | Level 1, SW1, E2E |
| ASIL B, external device without a CRC | Level 1, SW1, timeouts, transfer twice or read back |
| ASIL D, one bus | Level 2 with E2E. Do not rely on the hardware alone |
| ASIL D, redundant sensors | Two IPs with level 1 (option B). The area of two level 1 IPs (2 × 1.36) is about 14 % larger than that of one level 2 IP (2.4), but this option also covers the wires and the external devices |

### E.9 Evidence still required

Before an ASIL can be claimed for a product that uses this IP, the following is still required:

- a development process and an independent assessment according to ISO 26262-2, -5 and -8 for the ASIL in question, including the confidence in the tools;
- an FMEDA on the real netlist with the failure rates of the foundry, in place of the estimate in section E.5;
- a fault injection campaign that measures the real coverage of each mechanism and confirms that there are no false alarms at any frequency ratio of the two clocks. For ASIL D, the goal for the lockstep and ECC parts is ≥ 99.5 %;
- a deductive analysis (FTA) from SR1–SR7, for ASIL D;
- a dependent failure analysis on the layout (section E.6);
- a safety analysis of the system in which each assumption of section E.7 is confirmed.

---

*End of document.*
