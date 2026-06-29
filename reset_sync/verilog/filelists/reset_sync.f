// -----------------------------------------------------------------------------
// Filelist : reset_sync.f
// Usage    : invoke from reset_sync/verilog/sim/
//              xrun -sv -f ../filelists/reset_sync.f -timescale 1ns/1ps
//              xrun -sv -f ../filelists/reset_sync.f -timescale 1ns/1ps +define+CX_SIMONLY
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

// RTL — reset_sync.sv defines polarity_t at $unit scope; must precede tb
../rtl/reset_sync.sv

// Testbench
../tb/tb_reset_sync.sv
