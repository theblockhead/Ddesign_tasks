// -----------------------------------------------------------------------------
// Filelist : bin2gray.f
// Usage    : invoke from bin2gray/verilog/sim/
//              xrun -sv -f ../filelists/bin2gray.f -timescale 1ns/1ps
//            Icarus:
//              iverilog -g2012 -o sim.vvp -f ../filelists/bin2gray.f && vvp sim.vvp
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

../rtl/bin2gray.sv
../tb/tb_bin2gray.sv
