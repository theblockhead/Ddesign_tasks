// -----------------------------------------------------------------------------
// Filelist : reset_sync_seeded.f
// Usage    : invoke from reset_sync/verilog/sim/
//              xrun -sv -f ../filelists/reset_sync_seeded.f -timescale 1ns/1ps +define+CX_SIMONLY
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

../rtl/reset_sync.sv
../tb/tb_reset_sync_seeded.sv
