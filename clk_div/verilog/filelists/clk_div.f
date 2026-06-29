// -----------------------------------------------------------------------------
// Filelist : clk_div.f  (standalone clk_div module)
// Usage    : invoke from clk_div/verilog/sim/
//              xrun -sv -f ../filelists/clk_div.f -timescale 1ns/1ps
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

// RTL — clk_div.sv defines dc_t enum at $unit scope; must precede tb
../../clk_div.sv

// Testbench
../../tb_clk_div.sv
