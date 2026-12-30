//------------------------------------------------------------------------------
// i2c_icg : clock gating cell, behavioural model (15.1). Replace it with the library cell for an
//           ASIC; its TE pin is tied to 0 and connected to dft_scan_en_i by the DFT insertion.
//------------------------------------------------------------------------------
module i2c_icg (
  input  logic clk_i, en_i, cg_dis_i,
  output logic clk_o
);
  logic r_lat;
  always_latch if (!clk_i) r_lat = en_i | cg_dis_i;
  assign clk_o = clk_i & r_lat;
endmodule
