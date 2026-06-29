`default_nettype none
// -----------------------------------------------------------------------------
// Testbench : tb_edge_detect_falling
// Author    : varshith
// Created   : 04-06-2026
// Description: Tests edge_detect in FALLING mode. Corner cases:
//              reset behaviour, single 1->0 pulse, back-to-back falling edges, steady states, and rising edges (must NOT pulse).
//              Stimulus is driven #1 after posedge clk to model an upstream synchronous source (clk-to-Q delay).
// -----------------------------------------------------------------------------
module tb_edge_detect_falling;



 logic clk;
 logic rst_n;
 logic sig_in;
 logic sig_out;

 int errors = 0;
 int checks = 0;

 edge_detect #(.DETECT_MODE(FALLING)) dut (
  .clk    (clk),
  .rst_n  (rst_n),
  .sig_in (sig_in),
  .sig_out(sig_out)
 );

 initial clk = 1'b0;
 always #5 clk = ~clk;

 initial begin
  $dumpfile("tb_edge_detect_falling.vcd");
  $dumpvars(0, tb_edge_detect_falling);
  `ifdef XCELIUM
   $shm_open("tb_edge_detect_falling.shm");
   $shm_probe("AS");
  `endif
 end

 task automatic check(input logic exp, input string tag);
  checks++;
  if (sig_out !== exp) begin
   $display("[%0t] FAIL (%s): sig_out=%0b exp=%0b sig_in=%0b",
     $time, tag, sig_out, exp, sig_in);
   errors++;
  end
 endtask

 initial begin
  rst_n  = 1'b0;
  sig_in = 1'b1;     // start high so first falling is visible
  repeat (2) @(posedge clk);
  #1 check(1'b0, "reset_low_out"); // sig_d1=0 under reset, sig_in=1 -> ~1 & 0 = 0
  rst_n = 1'b1;

  // let sig_d1 latch to 1
  @(posedge clk); #1 check(1'b0, "after_latch_high");

  // falling edge
  @(posedge clk); #1 sig_in = 1'b0;
  #1 check(1'b1, "falling_edge_post_clk");
  @(posedge clk); #1 check(1'b0, "after_falling_clocked");

  // steady low
  @(posedge clk); #1 check(1'b0, "steady_low");

  // rising edge: must NOT pulse
  @(posedge clk); #1 sig_in = 1'b1;
  #1 check(1'b0, "rising_edge_in_falling_mode");
  @(posedge clk); #1 check(1'b0, "after_rising_clocked");

  // back-to-back falling edges
  @(posedge clk); #1 sig_in = 1'b0; #1 check(1'b1, "btb_f1");
  @(posedge clk); #1 sig_in = 1'b1; #1 check(1'b0, "btb_high");
  @(posedge clk); #1 sig_in = 1'b0; #1 check(1'b1, "btb_f2");
  @(posedge clk); #1 sig_in = 1'b1;

  // reset during a pending fall
  @(posedge clk); #1 sig_in = 1'b0; rst_n = 1'b0;
  @(posedge clk); #1 check(1'b0, "rst_active_sig_low"); // sig_d1=0, sig_in=0 -> 0
  @(posedge clk); #1 rst_n = 1'b1; sig_in = 1'b0;
  @(posedge clk); #1 check(1'b0, "post_rst_sig_held_low");

  // long steady low then rise and fall
  repeat (3) @(posedge clk);
  @(posedge clk); #1 sig_in = 1'b1;
  @(posedge clk);                          // sig_d1 becomes 1
  @(posedge clk); #1 sig_in = 1'b0;
  #1 check(1'b1, "fall_after_long_low");

  // === extra: input UNALIGNED with clk (mid-cycle fall) ===
  // get sig_d1 to 1 first
  @(posedge clk); #1 sig_in = 1'b1;
  @(posedge clk);                          // sig_d1 = 1
  #3 sig_in = 1'b0;                        // fall 3 units after posedge
  #1 check(1'b1, "unaligned_fall_comb");   // comb sig_out high mid-cycle
  @(posedge clk); #1 check(1'b0, "unaligned_fall_after_clk");

  // === extra: GLITCH (downward) entirely within one cycle, sig_d1 stays 1 ===
  @(posedge clk); #1 sig_in = 1'b1;
  @(posedge clk);                          // sig_d1 = 1
  #1 check(1'b0, "pre_glitch_high");
  #2 sig_in = 1'b0;                        // downward glitch starts
  #1 check(1'b1, "glitch_low_transient");  // sig_in=0, sig_d1=1 -> comb high
  #2 sig_in = 1'b1;                        // glitch ends
  #1 check(1'b0, "glitch_ended_high");
  @(posedge clk); #1 check(1'b0, "glitch_not_captured");
  @(posedge clk); #1 check(1'b0, "glitch_no_pulse_next");

  // === extra: glitch CROSSES posedge -> becomes a real fall later ===
  @(posedge clk); #1 sig_in = 1'b1;
  @(posedge clk);                          // sig_d1=1
  #7 sig_in = 1'b0;                        // drop late in cycle
  @(posedge clk);                          // sig_d1 latches 0 here
  #1 check(1'b0, "post_cross_steady_low"); // sig_in=0, sig_d1=0 -> no pulse
  @(posedge clk); #1 sig_in = 1'b1;

  // === extra: pulse never stretches beyond 1 clk in FALLING ===
  @(posedge clk);                          // sig_d1 follows sig_in (=1)
  @(posedge clk); #1 sig_in = 1'b0;        // fall at posedge
  #1 check(1'b1, "falling_pulse_window");
  @(posedge clk); #1 check(1'b0, "falling_pulse_capped_1clk");
  @(posedge clk); #1 check(1'b0, "falling_steady_low_no_pulse");

  repeat (2) @(posedge clk);
  if (errors == 0)
   $display("[%0t] tb_edge_detect_falling: PASS (%0d checks)", $time, checks);
  else
   $display("[%0t] tb_edge_detect_falling: FAIL (%0d/%0d errors)",
     $time, errors, checks);
  $finish;
 end

endmodule : tb_edge_detect_falling
`default_nettype wire
