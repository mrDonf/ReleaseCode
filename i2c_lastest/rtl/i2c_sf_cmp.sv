//------------------------------------------------------------------------------
// i2c_sf_cmp : two-rail comparator of a lockstep pair with self-test (20.9)
//------------------------------------------------------------------------------
module i2c_sf_cmp (
  input  logic             clk, rst_n,
  input  logic [7:0][31:0] a, b,
  input  logic             inj, inj_cmp,                   // invert one input bit; contradict the rails of group 0
  input  logic [7:0]       inj_arg,                        // [4:0] bit, [7:5] group
  input  logic             go, done_clr,
  output logic             f_ls, f_ls_oe, f_cmp,
  output logic [7:0]       f_ls_ix, f_cmp_ix,
  output logic             busy, done, ok
);
  logic [7:0][31:0] av;
  logic [7:0] diff_t, diff_c, r_dc_raw, flt_ls;
  (* dont_touch = "true" *) logic [7:0] r_dt, r_dc;
  logic [5:0] r_tp;
  logic [1:0] r_ph;
  logic       r_busy, r_busy_d, r_done, r_ok, t_bad, t_end, r_f_test;

  always_comb begin
    av = a;
    if (r_busy & ~r_tp[5]) for (int g = 0; g < 8; g++) av[g][r_tp[4:0]] = ~a[g][r_tp[4:0]];
    if (inj) av[inj_arg[7:5]][inj_arg[4:0]] = ~av[inj_arg[7:5]][inj_arg[4:0]];
    for (int g = 0; g < 8; g++) begin
      diff_t[g] = |(av[g] ^ b[g]);
      diff_c[g] = &(av[g] ~^ b[g]);
    end
  end
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin r_dt <= '0; r_dc_raw <= '1; end
    else        begin r_dt <= diff_t; r_dc_raw <= diff_c; end
  assign r_dc = r_dc_raw ^ {7'd0, inj_cmp};

  // ---- self-test: 33 patterns, 3 cycles each; the result of a pattern is read in its last cycle ----
  assign t_bad = (r_ph == 2'd2) & (r_tp[5] ? ((r_dt != 8'h00) | (r_dc != 8'hFF)) : ((r_dt != 8'hFF) | (r_dc != 8'h00)));
  assign t_end = r_busy & r_tp[5] & (r_ph == 2'd2);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin r_tp <= '0; r_ph <= '0; r_busy <= 1'b0; r_busy_d <= 1'b0; r_done <= 1'b0; r_ok <= 1'b0; r_f_test <= 1'b0; end
    else begin
      r_busy_d <= r_busy;
      r_f_test <= t_end & (t_bad | ~r_ok);
      if (go & ~r_busy) begin r_busy <= 1'b1; r_tp <= '0; r_ph <= '0; r_done <= 1'b0; r_ok <= 1'b1; end
      else if (r_busy) begin
        if (t_bad) r_ok <= 1'b0;
        r_ph <= (r_ph == 2'd2) ? 2'd0 : r_ph + 2'd1;
        if (r_ph == 2'd2) r_tp <= r_tp + 6'd1;
        if (t_end) begin r_busy <= 1'b0; r_done <= 1'b1; end
      end else if (done_clr) r_done <= 1'b0;
    end
  assign busy = r_busy;
  assign done = r_done;
  assign ok   = r_ok & r_done;

  assign flt_ls = (r_busy | r_busy_d) ? 8'h00 : (r_dt | ~r_dc);
  always_comb begin
    f_ls_ix = 8'd0;
    for (int g = 7; g >= 0; g--) if (flt_ls[g]) f_ls_ix = 8'(g);
  end
  assign f_ls     = (|flt_ls) & ~inj_cmp;
  assign f_ls_oe  = flt_ls[0] & ~inj_cmp;
  assign f_cmp    = (|(r_dt ~^ r_dc)) | r_f_test;
  assign f_cmp_ix = r_f_test ? 8'd1 : 8'd0;
endmodule
