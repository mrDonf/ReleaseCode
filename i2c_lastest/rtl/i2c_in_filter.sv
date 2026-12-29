//------------------------------------------------------------------------------
// i2c_in_filter : glitch filter after the synchronizer flops (4). Pulses of at most spklen
//                 cycles are removed; latency spklen + 1 cycles after the synchronizer.
//------------------------------------------------------------------------------
module i2c_in_filter (
  input  logic       clk, rst_n,
  input  logic       din_s,                     // output of the last synchronizer stage
  input  logic [7:0] spklen,
  output logic       dout, rise, fall
);
  logic       r_run, r_filt, r_filt_d;
  logic [7:0] r_cnt, cnt_now;
  logic       differ, accept;

  assign differ  = din_s ^ r_filt;
  assign cnt_now = r_run ? r_cnt : spklen;      // the limit is read only in the first cycle of a count
  assign accept  = differ & (cnt_now == 8'd0);

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      r_run <= 1'b0; r_cnt <= 8'd0; r_filt <= 1'b1; r_filt_d <= 1'b1;
    end else begin
      r_run    <= differ & ~accept;
      if (differ & ~accept) r_cnt  <= cnt_now - 8'd1;
      if (accept)           r_filt <= din_s;
      r_filt_d <= r_filt;
    end

  assign dout = r_filt;
  assign rise = r_filt & ~r_filt_d;
  assign fall = ~r_filt & r_filt_d;
endmodule
