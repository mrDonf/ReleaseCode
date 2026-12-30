//------------------------------------------------------------------------------
// i2c_dly : delay line of the lockstep pair, two flops per bit (20.9). INV = 1 carries the inverted value.
//   GATED = 1 : lanes of 16 bits, clocked only while a value moves through the line. Only for signals of the
//               same clock that are always defined: the enable is a comparison with the input.
//   GATED = 0 : for the inputs. The data read from a FIFO memory is written by the other clock and has no
//               reset, so it must not take part in an enable.
//------------------------------------------------------------------------------
module i2c_dly #(parameter int W = 1, parameter logic [W-1:0] RST = '0, parameter bit INV = 1'b0, parameter bit GATED = 1'b0) (
  input  logic         clk, rst_n,
  input  logic [W-1:0] d,
  output logic [W-1:0] q
);
  localparam logic [W-1:0] R0 = RST ^ {W{INV}};
  (* dont_touch = "true" *) logic [W-1:0] r_d1, r_d2;
  logic [W-1:0] din;
  assign din = d ^ {W{INV}};
  if (GATED) begin : g_gated
    for (genvar g = 0; g < W; g += 16) begin : g_lane
      localparam int N = (W - g > 16) ? 16 : W - g;
      logic en1, r_en2;
      assign en1 = (din[g +: N] != r_d1[g +: N]);
      always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)           r_en2 <= 1'b0;
        else if (en1 ^ r_en2) r_en2 <= en1;
      always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)           r_d1[g +: N] <= R0[g +: N];
        else if (en1)         r_d1[g +: N] <= din[g +: N];
      always_ff @(posedge clk or negedge rst_n)
        if (!rst_n)           r_d2[g +: N] <= R0[g +: N];
        else if (r_en2)       r_d2[g +: N] <= r_d1[g +: N];
    end
  end else begin : g_pipe
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n) {r_d2, r_d1} <= {R0, R0};
      else        {r_d2, r_d1} <= {r_d1, din};
  end
  assign q = r_d2 ^ {W{INV}};
endmodule
