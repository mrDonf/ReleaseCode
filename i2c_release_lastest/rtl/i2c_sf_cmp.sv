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

  // test pattern and injections as one mask per group, then one XOR
  logic [7:0][31:0] flip;
  logic [31:0]      tp_bit;
  assign tp_bit = {31'd0, r_busy & ~r_tp[5]} << r_tp[4:0];
  for (genvar g = 0; g < 8; g++) begin : g_grp
    assign flip[g]   = tp_bit ^ ({31'd0, inj & (inj_arg[7:5] == 3'(g))} << inj_arg[4:0]);
    assign av[g]     = a[g] ^ flip[g];
    assign diff_t[g] = |(av[g] ^ b[g]);
    assign diff_c[g] = &(av[g] ~^ b[g]);
  end
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)              r_dt <= '0;
    else if (diff_t != r_dt) r_dt <= diff_t;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                  r_dc_raw <= '1;
    else if (diff_c != r_dc_raw) r_dc_raw <= diff_c;
  assign r_dc = r_dc_raw ^ {7'd0, inj_cmp};

  // ---- self-test: 33 patterns, 3 cycles each; the result of a pattern is read in its last cycle ----
  assign t_bad = (r_ph == 2'd2) & (r_tp[5] ? ((r_dt != 8'h00) | (r_dc != 8'hFF)) : ((r_dt != 8'hFF) | (r_dc != 8'h00)));
  assign t_end = r_busy & r_tp[5] & (r_ph == 2'd2);
  logic start, ph_end, f_test_nxt, busy_nxt, done_nxt, ok_nxt;
  assign start      = go & ~r_busy;
  assign ph_end     = r_busy & (r_ph == 2'd2);
  assign f_test_nxt = t_end & (t_bad | ~r_ok);
  assign busy_nxt   = start | (r_busy & ~t_end);
  assign done_nxt   = ~start & (t_end | (r_done & (r_busy | ~done_clr)));
  assign ok_nxt     = start | (r_ok & ~(r_busy & t_bad));
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)              r_ph <= '0;
    else if (start | r_busy) r_ph <= (start | ph_end) ? 2'd0 : r_ph + 2'd1;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)              r_tp <= '0;
    else if (start | ph_end) r_tp <= start ? 6'd0 : r_tp + 6'd1;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)
      {r_busy, r_busy_d, r_done, r_ok, r_f_test} <= '0;
    else if ({busy_nxt, r_busy, done_nxt, ok_nxt, f_test_nxt} != {r_busy, r_busy_d, r_done, r_ok, r_f_test})
      {r_busy, r_busy_d, r_done, r_ok, r_f_test} <= {busy_nxt, r_busy, done_nxt, ok_nxt, f_test_nxt};
  assign busy = r_busy;
  assign done = r_done;
  assign ok   = r_ok & r_done;

  assign flt_ls = (r_busy | r_busy_d) ? 8'h00 : (r_dt | ~r_dc);
  assign f_ls_ix  = apb_i2c_pkg::low_idx(80'(flt_ls));
  assign f_ls     = (|flt_ls) & ~inj_cmp;
  assign f_ls_oe  = flt_ls[0] & ~inj_cmp;
  assign f_cmp    = (|(r_dt ~^ r_dc)) | r_f_test;
  assign f_cmp_ix = r_f_test ? 8'd1 : 8'd0;
endmodule
