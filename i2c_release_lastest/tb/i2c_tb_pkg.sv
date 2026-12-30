//------------------------------------------------------------------------------
// i2c_tb_pkg : register map, bit positions, command flags and CRC-8 used by the
//              apb_i2c testbench. Section numbers refer to architecture_spec_en.
//------------------------------------------------------------------------------
`timescale 1ns/1ps
package i2c_tb_pkg;

  // Register offsets (5.1) -----------------------------------------------------
  localparam logic [11:0]
    A_CTRL       = 12'h000, A_STATUS     = 12'h004, A_INTR_STAT  = 12'h008,
    A_INTR_EN    = 12'h00C, A_INTR_TEST  = 12'h010, A_FIFO_CTRL  = 12'h014,
    A_FIFO_STAT  = 12'h018, A_CMD        = 12'h01C, A_CRXDATA    = 12'h020,
    A_TTXDATA    = 12'h024, A_TRXDATA    = 12'h028, A_TADDR      = 12'h02C,
    A_TCFG       = 12'h030, A_HSCFG      = 12'h034, A_CSTAT      = 12'h038,
    A_TSTAT      = 12'h03C, A_TIM_SCL    = 12'h040, A_TIM_STA    = 12'h044,
    A_TIM_STO    = 12'h048, A_TIM_DAT    = 12'h04C, A_HS_TIM_SCL = 12'h050,
    A_HS_TIM_STA = 12'h054, A_HS_TIM_STO = 12'h058, A_HS_TIM_DAT = 12'h05C,
    A_FILTER     = 12'h060, A_TIMEOUT    = 12'h064, A_BUSIDLE    = 12'h068,
    A_DEVID      = 12'h06C, A_BUSMON     = 12'h070, A_DMA_CTRL   = 12'h074,
    A_DMA_BLK    = 12'h078, A_DMA_STAT   = 12'h07C, A_TADDR2     = 12'h080,
    A_TMASK      = 12'h084, A_TADDR10    = 12'h088, A_TACK       = 12'h08C,
    A_SMB_CTRL   = 12'h090, A_SMB_ALERT  = 12'h094, A_SMB_TLOW   = 12'h098,
    A_RECOV      = 12'h09C, A_PEC_STAT   = 12'h0A0, A_ARP_CTRL   = 12'h0A4,
    A_ARP_STAT   = 12'h0A8, A_CXFER      = 12'h0AC, A_UDID0      = 12'h0B0,
    A_UDID1      = 12'h0B4, A_UDID2      = 12'h0B8, A_UDID3      = 12'h0BC,
    A_DMA1_CTRL  = 12'h0C0, A_DMA1_BLK   = 12'h0C4, A_DMA1_STAT  = 12'h0C8,
    A_WAKE_CTRL  = 12'h0CC, A_WAKE_STAT  = 12'h0D0, A_CLKGATE    = 12'h0D4,
    A_CLKMON     = 12'h0D8, A_TXFER      = 12'h0DC, A_UFMCFG     = 12'h0E0,
    A_SMB_APIN   = 12'h0E4, A_PARAM      = 12'h0F8, A_VERSION    = 12'h0FC,
    A_SF_CAP     = 12'h100, A_SF_KEY     = 12'h104, A_SF_CTRL    = 12'h108,
    A_SF_FSTAT   = 12'h10C, A_SF_FFI     = 12'h110, A_SF_FEN     = 12'h114,
    A_SF_SEN     = 12'h118, A_SF_IEN     = 12'h11C, A_SF_CECNT   = 12'h120,
    A_SF_WDG     = 12'h124, A_SF_PAD     = 12'h128, A_SF_CLK     = 12'h12C,
    A_SF_CLKLIM  = 12'h130, A_SF_INJ     = 12'h134, A_SF_TEST    = 12'h138,
    A_SF_STAT    = 12'h13C;

  localparam logic [31:0] IP_VERSION = 32'h0003_0500;   // 5.2.25

  // CTRL (5.2.1) ---------------------------------------------------------------
  localparam logic [31:0]
    CTRL_EN      = 32'h0000_0001, CTRL_CTRL_EN = 32'h0000_0002,
    CTRL_TGT_EN  = 32'h0000_0004, CTRL_HS_EN   = 32'h0000_0008,
    CTRL_SBYTE   = 32'h0000_0010, CTRL_CMD_FL  = 32'h0000_0100,
    CTRL_CRX_FL  = 32'h0000_0200, CTRL_TTX_FL  = 32'h0000_0400,
    CTRL_TRX_FL  = 32'h0000_0800, CTRL_ABORT   = 32'h0001_0000,
    CTRL_BUSCLR  = 32'h0002_0000, CTRL_SMBRST  = 32'h0004_0000,
    CTRL_SWRST   = 32'h8000_0000;

  // STATUS (5.2.2) -------------------------------------------------------------
  localparam logic [31:0]
    ST_BUS_BUSY   = 32'h0000_0001, ST_CTRL_ACT   = 32'h0000_0002,
    ST_CTRL_HOLD  = 32'h0000_0004, ST_TGT_ACT    = 32'h0000_0008,
    ST_TGT_RW     = 32'h0000_0010, ST_TGT_HOLD   = 32'h0000_0020,
    ST_HS_ACT     = 32'h0000_0040, ST_BUSCLR_ACT = 32'h0000_0080,
    ST_CMD_FULL   = 32'h0000_0100, ST_CMD_EMPTY  = 32'h0000_0200,
    ST_CRX_FULL   = 32'h0000_0400, ST_CRX_EMPTY  = 32'h0000_0800,
    ST_TTX_FULL   = 32'h0000_1000, ST_TTX_EMPTY  = 32'h0000_2000,
    ST_TRX_FULL   = 32'h0000_4000, ST_TRX_EMPTY  = 32'h0000_8000,
    ST_SMBRST_ACT = 32'h0002_0000, ST_CFG_BUSY   = 32'h0004_0000,
    ST_CMD_LOCKED = 32'h0008_0000, ST_CTRL_WAIT  = 32'h0010_0000;

  // INTR_STAT / INTR_EN / INTR_TEST (4.8, 5.2.3) --------------------------------
  localparam logic [31:0]
    I_CMD_THR   = 32'h1 << 0,  I_CRX_THR   = 32'h1 << 1,  I_CMPL      = 32'h1 << 2,
    I_NACK      = 32'h1 << 3,  I_ARB_LOST  = 32'h1 << 4,  I_CMD_ERR   = 32'h1 << 5,
    I_CMD_STALL = 32'h1 << 6,  I_BUSCLR    = 32'h1 << 7,  I_TRX_THR   = 32'h1 << 8,
    I_TTX_THR   = 32'h1 << 9,  I_TX_REQ    = 32'h1 << 10, I_TADDR     = 32'h1 << 11,
    I_TSTOP     = 32'h1 << 12, I_TTX_DONE  = 32'h1 << 13, I_GC_SWRST  = 32'h1 << 14,
    I_HS_DET    = 32'h1 << 15, I_TRX_OVF   = 32'h1 << 16, I_TTX_UNF   = 32'h1 << 17,
    I_SCL_TOUT  = 32'h1 << 18, I_BUS_ERR   = 32'h1 << 19, I_FIFO_ERR  = 32'h1 << 20,
    I_DMA_DONE  = 32'h1 << 21, I_TACK_REQ  = 32'h1 << 22, I_TARB_LOST = 32'h1 << 23,
    I_PEC_ERR   = 32'h1 << 24, I_CLK_LOST  = 32'h1 << 25, I_ARA_DONE  = 32'h1 << 26,
    I_ARP       = 32'h1 << 27, I_TEXT_TOUT = 32'h1 << 28, I_CEXT_TOUT = 32'h1 << 29,
    I_SDA_TOUT  = 32'h1 << 30, I_QUICK     = 32'h1 << 31;
  localparam logic [31:0] EVENT_MASK = 32'hFFFF_FCFC;   // 4.8.1
  localparam logic [31:0] GRP_CTRL   = 32'h0000_00FF;   // without DMA_DONE
  localparam logic [31:0] GRP_TGT    = 32'h8CC0_FF00;   // without DMA_DONE
  localparam logic [31:0] GRP_ERR    = 32'h731F_0000;

  // CSTAT (5.2.13) -------------------------------------------------------------
  localparam logic [31:0]
    C_NACK_ADDR  = 32'h0001, C_NACK_DATA = 32'h0002, C_ARB_LOST  = 32'h0004,
    C_USER_ABORT = 32'h0008, C_CMD_ERR   = 32'h0010, C_SCL_TOUT  = 32'h0020,
    C_BUS_ERR    = 32'h0040, C_PEC_ERR   = 32'h0080, C_BLK_ERR   = 32'h0100,
    C_TEXT_TOUT  = 32'h0200, C_CEXT_TOUT = 32'h0400, C_QUICK_ERR = 32'h0800,
    C_BC_FAIL    = 32'h1000, C_BUS_TOUT  = 32'h2000, C_ALL       = 32'h3FFF;

  // CMD flags (4.4.1, 4.15.1) ----------------------------------------------------
  localparam logic [31:0]
    K_START = 32'h0_0100, K_STOP  = 32'h0_0200, K_READ = 32'h0_0400,
    K_NACK  = 32'h0_0800, K_NAKOK = 32'h0_1000, K_PEC  = 32'h0_2000,
    K_CNT   = 32'h0_4000, K_BLK   = 32'h0_8000, K_QUICK = 32'h1_0000;
  localparam logic [31:0] K_RDLAST = K_READ | K_NACK | K_STOP;  // 0xE00

  // TCFG (5.2.11) ----------------------------------------------------------------
  localparam logic [31:0]
    TC_GC_EN = 32'h01, TC_NOSTRETCH = 32'h02, TC_TNACK    = 32'h04,
    TC_DEVID = 32'h08, TC_AACK      = 32'h10, TC_ACKCTL   = 32'h20,
    TC_QUICK = 32'h40, TC_TTX_ACLR  = 32'h80;

  // RECOV (5.2.33) ---------------------------------------------------------------
  localparam logic [31:0]
    RV_TOUT_STOP = 32'h01, RV_BC_EARLY = 32'h02, RV_BC_RST = 32'h04,
    RV_CMD_LOCK  = 32'h08, RV_SDA_TOUT = 32'h10, RV_BFT1   = 32'h20;

  // SMB_CTRL (5.2.30), SMB_APIN (5.2.58) -------------------------------------------
  localparam logic [31:0]
    SC_SMBUS    = 32'h01, SC_TEXT_EN  = 32'h02, SC_CEXT_EN  = 32'h04,
    SC_ARA_EN   = 32'h10, SC_ARA_PEC  = 32'h20, SC_ZONE_PEC = 32'h40,
    SC_ALERT_OE = 32'h80, SC_BLK_MAX  = 32'h00FF_0000;
  localparam logic [31:0] AP_ALERT = 32'h001, AP_LINE = 32'h002, AP_IE = 32'h100;

  // ARP_STAT (5.2.36) ----------------------------------------------------------------
  localparam logic [31:0]
    AS_AV   = 32'h0001, AS_AR   = 32'h0002, AS_PREP   = 32'h0100, AS_RST = 32'h0200,
    AS_UDID = 32'h0400, AS_ASGN = 32'h0800, AS_REJ    = 32'h1000, AS_EV  = 32'h1F00;

  // Safety (5.2.44-5.2.56) -------------------------------------------------------------
  localparam logic [31:0] SF_KEY_OPEN = 32'h5AFE_12C0;
  localparam logic [31:0]
    SFC_APB = 32'h01, SFC_DMA = 32'h02, SFC_BUS = 32'h04, SFC_PAD = 32'h08,
    SFC_WDG = 32'h10, SFC_CLK = 32'h20, SFC_CFG_LOCK = 32'h100;
  localparam int                                   // bit numbers of SF_FSTAT
    F_APB_PE = 0,  F_CFG_PE = 1,  F_CFGI_PE = 2,  F_FIFO_UE = 3,  F_CDC_ERR = 4,
    F_FSM_PE = 5,  F_BUS_DAT = 6, F_BUS_DRV = 7,  F_PAD_SCL = 8,  F_PAD_SDA = 9,
    F_WDG_TO = 10, F_CLK_LOST = 11, F_CLK_RATIO = 12, F_DMA_PE = 13, F_LS_P = 14,
    F_LS_I = 15,   F_LS_CMP = 16, F_RST_ERR = 17, F_LOCK_ERR = 18, F_FIFO_CE = 24,
    F_CE_THR = 25;

  // DMA request / acknowledge types (3.4) ------------------------------------------
  localparam logic [1:0] RQ_SINGLE = 2'b00, RQ_LSINGLE = 2'b01,
                         RQ_BLOCK  = 2'b10, RQ_LBLOCK  = 2'b11;
  localparam logic [1:0] AK_OKAY = 2'b00, AK_DENY = 2'b01, AK_LAST = 2'b10;

  // TRX entry tags (4.5.2), already shifted to TRXDATA[9:8] ------------------------
  localparam logic [31:0] TG_DATA = 32'h000, TG_START = 32'h100,
                          TG_END  = 32'h200, TG_RSTART = 32'h300,
                          TG_PEC  = 32'h400;

  // Bus monitor event codes --------------------------------------------------------
  // byte event = {EV_BYTE, 3'b0, nack, data[7:0]}
  localparam int EV_S = 'h1000, EV_SR = 'h1001, EV_P = 'h1002, EV_PART = 'h2000;

  // Bus modes: table 6.2, UFm 4.27.4 ---------------------------------------------------
  // FST is not a mode of the standard: F/S protocol at about 3.3 MHz, the default speed of the tests
  // that check functions and not timing, so that they need less simulation time and smaller dumps
  localparam int SM = 0, FM = 1, FMP = 2, HSM = 3, UFM = 4, FST = 5;

  // CRC-8 x^8+x^2+x+1, init 0, MSB first (4.16.1) --------------------------------------
  function automatic logic [7:0] crc8(input logic [7:0] crc, input logic [7:0] d);
    logic [7:0] c;
    c = crc ^ d;
    for (int i = 0; i < 8; i++) c = c[7] ? ({c[6:0], 1'b0} ^ 8'h07) : {c[6:0], 1'b0};
    return c;
  endfunction


  localparam int MAX_SVA_PRINT = 100;             // assertion messages per checker and simulation
endpackage
