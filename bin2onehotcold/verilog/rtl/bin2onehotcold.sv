// -----------------------------------------------------------------------------
// Module    : bin2onehotcold
// Author    : varshith
// Created   : 02-07-2026
// Description: Parameterized binary-to-one-hot / one-cold decoder. Combinational.
// -----------------------------------------------------------------------------

module bin2onehotcold #(
 parameter int IN_WIDTH  = 3,
 parameter int OUT_WIDTH = 8,
 parameter bit MODE      = 1'b1   // 1 = one-hot, 0 = one-cold
)(
 input  logic                 en,
 input  logic [IN_WIDTH-1:0]  bin,
 output logic [OUT_WIDTH-1:0] dout
);

 logic [OUT_WIDTH-1:0] onehot;

 always_comb begin
  onehot = {OUT_WIDTH{1'b0}};
  if (en)
   for (int i = 0; i < OUT_WIDTH; i++)
    onehot[i] = (i == int'(bin));
 end

 assign dout = MODE ? onehot : ~onehot;

endmodule : bin2onehotcold
