//------------------------------------------------------------------------------
// i2c_dma_ch : one DMA channel (9): request handshake, end handshake, and the bits EN, DONE,
//              DENY, END of its CSRs. SEL, PFC, END_EN and BLK are held by i2c_regs.
//------------------------------------------------------------------------------
module i2c_dma_ch
  import apb_i2c_pkg::*;
#(parameter int FIFO_DEPTH = 16, parameter int TFIFO_DEPTH = 16, parameter bit SF = 1'b0) (
  input  logic        clk, rst_n, swrst, srst_busy,        // clk: cg_dma
  // CSR
  input  logic        wr_ctrl, wr_stat,                    // write of DMAn_CTRL with PSTRB[0]; write of DMAn_STAT
  input  logic [31:0] wdata,                               // masked by PSTRB
  input  logic        cfg_pfc, cfg_end_en,
  input  logic [1:0]  sel,
  input  logic [5:0]  cfg_blk,
  input  logic        other_on,                            // the other channel is enabled or busy
  input  logic [1:0]  other_sel,
  input  logic        cmd_dma_clr,                         // the controller has aborted a transfer
  // FIFO state
  input  logic [5:0]  cmd_lvl, crx_lvl, ttx_lvl, trx_lvl, crx_mpos, trx_mpos,
  input  logic        tgt_hold,
  // DMAC
  output logic        req, end_ack,
  output logic [1:0]  req_type,
  output logic        par_n,
  input  logic        ack, end_req,
  input  logic [1:0]  ack_type,
  // status
  output logic        en, busy, idle, st_done, st_deny, st_end, done,
  input  logic [1:0]  sp_inj,
  output logic [1:0]  sp_err,
  output logic        csr_pe, stat_pe
);
  dma_state_t r_state, state_n;
  logic [1:0] r_req_type, req_type_n;
  logic [5:0] r_deny_avail, deny_avail_n;
  logic       r_end_ack, r_en, en_n, r_done, done_n, r_deny, deny_n, r_end, end_n;

  // ---- FIFO multiplexer (3) ----
  logic [5:0] depth, avail, lpos, blk;
  logic       pfc, blk_en;
  assign depth  = sel[1] ? 6'(TFIFO_DEPTH) : 6'(FIFO_DEPTH);
  always_comb case (sel)
    2'd0:    begin avail = 6'(FIFO_DEPTH) - cmd_lvl;  lpos = 6'd0; end
    2'd1:    begin avail = crx_lvl;                   lpos = crx_mpos; end
    2'd2:    begin avail = 6'(TFIFO_DEPTH) - ttx_lvl; lpos = 6'd0; end
    default: begin avail = trx_lvl;                   lpos = trx_mpos; end
  endcase
  assign pfc    = cfg_pfc & sel[0];
  assign blk    = (cfg_blk > depth) ? depth : cfg_blk;
  assign blk_en = (blk != 6'd0);

  // ---- type of the request (9.4) ----
  logic       want;
  logic [1:0] want_type;
  always_comb begin
    want = 1'b1; want_type = RQ_SINGLE;
    if (pfc & (lpos != 6'd0))
      want_type = (lpos == 6'd1) ? RQ_LSINGLE : (blk_en & (lpos == blk)) ? RQ_LBLOCK : (blk_en & (lpos > blk)) ? RQ_BLOCK : RQ_SINGLE;
    else if (blk_en & (avail >= blk))             want_type = RQ_BLOCK;
    else if ((avail != 6'd0) & ~(pfc & blk_en))   want_type = RQ_SINGLE;
    else if (pfc & blk_en & (sel == 2'd3) & (avail != 6'd0) & (tgt_hold | (avail == 6'(TFIFO_DEPTH - 1)))) want_type = RQ_SINGLE;
    else want = 1'b0;
  end

  // ---- handshakes ----
  logic blocked, issue, ack_seen, ack_done, deny, end_ev, clr;
  assign clr      = wr_ctrl & wdata[3];
  assign blocked  = (avail == r_deny_avail);
  assign issue    = (r_state == D_IDLE) & ~ack & r_en & want & ~blocked & ~srst_busy;
  assign ack_seen = (r_state == D_REQ) & ack;
  assign deny     = ack_seen & (ack_type == AK_DENY);
  assign ack_done = ack_seen & (ack_type != AK_DENY) & (r_req_type[0] | (ack_type == AK_LAST));
  assign end_ev   = end_req & ~r_end_ack;
  assign done     = ack_done | (end_ev & cfg_end_en & r_en);
  always_comb begin
    state_n = r_state;
    case (r_state)
      D_IDLE:  if (ack) state_n = D_ACK; else if (issue) state_n = D_REQ;
      D_REQ:   if (ack | clr) state_n = D_ACK;
      D_ACK:   if (~ack) state_n = D_IDLE;
      default: state_n = D_IDLE;
    endcase
    req_type_n   = issue ? want_type : r_req_type;
    deny_avail_n = ack_seen ? (deny ? avail : 6'd0)
                 : ((r_state == D_IDLE) & (~r_en | ~blocked)) ? 6'd0 : r_deny_avail;
  end

  // ---- CSR bits ----
  logic [1:0] sel_nxt;
  logic       cfg_we;
  assign cfg_we  = ~r_en & ~busy;
  assign sel_nxt = cfg_we ? wdata[5:4] : sel;
  always_comb begin
    en_n = r_en;
    if (swrst | done | (cmd_dma_clr & (sel == 2'd0)))           en_n = 1'b0;
    else if (wr_ctrl & ~wdata[0])                               en_n = 1'b0;
    else if (wr_ctrl & ~(other_on & (sel_nxt == other_sel)))    en_n = 1'b1;
    done_n = swrst ? 1'b0 : done   ? 1'b1 : (r_done & ~(wr_stat & wdata[8]));
    deny_n = swrst ? 1'b0 : deny   ? 1'b1 : (r_deny & ~(wr_stat & wdata[16]));
    end_n  = swrst ? 1'b0 : end_ev ? 1'b1 : (r_end  & ~(wr_stat & wdata[24]));
  end

  always_ff @(posedge clk or negedge rst_n)
    if (!rst_n) begin
      r_state <= D_IDLE; r_req_type <= RQ_SINGLE; r_deny_avail <= '0; r_end_ack <= 1'b0;
      r_en <= 1'b0; r_done <= 1'b0; r_deny <= 1'b0; r_end <= 1'b0;
    end else begin
      r_state <= state_n; r_req_type <= req_type_n; r_deny_avail <= deny_avail_n; r_end_ack <= end_req;
      r_en <= en_n; r_done <= done_n; r_deny <= deny_n; r_end <= end_n;
    end

  assign req      = r_state[0];
  assign req_type = r_req_type;
  assign end_ack  = r_end_ack;
  assign par_n    = ~^{state_n[0], req_type_n, end_req};
  assign en       = r_en;
  assign busy     = (r_state != D_IDLE);
  assign idle     = ~busy & ~end_req & ~r_end_ack;
  assign {st_done, st_deny, st_end} = {r_done, r_deny, r_end};

  if (SF) begin : g_sp
    logic [1:0] r_sp;
    logic       r_en_p, r_st_p;
    always_ff @(posedge clk or negedge rst_n)
      if (!rst_n) begin r_sp <= 2'b00; r_en_p <= 1'b1; r_st_p <= 1'b1; end
      else begin
        r_sp   <= {^{end_req, deny_avail_n}, ^{state_n, req_type_n}};
        r_en_p <= ~en_n;
        r_st_p <= ~^{done_n, deny_n, end_n};
      end
    assign sp_err  = {^{r_end_ack, r_deny_avail}, ^{r_state, r_req_type}} ^ r_sp ^ sp_inj;
    assign csr_pe  = ~^{r_en, r_en_p};
    assign stat_pe = ~^{r_done, r_deny, r_end, r_st_p};
  end else begin : g_nsp
    assign sp_err = 2'b00;
    assign csr_pe = 1'b0;
    assign stat_pe = 1'b0;
  end
endmodule
