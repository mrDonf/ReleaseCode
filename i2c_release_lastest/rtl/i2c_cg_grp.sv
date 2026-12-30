//------------------------------------------------------------------------------
// i2c_cg_grp : level-1 clock gate of one functional group (15.2, 15.4)
//   CG_MODE = 0 : no cell. l1_o is the enable of the group; every flop of the group ANDs it in, so
//                 that the synthesis tool extracts one parent ICG.
//   CG_MODE = 1, 2 : explicit cell, l1_o = 1.
//------------------------------------------------------------------------------
module i2c_cg_grp #(
  parameter int CG_MODE = 1
) (
  input  logic clk_i, en_i, cg_dis_i,
  output logic clk_o, l1_o
);
  if (CG_MODE == 0) begin : g_infer
    assign clk_o = clk_i;
    assign l1_o  = en_i;
  end else begin : g_cell
    i2c_icg u_icg (.clk_i, .en_i, .cg_dis_i, .clk_o);
    assign l1_o = 1'b1;
  end
endmodule
