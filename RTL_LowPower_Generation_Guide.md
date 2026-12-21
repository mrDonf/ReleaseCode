# Low-Power RTL Generation Guide

This guide is for an AI agent that **writes synthesizable Verilog/SystemVerilog RTL from a specification**. Follow it so that the RTL you generate makes the synthesis tool (Design Compiler / Power Compiler, Genus, Yosys and similar) build a design with **low dynamic power**:
- most flip-flops behind clock gates;
- few clock sinks that toggle on every cycle;
- clock gates that open only when data really changes;
- quiet data paths.

The guide is complete on its own. It contains everything needed: the power model, how synthesis tools turn RTL into clock gates, the generation procedure, mandatory coding rules, code templates, decision formulas, a worked example and a final checklist.

**In scope** (RTL dynamic power):
- clock gating through register load enables, at the leaf level and across several levels;
- register organisation and grouping;
- operand isolation;
- glitch reduction;
- data and bus hold;
- FSM and counter coding;
- memory access.

**Out of scope:** power gating, multiple power domains, UPF, isolation and retention cells, multi-VDD, and library or Vt selection. Never generate them.

Conventions:
- `q` (suffix `_q`) is a register output.
- `nxt` (suffix `_nxt`) is the value the register should hold after the next clock edge.
- `en` (suffix `_en`) is a load enable: the register is written only when `en = 1`.
- *Duty* `d` of an enable is the fraction of clock edges at which it is 1.
- An enable is **exact** if `en = 0` implies `nxt == q`.
- *Efficiency* of a clock gate is the fraction of its open edges at which a register behind it really changes.

---

## Contents

0. [The ten golden rules](#0-the-ten-golden-rules)
1. [Why: where dynamic power goes](#1-why-where-dynamic-power-goes)
2. [What the synthesis tool does with your RTL](#2-what-the-synthesis-tool-does-with-your-rtl)
3. [Generation procedure: from spec to low-power RTL](#3-generation-procedure-from-spec-to-low-power-rtl)
4. [Mandatory coding rules](#4-mandatory-coding-rules)
5. [Template library](#5-template-library)
6. [Grouping and gating structure](#6-grouping-and-gating-structure)
7. [Data-path activity](#7-data-path-activity)
8. [Enable timing](#8-enable-timing)
9. [Architecture choices that save power](#9-architecture-choices-that-save-power)
10. [Cost model and decision formulas](#10-cost-model-and-decision-formulas)
11. [Worked example: APB timer/PWM](#11-worked-example-apb-timerpwm)
12. [Self-review checklist and anti-patterns](#12-self-review-checklist-and-anti-patterns)

---

## 0. The ten golden rules

1. **Every register has an explicit load enable**, written as `else if (en) q <= nxt;`. The only exception is a synchroniser for an asynchronous input. A register assigned on every cycle can never be clock-gated.
2. **Every enable is exact and narrow.** It is 1 only in the cycles where the value really changes or must be reloaded. Do not use enables of the form "while busy": load operands on `start`, shift on the shift strobe, count only while counting.
3. **Group registers by update event.** Registers written by the same event share one enable expression and one `always_ff`. Every group has **≥ 3 bits**, preferably 4–32.
4. **Separate fast registers from slow ones.** Counters and shift registers do not share a gate with configuration or status registers.
5. **FSM state is written under a state-change enable.** Never write `state <= state_nxt` unconditionally.
6. **No hidden holds:**
   - no `q <= (q & ~clr) | set`;
   - no `q <= 0` default on every cycle;
   - no `else q <= '0` as the last branch;
   - no `'x` assignments.
7. **Shared conditions are named AND factors.** Write `en = blk_active & local_cond`, so the tool can build a multi-stage gating tree. Every child enable must imply its parent term.
8. **Enables are shallow.** Derive them from registered state and decoded flags, not from deep arithmetic or late inputs.
9. **Quiet data paths:**
   - wide operators take their operands from registers loaded only when the result is used;
   - otherwise, AND-isolate the operands;
   - buses hold their value instead of returning to zero.
10. **Never put logic on a clock.** Use enables and ticks, never `clk & en` and never divided clocks. Use one clock edge per domain.

---

## 1. Why: where dynamic power goes

`P_dyn = Σ α·C·V²·f`, plus the internal power of the cells. The clock net has activity α = 1. Every flip-flop clock pin, every clock buffer and every clock gate (ICG) that is not itself gated toggles on **every** cycle, even when no data changes. In a control-dominated block (peripheral, bus controller, CPU control path) the clock dominates.

Measured on a 1.4 k-flop serial-bus controller (130 nm-class library, 50 MHz, routed, realistic activity):

| Item | Value |
|---|---|
| Clock network + flip-flop internal power | 97.5 % of dynamic power with naive RTL |
| One ungated flip-flop (its clock pin + its share of the clock tree) | ≈ 4.45 µW |
| One clock gate whose own clock is not gated (it toggles even when closed) | ≈ 3.35 µW |
| One gated flip-flop at duty d | ≈ 2.43·d µW |
| All combinational logic | 1–3 % |
| Rewriting the same function with exact enables, same tool settings | −66 % total power (bus controller), −56 % (small RISC-V core) |
| Adding a two-level gating tree (block gate above leaf gates) | a further −67 % |

**Priorities:**
1. registers that have no enable;
2. the number of free-running clock sinks (ungated flops plus top-level gates);
3. enable efficiency;
4. data-path toggling.

For arithmetic-heavy blocks (DSP, multipliers, wide adders), data-path toggling (§7) moves up to second place.

---

## 2. What the synthesis tool does with your RTL

### 2.1 How a clock gate is inferred

The tool gates **registers with a synchronous load enable**. In RTL, that means a register with a feedback path that keeps its value:

```systemverilog
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)  q <= RST;
  else if (en) q <= nxt;          // hold when !en  ->  feedback mux  ->  clock gate
```

The tool removes the feedback multiplexer and puts an integrated clock-gating cell (ICG: a latch transparent while the clock is low, followed by an AND gate) in front of the flops' clock pins. Registers whose enable functions are **logically equivalent** share one ICG.

A group of registers is gated only if **all** of these hold:

| Condition | What it means for your RTL |
|---|---|
| The enable is not constant | A register assigned on every cycle has enable ≡ 1. It is reported as *"always enabled"* and stays ungated. |
| The enable is visible as a hold structure | A hold computed by a Boolean equation (`q <= q & ~clr \| set`) or hidden in a two-process FSM may not be recognised (*"enable condition not met"*). |
| Width ≥ the minimum bit width (default **3**) | 1- and 2-bit registers with a private enable stay ungated (*"min bitwidth not met"*). |

Other inference behaviour:
- **Synchronous reset** counts as a synchronous control, so the gate enable becomes `en | srst`. Keep it inside the same `if` chain.
- **Max fan-out:** a group larger than the fan-out limit (often 16–64) gets several ICGs with the same enable. Each one is another free-running sink unless a parent gate covers it.
- **Common-factor (enhanced) gating:** several small groups whose enables share a visible AND factor can be gated together by that factor, if their total width is ≥ 2 × the minimum (6 by default).
- **Multi-stage gating:** the tool can factor a common AND term out of several leaf enables into an upper gate, so that a gate drives gates. It **only factors enables that already exist and that are written as AND terms**. It never creates an enable for a register that has none.
- **Gating across hierarchy:** sharing an enable across module boundaries needs a special mode and boundary optimisation. Most flows gate inside each module, so compute each enable in the module that owns its registers.
- **XOR self-gating** is an optional tool feature that compares D with Q to make an enable for registers that have none. It is a weak safety net: it costs XORs and timing, and it is often unavailable. An exact enable written in RTL is cheaper and narrower.
- **Operand isolation** is not done automatically by mainstream flows. It must be written in RTL (§7).
- **Multibit flops** are gated only if all their bits share the same enable. Same-enable groups help here too.

### 2.2 Clock-gate timing

The ICG sits upstream of its flops in the clock tree, so its clock arrives earlier than the flops' clock. The enable must arrive before that earlier edge. A gate higher in the tree (a parent gate) sees an even earlier edge. As a result, deep or late enables can fail timing, and the tool or engineer then removes the gate.

### 2.3 What not to generate

- `assign gclk = clk & en;` glitches and is not timed as a clock gate.
- Divided clocks generated by flops create new clock domains.
- Latches outside a dedicated clock-gate wrapper.

All gating must come from enables (preferred), or from one technology-independent ICG wrapper (§5.13) when an explicit gating tree is requested.

---

## 3. Generation procedure: from spec to low-power RTL

Do these steps in order. Keep the artefacts of steps 2–3 as a comment block at the top of each module (the **power plan**).

### Step 1. Extract from the spec

- Functions, modes and **idle states**: what the block does when nothing happens. Idle is usually most of the time.
- **Events** that change state: register writes, transfer start/stop, byte received, timer tick, input edge, error.
- **Rates**: how often each event occurs relative to the clock. Examples: configuration once per use case; one start per transfer; one tick per N cycles; one data bit per baud period.
- **Observability**: outputs, readable registers, interrupts, and their exact cycle timing.
- **Mission profile**: which use cases dominate (idle, low-rate traffic, burst traffic). Optimise the common case.

### Step 2. Register plan

List every state element before writing code:

| Group | Registers (bits) | Update events → enable | Rate class | Reset | Notes |
|---|---|---|---|---|---|
| `cfg_ctrl` | run, irq_en, pol (3) | `cfg_wr & sel_ctrl` | static | async | packed to reach 3 bits |
| `cnt` | cnt (16) | `tick` | per tick | async | wraps at period |
| … | | | | | |

Rate classes: **static** (configuration), **per-transfer**, **per-byte/word**, **per-bit/tick**, **every cycle**. Every-cycle registers must be justified (synchronisers or true per-cycle data). They are the only registers without an enable.

### Step 3. Enable architecture

- Define **block terms**: rare, shared conditions such as `cfg_wr` (any register write), `xfer_active`, `fifo_push`, `core_active`.
- Write every leaf enable as `block_term & local_term` where possible (§6.3).
- Check widths: groups narrower than 3 bits must be merged with groups written by the same event, or packed into the same register word.
- Decide merges and splits with the formulas in §10.

### Step 4. Write the RTL

Use the templates of §5 and obey every rule of §4.

### Step 5. Data-path pass

Apply §7: isolate wide operators, hold buses, register glitchy broadcast signals, choose low-toggle encodings.

### Step 6. Self-check

- Add the enable assertions (§5.14).
- Go through the checklist (§12).
- Make sure that every register of the module appears in the power plan with its enable.

---

## 4. Mandatory coding rules

| ID | Rule |
|---|---|
| R1 | Each register group has one `always_ff` with the shape `if (rst) … else if (grp_en) grp_q <= grp_nxt;`. |
| R2 | `grp_nxt` is computed combinationally, separately (`always_comb` or `assign`). For fields that do not change, the default is `grp_nxt = grp_q`. |
| R3 | `grp_en` is a separate named signal: the OR of the update events of the group. |
| R4 | No unconditional assignment to a register in a clocked block, except synchronisers (R13). |
| R5 | No `'x` / `'z` assignments; no `default: q <= 'x`. Use the hold value or a defined constant. |
| R6 | No per-cycle defaults inside `always_ff` (`q <= 0;` followed by `if (ev) q <= 1;`). |
| R7 | A synchronous reset is part of the enable: `if (srst \| en) q <= srst ? RST : nxt;`. |
| R8 | FSMs: next-state logic in `always_comb` with default `st_nxt = st_q`; register written `else if (st_en) st_q <= st_nxt;`. |
| R9 | One clock edge per clock domain; slow functions use **tick enables**, never divided clocks. |
| R10 | No logic on clock nets, and no latches except inside the ICG wrapper. |
| R11 | No `initial` blocks for state; resets define the state. |
| R12 | Do not wrap functional logic in `ifdef SYNTHESIS` / `translate_off`. Only assertions and simulation checks go there. |
| R13 | Synchronisers: two (or more) plain flops per asynchronous input bit, no enable, nothing else. |
| R14 | Storage arrays: `if (wr_en_row) mem[i] <= wdata;`. A reset on storage only if the spec makes the stored value observable before it is written. |
| R15 | Enables are combinational functions of registered state, decoded registered flags, and qualified (selected) inputs. No arithmetic deeper than a comparison. |
| R16 | Do not use `unique` / `priority` / `parallel_case` unless exclusivity is guaranteed by construction. |

---

## 5. Template library

Every template is synthesizable SystemVerilog. Rename signals to fit the design.

### 5.1 Generic register group

```systemverilog
// group g: fields written by events ev_a, ev_b   (rate: per transfer)
logic [W-1:0] g_q, g_nxt;
logic         g_en;

always_comb begin
  g_nxt = g_q;                          // unchanged fields reload themselves (exact)
  if (ev_a) g_nxt          = a_val;
  if (ev_b) g_nxt[B-1:0]   = b_val;     // later assignment has priority
end
assign g_en = ev_a | ev_b;

always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)    g_q <= G_RST;
  else if (g_en) g_q <= g_nxt;
```

Some tools may derive a narrower per-field enable from the nested holds. That is fine if every resulting field is ≥ 3 bits. Fields below 3 bits must not depend on a private hold condition: let them reload with the whole group.

### 5.2 Set/clear flag and pulse register

```systemverilog
// set/clear flag (set has priority)
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)            flag_q <= 1'b0;
  else if (set | clr)    flag_q <= set;

// one-cycle pulse register: clocked only on the edge that sets it and the edge that clears it
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)            pls_q <= 1'b0;
  else if (pls_q | ev)   pls_q <= ev;
```

Single-bit flags are below the width threshold on their own. Put flags written by the same event into one vector, and give the vector the OR of the flag conditions as its enable.

### 5.3 FSM with state-change enable

```systemverilog
typedef enum logic [2:0] {S_IDLE, S_START, S_DATA, S_STOP} st_t;
st_t st_q, st_nxt;
logic st_en;

always_comb begin
  st_nxt = st_q;
  case (st_q)
    S_IDLE:  if (go)            st_nxt = S_START;
    S_START: if (tick)          st_nxt = S_DATA;
    S_DATA:  if (tick & last)   st_nxt = S_STOP;
    S_STOP:  if (tick)          st_nxt = S_IDLE;
    default:                    st_nxt = S_IDLE;
  endcase
end
assign st_en = (st_nxt != st_q);       // or the OR of the transition conditions

always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)     st_q <= S_IDLE;
  else if (st_en) st_q <= st_nxt;
```

Registers that are loaded on the same transitions, such as a bit counter reloaded on `S_START`, can share the state's group and enable. Data registers that change on other events keep their own groups.

### 5.4 Configuration register bank (APB-style)

```systemverilog
logic cfg_wr;                                   // block term shared by all config gates
assign cfg_wr = psel & penable & pwrite;

// one gate per register word: fields written together live in the same word
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)                          ctrl_q <= CTRL_RST;
  else if (cfg_wr & (paddr == A_CTRL)) ctrl_q <= pwdata[CTRL_W-1:0];

always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)                          div_q <= '0;
  else if (cfg_wr & (paddr == A_DIV))  div_q <= pwdata[15:0];
```

Rules for register banks:
- **Packing.** Pack small fields that software writes together into one word, so the word reaches ≥ 3 bits. A 1-bit control register with its own address stays ungated.
- **Byte enables.** If byte enables exist, prefer one gate per word with `nxt = (wdata & bmask) | (q & ~bmask)` when partial writes are rare. Use one gate per byte lane when partial writes are common.
- **Read data.** Gate the read mux with the select, so it is static while the bus is idle. Use an AND-OR one-hot mux. If read data must be registered, load it only on a read access, never on every cycle.

```systemverilog
always_comb begin
  prdata = '0;
  if (psel & ~pwrite)
    case (paddr)
      A_CTRL:  prdata = {{(32-CTRL_W){1'b0}}, ctrl_q};
      A_DIV:   prdata = {16'd0, div_q};
      default: prdata = '0;
    endcase
end
```

### 5.5 Status / interrupt registers

```systemverilog
// sticky status bits, software clears by writing 1 (W1C), hardware set wins
logic [N-1:0] st_q, st_nxt, st_set, st_clr;
logic         st_en;
assign st_set = hw_event_vec;                                     // per-bit pulses
assign st_clr = (cfg_wr & (paddr == A_STAT)) ? pwdata[N-1:0] : '0;
assign st_nxt = (st_q & ~st_clr) | st_set;
assign st_en  = (|st_set) | (cfg_wr & (paddr == A_STAT));
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)     st_q <= '0;
  else if (st_en) st_q <= st_nxt;

assign irq_o = |(st_q & ie_q);          // derived from flops: no extra register needed
```

If an output or mirror must be registered and is a function of slowly changing state, load it **on change**:

```systemverilog
assign out_nxt = f(state_q, cfg_q);       // group of >= 4 bits
assign out_en  = (out_nxt != out_q);      // exact by construction
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)      out_q <= '0;
  else if (out_en) out_q <= out_nxt;
```

Use load-on-change only for groups of ≥ 4 bits that change rarely. It costs one XOR per bit plus an OR tree. Never use it for counters or data paths that change on most cycles.

### 5.6 Counters and timers

```systemverilog
// down-counter: reload on start, count only while running and not done
assign cnt_en = start | (run & (cnt_q != '0));
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)      cnt_q <= '0;
  else if (cnt_en) cnt_q <= start ? LOAD : cnt_q - 1'b1;
assign done = run & (cnt_q == '0);        // zero detect is cheaper than compare-to-register

// prescaler producing a tick; the main counter's enable is the tick
assign tick   = run & (psc_q == psc_lim_q);
assign psc_en = run | (psc_q != '0);      // runs while enabled, clears once after stop
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)      psc_q <= '0;
  else if (psc_en) psc_q <= (tick | ~run) ? '0 : psc_q + 1'b1;

// timeout counter: cleared by activity, saturates at the limit (then its clock stops)
assign to_en  = act ? (to_q != '0) : (to_q != TO_LIM);
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)     to_q <= '0;
  else if (to_en) to_q <= act ? '0 : to_q + 1'b1;
assign timeout = (to_q == TO_LIM);

// wide free-running counter split into chunks: the upper chunk is clocked only on carry
assign lo_en = run | clr;
assign hi_en = (run & (&lo_q)) | clr;
always_ff @(posedge clk or negedge rst_n) if (!rst_n) lo_q <= '0; else if (lo_en) lo_q <= clr ? '0 : lo_q + 1'b1;
always_ff @(posedge clk or negedge rst_n) if (!rst_n) hi_q <= '0; else if (hi_en) hi_q <= clr ? '0 : hi_q + 1'b1;
// {hi_q, lo_q} behaves exactly like one wide counter
```

Counter rules:
- A counter is clocked only while it counts or clears.
- A counter whose value matters only up to a limit saturates there.
- Use ticks, not divided clocks.

### 5.7 Shift registers and serialisers

```systemverilog
assign sh_en = load | (busy & bit_tick);         // not "every cycle while busy"
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)     sh_q <= '0;
  else if (sh_en) sh_q <= load ? tx_data : {sh_q[W-2:0], 1'b0};

assign bc_en = load | (busy & bit_tick);         // same event -> may share the group
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)     bc_q <= '0;
  else if (bc_en) bc_q <= load ? NBITS - 1 : bc_q - 1'b1;   // bits left after the current one
```

### 5.8 FIFO and register file

```systemverilog
logic [W-1:0] mem [DEPTH];
// storage: per-row exact enable; no reset (data are read only after being written, behind !empty)
for (genvar i = 0; i < DEPTH; i++) begin : g_row
  always_ff @(posedge clk)
    if (push & (wptr_q == i)) mem[i] <= wdata;     // 'push' = shared factor -> parent gate
end
always_ff @(posedge clk or negedge rst_n) if (!rst_n) wptr_q <= '0; else if (push) wptr_q <= wptr_q + 1'b1;
always_ff @(posedge clk or negedge rst_n) if (!rst_n) rptr_q <= '0; else if (pop)  rptr_q <= rptr_q + 1'b1;
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)            cnt_q <= '0;
  else if (push ^ pop)   cnt_q <= push ? cnt_q + 1'b1 : cnt_q - 1'b1;
assign rdata = mem[rptr_q];                        // or a read register loaded only on pop
```

Here `push`, `pop` are the qualified operations (`push = wr_req & ~full`, `pop = rd_req & ~empty`) and DEPTH is a power of 2.

Choosing the storage gating:
- **Per-row gates** add DEPTH gates. With `push` as a common AND factor, the tool can put one parent gate above them, so that idle rows cost nothing. This is best when writes are rare or the FIFO is deep.
- **One gate per array** (`if (push) mem[wptr] <= …`, decoder inside the data path) gives one gate, but all rows are clocked on every push. This is acceptable only for small, frequently written arrays.
- **Large storage** (more than about 1–2 kbit) belongs in an SRAM macro if the technology has one (§7.7).

### 5.9 Pipeline with valid qualification

```systemverilog
// valid bits: pulse-style exact enable; data: loaded only with valid (bubbles are not loaded)
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)                v1_q <= 1'b0;
  else if (v0 | v1_q)        v1_q <= v0;                 // add "& ~stall" terms if the pipe stalls
always_ff @(posedge clk)
  if (v0)                    d1_q <= f(d0);              // no reset on pure data registers
```

Data registers without reset are smaller and need no reset tree. Use them when `valid` qualifies every consumer.

### 5.10 Edge detector and input filter

```systemverilog
// edge detect on several synchronised inputs: delayed copy loaded only on change
assign ed_en = |(in_s != in_d_q);                         // group the inputs (>= 3 bits)
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)      in_d_q <= '0;
  else if (ed_en)  in_d_q <= in_s;
assign rise = in_s & ~in_d_q;

// glitch filter: output follows the input after it differs for N consecutive cycles
assign diff   = (in_s != filt_q);
assign fc_en  = diff | (fc_q != '0);                      // counts only while the input differs
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)      fc_q <= '0;
  else if (fc_en)  fc_q <= (diff & (fc_q != N-1)) ? fc_q + 1'b1 : '0;
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)                       filt_q <= 1'b0;
  else if (diff & (fc_q == N-1))    filt_q <= in_s;
```

### 5.11 Synchroniser (the only register without an enable)

```systemverilog
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n) {s2_q, s1_q} <= '0;
  else        {s2_q, s1_q} <= {s1_q, async_in};
```

Synchronise only truly asynchronous inputs. Never put an enable or logic between the stages.

### 5.12 Multi-stage enable structure

```systemverilog
// block term: registered, rare, early (asserted one cycle before the first child needs a clock)
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)                 xfer_act_q <= 1'b0;
  else if (xfer_act_q != xfer_act_nxt) xfer_act_q <= xfer_act_nxt;

assign a_en = xfer_act_q & a_local;     // child enable = block term AND local term
assign b_en = xfer_act_q & b_local;     // child => parent holds by construction
assign c_en = xfer_act_q & c_local;
```

Written this way, the tool can factor `xfer_act_q` into a parent gate above the a/b/c leaf gates. The block term must cover every cycle in which any child needs a clock. Each child keeps its full local condition, so correctness never depends on the parent gate.

### 5.13 Explicit ICG wrapper (only when an explicit gating tree is requested)

```systemverilog
module cg_cell (input logic clk, input logic en, input logic te, output logic gclk);
`ifdef CG_LIB_ICG
  `CG_LIB_ICG u_icg (.CLK(clk), .E(en), .TE(te), .GCLK(gclk));   // library integrated clock gate
`else
  logic en_l;
  always_latch if (!clk) en_l = en | te;      // transparent low: glitch-free for posedge flops
  assign gclk = clk & en_l;
`endif
endmodule
```

Rules for the wrapper:
- Use one wrapper module for every explicit gate.
- Tie `te` to scan enable (or 0 if there is no test logic).
- Never put logic on `gclk`.
- Registers on `gclk` keep their own full enables.
- Use an explicit tree only for a block-level parent gate over many leaf groups that are idle together: for example a whole sub-unit that is inactive most of the time, or a large array behind a rare write. Leaf gates should still be inferred from enables.

### 5.14 Enable assertions (simulation only)

```systemverilog
`ifndef SYNTHESIS
  // the enable is never too narrow: when it is low, the full next-value function equals the held value
  a_en_g:  assert property (@(posedge clk) disable iff (!rst_n) !g_en |-> (g_nxt == g_q));
  // child implies parent (multi-stage structure)
  a_par_a: assert property (@(posedge clk) disable iff (!rst_n) a_en |-> xfer_act_q);
  // optional efficiency probe: gate open but nothing changes (should be rare)
  c_waste_g: cover property (@(posedge clk) g_en && (g_nxt == g_q));
`endif
```

`g_nxt` must be the **complete** next-value function: hold as the default, with every event applied. Then `!g_en |-> g_nxt == g_q` proves that the enable covers every change. Add one assertion per group.

---

## 6. Grouping and gating structure

### 6.1 Group width and fan-out

- Every group must be ≥ 3 bits, the default minimum width of the tools. Aim for 4–32 bits per group.
- Very large groups are split by the tool's fan-out limit into several gates with the same enable. That is fine when a parent term exists (§6.3).

### 6.2 Merge or split

- **Merge** groups whose registers change in the same cycles, or that almost never change (all static configuration written by one event).
- **Split** a group when one part changes often and another rarely: never put a counter in the same group as configuration.
- Use formula (b) of §10 when unsure.

### 6.3 Parent (block) terms

- Many leaf groups that are idle together most of the time should share a named block term in their enables. Examples:
  - `cfg_wr` for the register bank;
  - `push` for storage rows;
  - `xfer_act` for a transfer engine;
  - `core_act` for a processing unit.
- A parent gate pays off when `k·(1 − d_p) > 1 + b` (§10).
- Two levels (parent + leaf) is the normal target. Add a third level only for large arrays behind a very rare event.
- **Child ⇒ parent.** Every child enable implies its parent term; check this with an assertion (§5.14).
- **Parent terms are registered or decoded:** a registered "active" flag or a decoded address/state flag, never a wide OR of many child enables (§8).

### 6.4 Co-idleness and locality

- Registers whose idle cycles coincide can share a gate almost for free.
- Registers of the same function usually sit close together after placement, which keeps gated sub-trees short.
- Do not share a gate across unrelated sub-units unless they are idle together almost always.

### 6.5 Hierarchy

- Compute each enable inside the module that owns its registers.
- When a block term serves several sub-modules, pass it as a named port (`blk_act`) and AND it into each child enable inside the sub-module.

---

## 7. Data-path activity

### 7.1 Operand isolation

A multiplier, divider, wide adder or comparator toggles whenever its operands change, even if its result is not used.
- **Preferred:** feed it from operand registers that are loaded only when the result will be used (`if (start) a_q <= a;`). The unit is then quiet automatically.
- **Otherwise:** AND-isolate the operands, `a_iso = a & {W{use}}`. Do this for units ≥ 8 bits whose result is used in fewer than about half of the cycles. Isolation adds delay and toggles itself when `use` changes.
- **Select ordering:** put the expensive operator behind the rarely taken mux select, so its operands can be held.

### 7.2 Glitch reduction

Glitches grow with logic depth and unbalanced arrival times: ripple chains, long `if/else if` priority chains, cascaded muxes, wide comparators on counters, XOR trees.
- Use AND-OR one-hot selects instead of long priority chains when the conditions are exclusive by construction.
- Use balanced adder trees for sums of many terms.
- Register a glitchy signal before it drives a high-fan-out net or a long route, when the latency is allowed by the spec.
- Keep memory chip-enables and wide mux selects glitch-free: drive them from registers or from simple decodes of registers. An ICG filters glitches on its own enable, but SRAM enables and mux selects do not.

### 7.3 Precompute and share decoded flags

- Compute a comparison such as `cnt == LIMIT` or `addr == REG_X` once, and register it if it is used much later.
- Share one comparator between users of the same comparison within one `always` block (tools share resources only within a block).
- Share an arithmetic unit between correlated operands only. Multiplexing unrelated operands into one unit increases its toggling.

### 7.4 Hold instead of zeroing

- `assign bus = valid ? data : '0;` toggles every bit twice per transfer. Hold the last value (`if (valid) bus_q <= data;`), or leave the data unqualified when the consumer ignores it while invalid.
- Do not clear data registers at the end of a transfer when they are reloaded at the next start.
- For top-level outputs, follow the spec exactly. Holding is allowed only where the spec defines the value as don't-care.

### 7.5 Encodings

- Gray code (or another low-toggle code) for counters and pointers that change often and feed wide logic, or that cross clock domains.
- One-hot FSMs when the decode is heavy; compact binary when the FSM is small and changes rarely.
- Down-counters to zero, because a zero detect is cheap.

### 7.6 Shared-bus inputs

A slave on a shared bus sees every transfer addressed to other slaves. Qualify address and data decoding with the slave's own select before they reach wide logic. Register bus inputs only when the slave is selected.

### 7.7 Memories

- Assert chip-enable only on an access; read only when the data is consumed.
- Keep address and data inputs stable while chip-enable is low.
- Bank wide or deep memories, so that only the accessed bank is enabled.

---

## 8. Enable timing

- Gate enables feed a latch clocked by an earlier version of the clock (§2.2). Keep them **shallow**: registered state → small decode → enable.
- No adders, multipliers or long carry chains in an enable. If an enable needs `cnt + 1 == LIMIT`, precompute `cnt == LIMIT-1` or register the flag.
- Late primary inputs in an enable: AND them with an early, registered term. The early term alone then still gives a useful gate if the late term must be excluded from the gate enable.
- Parent terms sit highest in the clock tree and have the least time. Use a **registered** activity flag that rises one cycle before the first child needs a clock and falls after the last one. A combinational OR of tens of child enables as a parent can lose several nanoseconds of setup margin.

---

## 9. Architecture choices that save power

When generating from a spec you also choose the micro-architecture. Prefer:

- **Tick enables instead of clock dividers.** A slow function clocked by `tick` behind a gate costs about the same as a divided clock, with no new clock domain.
- **Event-driven control.** FSMs that wait in idle states with no activity. Avoid polling counters that run while nothing happens. Timeouts saturate.
- **Register organisation by write event.** Group configuration fields by how software uses them: fields written together go in the same word.
- **Rate-separated sub-units.** Separate the always-on part (bus interface, wake-up detection) from the per-transfer engine, so a block term can gate the engine while idle.
- **Minimal registers.** Do not register outputs, add pipeline stages or duplicate state unless the spec or timing needs them. Every flop costs clock power.
- **No reset on pure data and storage** when valid flags or empty flags guarantee that the data is written before it is used. Keep resets on control state, and wherever the spec makes the value observable.
- **Quiescence visibility.** If the spec allows or asks for it, provide an idle/quiescent status that a system clock controller can use to stop the block's clock entirely. This is the largest saving in real use (about −75 % for a mostly idle peripheral). Never add ports the spec does not define without approval.
- **Storage technology.** Use an SRAM macro for large storage when available; flops for small FIFOs, with row gating and a parent term.

---

## 10. Cost model and decision formulas

The values come from a 130 nm-class library at 50 MHz. Absolute numbers scale with f·C·V², but the **ratios** carry over:
- a free-running ICG costs about 0.75 × an ungated flop;
- a gated flop costs about 0.55 × an ungated flop × its duty;
- a clock delay buffer added for latency balancing costs about 1–1.5 ICGs.

| Quantity | Value |
|---|---|
| Ungated flop | 4.45 µW |
| Free-running ICG | 3.35 µW |
| ICG behind a parent gate of duty d_p | 1.33·d_p µW |
| Gated flop at duty d | 2.43·d µW |
| Gated sub-tree, n flops, wire length L µm | d·(2.26·n + 0.070·L + 13.5) µW |

**(a) Gate a group of n flops with duty d?**

```
n · (1 − d) > 0.75
```

This is true for almost any group with n ≥ 3 and d < 0.7. Never gate a lone bit: group it.

**(b) Merge groups into one gate?** Δd_i is the extra duty that group i suffers when it shares the union enable. Merge if

```
2.43 · Σ n_i · Δd_i  <  3.35
```

**(c) Parent gate over k child gates** with parent duty d_p, and b = extra clock delay buffers in ICG units (large when the clock-tree tool balances latency across gate levels, about 0 otherwise). Add the parent if

```
k · (1 − d_p) > 1 + b
```

**(d) Load-on-change** for w bits that change in a fraction c of cycles. The saving is about w·4.45·(1 − c) − 3.35 − (0.1…0.2)·w µW. It pays for w ≥ 4 when c < 0.5.

**(e) Per-row versus per-array gating** of a storage array with R rows of w bits, write rate r per cycle:
- per row (with parent `push`): ≈ R·1.33·r + w·2.43·r;
- per array: ≈ 3.35 + R·w·2.43·r.

Per row wins for all but tiny arrays.

---

## 11. Worked example: APB timer/PWM

**Spec (summary).** APB slave, 32-bit data.

Registers:
- CTRL @0x00: RUN [0], IRQ_EN [1], POL [2].
- PRESC @0x04 [15:0].
- PERIOD @0x08 [15:0].
- CMP @0x0C [15:0].
- STATUS @0x10: OVF [0], W1C.
- COUNT @0x14 [15:0], read-only.

Behaviour:
- While RUN = 1, a prescaler generates a tick every PRESC+1 cycles.
- COUNT increments on each tick and wraps to 0 after reaching PERIOD. The wrap sets OVF.
- `pwm_o = POL ^ (RUN & (COUNT < CMP))`, registered.
- `irq_o = OVF & IRQ_EN`.

**Power plan.**

| Group | Bits | Enable | Rate | Note |
|---|---|---|---|---|
| ctrl | 3 | `cfg_wr & a==CTRL` | static | the three CTRL bits are packed in one word to reach 3 bits |
| presc, period, cmp | 16 each | `cfg_wr & a==…` | static | `cfg_wr` = block term of the bank |
| psc (prescaler) | 16 | `run \| psc!=0` | every cycle while running | clears once after stop, then idle |
| cnt | 16 | `tick` | per tick | |
| ovf | 1 | `wrap \| clr` | rare | 1 bit: below width, accepted |
| pwm | 1 | `pwm_nxt != pwm_q` | per edge of PWM | 1 bit: below width, accepted (registered output by spec) |

```systemverilog
module lp_timer (
  input  logic        clk,
  input  logic        rst_n,
  input  logic        psel, penable, pwrite,
  input  logic [4:0]  paddr,
  input  logic [31:0] pwdata,
  output logic [31:0] prdata,
  output logic        pwm_o,
  output logic        irq_o
);
  localparam logic [4:0] A_CTRL = 5'h00, A_PRESC = 5'h04, A_PERIOD = 5'h08,
                         A_CMP  = 5'h0C, A_STAT  = 5'h10, A_COUNT  = 5'h14;

  // ---------------- register bank: block term cfg_wr ----------------
  logic        cfg_wr;
  logic [2:0]  ctrl_q;                    // {pol, irq_en, run}
  logic [15:0] presc_q, period_q, cmp_q;
  assign cfg_wr = psel & penable & pwrite;

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                            ctrl_q   <= '0;
    else if (cfg_wr & (paddr == A_CTRL))   ctrl_q   <= pwdata[2:0];
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                            presc_q  <= '0;
    else if (cfg_wr & (paddr == A_PRESC))  presc_q  <= pwdata[15:0];
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                            period_q <= '0;
    else if (cfg_wr & (paddr == A_PERIOD)) period_q <= pwdata[15:0];
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                            cmp_q    <= '0;
    else if (cfg_wr & (paddr == A_CMP))    cmp_q    <= pwdata[15:0];

  logic run;
  assign run = ctrl_q[0];

  // ---------------- prescaler: runs only while RUN, clears once after stop ----------------
  logic [15:0] psc_q;
  logic        tick, psc_en;
  assign tick   = run & (psc_q == presc_q);
  assign psc_en = run | (psc_q != '0);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)      psc_q <= '0;
    else if (psc_en) psc_q <= (tick | ~run) ? '0 : psc_q + 16'd1;

  // ---------------- main counter: clocked only on tick ----------------
  logic [15:0] cnt_q;
  logic        wrap;
  assign wrap = tick & (cnt_q == period_q);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)    cnt_q <= '0;
    else if (tick) cnt_q <= wrap ? '0 : cnt_q + 16'd1;

  // ---------------- status (W1C, set wins) ----------------
  logic ovf_q, ovf_clr;
  assign ovf_clr = cfg_wr & (paddr == A_STAT) & pwdata[0];
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)               ovf_q <= 1'b0;
    else if (wrap | ovf_clr)  ovf_q <= wrap;
  assign irq_o = ovf_q & ctrl_q[1];

  // ---------------- PWM output: registered, loaded on change ----------------
  logic pwm_q, pwm_nxt;
  assign pwm_nxt = ctrl_q[2] ^ (run & (cnt_q < cmp_q));    // inputs change only on tick / config write
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                 pwm_q <= 1'b0;
    else if (pwm_nxt != pwm_q)  pwm_q <= pwm_nxt;
  assign pwm_o = pwm_q;

  // ---------------- read mux: static while the bus is idle ----------------
  always_comb begin
    prdata = '0;
    if (psel & ~pwrite)
      case (paddr)
        A_CTRL:   prdata = {29'd0, ctrl_q};
        A_PRESC:  prdata = {16'd0, presc_q};
        A_PERIOD: prdata = {16'd0, period_q};
        A_CMP:    prdata = {16'd0, cmp_q};
        A_STAT:   prdata = {31'd0, ovf_q};
        A_COUNT:  prdata = {16'd0, cnt_q};
        default:  prdata = '0;
      endcase
  end

`ifndef SYNTHESIS
  a_psc: assert property (@(posedge clk) disable iff (!rst_n)
           !psc_en |-> ((run ? (tick ? 16'd0 : psc_q + 16'd1) : 16'd0) == psc_q));
  a_pwm: assert property (@(posedge clk) disable iff (!rst_n)
           ##1 (pwm_q == $past(pwm_nxt)));          // registered output = previous next value
`endif
endmodule
```

Results of this structure:
- **Idle** (RUN = 0): every register except the 1-bit `pwm_q` and `ovf_q` sits behind a closed gate. The free-running clock reaches only six ICGs (ctrl, presc, period, cmp, psc, cnt) and those two flops. The four configuration gates share the `cfg_wr` factor, so a parent gate can cover them as well.
- **Running:** only the prescaler is clocked on every cycle. The counter is clocked once per tick; configuration and status are clocked only on writes or wraps.

A naive version of the same spec clocks most of its flops on every cycle:
- `cnt <= tick ? … : cnt` written as a two-process `cnt_nxt` without an enable;
- prescaler always counting;
- registered `prdata` loaded every cycle;
- `pwm_o <= …` every cycle.

---

## 12. Self-review checklist and anti-patterns

### 12.1 Checklist (all must be "yes")

- [ ] Every module starts with a power plan: groups, bits, enables, rates.
- [ ] Every register appears in the plan. Registers without an enable are synchronisers only.
- [ ] Every group ≥ 3 bits, or explicitly accepted as a small ungated exception (with a reason).
- [ ] Enables are exact and narrow: start / strobe / tick / write events, not "while busy".
- [ ] Fast registers are separate from slow ones.
- [ ] FSM state written under a change enable.
- [ ] No hidden holds, no per-cycle defaults, no `'x`, synchronous reset inside the enable.
- [ ] Shared conditions written as named AND factors. Child ⇒ parent asserted.
- [ ] Enables shallow; parent terms registered or decoded.
- [ ] Wide operators isolated or fed from enabled registers; buses hold; glitchy broadcasts registered.
- [ ] No logic on clocks; no divided clocks; no latches outside the ICG wrapper; one edge per domain.
- [ ] Ports, register map, reset values and output timing exactly as the spec defines.
- [ ] One enable assertion per group.

### 12.2 Anti-patterns

| Anti-pattern | Consequence | Write instead |
|---|---|---|
| `q <= f(...)` every cycle | always enabled, ungated | `if (en) q <= nxt;` with event enable, or load on change (§5.5) |
| `state <= state_nxt` unconditional | FSM flops ungated | §5.3 |
| `flag <= (flag & ~clr) \| set` | hidden hold | `if (set \| clr) flag <= set;` |
| `q <= 0; if (ev) q <= 1;` | always enabled | `if (q \| ev) q <= ev;` |
| `else q <= '0;` as the last branch | always enabled | hold instead; clear only on its event |
| 1–2-bit registers with private enables | below width, ungated | pack by event into ≥ 3-bit groups |
| several `if (cond_i) q[field_i] <= …` in one block | many tiny gates or ungated fields | one group enable + combinational `nxt` (§5.1) |
| counter enabled by "busy" / "active" | gate opens while the counter holds | enable = counting or clearing; saturate |
| shift register clocked every cycle of a transfer | wasted gate openings | enable = bit strobe |
| registered read data loaded every cycle | always enabled | combinational select-gated mux, or load on read |
| divided clock `clk_div <= ~clk_div` | new clock domain, CDC | tick enable |
| `gclk = clk & en` | glitches, untimed | enable inference, or the ICG wrapper |
| `default: q <= 'x` / `nxt = 'x` | enable not extractable, sim/synth mismatch | defined value or hold |
| enable = OR of 10+ terms, or arithmetic | gate timing failure | registered activity flag; precomputed compare |
| `valid ? data : '0` on internal buses | double toggling | hold the last value |
| unisolated multiplier / divider | toggles on every operand change | operand registers on start, or AND isolation |
| reset on every data / storage register | larger flops, reset tree | reset control only, when data is valid-qualified |
| extra output / pipeline registers not required | more clock sinks | register only where spec or timing requires |
