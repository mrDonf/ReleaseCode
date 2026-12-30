//------------------------------------------------------------------------------
// i2c_cg_tree : level-2 clock gates, one per unit (15.4). Only CG_MODE = 2 has cells; otherwise the
//               clocks pass through and the tool infers the leaf gates from the unit enables.
//               The unit enable also stays in front of every flop: a unit whose next value is only
//               valid while it is enabled must hold when CG_DIS = 1 forces the cells open.
//------------------------------------------------------------------------------
module i2c_cg_tree #(
  parameter int CG_MODE = 1,
  parameter int N       = 1
) (
  input  logic         clk_i, cg_dis_i,
  input  logic [N-1:0] en_i,
  output logic [N-1:0] clk_o
);
  for (genvar i = 0; i < N; i++) begin : g_leaf
    if (CG_MODE == 2) begin : g_cell
      i2c_icg u_icg (.clk_i, .en_i(en_i[i]), .cg_dis_i, .clk_o(clk_o[i]));
    end else begin : g_wire
      assign clk_o[i] = clk_i;
    end
  end
endmodule
