//------------------------------------------------------------------------------
// i2c_fifo_rside : read side of one FIFO (6, 14.4): pointer, empty, level, flush, lock, mark search.
//   ASYNC = 1 : a flush drains one entry per cycle, so the Gray pointer never jumps.
//   ASYNC = 0 : a flush moves the pointer to the write pointer at once.
//------------------------------------------------------------------------------
module i2c_fifo_rside
  import apb_i2c_pkg::*;
#(parameter int DEPTH = 16, parameter bit ASYNC = 1'b1, parameter bit MARK = 1'b0, parameter bit SF = 1'b0) (
  input  logic        clk, rst_n, srst,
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
  logic [5:0] r_rbin, r_rgray, wbin_s, rbin_nxt, drain_to_nxt, r_drain_to;
  logic       r_drain, drain_nxt, drain_step, raw_empty;

  assign wbin_s    = g2b(wgray_s);
  assign raw_empty = (r_rbin == wbin_s);
  assign empty     = raw_empty | r_drain | discard;
  assign level     = (r_drain | discard) ? 6'd0 : ((wbin_s - r_rbin) & PM);
  assign re        = pop & ~empty;

  if (ASYNC) begin : g_async
    assign drain_step   = r_drain & (r_rbin != r_drain_to);
    assign disc_step    = discard & ~r_drain & ~raw_empty;
    assign drain_nxt    = srst ? 1'b0 : (flush | flush_to) ? 1'b1 : (r_drain & (r_rbin != r_drain_to));
    assign drain_to_nxt = srst ? 6'd0 : flush ? wbin_s : flush_to ? flush_ptr : r_drain_to;
    assign rbin_nxt     = srst ? 6'd0 : (re | drain_step | disc_step) ? ((r_rbin + 6'd1) & PM) : r_rbin;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n) begin r_drain <= 1'b0; r_drain_to <= 6'd0; end
      else        begin r_drain <= drain_nxt; r_drain_to <= drain_to_nxt; end
  end else begin : g_sync
    assign drain_step   = 1'b0;
    assign disc_step    = discard & ~raw_empty;
    assign drain_nxt    = 1'b0;
    assign drain_to_nxt = 6'd0;
    assign r_drain      = 1'b0;
    assign r_drain_to   = 6'd0;
    assign rbin_nxt     = srst ? 6'd0 : (flush | flush_to | discard) ? wbin_nxt : re ? ((r_rbin + 6'd1) & PM) : r_rbin;
  end
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin r_rbin <= 6'd0; r_rgray <= 6'd0; end
    else        begin r_rbin <= rbin_nxt; r_rgray <= b2g(rbin_nxt); end
  assign rbin    = r_rbin;
  assign rgray   = r_rgray;
  assign drain   = r_drain;
  assign ptr_chg = (rbin_nxt != r_rbin) | (drain_nxt != r_drain) | (drain_to_nxt != r_drain_to);

  // ---- position of the first marked entry, 1 = head ----
  if (MARK) begin : g_mpos
    logic [AW-1:0] idx;
    always_comb begin
      mpos = 6'd0;
      idx  = '0;
      for (int i = DEPTH-1; i >= 0; i--) begin
        idx = AW'(r_rbin[AW-1:0] + AW'(i));
        if (mpos_en && (6'(i) < level) && marks[idx]) mpos = 6'(i) + 6'd1;
      end
    end
  end else begin : g_nmpos
    assign mpos = 6'd0;
  end

  if (SF) begin : g_sf
    logic r_rbin_p;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n) r_rbin_p <= 1'b0;
      else        r_rbin_p <= ^{rbin_nxt, drain_nxt, drain_to_nxt};
    assign ptr_err = (^{r_rbin, r_drain, r_drain_to, r_rbin_p} ^ inj_p) | ((^r_rgray) ^ r_rbin[0]);
  end else begin : g_nsf
    assign ptr_err = 1'b0;
  end
endmodule
