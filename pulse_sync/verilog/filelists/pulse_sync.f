// -----------------------------------------------------------------------------
// Filelist : pulse_sync.f
// Usage    : invoke from pulse_sync/verilog/sim/
//              xrun -sv -f ../filelists/pulse_sync.f -timescale 1ns/1ps
//              xrun -sv -f ../filelists/pulse_sync.f -timescale 1ns/1ps +define+CX_SIMONLY
// All paths below are relative to the sim/ run directory.
// -----------------------------------------------------------------------------

+access+r

// edge_detect must come first — defines edge_mode_t typedef used by pulse_sync
../../../edge_detect/verilog/rtl/edge_detect.sv
../../../data_sync/verilog/rtl/data_sync.sv
../rtl/pulse_sync.sv
../tb/tb_pulse_sync.sv
