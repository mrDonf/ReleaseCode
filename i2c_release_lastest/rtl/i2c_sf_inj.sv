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
  logic pend_nxt, second_nxt;
  assign pend_nxt   = key_open & (go ? exists : (pend & ~used));
  assign second_nxt = pend & ~go;
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)                                     {pend, second} <= 2'b00;
    else if ({pend_nxt, second_nxt} != {pend, second}) {pend, second} <= {pend_nxt, second_nxt};
  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n)  {id, arg} <= '0;
    else if (go) {id, arg} <= {wid, warg};
endmodule
