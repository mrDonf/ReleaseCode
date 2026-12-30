//------------------------------------------------------------------------------
// i2c_csr_lane : one unit of a register, one byte lane at most: leaf clock gate, flops with enable and,
//                with SF = 1, the odd parity bit, which is loaded together with the data (20.3).
//------------------------------------------------------------------------------
module i2c_csr_lane #(
  parameter int           W       = 8,
  parameter logic [W-1:0] RST     = '0,
  parameter bit           SF      = 1'b0,
  parameter int           CG_MODE = 1
) (
  input  logic         clk, rst_n,              // clk: clock of the group
  input  logic         l1, cg_dis,
  input  logic         en,
  input  logic [W-1:0] d,
  output logic [W-1:0] q,
  output logic         p                        // odd parity as stored; 1 with SF = 0 is never used
);
  logic ck;
  i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_tree (.clk_i(clk), .cg_dis_i(cg_dis), .en_i(en), .clk_o(ck));
  always_ff @(posedge ck or negedge rst_n)
    if (!rst_n)  q <= RST;
    else if (l1)
      if (en)    q <= d;
  if (SF) begin : g_p
    logic r_p;
    always_ff @(posedge ck or negedge rst_n)
      if (!rst_n)  r_p <= ~^RST;
      else if (l1)
        if (en)    r_p <= ~^d;
    assign p = r_p;
  end else begin : g_np
    assign p = 1'b1;
  end
`ifdef CG_CHECK
  a_cg_p: assert property (@(posedge clk) disable iff (!rst_n) en |-> l1);
`endif
endmodule
