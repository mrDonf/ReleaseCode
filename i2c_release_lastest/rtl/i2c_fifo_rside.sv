//------------------------------------------------------------------------------
// i2c_fifo_rside : read side of one FIFO (6, 14.4): pointer, empty, level, flush, lock, mark search.
//   ASYNC = 1 : a flush drains one entry per cycle, so the Gray pointer never jumps.
//   ASYNC = 0 : a flush moves the pointer to the write pointer at once.
//------------------------------------------------------------------------------
module i2c_fifo_rside
  import apb_i2c_pkg::*;
#(parameter int DEPTH = 16, parameter bit ASYNC = 1'b1, parameter bit MARK = 1'b0, parameter bit SF = 1'b0, parameter int CG_MODE = 1) (
  input  logic        clk, rst_n, srst,
  input  logic        l1_grp, cg_dis,
  input  logic        pop, flush, discard,
  input  logic        flush_to,                 // TTX: drain up to flush_ptr
  input  logic [5:0]  flush_ptr,
  input  logic [5:0]  wgray_s,                  // synchronized write pointer (Gray)
  input  logic [5:0]  wbin_nxt,                 // only used when ASYNC = 0
  input  logic        mpos_en,
  input  logic [31:0] marks,
  output logic        re, empty, drain, ptr_chg, disc_step,
  output logic [5:0]  rbin, rgray, level, mpos,
  input  logic        inj_p,
  output logic        ptr_err
);
  localparam logic [5:0] PM = 6'(2*DEPTH - 1);
  localparam int         AW = $clog2(DEPTH);
  logic [5:0] r_rbin, r_rgray, wbin_s, rbin_nxt, r_drain_to, drain_to_nxt;
  logic       r_drain, drain_nxt, raw_empty, step, jump, rptr_en, drain_en, ck_rptr, ck_drain;

  assign wbin_s    = g2b(wgray_s);
  assign raw_empty = (r_rbin == wbin_s);
  assign empty     = raw_empty | r_drain | discard;
  assign level     = (wbin_s - r_rbin) & PM & {6{~(r_drain | discard)}};
  assign re        = pop & ~empty;
  assign disc_step = discard & ~r_drain & ~raw_empty;

  // ---- u_drain: flush command ----
  if (ASYNC) begin : g_async
    logic drain_go;
    assign drain_go     = r_drain & (r_rbin != r_drain_to);
    assign step         = re | drain_go | disc_step;
    assign jump         = 1'b0;
    assign drain_en     = srst | flush | flush_to | (r_drain & ~drain_go);
    assign drain_nxt    = ~srst & (flush | flush_to | drain_go);
    assign drain_to_nxt = {6{~srst}} & (flush ? wbin_s : flush_to ? flush_ptr : r_drain_to);
    always_ff @(posedge ck_drain or negedge rst_n)
      if (!rst_n)       {r_drain, r_drain_to} <= '0;
      else if (l1_grp)
        if (drain_en)   {r_drain, r_drain_to} <= {drain_nxt, drain_to_nxt};
  end else begin : g_sync
    assign step         = re;
    assign jump         = flush | flush_to;
    assign drain_en     = 1'b0;
    assign drain_nxt    = 1'b0;
    assign drain_to_nxt = 6'd0;
    assign {r_drain, r_drain_to} = '0;
  end

  // ---- u_rptr: read pointer ----
  // ASYNC = 0: a flush also takes the entry written in this cycle; the lock follows the write pointer one cycle later
  logic follow;
  assign follow   = ~ASYNC & disc_step & ~jump;
  assign rbin_nxt = {6{~srst}} & (jump ? wbin_nxt : follow ? wbin_s : step ? ((r_rbin + 6'd1) & PM) : r_rbin);
  assign rptr_en  = srst | step | follow | (jump & (wbin_nxt != r_rbin));
  assign ptr_chg  = rptr_en | drain_en;
  i2c_cg_tree #(.CG_MODE(CG_MODE), .N(2)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i({rptr_en, drain_en}), .clk_o({ck_rptr, ck_drain}));
  always_ff @(posedge ck_rptr or negedge rst_n)
    if (!rst_n)      {r_rbin, r_rgray} <= '0;
    else if (l1_grp)
      if (rptr_en)   {r_rbin, r_rgray} <= {rbin_nxt, b2g(rbin_nxt)};
  assign rbin    = r_rbin;
  assign rgray   = r_rgray;
  assign drain   = r_drain;

`ifdef CG_CHECK
  a_cg_p: assert property (@(posedge clk) disable iff (!rst_n) (rptr_en | drain_en) |-> l1_grp);
  a_cg_x: assert property (@(posedge clk) disable iff (!rst_n) !rptr_en |-> rbin_nxt == r_rbin);
  a_cg_d: assert property (@(posedge clk) disable iff (!rst_n) !drain_en |-> {drain_nxt, drain_to_nxt} == {r_drain, r_drain_to});
`endif

  // ---- position of the first marked entry, 1 = head. The search runs only while a DMA channel uses it ----
  if (MARK) begin : g_mpos
    logic [2*DEPTH-1:0] rot;
    logic [DEPTH-1:0]   hit, first;
    assign rot   = {2{marks[DEPTH-1:0] & {DEPTH{mpos_en}}}} >> r_rbin[AW-1:0];
    for (genvar i = 0; i < DEPTH; i++) assign hit[i] = rot[i] & (6'(i) < level);
    assign first = hit & (~hit + 1'b1);                    // one-hot: the lowest set bit
    always_comb begin
      mpos = 6'd0;
      for (int i = 0; i < DEPTH; i++) mpos |= {6{first[i]}} & (6'(i) + 6'd1);
    end
  end else begin : g_nmpos
    assign mpos = 6'd0;
  end

  if (SF) begin : g_sf
    logic r_rbin_p, sp_en, ck_sp;
    assign sp_en = rptr_en | drain_en;
    i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_sp (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(sp_en), .clk_o(ck_sp));
    always_ff @(posedge ck_sp or negedge rst_n)
      if (!rst_n)    r_rbin_p <= 1'b0;
      else if (l1_grp)
        if (sp_en)   r_rbin_p <= ^{rbin_nxt, drain_nxt, drain_to_nxt};
    assign ptr_err = (^{r_rbin, r_drain, r_drain_to, r_rbin_p} ^ inj_p) | ((^r_rgray) ^ r_rbin[0]);
  end else begin : g_nsf
    assign ptr_err = 1'b0;
  end
endmodule
