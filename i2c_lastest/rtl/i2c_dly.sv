//------------------------------------------------------------------------------
// i2c_dly : delay line of the lockstep pair, two flops per bit (20.9). INV = 1 carries the inverted value.
//------------------------------------------------------------------------------
module i2c_dly #(parameter int W = 1, parameter logic [W-1:0] RST = '0, parameter bit INV = 1'b0) (
  input  logic         clk, rst_n,
  input  logic [W-1:0] d,
  output logic [W-1:0] q
);
  (* dont_touch = "true" *) logic [W-1:0] r_d1, r_d2;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin r_d1 <= RST ^ {W{INV}}; r_d2 <= RST ^ {W{INV}}; end
    else        begin r_d1 <= d ^ {W{INV}};   r_d2 <= r_d1; end
  assign q = r_d2 ^ {W{INV}};
endmodule
