# Low-Power RTL Generation Guide

This guide is for an AI agent that **writes synthesizable Verilog/SystemVerilog RTL from a specification**. Follow it so that the RTL you generate makes the synthesis tool (Design Compiler / Power Compiler, Genus, Yosys and similar) build a design with **low dynamic power**:
- most flip-flops behind clock gates;
- a clock-gating tree partitioned into levels that match the activity structure of the design;
- few clock sinks that toggle on every cycle;
- clock gates that open only when data really changes;
- quiet data paths.

The guide is complete on its own. It contains:
- the power model;
- how synthesis tools turn RTL into clock gates;
- how to partition a multi-level clock-gating tree;
- the generation procedure;
- mandatory coding rules and code templates;
- decision formulas;
- worked examples;
- a final checklist.

**In scope** (RTL dynamic power):
- clock gating through register load enables;
- multi-level clock-gating trees;
- register organisation;
- operand isolation, glitch reduction, data and bus hold;
- FSM and counter coding;
- memory access.

**Out of scope:** power gating, multiple power domains, UPF, isolation and retention cells, multi-VDD, and library or Vt selection. Never generate them.

Conventions:
- `q` (suffix `_q`) is a register output.
- `nxt` (suffix `_nxt`) is the value the register should hold after the next clock edge.
- `en` (suffix `_en`) is a load enable: the register is written only when `en = 1`.
- *Duty* `d` of an enable or gate is the fraction of clock edges at which it is 1, over the expected use of the design.
- An enable is **exact** if `en = 0` implies `nxt == q`.
- *Efficiency* of a clock gate is the fraction of its open edges at which a register behind it really changes.
- **L1, L2, …** are levels of the clock-gating tree, counted from the root clock. The **leaf level** is the register-group enables.

---

## Contents

0. [The golden rules](#0-the-golden-rules)
1. [Why: where dynamic power goes](#1-why-where-dynamic-power-goes)
2. [What the synthesis tool does with your RTL](#2-what-the-synthesis-tool-does-with-your-rtl)
3. [Generation procedure: from spec to low-power RTL](#3-generation-procedure-from-spec-to-low-power-rtl)
4. [Mandatory coding rules](#4-mandatory-coding-rules)
5. [Template library: leaf level](#5-template-library-leaf-level)
6. [Partitioning a multi-level clock-gating tree](#6-partitioning-a-multi-level-clock-gating-tree)
7. [Data-path activity](#7-data-path-activity)
8. [Enable timing](#8-enable-timing)
9. [Architecture choices that save power](#9-architecture-choices-that-save-power)
10. [Cost model and decision formulas](#10-cost-model-and-decision-formulas)
11. [Worked example: APB timer/PWM (two levels)](#11-worked-example-apb-timerpwm-two-levels)
12. [Self-review checklist and anti-patterns](#12-self-review-checklist-and-anti-patterns)

---

## 0. The golden rules

1. **Every register has an explicit load enable**, written as `else if (en) q <= nxt;`. The only exception is a synchroniser for an asynchronous input. A register assigned on every cycle can never be clock-gated.
2. **Every enable is exact and narrow.** It is 1 only in the cycles where the value really changes or must be reloaded. Do not use enables of the form "while busy": load operands on `start`, shift on the shift strobe, count only while counting.
3. **Group registers by update event.** Registers written by the same event share one enable and one `always_ff`. Every group has **≥ 3 bits**, preferably 4–32.
4. **Separate fast registers from slow ones.** Counters and shift registers never share a gate with configuration or status registers.
5. **FSM state is written under a state-change enable.** Never write `state <= state_nxt` unconditionally.
6. **No hidden holds:**
   - no `q <= (q & ~clr) | set`;
   - no `q <= 0` default on every cycle;
   - no `else q <= '0` as the last branch;
   - no `'x` assignments.
7. **Partition the gating tree to match the activity hierarchy.** Use:
   - 2 levels for a small single-function block;
   - 3 levels for a block with several functional units;
   - 4 levels for large or replicated designs (channels, banks, cores).

   Each level has one named **activity term** per node (§6).
8. **Child ⇒ parent.** Every leaf enable and every child activity term implies all its ancestor terms. Leaves keep their full condition, so correctness never depends on an upper gate.
9. **Enables and activity terms are shallow and early.** Upper-level terms are *registered* activity flags or simple decodes of registered state. They are never wide ORs of leaf enables, and never contain arithmetic.
10. **Quiet data paths:**
    - wide operators take their operands from registers loaded only when the result is used;
    - otherwise, AND-isolate the operands;
    - buses hold their value instead of returning to zero.
11. **Never put logic on a clock** except inside the single clock-gate wrapper. Use enables and ticks, never `clk & en`, never divided clocks. Use one clock edge per domain.

---

## 1. Why: where dynamic power goes

`P_dyn = Σ α·C·V²·f`, plus the internal power of the cells. The clock net has activity α = 1. Every flip-flop clock pin, every clock buffer and every clock gate (ICG) whose own clock is not gated toggles on **every** cycle, even when no data changes.

In control-dominated designs (peripherals, bus controllers, DMA, CPU control paths) the clock network and the flip-flops' internal clock power usually make up most of the dynamic power. The combinational logic is a small share. Two consequences follow:
- what matters most is **how many clock pins toggle per cycle**, and how much clock wiring and how many buffers drive them;
- RTL coding decides this, because the synthesis tool can only gate what the RTL expresses as enables, and can only build gating levels that the RTL makes visible.

**Priorities:**
1. registers that have no enable;
2. **free-running clock sinks**: ungated flops plus clock gates sitting directly on the root clock. A well-partitioned multi-level tree reduces them to a handful;
3. enable efficiency;
4. data-path toggling.

For arithmetic-heavy blocks (DSP, multipliers, wide adders), data-path toggling (§7) moves up to second place.

---

## 2. What the synthesis tool does with your RTL

### 2.1 How a leaf clock gate is inferred

The tool gates **registers with a synchronous load enable**: registers with a feedback path that keeps their value.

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
- **Max fan-out:** a group larger than the fan-out limit (often 16–64 flops) gets several ICGs with the same enable.
- **Common-factor gating:** several small groups whose enables share a visible AND factor can be gated together by that factor, if their total width reaches about twice the minimum width.
- **Multibit flops** are gated only if all their bits share the same enable.
- **XOR self-gating** is an optional tool feature that compares D with Q to make an enable for registers that have none. It costs XORs and timing and is often unavailable. Never rely on it; write exact enables.
- **Operand isolation** is not done automatically by mainstream flows. It must be written in RTL (§7).

### 2.2 How the tool builds upper levels

- **Multi-stage gating** (an option, often called `num_stages`):
  - the tool factors a common AND term out of several leaf enables and puts it in an upper ICG that drives the leaf ICGs;
  - it only factors terms that already exist and that are written as AND factors;
  - it never creates an activity term, and never invents a level the RTL does not express;
  - the result depends on the tool and is hard to predict beyond two stages.
- **Gating across hierarchy** needs a special mode and boundary optimisation. Without it, enables are factored only inside one module.
- **RTL-instantiated clock gates** (an ICG wrapper written in RTL) are recognised, kept, and treated as clock-gating cells by synthesis and clock-tree synthesis. This is the deterministic way to build a tree of 3–4 levels (§6.5).

### 2.3 Clock-gate timing

An ICG sits upstream of its flops in the clock tree, so its clock arrives **earlier** than the flops' clock, and its enable must arrive before that earlier edge. An upper-level ICG sits even closer to the root and sees an even earlier edge. Upper-level terms therefore get the least time. That is why they must be registered or simply decoded (§8).

### 2.4 What not to generate

- `assign gclk = clk & en;` outside the wrapper, which glitches and is not timed as a gate.
- Divided clocks made by flops, which create new clock domains.
- Latches outside the clock-gate wrapper.

---

## 3. Generation procedure: from spec to low-power RTL

Do these steps in order. Put the artefacts of steps 2–4 in a comment block at the top of each module, called the **power plan**. The tree of step 4 also goes at the top of the top module.

### Step 1. Extract from the spec

- **Functional units:**
  - bus interface;
  - register bank;
  - engines (transmit, receive, compute);
  - FIFOs and buffers;
  - channels;
  - pipelines;
  - memories.
- **Modes, phases and idle states.** Idle is usually most of the time.
- **Events** that change state: register writes, start/stop, data received, timer tick, input edge, error.
- **Rates**: how often each event occurs relative to the clock.
- **Observability**: outputs, readable registers, interrupts, and their exact cycle timing.
- **Activity matrix**: for every mode or phase, which units are active. This matrix is the basis of the gating tree:

| Mode / phase | bus IF | regbank | TX engine | RX engine | FIFO | timer |
|---|---|---|---|---|---|---|
| idle | listen | – | – | – | – | – |
| config | ✓ | ✓ | – | – | – | – |
| transmit | listen | – | ✓ | – | pop | ✓ |
| receive | listen | – | – | ✓ | push | ✓ |

### Step 2. Register plan (leaf level)

List every state element before writing code:

| Unit | Group | Registers (bits) | Update events → leaf enable | Rate class | Reset |
|---|---|---|---|---|---|
| regbank | `ctrl` | run, irq_en, pol (3) | `cfg_wr & sel_ctrl` | static | async |
| timer | `cnt` | cnt (16) | `tick` | per tick | async |

Rate classes:
- **static** (configuration);
- **per-transfer**;
- **per-byte/word**;
- **per-bit/tick**;
- **every cycle**.

Only synchronisers and true per-cycle data may be every cycle.

### Step 3. Choose the tree depth

Choose 2, 3 or 4 levels with §6.2.

### Step 4. Partition the tree

Partition the clock-gating tree with §6.3:
- the nodes of each level and their activity terms;
- the children of each node;
- the always-on part;
- the expected duty of each node.

Draw it as an ASCII tree in the power plan.

### Step 5. Write the RTL

- Use the leaf templates (§5) and the tree templates (§6.5).
- Obey every rule of §4.

### Step 6. Data-path pass

Apply §7.

### Step 7. Self-check

- Enable and hierarchy assertions (§5.14, §6.7).
- The checklist (§12).
- Every register appears in the power plan with its leaf enable and its tree node.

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
| R10 | No logic on clock nets and no latches, except inside the single ICG wrapper module (§6.5). |
| R11 | No `initial` blocks for state; resets define the state. |
| R12 | Do not wrap functional logic in `ifdef SYNTHESIS` / `translate_off`. Only assertions and simulation checks go there. |
| R13 | Synchronisers: two (or more) plain flops per asynchronous input bit, no enable, always on the root clock. |
| R14 | Storage arrays: `if (wr_en_row) mem[i] <= wdata;`. A reset on storage only if the spec makes the stored value observable before it is written. |
| R15 | Leaf enables are combinational functions of registered state, decoded registered flags, and qualified inputs. No arithmetic deeper than a comparison. |
| R16 | Every upper-level activity term is a named signal: a registered flag, or a decode of at most a few registered signals. |
| R17 | All sequential assignments are non-blocking (`<=`), so that flops on derived gated clocks sample correctly in zero-delay simulation. |
| R18 | Do not use `unique` / `priority` / `parallel_case` unless exclusivity is guaranteed by construction. |

---

## 5. Template library: leaf level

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

Single-bit flags are below the width threshold on their own. Put flags written by the same event into one vector, with the OR of the flag conditions as its enable.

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

Registers loaded on the same transitions (e.g. a bit counter reloaded on `S_START`) can share the state's group. The FSM state also gives the unit's activity term for free: `unit_act = (st_q != S_IDLE)` (§6.4).

### 5.4 Configuration register bank (APB-style)

```systemverilog
logic cfg_wr;                                   // activity term of the register-bank node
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
- **Packing.** Pack small fields that software writes together into one word, so the word reaches ≥ 3 bits.
- **Byte enables.** Prefer one gate per word with `nxt = (wdata & bmask) | (q & ~bmask)` when partial writes are rare. Use one gate per byte lane when they are common.
- **Read data.** Gate the read mux with the select, so it is static while the bus is idle. If read data must be registered, load it only on a read access.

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

Use load-on-change only for groups of ≥ 4 bits that change rarely. Never use it for counters or data paths that change on most cycles.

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
    if (push & (wptr_q == i)) mem[i] <= wdata;     // 'push' = activity term of the storage node
end
always_ff @(posedge clk or negedge rst_n) if (!rst_n) wptr_q <= '0; else if (push) wptr_q <= wptr_q + 1'b1;
always_ff @(posedge clk or negedge rst_n) if (!rst_n) rptr_q <= '0; else if (pop)  rptr_q <= rptr_q + 1'b1;
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)            cnt_q <= '0;
  else if (push ^ pop)   cnt_q <= push ? cnt_q + 1'b1 : cnt_q - 1'b1;
assign rdata = mem[rptr_q];                        // or a read register loaded only on pop
```

Here `push = wr_req & ~full` and `pop = rd_req & ~empty`, and DEPTH is a power of 2.

Storage gating options:
- **Per-row leaf gates under a storage node** with term `push`, so that idle rows cost nothing. This is the default.
- **For deep arrays**, add an intermediate level per bank of rows, with term `push & (wptr_q[MSBs] == b)` (§6.6).
- **One gate per array** (`if (push) mem[wptr] <= …`) is acceptable only for small, frequently written arrays.
- **Large storage** (beyond a few kbit) belongs in an SRAM macro when the technology has one.

### 5.9 Pipeline with valid qualification

```systemverilog
always_ff @(posedge clk or negedge rst_n)
  if (!rst_n)                v1_q <= 1'b0;
  else if (v0 | v1_q)        v1_q <= v0;                 // add "& ~stall" terms if the pipe stalls
always_ff @(posedge clk)
  if (v0)                    d1_q <= f(d0);              // no reset on pure data registers
```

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
always_ff @(posedge clk or negedge rst_n)       // root clock, never a gated clock
  if (!rst_n) {s2_q, s1_q} <= '0;
  else        {s2_q, s1_q} <= {s1_q, async_in};
```

### 5.12 Leaf enable with ancestor terms (inferred levels)

```systemverilog
assign a_en = unit_act & a_local;     // leaf = ancestor term(s) AND local condition
assign b_en = unit_act & b_local;
```

This form lets the tool factor `unit_act` into an upper gate (§6.5, method A).

### 5.13 Clock-gate wrapper (the only place with logic on a clock)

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

### 5.14 Leaf enable assertions (simulation only)

```systemverilog
`ifndef SYNTHESIS
  // the enable is never too narrow: when it is low, the full next-value function equals the held value
  a_en_g:    assert property (@(posedge clk) disable iff (!rst_n) !g_en |-> (g_nxt == g_q));
  // optional efficiency probe: gate open but nothing changes (should be rare)
  c_waste_g: cover  property (@(posedge clk) g_en && (g_nxt == g_q));
`endif
```

`g_nxt` must be the **complete** next-value function: hold by default, with every event applied. Add one assertion per group.

---

## 6. Partitioning a multi-level clock-gating tree

### 6.1 Concepts

```
root clk ──┬── always-on logic (bus decode, synchronisers, wake detection, activity controller)
           └── L1 gate [ip_act] ──┬── L2 gate [unit_act] ──┬── L3 gate [cluster_act] ──┬── leaf gate [g_en] ── flops
                                  │                        │                           └── leaf gate ...
                                  │                        └── leaf gate ...
                                  └── L2 gate ...
```

- **Node.** A node is a clock gate driven by an **activity term**. The term is 1 in every cycle in which any flop below the node may need a clock edge.
- **Leaf gates.** Leaf gates are the register-group enables of §5. They stay exact.
- **Upper nodes.** Upper nodes are coarse: they are open whenever their subtree is active. Their duty is ≥ the duty of each child.
- **Free-running sinks.** Only the always-on logic and the L1 gate(s) see the root clock on every cycle. Every level below adds a filter: a closed node stops its whole subtree, including the leaf ICGs' own clock pins and the clock buffers and wiring of the subtree.
- **Correctness invariant.** Every leaf enable and every child term implies all its ancestor terms (**child ⇒ parent**). When it holds, the upper gates never change the function; they only remove clock edges that no flop would use.

### 6.2 Choosing the depth

The depth is counted in gate levels from the root down to the flops, including the leaf.

| Design class | Typical content | Depth | Levels |
|---|---|---|---|
| Small, one function | a single engine or a small peripheral, up to a few hundred flops, a few dozen leaf groups | **2** | L1 block (`ip_act`) → leaf |
| Medium, several units | several functional units (bus IF + register bank + TX/RX engines + FIFOs + timers), hundreds to a few thousand flops | **3** | L1 block → L2 unit → leaf |
| Large or replicated | multi-channel engines, multi-bank storage, CPU or accelerator cores, several thousand flops or more, independent sub-modes | **4** | L1 block → L2 unit / channel → L3 cluster / bank / stage → leaf |

The flop counts are orientation only. Decide with these criteria:
1. **Fan-out.** Add a level under a node when it has many children: more than about 8–16 child gates, or a single leaf group split many times by the fan-out limit.
2. **Duty contrast.** Add a level only when a subset of the children is idle together **much more often** than their parent (§10, formula (d)). A level whose duty is close to its parent's saves nothing.
3. **At least three children** under every intermediate node. A node with one or two children is pure overhead: merge it with its parent or child.
4. **Natural boundaries.** Levels should follow the design hierarchy: block → unit → channel/bank/stage → register group. Activity terms are then available locally and clock subtrees stay compact after placement.
5. **Timing budget.** Each level is one more ICG on the clock path and gets an earlier clock edge for its enable. At high frequency relative to the library speed, stop at 3 levels. Never exceed 4 levels inside one block.

### 6.3 Partitioning procedure

1. **List the leaf groups** (register plan) with their unit, events and expected duty.
2. **Build the activity matrix** (modes × units, §3 step 1). Units that are inactive in the same modes are candidates for one node.
3. **Separate the always-on part.** It stays on the root clock:
   - bus address decode and the bus handshake needed to wake the block;
   - synchronisers;
   - input wake detectors;
   - interrupt outputs that must be valid while the block sleeps;
   - the activity controller that computes the L1 term.

   Keep it as small as possible.
4. **Form the nodes top-down.**
   - L1 = everything except the always-on part.
   - L2 = one node per functional unit (register bank, each engine, each FIFO, timer, CSR block, each channel).
   - L3 = clusters inside a large unit (per channel function, per memory bank, per pipeline stage, per descriptor set).
   - The leaf level is the register groups.
5. **Check every node** with the criteria of §6.2:
   - merge nodes with < 3 children;
   - split nodes with too many children and a strong duty contrast;
   - move a leaf group that is active in different modes from its siblings to the node whose activity matches it.
6. **Define one activity term per node** (§6.4) and verify child ⇒ parent for each term.
7. **Decide the implementation method** (§6.5) and write the tree into the power plan:

```
clk (root)
├─ always-on: apb decode, sync[3:0], wake_det, act_ctl                    (free-running)
└─ L1 ip_act = act_ctl.ip_act_q                                     duty: low (traffic only)
   ├─ L2 rb_act   = cfg_wr                                          duty: very low
   │   └─ leaf: ctrl(8) div(16) ie(6) ...
   ├─ L2 tx_act   = tx_busy_q | tx_start                            duty: TX share of time
   │   └─ leaf: tx_fsm(3) tx_sh(9) tx_bc(4) tx_baud(16)
   ├─ L2 rx_act   = rx_busy_q | rx_start_det                        duty: RX share of time
   │   └─ leaf: rx_fsm(3) rx_sh(9) rx_bc(4) rx_baud(16) rx_flt(4)
   └─ L2 fifo_act = push | pop                                      duty: per byte
       └─ leaf: rows[16](8 each) ptrs(10) cnt(5)
```

### 6.4 Designing activity terms

An activity term must be **a superset** of the activity of its subtree, **early**, and **cheap**.

| Source | Typical term |
|---|---|
| FSM not idle | `unit_act = (st_q != S_IDLE) \| start_req` |
| Busy flag | `unit_act = busy_q \| start` |
| Register-bank access | `rb_act = psel & penable & pwrite` (write), plus read capture if registered |
| Storage | `mem_act = push`, per bank `push & (wptr_q[MSB:K] == b)` |
| Channel enable | `ch_act[i] = ch_en_q[i] & (ch_busy_q[i] \| ch_req[i])` |
| Tick-driven unit | `tmr_act = run_q` (the prescaler runs; the counter leaf uses `tick`) |
| Pipeline stage | `stg_act[k] = valid_q[k-1] \| valid_q[k]` |
| Block | `ip_act = bus_sel \| (|unit_act_q) \| wake_event` (registered, see below) |

Rules:
1. **Registered flags for L1 and L2.** Compute `act_nxt` from wake events and "still active" conditions, and register it.
   - The flag must rise **one cycle before** the first child needs a clock, or be ORed with the combinational wake event for that first cycle: `act = act_q | wake`.
   - It must fall only **after** the last child edge (include the completion cycle).
2. **The term's flop lives one level up.** The flop that holds the term of node N must be clocked by N's parent clock (or the root), never by N's own gated clock. Otherwise the node can never wake up.
3. **The parent sees the child's wake events.** The parent term must cover every cycle in which a child term may change, including the cycle it rises. In practice: `parent_act ⊇ OR of (child_act | child_wake)`.
4. **Cross-unit hand-offs.** When unit A produces data for unit B (e.g. register bank → TX FIFO push), the receiving flops are clocked only if B's subtree is open in that cycle. Either:
   - include the hand-off event in B's term (`fifo_act = push | pop`);
   - or put the receiving storage in A's subtree.
5. **No wide ORs as terms.** Never build a parent term as the OR of all leaf enables below it. That OR is deep, late and glitchy. Use the unit's state (busy, FSM, valid) instead, since it already summarises the subtree.
6. **Coarse is fine, narrow is fatal.** A term that is too wide only wastes some power. A term that is too narrow loses clock edges and breaks the function. When in doubt, widen the term by one cycle.
7. **Leaves stay exact.** Ancestor terms never replace the leaf's own condition.

### 6.5 Implementation methods

**Method A: inferred levels.** Use it for depth 2, and for depth 3 when the tool's multi-stage option is known to be used.
- Write every leaf enable as `term_L1 & term_L2 & … & local`, with each term a named signal (§5.12).
- The tool can factor the common terms into upper gates when the number of stages is set to the planned depth.
- The tree is not guaranteed: the tool decides which factors to share, and the result often stops at two stages.

```systemverilog
assign tx_sh_en  = ip_act & tx_act & (load | (tx_busy_q & bit_tick));
assign tx_bc_en  = ip_act & tx_act & (load | (tx_busy_q & bit_tick));
assign tx_bd_en  = ip_act & tx_act & tx_busy_q;
```

**Method B: explicit gated clocks.** This is required for depth ≥ 3 when the structure must be deterministic, and recommended for depth 4.
- Instantiate one `cg_cell` (§5.13) per upper node, from L1 down to the last level above the leaf.
- Pass the gated clock down as the clock port of the unit or cluster module.
- The leaf level stays inferred from enables inside each module.

```systemverilog
module ip_top (input logic clk, rst_n, scan_en, /* bus and I/O ports */ ...);
  // ---------------- always-on (root clock) ----------------
  logic ip_act_q, ip_act, wake;
  assign wake = bus_sel | rx_start_det | tx_req;          // shallow decode of root-domain signals
  always_ff @(posedge clk or negedge rst_n)                // L1 term flop on the root clock
    if (!rst_n)                          ip_act_q <= 1'b0;
    else if (ip_act_q != ip_act_nxt)     ip_act_q <= ip_act_nxt;
  assign ip_act_nxt = wake | tx_busy_q | rx_busy_q | fifo_nempty_q;   // stays on until all units are idle
  assign ip_act     = ip_act_q | wake;                     // open in the wake cycle too

  logic clk_ip;
  cg_cell u_cg_l1 (.clk(clk), .en(ip_act), .te(scan_en), .gclk(clk_ip));

  // ---------------- L2 nodes (terms computed in the clk_ip domain or the root domain) ----------------
  logic clk_rb, clk_tx, clk_rx, clk_ff;
  cg_cell u_cg_rb (.clk(clk_ip), .en(cfg_wr),               .te(scan_en), .gclk(clk_rb));
  cg_cell u_cg_tx (.clk(clk_ip), .en(tx_busy_q | tx_start), .te(scan_en), .gclk(clk_tx));
  cg_cell u_cg_rx (.clk(clk_ip), .en(rx_busy_q | rx_start), .te(scan_en), .gclk(clk_rx));
  cg_cell u_cg_ff (.clk(clk_ip), .en(push | pop),           .te(scan_en), .gclk(clk_ff));

  regbank   u_rb (.clk(clk_rb), .rst_n, ...);   // leaf enables inside (inferred)
  tx_engine u_tx (.clk(clk_tx), .rst_n, ...);   // its busy flag tx_busy_q must be clocked by clk_ip
  rx_engine u_rx (.clk(clk_rx), .rst_n, ...);   //   or the root clock (rule 6.4-2)
  fifo      u_ff (.clk(clk_ff), .rst_n, ...);
endmodule
```

Rules for method B:
- **One wrapper** module for every gate. `te` goes to scan enable (or 0 without test logic) at **every** level.
- **No logic on gated clocks.** A gated clock only goes through `cg_cell` instances and module clock ports.
- **Terms of node N are clocked by N's parent clock.** In the example, `tx_busy_q` and `rx_busy_q` are clocked by `clk_ip` or `clk`, not by `clk_tx` / `clk_rx`. Put the busy flag in a small controller of the parent, or route the busy flop's clock from the parent.
- **Leaf flops keep their full enables.** A flop on `clk_tx` still uses `if (tx_sh_en)`.
- **Asynchronous resets** are unaffected by the gates.
- **Synchronisers** and other always-on flops never sit on a gated clock.
- **Clock-tree synthesis** sees these gates as clock-gating cells. Latency balancing across levels may add delay buffers to the shallower branches. Keep the tree balanced in depth where possible: every leaf sits at the same number of levels. Otherwise state in the power plan which branches are shallower.

**Method C: mixed.** Use method B for L1 and L2 (explicit, deterministic, where the big savings are) and method A below (inferred leaves, optionally an inferred L3 by AND factoring). This is the recommended default for depth 3–4.

### 6.6 Reference trees by design class

**Small peripheral (depth 2):**

```
clk ─ always-on (bus decode, sync, wake)
    └ L1 ip_act ─ leaf: cfg words, status, fsm, counters, shift registers
```

**Serial controller with FIFOs (depth 3):**

```
clk ─ always-on (bus decode, sync, start detect, act_ctl)
    └ L1 ip_act
        ├ L2 rb_act   = cfg_wr                 ─ leaf: config words
        ├ L2 tx_act   = tx_busy | tx_start     ─ leaf: fsm, shift, bit cnt, baud cnt
        ├ L2 rx_act   = rx_busy | start_det    ─ leaf: fsm, shift, bit cnt, baud cnt, filter
        ├ L2 txf_act  = tx_push | tx_pop       ─ leaf: rows, ptrs
        └ L2 rxf_act  = rx_push | rx_pop       ─ leaf: rows, ptrs
```

**Multi-channel DMA / multi-port engine (depth 4):**

```
clk ─ always-on (bus slave decode, request sync, arbiter state, act_ctl)
    └ L1 dma_act = any channel enabled & (busy | request)
        ├ L2 cfg_act = cfg_wr                                    ─ leaf: global config
        ├ L2 ch_act[i] = ch_en[i] & (ch_busy[i] | ch_req[i])      (one per channel)
        │   ├ L3 desc_act[i] = desc_load[i]                      ─ leaf: descriptor fields
        │   ├ L3 addr_act[i] = ch_xfer[i]                        ─ leaf: src/dst address counters, length
        │   └ L3 buf_act[i]  = buf_push[i] | buf_pop[i]          ─ leaf: buffer rows
        └ L2 bus_act = master_busy                               ─ leaf: master interface regs
```

**Processor core or accelerator (depth 3–4):**

```
clk ─ always-on (debug/interrupt wake, sync, act_ctl)
    └ L1 core_act = !sleep | wake
        ├ L2 fetch_act  = fetch_valid | redirect     ─ leaf: pc, fetch buffer
        ├ L2 exec_act   = issue_valid                ─ leaf: operand regs, result regs
        ├ L2 muldiv_act = md_start | md_busy         ─ leaf: md operands, iteration regs
        ├ L2 lsu_act    = mem_req | mem_wait         ─ leaf: address, data, byte enables
        ├ L2 csr_act    = csr_wr | trap | count_tick ─ leaf: CSR words, split counters
        └ L2 rf_act     = rf_we
            └ L3 bank_act[b] = rf_we & (rd_addr[MSB:K] == b)   ─ leaf: register rows
```

**Large register file or memory built from flops (depth 3–4):**

```
L1 (unit term) → L2 any write (we) → L3 bank (we & addr high bits) → leaf rows (we & addr == row)
```

### 6.7 Tree assertions (simulation only)

```systemverilog
`ifndef SYNTHESIS
  // child => parent, for every leaf enable and every child term (the ICG latch samples while clk is low)
  a_tx_leaf_par: assert property (@(negedge clk) disable iff (!rst_n) tx_sh_en |-> (tx_act && ip_act));
  a_tx_par:      assert property (@(negedge clk) disable iff (!rst_n) tx_act   |-> ip_act);
  // no flop below a node changes while the node is closed (generic form per register group)
  a_tx_quiet:    assert property (@(posedge clk) disable iff (!rst_n) !tx_act |=> $stable(tx_sh_q));
  // a node is not open for nothing for long periods (efficiency probe)
  c_tx_idle_open: cover property (@(posedge clk) tx_act && !tx_sh_en && !tx_bc_en && !tx_bd_en);
`endif
```

Write one child ⇒ parent assertion for every leaf group and every node.

### 6.8 Documentation in the power plan

For every node, record:
- the level;
- the term and its definition;
- where the term's flop is clocked;
- the children;
- the expected duty per mode;
- the implementation method (A, B or C).

For every leaf group, record its node. Synthesis and clock-tree engineers use this table to set the number of stages, the fan-out limits and the latency-balancing choices.

---

## 7. Data-path activity

### 7.1 Operand isolation

A multiplier, divider, wide adder or comparator toggles whenever its operands change, even if its result is not used.
- **Preferred:** feed it from operand registers loaded only when the result will be used (`if (start) a_q <= a;`). The unit is then quiet automatically.
- **Otherwise:** AND-isolate the operands, `a_iso = a & {W{use}}`, for units ≥ 8 bits whose result is used in fewer than about half of the cycles.
- **Select ordering:** put the expensive operator behind the rarely taken mux select, so its operands can be held.

### 7.2 Glitch reduction

- Use AND-OR one-hot selects instead of long `if/else if` priority chains, when the conditions are exclusive by construction.
- Use balanced adder trees for sums of many terms.
- Register a glitchy signal before it drives a high-fan-out net or a long route, when the latency is allowed.
- Drive memory chip-enables and wide mux selects from registers or from simple decodes of registers. An ICG filters glitches on its own enable, but SRAM enables and mux selects do not.

### 7.3 Precompute and share decoded flags

- Compute a comparison such as `cnt == LIMIT` or `addr == REG_X` once, and register it if it is used much later.
- Share one comparator between users of the same comparison within one `always` block.
- Share an arithmetic unit only between correlated operands. Multiplexing unrelated operands into one unit increases its toggling.

### 7.4 Hold instead of zeroing

- `assign bus = valid ? data : '0;` toggles every bit twice per transfer. Hold the last value instead, or leave the data unqualified when the consumer ignores it.
- Do not clear data registers at the end of a transfer when they are reloaded at the next start.
- For top-level outputs, follow the spec exactly.

### 7.5 Encodings

- Gray code for counters and pointers that change often and feed wide logic, or that cross clock domains.
- One-hot FSMs when the decode is heavy; compact binary when the FSM is small and changes rarely.
- Down-counters to zero.

### 7.6 Shared-bus inputs

Qualify address and data decoding with the slave's own select before they reach wide logic. Register bus inputs only when the slave is selected.

### 7.7 Memories

- Assert chip-enable only on an access; read only when the data is consumed.
- Keep address and data inputs stable while chip-enable is low.
- Bank wide or deep memories, so that only the accessed bank is enabled.

---

## 8. Enable timing

- **Leaf enables:** registered state → small decode → enable. No adders, multipliers or carry chains. If an enable needs `cnt + 1 == LIMIT`, use `cnt == LIMIT-1` or register the flag.
- **Late primary inputs:** AND them with an early registered term, so that a useful gate remains even if the late term must be dropped from the gate enable.
- **Upper-level terms** have the earliest clock and the least time:
  - L1 and L2 terms are registered flags (with the one-cycle lead of §6.4), or a decode of at most a few registered signals;
  - L3 terms may be a shallow decode such as `we & (addr[MSB:K] == b)`, with `we` and `addr` from registers.
- **Depth and frequency:** each additional level shortens the enable budget of the levels above it. When the clock period is tight, use fewer levels (§6.2, criterion 5).

---

## 9. Architecture choices that save power

When generating from a spec you also choose the micro-architecture. Prefer:

- **Tick enables instead of clock dividers.** A slow function clocked by `tick` behind a gate costs about the same as a divided clock, with no new clock domain.
- **Event-driven control.** FSMs wait in idle states with no activity. Avoid polling counters that run while nothing happens. Timeouts saturate.
- **Units with clear busy/idle state.** Give every functional unit an explicit busy flag or idle FSM state. This makes its activity term free and accurate (§6.4).
- **A small always-on part.** Keep only bus decode, synchronisers, wake detection and the activity controller on the root clock. Everything else sits behind L1.
- **Register organisation by write event.** Fields written together go in the same register word.
- **Minimal registers.** Do not add output registers, pipeline stages or duplicate state unless the spec or timing needs them.
- **No reset on pure data and storage** when valid or empty flags guarantee that data is written before it is used.
- **Quiescence visibility.** If the spec allows or asks for it, provide an idle/quiescent indication derived from the L1 term, so that a system clock controller can stop the block's clock entirely. Never add ports the spec does not define without approval.
- **Storage technology.** Use an SRAM macro for large storage when available. Small storage built from flops uses row gating under a storage node.

---

## 10. Cost model and decision formulas

Use symbolic unit costs per clock cycle:
- **F**: one flip-flop clock pin plus its share of the clock wiring and buffers;
- **G**: one ICG clock pin plus its share of the clock wiring and buffers. G is of the same order as F, typically between one and two F;
- **B**: extra clock buffers that clock-tree synthesis adds for one more gate level (latency balancing), in the same unit.

A flop behind gates of combined duty d costs about d·F. An ICG whose own clock has duty d costs about d·G.

**(a) Gate a group of n flops with duty d?**

```
n · F · (1 − d) > G            (with G ≈ F:  n · (1 − d) > 1)
```

This is true for almost any group with n ≥ 3 and d < 0.6. Never gate a lone bit: group it.

**(b) Merge leaf groups into one gate?** Δd_i is the extra duty that group i gets from the union enable. Merge if

```
F · Σ n_i · Δd_i  <  G
```

**(c) Add a parent node over k child gates** whose own clock has duty d_up, with parent duty d_p. Add it if

```
k · G · (d_up − d_p)  >  G · d_up + B
```

Directly under the root (d_up = 1) this becomes `k·(1 − d_p) > 1 + B/G`.

**(d) Insert an intermediate level** between node P (duty d_P) and a subset S of its children (k_s children, combined duty d_s). Insert it if

```
k_s · (d_P − d_s)  >  d_P + B/G
```

A level pays off only with several children (k_s ≥ 3) and a clear duty contrast (d_s well below d_P).

**(e) Load-on-change** for w bits that change in a fraction c of the cycles, with X the cost per bit of the comparator. Use it if

```
w · F · (1 − c)  >  G + w · X
```

It pays for w ≥ 4 and c < 0.5.

**(f) Storage array**, R rows of w bits, write rate r per cycle:
- per-row gates under a node with term `push`: ≈ R·G·r + w·F·r;
- one gate per array: ≈ G + R·w·F·r.

Per row wins for all but tiny arrays. Add a bank level (formula (d)) when R is large.

---

## 11. Worked example: APB timer/PWM (two levels)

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

**Depth.** Small, single-function block: two levels (§6.2). Upper nodes use inferred factoring (method A): `cfg_wr` for the register bank, `run`-based terms for the counters.

**Power plan.**

```
clk (root)
├─ ungated 1-bit flops: ovf, pwm (below width, accepted)
├─ node cfg_wr ─ leaf: ctrl(3) presc(16) period(16) cmp(16)       duty: register writes only
└─ leaf psc(16)  en = run | psc != 0                               duty: while running
   leaf cnt(16)  en = tick                                         duty: per tick
```

| Group | Bits | Enable | Rate | Note |
|---|---|---|---|---|
| ctrl | 3 | `cfg_wr & a==CTRL` | static | the CTRL bits are packed in one word to reach 3 bits |
| presc, period, cmp | 16 each | `cfg_wr & a==…` | static | common factor `cfg_wr` |
| psc | 16 | `run \| psc!=0` | every cycle while running | clears once after stop, then idle |
| cnt | 16 | `tick` | per tick | |
| ovf | 1 | `wrap \| clr` | rare | below width, accepted |
| pwm | 1 | `pwm_nxt != pwm_q` | per PWM edge | below width, accepted (registered output by spec) |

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

  // ---------------- register bank: node term cfg_wr ----------------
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

What this structure achieves:
- **Idle** (RUN = 0): every register except the 1-bit `pwm_q` and `ovf_q` sits behind a closed gate. The free-running clock reaches only the leaf ICGs and those two flops. The four configuration gates share the `cfg_wr` factor, so an upper gate can cover them.
- **Running:** only the prescaler is clocked on every cycle. The counter is clocked once per tick; configuration and status only on writes or wraps.
- **Scaling up.** If this timer became one of eight channels in a larger block, the plan would move to depth 3–4:
  - L1 `tmr_act` (any channel running, or a register access);
  - L2 `ch_act[i] = run_q[i]`, with the channel's psc and cnt groups as leaves;
  - L2 `cfg_wr` for the shared register bank.

---

## 12. Self-review checklist and anti-patterns

### 12.1 Checklist (all must be "yes")

- [ ] The top module has a power plan: depth (2/3/4) with justification, an ASCII tree of nodes and activity terms, the always-on part, and the duty per node.
- [ ] Every module has its leaf register plan; every register appears with its leaf enable and its tree node.
- [ ] Registers without an enable are synchronisers only, on the root clock.
- [ ] Every leaf group ≥ 3 bits, or an accepted small exception with a reason.
- [ ] Leaf enables are exact and narrow: start / strobe / tick / write events, not "while busy".
- [ ] Fast registers are separate from slow ones.
- [ ] FSM state is written under a change enable.
- [ ] No hidden holds, no per-cycle defaults, no `'x`, synchronous reset inside the enable.
- [ ] Every intermediate node has ≥ 3 children and a clear duty contrast with its parent.
- [ ] Every node term is a named, registered flag or a shallow decode; no wide OR of leaf enables.
- [ ] Each node term's flop is clocked by the parent level or the root, never by its own gated clock.
- [ ] Child ⇒ parent holds for every leaf and node, with assertions written (§6.7).
- [ ] Cross-unit hand-off events are included in the receiving node's term.
- [ ] Explicit gates use one `cg_cell` module, with `te` connected at every level and no other logic on clocks.
- [ ] Wide operators isolated or fed from enabled registers; buses hold; glitchy broadcast signals registered.
- [ ] No divided clocks, no latches outside `cg_cell`, one edge per domain, non-blocking assignments only.
- [ ] Ports, register map, reset values and output timing exactly as the spec defines.

### 12.2 Anti-patterns

| Anti-pattern | Consequence | Write instead |
|---|---|---|
| `q <= f(...)` every cycle | always enabled, ungated | `if (en) q <= nxt;` with event enable, or load on change (§5.5) |
| `state <= state_nxt` unconditional | FSM flops ungated | §5.3 |
| `flag <= (flag & ~clr) \| set` | hidden hold | `if (set \| clr) flag <= set;` |
| `q <= 0; if (ev) q <= 1;` | always enabled | `if (q \| ev) q <= ev;` |
| 1–2-bit registers with private enables | below width, ungated | pack by event into ≥ 3-bit groups |
| several `if (cond_i) q[field_i] <= …` in one block | many tiny gates or ungated fields | one group enable + combinational `nxt` (§5.1) |
| counter enabled by "busy" | gate opens while the counter holds | enable = counting or clearing; saturate |
| flat design: hundreds of leaf gates on the root clock | many free-running sinks, large idle power | partition into 2–4 levels (§6) |
| parent term = OR of all leaf enables | late, glitchy, timing failure | registered unit busy/active flag |
| node term flop clocked by its own gated clock | the node never wakes up | clock the term flop from the parent level |
| hand-off into a unit whose node may be closed | lost data | include the hand-off event in the receiver's term |
| intermediate node with 1–2 children | overhead without saving | merge with parent or child |
| more than 4 levels, or deep levels at tight frequency | enable timing failure, skew | ≤ 4 levels; 3 at tight frequency |
| synchroniser on a gated clock | missed input edges | root clock only |
| divided clock `clk_div <= ~clk_div` | new clock domain, CDC | tick enable |
| `gclk = clk & en` outside the wrapper | glitches, untimed | `cg_cell`, or enable inference |
| `default: q <= 'x` / `nxt = 'x` | enable not extractable, sim/synth mismatch | defined value or hold |
| `valid ? data : '0` on internal buses | double toggling | hold the last value |
| unisolated multiplier / divider | toggles on every operand change | operand registers on start, or AND isolation |
| reset on every data / storage register | larger flops, reset tree | reset control only, when data is valid-qualified |
| extra output / pipeline registers not required | more clock sinks | register only where spec or timing requires |
