// -----------------------------------------------------------------------------
// Filelist : clk_gate.f  (top-level with data_sync enable synchronizer)
// Usage    : invoke from clk_gate/verilog/sim/
//              xrun -sv -f ../filelists/clk_gate.f -timescale 1ns/1ps
//            Icarus:
//              iverilog -g2012 -o sim.vvp -f ../filelists/clk_gate.f && vvp sim.vvp
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

// Submodules first so their definitions are visible to the wrappers
../../../data_sync/verilog/rtl/data_sync.sv
../rtl/clk_gate_low.sv
../rtl/clk_gate_high.sv
../rtl/clk_gate_top.sv

// Testbench
../tb/tb_clk_gate.sv
