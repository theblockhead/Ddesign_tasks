`default_nettype none
// -----------------------------------------------------------------------------
// Testbench : tb_edge_detect_rising
// Author    : varshith
// Created   : 04-06-2026
// Description: Tests edge_detect in RISING mode. Checks corner cases:
//              reset behaviour, single pulse, back-to-back rising edges, no-edge steady states, and falling edges - NO pulse.
//              Stimulus is driven #1 after posedge clk to model an upstream synchronous source (clk-to-Q delay).
// -----------------------------------------------------------------------------
module tb_edge_detect_rising;


 logic clk;
 logic rst_n;
 logic sig_in;
 logic sig_out;

 int errors = 0;
 int checks = 0;

 edge_detect #(.DETECT_MODE(RISING)) dut (
  .clk    (clk),
  .rst_n  (rst_n),
  .sig_in (sig_in),
  .sig_out(sig_out)
 );

 // 100 MHz clock
 initial clk = 1'b0;
 always #5 clk = ~clk;

 // dumps
 initial begin
  // Icarus / generic VCD
  $dumpfile("tb_edge_detect_rising.vcd");
  $dumpvars(0, tb_edge_detect_rising);
  // Cadence SHM (XCELIUM is auto-defined by xrun; other sims skip)
  `ifdef XCELIUM
   $shm_open("tb_edge_detect_rising.shm");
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

  // rising edge: drive sig_in high #1 after posedge (upstream flop clk-to-Q)
  @(posedge clk); #1 sig_in = 1'b1;
  #1 check(1'b1, "rising_edge_post_clk");   // combinational pulse this cycle
  @(posedge clk); #1 check(1'b0, "after_rising_clocked");

  // steady high - no edge
  @(posedge clk); #1 check(1'b0, "steady_high");

  // falling edge: must NOT pulse in RISING mode
  @(posedge clk); #1 sig_in = 1'b0;
  #1 check(1'b0, "falling_edge_in_rising_mode");
  @(posedge clk); #1 check(1'b0, "after_falling_clocked");

  // back-to-back rising edges (1 cycle high, 1 cycle low, 1 cycle high)
  @(posedge clk); #1 sig_in = 1'b1; #1 check(1'b1, "btb_r1");
  @(posedge clk); #1 sig_in = 1'b0; #1 check(1'b0, "btb_low");
  @(posedge clk); #1 sig_in = 1'b1; #1 check(1'b1, "btb_r2");
  @(posedge clk); #1 sig_in = 1'b0;

  // async reset corner: assert reset mid-stream while sig_in high
  @(posedge clk); #1 sig_in = 1'b1; rst_n = 1'b0;
  @(posedge clk); #1 check(1'b1, "rst_active_sig_high"); // sig_d1=0, sig_in=1 -> still pulses comb.
  @(posedge clk); #1 rst_n = 1'b1; sig_in = 1'b1;
  @(posedge clk); #1 check(1'b0, "post_rst_sig_held_high");

  // long steady high then drop and rise again
  repeat (3) @(posedge clk);
  #1 check(1'b0, "long_high_no_edge");
  @(posedge clk); #1 sig_in = 1'b0;
  @(posedge clk); #1 sig_in = 1'b1; #1 check(1'b1, "rise_after_long_high");
  @(posedge clk); #1 sig_in = 1'b0;

  // === extra: input UNALIGNED with clk (mid-cycle rise) ===
  // clk period = 10; rise 3 time units after posedge -> comb pulse for ~7 units
  @(posedge clk); #1 sig_in = 1'b0;
  @(posedge clk);                          // align to posedge
  #3 sig_in = 1'b1;                        // rise mid-cycle
  #1 check(1'b1, "unaligned_rise_comb");   // comb sig_out high mid-cycle
  @(posedge clk); #1 check(1'b0, "unaligned_rise_after_clk"); // sig_d1 catches up

  // === extra: GLITCH on sig_in entirely within one cycle ===
  // sig_in 0->1->0 between posedges; sig_d1 samples 0 at next clk -> no capture
  @(posedge clk); #1 sig_in = 1'b0;        // flush: settle sig_in low
  @(posedge clk);                          // sig_d1 latches 0 here
  #1 check(1'b0, "pre_glitch_low");
  #2 sig_in = 1'b1;                        // glitch starts
  #1 check(1'b1, "glitch_high_transient"); // combinational sig_out glitches
  #2 sig_in = 1'b0;                        // glitch ends pre-posedge
  #1 check(1'b0, "glitch_ended_low");
  @(posedge clk); #1 check(1'b0, "glitch_not_captured"); // sig_d1 still 0
  @(posedge clk); #1 check(1'b0, "glitch_no_pulse_next");

  // === extra: glitch THAT CROSSES posedge (becomes a real edge) ===
  @(posedge clk); #1 sig_in = 1'b0;
  #7 sig_in = 1'b1;                        // rises late in cycle
  @(posedge clk);                          // sig_d1 latches 1 here
  #1 check(1'b0, "glitch_crossed_now_steady"); // sig_in=1, sig_d1=1 -> no pulse
  @(posedge clk); #1 sig_in = 1'b0;

  // === extra: back-to-back rises confirm pulse never exceeds 1 clk in RISING ===
  // Hold sig_in high across multiple posedges -> sig_out should be HIGH for exactly
  // the comb window then DROP at next posedge (cannot stretch beyond 1 clk).
  @(posedge clk); #1 sig_in = 1'b0;
  @(posedge clk); #1 sig_in = 1'b1;        // rise at posedge
  #1 check(1'b1, "rising_pulse_window");
  @(posedge clk); #1 check(1'b0, "rising_pulse_capped_1clk"); // sig_d1 latched -> low
  @(posedge clk); #1 check(1'b0, "rising_steady_high_no_pulse");
  @(posedge clk); #1 sig_in = 1'b0;

  repeat (2) @(posedge clk);
  if (errors == 0)
   $display("[%0t] tb_edge_detect_rising: PASS (%0d checks)", $time, checks);
  else
   $display("[%0t] tb_edge_detect_rising: FAIL (%0d/%0d errors)",
     $time, errors, checks);
  $finish;
 end

endmodule : tb_edge_detect_rising
`default_nettype wire
