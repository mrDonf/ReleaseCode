//------------------------------------------------------------------------------
// i2c_fifo_mark : end-of-frame marks of CRX and TRX (6.1), one bit per row of the memory.
//                 Always flops: they have a reset and all of them are read in parallel (mark search
//                 in i2c_fifo_rside). Written with the row of i2c_fifo_mem, in the same cycle.
//------------------------------------------------------------------------------
module i2c_fifo_mark #(
  parameter int DEPTH   = 16,
  parameter int CG_MODE = 1
) (
  input  logic              wclk, wrst_n,       // cg_rxm
  input  logic              l1_mem, cg_dis,
  input  logic              we,
  input  logic [4:0]        waddr,
  input  logic              wmark,
  output logic [31:0]       marks
);
  localparam int AW = $clog2(DEPTH);
  logic [DEPTH-1:0] row_en, r_mark, mark_nxt;
  logic             mark_en, ck_mark;

  assign row_en   = {{(DEPTH-1){1'b0}}, we} << waddr[AW-1:0];
  assign mark_nxt = (r_mark & ~row_en) | (row_en & {DEPTH{wmark}});
  assign mark_en  = (mark_nxt != r_mark);
  i2c_cg_tree #(.CG_MODE(CG_MODE)) u_cg_mark (.clk_i(wclk), .cg_dis_i(cg_dis), .en_i(mark_en), .clk_o(ck_mark));

  always_ff @(posedge ck_mark or negedge wrst_n)
    if (!wrst_n)     r_mark <= '0;
    else if (l1_mem)
      if (mark_en)   r_mark <= mark_nxt;

  assign marks = 32'(r_mark);
endmodule
