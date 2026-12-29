//------------------------------------------------------------------------------
// i2c_dffe : leaf unit = one enable, one group of flops (15.4). LEAF = 1 (CG_MODE = 2) adds an
//            explicit leaf ICG. The enable stays in the data path, so CG_DIS and scan are safe.
//------------------------------------------------------------------------------
module i2c_dffe #(
  parameter int           W    = 1,
  parameter logic [W-1:0] RST  = '0,
  parameter bit           LEAF = 1'b0
) (
  input  logic         clk, rst_n, en, cg_dis, te,
  input  logic [W-1:0] d,
  output logic [W-1:0] q
);
  logic clk_g;
  i2c_icg #(.GATE(LEAF)) u_icg (.clk_i(clk), .en_i(en), .cg_dis_i(cg_dis), .te_i(te), .clk_o(clk_g));
  always_ff @(posedge clk_g or negedge rst_n)
    if (!rst_n)  q <= RST;
    else if (en) q <= d;
endmodule
