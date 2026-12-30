//------------------------------------------------------------------------------
// i2c_sf_edc : Hsiao SEC-DED code over data and FIFO pointer (20.4). chk_o are the check bits of
//              (data_i, ptr_i); with chk_i the block also decodes: data_o, ce, ue.
//------------------------------------------------------------------------------
module i2c_sf_edc #(parameter int W = 17) (
  input  logic [W-1:0] data_i,
  input  logic [5:0]   ptr_i,
  input  logic [5:0]   chk_i,
  output logic [5:0]   chk_o,
  output logic [W-1:0] data_o,
  output logic         ce, ue
);
  function automatic logic [5:0] dcol(input int i);
    case (i)
      0: return 6'h0B;  1: return 6'h1C;  2: return 6'h25;  3: return 6'h15;  4: return 6'h0D;  5: return 6'h16;
      6: return 6'h32;  7: return 6'h2A;  8: return 6'h23;  9: return 6'h38; 10: return 6'h13; 11: return 6'h29;
     12: return 6'h2C; 13: return 6'h34; 14: return 6'h1A; 15: return 6'h07; default: return 6'h0E;
    endcase
  endfunction
  function automatic logic [5:0] pcol(input int i);
    case (i)
      0: return 6'h37;  1: return 6'h1F;  2: return 6'h3D;  3: return 6'h2F;  4: return 6'h3B;  default: return 6'h26;
    endcase
  endfunction
  logic [5:0]   syn;
  logic [W-1:0] flip;
  always_comb begin
    chk_o = 6'h02;
    for (int i = 0; i < W; i++) if (data_i[i]) chk_o ^= dcol(i);
    for (int j = 0; j < 6; j++) if (ptr_i[j])  chk_o ^= pcol(j);
  end
  always_comb begin
    syn = chk_i ^ chk_o;
    for (int i = 0; i < W; i++) flip[i] = (syn == dcol(i));
    ce     = (|flip) | ((syn != 6'd0) & ((syn & (syn - 6'd1)) == 6'd0));
    ue     = (syn != 6'd0) & ~ce;
    data_o = data_i ^ flip;
  end
endmodule
