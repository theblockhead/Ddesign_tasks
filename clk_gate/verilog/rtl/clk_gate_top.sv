// -----------------------------------------------------------------------------
// Module    : clk_gate_top
// Author    : varshith
// Created   : 02-07-2026
// Description: Top wrapper that instantiates clk_gate_low (output gated LOW when
//              disabled) or clk_gate_high (output gated HIGH when disabled)
//              based on the GATE_HIGH parameter.
// -----------------------------------------------------------------------------

module clk_gate_top #(
 parameter int   EN_SYNC_DEPTH = 2,
 parameter logic GATE_HIGH     = 1'b0  // 0 -> gate low when disabled, 1 -> gate high
)(
 input  logic clk_in,
 input  logic en,      // asynchronous enable
 input  logic rst_n,   // active-low asynchronous reset
 output logic ack,     // high once the clock has been successfully enabled
 output logic clk_out
);

 generate
  if (GATE_HIGH) begin : gen_high
   clk_gate_high #(.EN_SYNC_DEPTH(EN_SYNC_DEPTH)) u_high (
    .clk_in (clk_in),
    .en     (en),
    .rst_n  (rst_n),
    .ack    (ack),
    .clk_out(clk_out)
   );
  end else begin : gen_low
   clk_gate_low #(.EN_SYNC_DEPTH(EN_SYNC_DEPTH)) u_low (
    .clk_in (clk_in),
    .en     (en),
    .rst_n  (rst_n),
    .ack    (ack),
    .clk_out(clk_out)
   );
  end
 endgenerate

endmodule : clk_gate_top
