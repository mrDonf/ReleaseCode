//------------------------------------------------------------------------------
// i2c_sf_inj : one pending fault injection (20.12). One instance per clock part; exists = the pair
//              ID/ARG belongs to this part and is present in this configuration.
//------------------------------------------------------------------------------
module i2c_sf_inj (
  input  logic       clk, rst_n,
  input  logic       go, exists, key_open, used,
  input  logic [4:0] wid,
  input  logic [7:0] warg,
  output logic       pend, second,                         // second: not the first cycle of the pending injection
  output logic [4:0] id,
  output logic [7:0] arg
);
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin pend <= 1'b0; second <= 1'b0; id <= '0; arg <= '0; end
    else begin
      if (~key_open)          pend <= 1'b0;
      else if (go)            pend <= exists;
      else if (used)          pend <= 1'b0;
      second <= pend & ~go;
      if (go) begin id <= wid; arg <= warg; end
    end
endmodule
