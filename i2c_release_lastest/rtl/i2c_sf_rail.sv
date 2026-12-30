//------------------------------------------------------------------------------
// i2c_sf_rail : receiving side of a two-wire handshake level, after the synchronizers (20.5).
//               With SF = 0 the true wire is used directly.
//------------------------------------------------------------------------------
module i2c_sf_rail #(parameter bit SF = 1'b0) (
  input  logic clk, rst_n, s_t, s_n, inj,
  output logic x_s, flt
);
  if (SF) begin : g_sf
    logic v, r_l, r_nv;
    assign v   = s_t ^ (s_n ^ inj);
    assign x_s = v ? s_t : r_l;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n)                       {r_l, r_nv} <= 2'b00;
      else if ({x_s, ~v} != {r_l, r_nv}) {r_l, r_nv} <= {x_s, ~v};
    assign flt = ~v & r_nv;
  end else begin : g_nsf
    assign x_s = s_t;
    assign flt = 1'b0;
  end
endmodule
