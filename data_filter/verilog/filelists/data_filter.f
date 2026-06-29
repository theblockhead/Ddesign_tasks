// -----------------------------------------------------------------------------
// Filelist : data_filter.f
// Usage    : invoke from data_filter/verilog/sim/
//              xrun -sv -f ../filelists/data_filter.f -timescale 1ns/1ps
//              xrun -sv -f ../filelists/data_filter.f -timescale 1ns/1ps +define+CX_SIMONLY
//            Icarus:
//              iverilog -g2012 -o sim.vvp -f ../filelists/data_filter.f && vvp sim.vvp
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

// data_sync is required when SYNC=1 DUTs are instantiated
../../../data_sync/verilog/rtl/data_sync.sv
../rtl/data_filter.sv
../tb/tb_data_filter.sv
