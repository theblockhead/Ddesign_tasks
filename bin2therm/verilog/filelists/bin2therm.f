// -----------------------------------------------------------------------------
// Filelist : bin2therm.f
// Usage    : invoke from bin2therm/verilog/sim/
//              xrun -sv -f ../filelists/bin2therm.f -timescale 1ns/1ps
//            Icarus:
//              iverilog -g2012 -o sim.vvp -f ../filelists/bin2therm.f && vvp sim.vvp
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

../rtl/bin2therm.sv
../tb/tb_bin2therm.sv
