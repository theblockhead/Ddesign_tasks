// -----------------------------------------------------------------------------
// Module    : clk_gate_low
// Author    : varshith
// Created   : 02-07-2026
// Description: Glitch-free "gate-low" clock gate. Propagates clk_in when
//              enabled and forces clk_out LOW when disabled.
//
//              The enable is treated as asynchronous to clk_in and is first
//              passed through a data_sync synchronizer. The synchronized enable
//              is then sampled by a negative-level-sensitive latch (transparent
//              while clk_in is LOW, holds while clk_in is HIGH). Because the
//              gating term can only change during the low phase, the output AND
//              gate cannot produce a runt pulse on the active (high) phase:
//
//                clk_out = clk_in & en_latch
//
//              ack asserts once the enable has propagated and the clock is
//              actually being passed (en_latch = 1). Fully synthesizable
//              (standard integrated-clock-gating latch + AND structure).
// -----------------------------------------------------------------------------

module clk_gate_low #(
 parameter int EN_SYNC_DEPTH = 2   // synchronizer depth for the async enable
)(
 input  logic clk_in,
 input  logic en,      // asynchronous enable
 input  logic rst_n,   // active-low asynchronous reset
 output logic ack,     // high once the clock has been successfully enabled
 output logic clk_out
);

 logic en_sync;
 logic en_latch;

 // ----------------------------------------------------------------------
 // Synchronize the asynchronous enable into the clk_in domain.
 // ----------------------------------------------------------------------
 generate
  if (EN_SYNC_DEPTH == 0) begin : gen_no_sync
   assign en_sync = en;
  end else begin : gen_sync
   data_sync #(.WIDTH(1), .DEPTH(EN_SYNC_DEPTH), .RESET_POLARITY(1'b0)) u_en_sync (
    .clk(clk_in), .rst(rst_n), .data_in(en), .data_out(en_sync));
  end
 endgenerate

 // ----------------------------------------------------------------------
 // Negative-level-sensitive enable latch: transparent while clk_in is low.
 // Reset clears the latch so the clock starts gated (off).
 // ----------------------------------------------------------------------
 always_latch begin
  if (!rst_n)       en_latch = 1'b0;
  else if (!clk_in) en_latch = en_sync;
 end

 assign clk_out = clk_in & en_latch;
 assign ack     = en_latch;

endmodule : clk_gate_low
