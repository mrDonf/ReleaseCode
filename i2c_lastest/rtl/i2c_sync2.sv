//------------------------------------------------------------------------------
// i2c_sync2 : one-bit level synchronizer, STAGES + EXTRA flops (14.1)
//------------------------------------------------------------------------------
module i2c_sync2 #(
  parameter int   STAGES  = 2,
  parameter int   EXTRA   = 0,
  parameter logic RST_VAL = 1'b0,
  parameter bit   JITTER  = 1'b1                 // CDC_JITTER acts on this bit; 0 for the pads, whose latency is measured
) (
  input  logic clk, rst_n, d,
  output logic q
);
  localparam int N = STAGES + EXTRA;
  (* ASYNC_REG = "TRUE", dont_touch = "true" *) logic [N-1:0] r_s;

`ifdef CDC_JITTER
  // Simulation only: the first stage may take the old value when the input has just changed (14.10)
  logic r_d, d_j;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) r_d <= RST_VAL; else r_d <= d;
  always_comb d_j = d;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) r_s <= {N{RST_VAL}};
    else        r_s <= {r_s[N-2:0], (JITTER && d_j != r_d && ($urandom & 1) != 0) ? r_s[0] : d_j};
`else
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) r_s <= {N{RST_VAL}};
    else        r_s <= {r_s[N-2:0], d};
`endif
  assign q = r_s[N-1];
endmodule
