// -----------------------------------------------------------------------------
// Module    : bin2therm
// Author    : varshith
// Created   : 18-06-2026
// Description: Parameterized binary-to-thermometer decoder. Combinational.
//              When en=1, every output bit at or below the position given by
//              the binary input is asserted; when en=0 the output is all-zero.
// -----------------------------------------------------------------------------

module bin2therm #(
 parameter int IN_WIDTH  = 3,
 parameter int OUT_WIDTH = 8
)(
 input  logic                 en,
 input  logic [IN_WIDTH-1:0]  bin,
 output logic [OUT_WIDTH-1:0] therm
);

 always_comb begin
  if (en)
   for (int i = 0; i < OUT_WIDTH; i++)
    therm[i] = (i <= int'(bin));
  else
   therm = {OUT_WIDTH{1'b0}};
 end

endmodule : bin2therm
