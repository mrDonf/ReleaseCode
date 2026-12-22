// -----------------------------------------------------------------------------
// dma_test_pkg - virtual sequences and tests of dma_axi64
// -----------------------------------------------------------------------------
`ifndef DMA_TEST_PKG_SV
`define DMA_TEST_PKG_SV

`include "uvm_macros.svh"

package dma_test_pkg;
  import uvm_pkg::*;
  import vip_common_pkg::*;
  import apb_pkg::*;
  import axi5_pkg::*;
  import dma_env_pkg::*;

  `include "dma_vseq_lib.svh"
  `include "dma_tests.svh"
endpackage : dma_test_pkg

`endif
