# Usage, in sim/:
#   vsim -c -do run.do                                          all tests
#   vsim -c -do "set TEST 5; do run.do"                         one test
#   vsim -c -do "set GEN {-gSMBUS_EN=0 -gARP_EN=0}; do run.do"  other parameters
#   vsim -c -do "set ARGS {+SEED=3 +VERBOSE}; do run.do"        other plusargs
#   vsim -c -do "set COV 1; do run.do"                          coverage, saved in tb_top.ucdb
#   vsim -c -do "set TEST 5; set VCD 1; do run.do"              waveform tb_top.vcd
#   vsim -c -do "set DEF +define+CG_CHECK; set GEN -gCG_MODE=0; do run.do"   clock gating assertions of the RTL
onbreak {resume}
if {![info exists LIB]}  {set LIB work}
if {![info exists GEN]}  {set GEN ""}
if {![info exists ARGS]} {set ARGS ""}
if {![info exists DEF]}  {set DEF ""}
if {[info exists TEST]}  {append ARGS " +TEST=$TEST"}
if {![file exists $LIB]} {vlib $LIB}
set acc ""
if {[info exists VCD]}   {append ARGS " +VCD"; set acc "-voptargs=+acc"}
set covc ""; set covs ""
if {[info exists COV]} {set covc "+cover=bcesf"; set covs "-coverage"}
eval vlog -quiet -sv -suppress 2583,13314 -timescale 1ns/1ps -work $LIB $DEF $covc -f ../rtl/rtl.f
eval vlog -quiet -sv -suppress 2583,13314 -timescale 1ns/1ps -work $LIB $DEF +define+USE_RTL +incdir+../tb \
  ../tb/i2c_tb_pkg.sv ../tb/apb_master_bfm.sv ../tb/i2c_target_bfm.sv ../tb/i2c_controller_bfm.sv \
  ../tb/i2c_bus_monitor.sv ../tb/apb_i2c_checker.sv ../tb/i2c_tb_cov.sv ../tb/tb_top.sv
eval vsim -c -quiet $acc $covs $GEN $ARGS -lib $LIB tb_top
run -all
if {[info exists COV]} {coverage save tb_top.ucdb}
quit -f
