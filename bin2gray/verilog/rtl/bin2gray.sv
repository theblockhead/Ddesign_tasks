// -----------------------------------------------------------------------------
// Module    : bin2gray
// Author    : varshith
// Created   : 24-06-2026
// Description: Parameterized binary-to-Gray-code converter. Combinational.
//              Gray code differs from the previous value in exactly one bit as
//              the binary input increments. Conversion is gray = bin ^ (bin>>1):
//              the MSB passes through unchanged, each lower bit is the XOR of
//              the two adjacent binary bits above it.
// -----------------------------------------------------------------------------

module bin2gray #(
 parameter int WIDTH = 4
)(
 input  logic [WIDTH-1:0] bin,
 output logic [WIDTH-1:0] gray
);

 always_comb
  gray = bin ^ (bin >> 1);

endmodule : bin2gray
