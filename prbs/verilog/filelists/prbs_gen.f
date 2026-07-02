// -----------------------------------------------------------------------------
// Filelist : prbs_gen.f
// Usage    : invoke from prbs/verilog/sim/
//              xrun -sv -f ../filelists/prbs_gen.f -timescale 1ns/1ps
//            Icarus:
//              iverilog -g2012 -o sim.vvp -f ../filelists/prbs_gen.f && vvp sim.vvp
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

../rtl/prbs_gen.sv
../tb/tb_prbs_gen.sv
