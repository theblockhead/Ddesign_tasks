`default_nettype none
// -----------------------------------------------------------------------------
// Testbench : tb_edge_detect_both
// Author    : varshith
// Created   : 04-06-2026
// Description: Tests edge_detect in BOTH mode. Corner cases:
//              reset behaviour, rising edge, falling edge, back-to-back toggles, steady states (no pulse), and reset-during-edge.
//              Stimulus is driven #1 after posedge clk to model an upstream synchronous source (clk-to-Q delay).
// -----------------------------------------------------------------------------
module tb_edge_detect_both;


 logic clk;
 logic rst_n;
 logic sig_in;
 logic sig_out;

 int errors = 0;
 int checks = 0;

 edge_detect #(.DETECT_MODE(BOTH)) dut (
  .clk    (clk),
  .rst_n  (rst_n),
  .sig_in (sig_in),
  .sig_out(sig_out)
 );

 initial clk = 1'b0;
 always #5 clk = ~clk;

 initial begin
  $dumpfile("tb_edge_detect_both.vcd");
  $dumpvars(0, tb_edge_detect_both);
  `ifdef XCELIUM
   $shm_open("tb_edge_detect_both.shm");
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
  sig_in = 1'b0;
  repeat (2) @(posedge clk);
  #1 check(1'b0, "reset_low_out");
  rst_n = 1'b1;

  // steady low - no edge
  @(posedge clk); #1 check(1'b0, "steady_low");

  // rising edge -> pulse
  @(posedge clk); #1 sig_in = 1'b1;
  #1 check(1'b1, "rising_edge");
  @(posedge clk); #1 check(1'b0, "after_rising_clocked");

  // steady high - no edge
  @(posedge clk); #1 check(1'b0, "steady_high");

  // falling edge -> pulse
  @(posedge clk); #1 sig_in = 1'b0;
  #1 check(1'b1, "falling_edge");
  @(posedge clk); #1 check(1'b0, "after_falling_clocked");

  // back-to-back toggles every cycle - sig_out high every cycle window
  @(posedge clk); #1 sig_in = 1'b1; #1 check(1'b1, "toggle_r");
  @(posedge clk); #1 sig_in = 1'b0; #1 check(1'b1, "toggle_f");
  @(posedge clk); #1 sig_in = 1'b1; #1 check(1'b1, "toggle_r2");
  @(posedge clk); #1 sig_in = 1'b0; #1 check(1'b1, "toggle_f2");

  // hold steady high for several cycles
  @(posedge clk); #1 sig_in = 1'b1;
  repeat (3) @(posedge clk);
  #1 check(1'b0, "hold_high_no_edge");

  // async reset during high - sig_d1 forced to 0, sig_in stays 1 -> XOR=1
  @(posedge clk); #1 rst_n = 1'b0;
  @(posedge clk); #1 check(1'b1, "rst_with_sig_high");
  @(posedge clk); #1 rst_n = 1'b1;
  @(posedge clk); #1 check(1'b0, "post_rst_steady_high");

  // glitch-window awareness: drop sig_in right at clk
  @(posedge clk); #1 sig_in = 1'b0;
  #1 check(1'b1, "falling_edge_post_rst");
  @(posedge clk);

  // === extra: input UNALIGNED with clk (mid-cycle rise) ===
  @(posedge clk); #1 sig_in = 1'b0; @(posedge clk);
  #3 sig_in = 1'b1;
  #1 check(1'b1, "unaligned_rise_comb");
  @(posedge clk); #1 check(1'b0, "unaligned_rise_after_clk");

  // === extra: UNALIGNED fall ===
  #3 sig_in = 1'b0;
  #1 check(1'b1, "unaligned_fall_comb");
  @(posedge clk); #1 check(1'b0, "unaligned_fall_after_clk");

  // === extra: GLITCH entirely within one cycle (not captured by sig_d1) ===
  @(posedge clk); #1 sig_in = 1'b0;
  #1 check(1'b0, "pre_glitch_low");
  #2 sig_in = 1'b1; #1 check(1'b1, "glitch_high_transient_both");
  #2 sig_in = 1'b0; #1 check(1'b0, "glitch_ended_low_both");
  @(posedge clk); #1 check(1'b0, "glitch_not_captured_both");

  // === extra: BACK-TO-BACK toggle every cycle -> sig_out STAYS HIGH for many clks ===
  // (BOTH mode is the only one that can produce a >1 clk-wide sig_out window)
  @(posedge clk); #1 sig_in = 1'b1; #1 check(1'b1, "stretched_t1");
  @(posedge clk); #1 sig_in = 1'b0; #1 check(1'b1, "stretched_t2");
  @(posedge clk); #1 sig_in = 1'b1; #1 check(1'b1, "stretched_t3");
  @(posedge clk); #1 sig_in = 1'b0; #1 check(1'b1, "stretched_t4");
  @(posedge clk); #1 sig_in = 1'b1; #1 check(1'b1, "stretched_t5");
  @(posedge clk); #1 sig_in = 1'b0; #1 check(1'b1, "stretched_t6");
  // stop toggling: hold sig_in low one extra cycle -> sig_d1 catches up, sig_out drops
  @(posedge clk); #1 check(1'b0, "stretched_drop_after_steady");

  repeat (2) @(posedge clk);
  if (errors == 0)
   $display("[%0t] tb_edge_detect_both: PASS (%0d checks)", $time, checks);
  else
   $display("[%0t] tb_edge_detect_both: FAIL (%0d/%0d errors)",
     $time, errors, checks);
  $finish;
 end

endmodule : tb_edge_detect_both
`default_nettype wire
