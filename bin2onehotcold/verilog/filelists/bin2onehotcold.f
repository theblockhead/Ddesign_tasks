// -----------------------------------------------------------------------------
// Filelist : bin2onehotcold.f
// Usage    : invoke from bin2onehotcold/verilog/sim/
//              xrun -sv -f ../filelists/bin2onehotcold.f -timescale 1ns/1ps
//            Icarus:
//              iverilog -g2012 -o sim.vvp -f ../filelists/bin2onehotcold.f && vvp sim.vvp
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

../rtl/bin2onehotcold.sv
../tb/tb_bin2onehotcold.sv
