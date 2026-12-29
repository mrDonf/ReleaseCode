//------------------------------------------------------------------------------
// i2c_fifo_mem : storage of one FIFO (6.1). Synchronous write, asynchronous read, no reset on the data.
//                The mark bits (MARK = 1) belong to the write domain.
//------------------------------------------------------------------------------
module i2c_fifo_mem #(
  parameter int DEPTH   = 16,
  parameter int WIDTH   = 17,
  parameter bit MARK    = 1'b0,
  parameter int CG_MODE = 1
) (
  input  logic              wclk, wrst_n, cg_dis, te,
  input  logic              we,
  input  logic [4:0]        waddr,
  input  logic [WIDTH-1:0]  wdata,
  input  logic              wmark,
  input  logic [4:0]        raddr,
  output logic [WIDTH-1:0]  rdata,
  output logic [31:0]       marks
);
  localparam int AW = $clog2(DEPTH);
  logic [WIDTH-1:0] mem [DEPTH];
  logic             wclk_g;

  i2c_icg #(.GATE(CG_MODE != 0)) u_icg (.clk_i(wclk), .en_i(we), .cg_dis_i(cg_dis), .te_i(te), .clk_o(wclk_g));

  for (genvar i = 0; i < DEPTH; i++) begin : g_row
    logic row_en, row_clk;
    assign row_en = we & (waddr[AW-1:0] == AW'(i));
    i2c_icg #(.GATE(CG_MODE == 2)) u_icg_row (.clk_i(wclk_g), .en_i(row_en), .cg_dis_i(cg_dis), .te_i(te), .clk_o(row_clk));
    always_ff @(posedge row_clk) if (row_en) mem[i] <= wdata;
  end

  if (MARK) begin : g_mark
    logic [DEPTH-1:0] r_mark;
    always_ff @(posedge wclk_g or negedge wrst_n)
      if (!wrst_n) r_mark <= '0;
      else if (we) r_mark[waddr[AW-1:0]] <= wmark;
    always_comb begin marks = '0; marks[DEPTH-1:0] = r_mark; end
  end else begin : g_nmark
    assign marks = '0;
  end

  assign rdata = mem[raddr[AW-1:0]];
endmodule
