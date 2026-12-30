//------------------------------------------------------------------------------
// i2c_sf_apbchk : parity of the APB request signals (20.2), combinational
//------------------------------------------------------------------------------
module i2c_sf_apbchk (
  input  logic        en,
  input  logic        psel, penable, pwrite,
  input  logic [11:0] paddr,
  input  logic [31:0] pwdata,
  input  logic [3:0]  pstrb,
  input  logic [2:0]  pprot,
  input  logic        pselchk, penablechk, pctrlchk,
  input  logic [1:0]  paddrchk,
  input  logic [3:0]  pwdatachk,
  input  logic        pstrbchk,
  input  logic        inj,
  output logic        apb_pe,
  output logic [7:0]  info                                 // [0] PSEL [1] PENABLE [2] control [3] address [4] data [5] strobe
);
  logic [5:0] e;
  assign e[0] = ~(psel ^ pselchk);
  assign e[1] = psel & ~(penable ^ penablechk);
  assign e[2] = psel & ~^{pprot, pwrite, pctrlchk};
  assign e[3] = psel & ((~^{paddr[7:0], paddrchk[0]}) | (~^{paddr[11:8], paddrchk[1]}));
  assign e[4] = psel & pwrite & ((~^{pwdata[7:0], pwdatachk[0]}) | (~^{pwdata[15:8], pwdatachk[1]})
                               | (~^{pwdata[23:16], pwdatachk[2]}) | (~^{pwdata[31:24], pwdatachk[3]}));
  assign e[5] = psel & pwrite & ~^{pstrb, pstrbchk};
  assign apb_pe = en & ((|e) ^ inj);
  assign info   = {2'b00, e};
endmodule
