// -----------------------------------------------------------------------------
// Filelist : data_sync.f
// Usage    : invoke from data_sync/verilog/sim/
//              xrun -sv -f ../filelists/data_sync.f -timescale 1ns/1ps
//              xrun -sv -f ../filelists/data_sync.f -timescale 1ns/1ps +define+CX_SIMONLY
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

../rtl/data_sync.sv
../tb/tb_data_sync.sv
