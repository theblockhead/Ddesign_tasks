
// -----------------------------------------------------------------------------
// Module    : edge_detect
// Author    : varshith
// Created   : 04-06-2026
// Description: Detects rising, falling, or both edges of a signal in a single
//              clock domain.
//
//              Integrator notes:
//                - sig_out is COMBINATIONAL (sig_in & ~sig_d1 style), prone to  
//                  glitches at the clock edge where sig_in and sig_d1 transition together.
//                - Safe to use when sig_out drives synchronous logic in the
//                  same clock domain 
//                - Do NOT connect sig_out directly to:
//                    1. Asynchronous resets of other flops
//                    2. Clock gating cell enables
//                    3. Inputs crossing into another clock domain (needs CDC)
//                    4. Edge-sensitive interrupt inputs
//                  In these cases, register sig_out externally before use.
//                - sig_in is assumed synchronous to clk. If it is asynchronous,
//                  add a 2-flop synchroniser before this module.
// -----------------------------------------------------------------------------
/*

edge_detect #(
 .DETECT_MODE (RISING)
) dut (
 .clk     (),
 .rst_n   (),
 .sig_in  (),
 .sig_out ()
);
*/

typedef enum logic [1:0] {
 RISING  = 2'd0,
 FALLING = 2'd1,
 BOTH    = 2'd2
} edge_mode_t;

module edge_detect
#(
 parameter edge_mode_t DETECT_MODE = RISING
) (
 input  logic clk,
 input  logic rst_n,
 input  logic sig_in,
 output logic sig_out
);

// declarations
logic sig_d1;

//RTL
always_ff @(posedge clk or negedge rst_n) begin
 if (!rst_n)
  sig_d1 <= 1'b0;
 else
  sig_d1 <= sig_in;
end

generate
 if (DETECT_MODE == RISING) begin : gen_rising
  assign sig_out =  sig_in & ~sig_d1;
 end
 else if (DETECT_MODE == FALLING) begin : gen_falling
  assign sig_out = ~sig_in &  sig_d1;
 end
 else if (DETECT_MODE == BOTH) begin : gen_both
  assign sig_out =  sig_in ^  sig_d1;
 end
 else begin : gen_invalid
  `ifndef SYNTHESIS
   initial $fatal(1, "moduel - EDGE_DETECT, invalid DETECT_MODE=%0d", DETECT_MODE);
  `endif
  assign sig_out = 1'b0;
 end
endgenerate

endmodule : edge_detect
