//------------------------------------------------------------------------------
// i2c_sf_fcu : fault collection, safe state, fault outputs (20.11)
//   The faults of clk_i reach clk_p inside the event payload (ev_take, ev_flt, ev_info).
//------------------------------------------------------------------------------
module i2c_sf_fcu
  import apb_i2c_pkg::*;
#(parameter bit ASYNC = 1'b1, parameter int SYNC_STAGES = 2, parameter bit LS = 1'b0) (
  input  logic        clk_p, rst_p_n, clk_i, rst_i_n,
  input  logic [17:0] fen, sen,
  input  logic [25:0] ien,
  // ---- clk_i ----
  input  logic [13:0] flt_i,                               // FI_*
  input  logic [7:0]  flt_i_ix,                            // INFO of the lowest one
  input  logic        ls_oe,                               // difference in the group of the pad outputs (domain clk_i)
  input  logic        clr_safe, clr_fo_i, cfg_en_i,
  input  logic        inj_safe,                            // group 31
  output logic        f_safe_pair,
  output logic [13:0] r_flt,
  output logic [7:0]  r_flt_ix,
  output logic        safe, pad_en,
  output logic [1:0]  fault_i,
  // ---- clk_p ----
  input  logic [25:0] flt_p,                               // F_*, without CE_THR
  input  logic [7:0]  flt_p_ix,                            // INFO of the lowest one
  input  logic [1:0]  ce_add,                              // number of corrected errors reported in this cycle
  input  logic        ce_clr,
  input  logic [7:0]  ce_thr,
  input  logic [31:0] w1c,
  input  logic        clr_rstf,
  input  logic        safe_s, fo_i_s,                      // synchronized to clk_p
  output logic [25:0] fstat,
  output logic [13:0] ffi,                                 // {INFO, VALID, ID}
  output logic [7:0]  ce_cnt,
  output logic [3:0]  stat,
  output logic [1:0]  fault_p,
  output logic        ce_o, irq, irq_chk
);
  // ==== clk_i ====
  logic r_safe, r_safe_n, r_nv, sreq_s, safe_set, safe_clr, r_sreq, r_sreq_n, pair_bad;
  logic [17:0] sel_i;                                      // bit position in SF_FEN / SF_SEN
  always_comb begin
    sel_i = '0;
    sel_i[F_CFGI_PE] = r_flt[FI_CFGI];    sel_i[F_FIFO_UE] = r_flt[FI_FIFO_UE]; sel_i[F_CDC_ERR]   = r_flt[FI_CDC];
    sel_i[F_FSM_PE]  = r_flt[FI_FSM];     sel_i[F_BUS_DAT] = r_flt[FI_BUS_DAT]; sel_i[F_BUS_DRV]   = r_flt[FI_BUS_DRV];
    sel_i[F_PAD_SCL] = r_flt[FI_PAD_SCL]; sel_i[F_PAD_SDA] = r_flt[FI_PAD_SDA]; sel_i[F_WDG_TO]    = r_flt[FI_WDG];
    sel_i[F_LS_I]    = r_flt[FI_LS];      sel_i[F_LS_CMP]  = r_flt[FI_LSCMP];   sel_i[F_CLK_RATIO] = r_flt[FI_RATIO];
    sel_i[F_RST_ERR] = r_flt[FI_RST];
  end
  assign safe_set = (|(sel_i & sen)) | (ls_oe & sen[ASYNC ? F_LS_I : F_LS_P]) | sreq_s;
  assign safe_clr = clr_safe & ~cfg_en_i & ~safe_set;
  assign pair_bad = ~(r_safe ^ (r_safe_n ^ inj_safe));
  assign f_safe_pair = pair_bad & r_nv;
  always_ff @(posedge clk_i or negedge rst_i_n)
    if (!rst_i_n)                                r_flt <= '0;
    else if (flt_i != r_flt)                     r_flt <= flt_i;
  always_ff @(posedge clk_i or negedge rst_i_n)
    if (!rst_i_n)                                r_flt_ix <= '0;
    else if (flt_i_ix != r_flt_ix)               r_flt_ix <= flt_i_ix;
  always_ff @(posedge clk_i or negedge rst_i_n)
    if (!rst_i_n)                                r_nv <= 1'b0;
    else if (pair_bad ^ r_nv)                    r_nv <= pair_bad;
  (* dont_touch = "true" *) logic r_s, r_sn;
  always_ff @(posedge clk_i or negedge rst_i_n)
    if (!rst_i_n)      begin r_s <= 1'b0; r_sn <= 1'b1; end
    else if (safe_set) begin r_s <= 1'b1; r_sn <= 1'b0; end
    else if (safe_clr) begin r_s <= 1'b0; r_sn <= 1'b1; end
  assign r_safe   = r_s;
  assign r_safe_n = r_sn;
  if (LS) begin : g_safe2                                  // SAFETY_LVL = 2: a second flag blocks the pads as well
    (* dont_touch = "true" *) logic r_s2;
    always_ff @(posedge clk_i or negedge rst_i_n)
      if (!rst_i_n)      r_s2 <= 1'b0;
      else if (safe_set) r_s2 <= 1'b1;
      else if (safe_clr) r_s2 <= 1'b0;
    assign pad_en = ~r_safe & r_safe_n & ~r_s2;
  end else begin : g_safe1
    assign pad_en = ~r_safe & r_safe_n;
  end
  assign safe = r_safe;

  // ==== clk_p ====
  logic [25:0] fstat_nxt, set, kept;
  logic [7:0]  ce_old, ce_nxt;
  logic [8:0]  ce_sum;
  logic        thr_hit, r_rstf, r_irq, ffi_ld, fo_nxt, sreq_nxt, irq_nxt;
  logic [1:0]  r_fo_p;
  assign ce_old  = ce_cnt & {8{~ce_clr}};
  assign ce_sum  = {1'b0, ce_old} + {7'd0, ce_add};
  assign ce_nxt  = ce_sum[7:0] | {8{ce_sum[8]}};           // stops at 255
  assign thr_hit = (ce_thr != 8'd0) & (ce_add != 2'd0) & (ce_nxt >= ce_thr) & (ce_old < ce_thr);
  always_comb begin
    set           = flt_p;
    set[F_CE_THR] = thr_hit;
  end
  assign kept      = fstat & ~w1c[25:0];
  assign fstat_nxt = kept | set;
  assign ffi_ld    = (kept == '0) & ((set != '0) | ffi[5]);          // first fault, or the last one was cleared
  assign fo_nxt    = |(fstat[17:0] & fen);
  assign sreq_nxt  = |(fstat[17:0] & sen);
  assign irq_nxt   = |(fstat_nxt & ien);
  always_ff @(posedge clk_p or negedge rst_p_n)
    if (!rst_p_n)                 fstat <= '0;
    else if (fstat_nxt != fstat)  fstat <= fstat_nxt;
  always_ff @(posedge clk_p or negedge rst_p_n)
    if (!rst_p_n)                 ffi <= '0;
    else if (ffi_ld)              ffi <= {flt_p_ix, 1'b1, 5'(low_idx(80'(set)))} & {14{set != '0}};
  always_ff @(posedge clk_p or negedge rst_p_n)
    if (!rst_p_n)                      ce_cnt <= '0;
    else if (ce_clr | (ce_add != 2'd0)) ce_cnt <= ce_nxt;
  always_ff @(posedge clk_p or negedge rst_p_n)
    if (!rst_p_n)                 r_rstf <= 1'b1;
    else if (clr_rstf)            r_rstf <= 1'b0;
  always_ff @(posedge clk_p or negedge rst_p_n)
    if (!rst_p_n)
      {r_fo_p, r_sreq, r_sreq_n, r_irq, irq_chk} <= 6'b01_01_01;
    else if ({fo_nxt, ~fo_nxt, sreq_nxt, ~sreq_nxt, irq_nxt, ~irq_nxt} != {r_fo_p, r_sreq, r_sreq_n, r_irq, irq_chk})
      {r_fo_p, r_sreq, r_sreq_n, r_irq, irq_chk} <= {fo_nxt, ~fo_nxt, sreq_nxt, ~sreq_nxt, irq_nxt, ~irq_nxt};
  assign fault_p = r_fo_p;
  assign irq     = r_irq;
  assign ce_o    = fstat[F_CE_THR];

  if (ASYNC) begin : g_async
    logic st, sn;
    logic [1:0] r_fo_i;
    i2c_sync2 #(.STAGES(SYNC_STAGES), .RST_VAL(1'b0)) u_st (.clk(clk_i), .rst_n(rst_i_n), .d(r_sreq),   .q(st));
    i2c_sync2 #(.STAGES(SYNC_STAGES), .RST_VAL(1'b1)) u_sn (.clk(clk_i), .rst_n(rst_i_n), .d(r_sreq_n), .q(sn));
    i2c_sf_rail #(.SF(1'b1)) u_rail (.clk(clk_i), .rst_n(rst_i_n), .s_t(st), .s_n(sn), .inj(1'b0), .x_s(sreq_s), .flt());
    always_ff @(posedge clk_i or negedge rst_i_n)
      if (!rst_i_n)               r_fo_i <= 2'b01;
      else if (|(sel_i & fen))    r_fo_i <= 2'b10;
      else if (clr_fo_i)          r_fo_i <= 2'b01;
    assign fault_i = r_fo_i;
    assign stat    = {r_rstf, fo_i_s, r_fo_p[1], safe_s};
  end else begin : g_sync
    assign sreq_s  = r_sreq | ~r_sreq_n;
    assign fault_i = r_fo_p;
    assign stat    = {r_rstf, r_fo_p[1], r_fo_p[1], r_safe};
  end
endmodule
