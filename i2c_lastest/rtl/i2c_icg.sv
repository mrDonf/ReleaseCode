//------------------------------------------------------------------------------
// i2c_icg : clock gate, behavioural model. Replace it with the library cell for an ASIC (15.1).
//           EN = 0 (CG_MODE = 0) connects the clock directly.
//------------------------------------------------------------------------------
module i2c_icg #(
  parameter bit GATE = 1'b1
) (
  input  logic clk_i, en_i, cg_dis_i, te_i,
  output logic clk_o
);
  if (GATE) begin : g_gate
    logic r_lat;
    always_latch if (!clk_i) r_lat = en_i | cg_dis_i | te_i;
    assign clk_o = clk_i & r_lat;
  end else begin : g_wire
    assign clk_o = clk_i;
  end
endmodule
