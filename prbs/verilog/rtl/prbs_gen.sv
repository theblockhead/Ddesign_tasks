// -----------------------------------------------------------------------------
// Module    : prbs_gen
// Author    : varshith
// Created   : 02-07-2026
// Description: Configurable-polynomial PRBS (pseudo-random bit sequence)
//              generator, built as a Fibonacci LFSR.
//
//              The feedback polynomial is fully configurable via the POLY tap
//              mask: bit i of POLY selects state bit lfsr[i] into the feedback
//              XOR. The feedback bit is shifted into lfsr[0] and the register
//              shifts up, so lfsr[WIDTH-1] is the serial PRBS output.
//
//                fb   = ^(lfsr & POLY)          (INV=0, XOR  feedback)
//                fb   = ~^(lfsr & POLY)         (INV=1, XNOR feedback)
//                lfsr = {lfsr[WIDTH-2:0], fb}   (when advancing)
//
//              With a primitive POLY the sequence is maximal length (period
//              2^WIDTH - 1). The degenerate lock state is all-zero for XOR
//              feedback and all-one for XNOR feedback; SEED must avoid it.
//
//              Examples (POLY = state-bit tap mask):
//                PRBS7  : WIDTH=7,  x^7 +x^6 +1  -> POLY = 7'h60
//                PRBS15 : WIDTH=15, x^15+x^14+1  -> POLY = 15'h6000
//
//              en advances the sequence; when low the state holds. Fully
//              synthesizable.
// -----------------------------------------------------------------------------

module prbs_gen #(
 parameter int               WIDTH          = 7,
 parameter logic [WIDTH-1:0] POLY           = 7'h60,          // feedback tap mask
 parameter logic [WIDTH-1:0] SEED           = {WIDTH{1'b1}},  // reset / initial state
 parameter logic             INV            = 1'b0,           // 0: XOR fb, 1: XNOR fb
 parameter logic             RESET_POLARITY = 1'b1            // 1: active-high rst, 0: active-low
)(
 input  logic             clk,
 input  logic             rst,
 input  logic             en,
 output logic [WIDTH-1:0] prbs,       // full parallel LFSR state
 output logic             serial_out  // serial PRBS bit (MSB of the state)
);

 // SIM ONLY: guard against illegal configuration
 initial begin
  if (WIDTH < 2)
   $fatal(1, "prbs_gen: WIDTH must be >= 2, got %0d", WIDTH);
  if (POLY == '0)
   $fatal(1, "prbs_gen: POLY must have at least one tap (non-zero)");
  if (!INV && SEED == '0)
   $fatal(1, "prbs_gen: SEED must be non-zero for XOR feedback (all-zero locks up)");
  if ( INV && SEED == '1)
   $fatal(1, "prbs_gen: SEED must not be all-ones for XNOR feedback (locks up)");
 end

 logic [WIDTH-1:0] lfsr;
 logic             fb;

 // feedback: XOR (or XNOR) reduction of the tapped state bits
 always_comb begin
  fb = ^(lfsr & POLY);
  if (INV) fb = ~fb;
 end

 generate
  if (RESET_POLARITY) begin : gen_ah
   always_ff @(posedge clk or posedge rst) begin
    if (rst)     lfsr <= SEED;
    else if (en) lfsr <= {lfsr[WIDTH-2:0], fb};
   end
  end else begin : gen_al
   always_ff @(posedge clk or negedge rst) begin
    if (!rst)    lfsr <= SEED;
    else if (en) lfsr <= {lfsr[WIDTH-2:0], fb};
   end
  end
 endgenerate

 assign prbs       = lfsr;
 assign serial_out = lfsr[WIDTH-1];

endmodule : prbs_gen
