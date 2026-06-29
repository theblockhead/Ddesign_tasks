// -----------------------------------------------------------------------------
// Module    : pulse_sync
// Author    : varshith
// Created   : 17-06-2026
// Description: Synchronizer for pulse signals. Assumes default value is 0 and
//              pulse is active-high with width == 1 clock (clk1 domain).
//              Active-low reset (rst_n).
//
// -----------------------------------------------------------------------------
module pulse_sync #(
    parameter DEPTH = 2
)(
    input  logic clk1,
    input  logic clk2,
    input  logic rst1_n,
    input  logic rst2_n,
    input  logic pulse_in,
    output logic pulse_out
);

logic level, level_sync;

always_ff @(posedge clk1 or negedge rst1_n) begin
    if (!rst1_n)       level <= 1'b0;
    else if (pulse_in) level <= ~level;
end

data_sync #(.WIDTH(1), .DEPTH(DEPTH), .RESET_POLARITY(1'b0)) u_sync (
    .clk(clk2),
    .rst(rst2_n),
    .data_in(level),
    .data_out(level_sync)
);

edge_detect #(.DETECT_MODE(BOTH)) u_edge (
    .clk(clk2),
    .rst_n(rst2_n),
    .sig_in(level_sync),
    .sig_out(pulse_out)
);

endmodule : pulse_sync
