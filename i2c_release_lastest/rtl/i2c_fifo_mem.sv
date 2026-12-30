//------------------------------------------------------------------------------
// i2c_fifo_mem : storage of one FIFO (6.1), nothing else: no pointers, no flags, no reset.
//                1 synchronous write port, 1 asynchronous read port, which belongs to the other clock.
//                Behavioural flop array with one clock gating unit per row.
//                To use a library memory, replace the body and keep the ports. rdata must follow raddr
//                in the same cycle. A macro may ignore l1_mem and cg_dis: we is valid in every mode.
//------------------------------------------------------------------------------
module i2c_fifo_mem #(
  parameter int DEPTH   = 16,
  parameter int WIDTH   = 17,
  parameter int CG_MODE = 1
) (
  input  logic              wclk,               // cg_mem or cg_rxm
  input  logic              l1_mem, cg_dis,
  input  logic              we,
  input  logic [4:0]        waddr,
  input  logic [WIDTH-1:0]  wdata,
  input  logic [4:0]        raddr,
  output logic [WIDTH-1:0]  rdata
);
  localparam int AW = $clog2(DEPTH);
  logic [WIDTH-1:0] mem [DEPTH];
  logic [DEPTH-1:0] row_en, ck_row;

  assign row_en = {{(DEPTH-1){1'b0}}, we} << waddr[AW-1:0];
  i2c_cg_tree #(.CG_MODE(CG_MODE), .N(DEPTH)) u_cg_tree (.clk_i(wclk), .cg_dis_i(cg_dis), .en_i(row_en), .clk_o(ck_row));

  // one register per row: with CG_MODE = 2 every row has its own clock, so it is not one inferred array
  for (genvar i = 0; i < DEPTH; i++) begin : g_row
    logic [WIDTH-1:0] r_row;
    always_ff @(posedge ck_row[i])
      if (l1_mem)
        if (row_en[i]) r_row <= wdata;
    assign mem[i] = r_row;
  end

  assign rdata = mem[raddr[AW-1:0]];
endmodule
