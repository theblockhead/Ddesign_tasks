// -----------------------------------------------------------------------------
// Filelist : data_delay.f
// Usage    : invoke from data_delay/verilog/sim/
//              xrun -sv -f ../filelists/data_delay.f -timescale 1ns/1ps
//              xrun -sv -f ../filelists/data_delay.f -timescale 1ns/1ps +define+CX_SIMONLY
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

// data_sync is required when SYNC=1 DUTs are instantiated
../../../data_sync/verilog/rtl/data_sync.sv
../rtl/data_delay.sv
../tb/tb_data_delay.sv
