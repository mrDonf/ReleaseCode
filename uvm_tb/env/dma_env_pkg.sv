// -----------------------------------------------------------------------------
// dma_env_pkg - verification environment of dma_axi64 built on the user's APB and AXI5 VIPs (VIPs used unmodified)
// -----------------------------------------------------------------------------
`ifndef DMA_ENV_PKG_SV
`define DMA_ENV_PKG_SV

`include "uvm_macros.svh"

package dma_env_pkg;
  import uvm_pkg::*;
  import vip_common_pkg::*;
  import apb_pkg::*;
  import axi5_pkg::*;

  `include "dma_defs.svh"
  `include "dma_reg_model.svh"
  `include "dma_scoreboard.svh"
  `include "dma_periph_model.svh"
  `include "dma_coverage.svh"
  `include "dma_env.svh"
endpackage : dma_env_pkg

`endif
