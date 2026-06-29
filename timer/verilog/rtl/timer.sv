// -----------------------------------------------------------------------------
// Module    : down_counter_timer
// Author    : varshith
// Created   : 04-06-2026
// Description: Parameterised down counter timer with level-based start/done
//              handshake. load_val is consumed directly from the input port
//              - the integrator must hold load_val stable around the load
//              pulse so it can be sampled into count.
//
//              integrator notes:
//                - load_val: level - the down-count preload value. Sampled
//                  into count only on a posedge where load is asserted, so
//                  hold it stable around the load pulse.
//                - load: level - forces count <= load_val (and clears done)
//                  on the next posedge, regardless of start. Use to reload
//                  mid-run or to clear a pending done.
//                - start: level, active high - gates both the countdown and
//                  done. While start is high (and load low) the counter
//                  decrements each cycle; while start is low the counter
//                  freezes (holds count) and done is cleared.
//                - done: level - asserts on the cycle count reaches zero by
//                  decrementing through 1->0. Clears when start is deasserted
//                  or load is asserted.
//                - Deasserting start mid-count pauses (count freezes);
//                  re-asserting start resumes the remaining interval from the
//                  frozen count. To restart a full interval, pulse load (or
//                  load a new load_val) while paused before resuming.
//
//              Latency: load_val = N (N >= 1) produces an N-cycle delay from
//              the first posedge with start high to the posedge done asserts.
//             * load_val = 0 collapses to a 1-cycle delay (same as load_val = 1)
//              - done asserts the cycle after start is sampled high. The
//                integrator does not need to special-case zero.
//
// -----------------------------------------------------------------------------
/*

down_counter_timer #(
 .WIDTH (8)
) dut (
 .clk      (),
 .rst_n    (),
 .load     (),
 .load_val (),
 .start    (),
 .done     ()
);
*/

module down_counter_timer #(
 parameter int WIDTH = 8
) (
 input  logic             clk,
 input  logic             rst_n,
 input  logic             load,
 input  logic [WIDTH-1:0] load_val,
 input  logic             start,
 output logic             done
);

 logic [WIDTH-1:0] count;

 always_ff @(posedge clk or negedge rst_n) begin
  if (!rst_n)
   count <= {{(WIDTH){1'b0}}};
  else if (load)
   count <= load_val;
  else if (start && |count)            // |count : reduction OR == (count != 0)
   count <= count - {{(WIDTH-1){1'b0}}, 1'b1};
 end

 always_ff @(posedge clk or negedge rst_n) begin
  if (!rst_n)
   done <= 1'b0;
  else if (load || !start)
   done <= 1'b0;
  else if (~|(count >> 1))             // ~|(count>>1) : (count==0 || count==1), width-safe
   done <= 1'b1;
 end

 // guard
`ifndef SYNTHESIS
 initial begin
  assert (WIDTH > 0)
  else $fatal(1, "DOWN_COUNTER_TIMER WIDTH must be > 0, got %0d", WIDTH);
 end
`endif

endmodule : down_counter_timer

