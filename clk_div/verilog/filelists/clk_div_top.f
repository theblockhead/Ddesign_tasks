// -----------------------------------------------------------------------------
// Filelist : clk_div_top.f  (top-level with data_sync en-synchronizer)
// Usage    : invoke from clk_div/verilog/sim/
//              xrun -sv -f ../filelists/clk_div_top.f -timescale 1ns/1ps
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

// Submodules before top so their definitions are visible to clk_div_top
../../../data_sync/verilog/rtl/data_sync.sv
../../clk_div_ah.sv
../../clk_div_al.sv
../../clk_div_top.sv

// Testbench
../../tb_clk_div_top.sv
