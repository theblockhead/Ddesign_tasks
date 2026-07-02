// -----------------------------------------------------------------------------
// Testbench : tb_clk_gate
// Author    : varshith
// Created   : 02-07-2026
// Description: Testbench for the clk_gate family. Instantiates clk_gate_top in
//              both modes off a common free-running clock and asynchronous
//              enable:
//                dutL : GATE_HIGH=0 -> output forced LOW  when disabled
//                dutH : GATE_HIGH=1 -> output forced HIGH when disabled
//
//              Verification:
//                * Mid-phase functional monitor: away from clk edges the gated
//                  output must equal its ideal value derived from the port-level
//                  ack (clk_in & ack for gate-low, clk_in | ~ack for gate-high).
//                * Runt-pulse (glitch) monitor: no interval between consecutive
//                  clk_out edges may be shorter than a clock half-period, which
//                  is the definitive check for glitch-free gating.
//                * ack must assert after the async enable propagates and
//                  deassert after it is removed.
//                * The enable is toggled at non-edge-aligned times to exercise
//                  its asynchronous nature.
// -----------------------------------------------------------------------------

module tb_clk_gate;

 localparam real PERIOD = 10.0;
 localparam real HALF   = PERIOD / 2.0;

 logic clk_in;
 logic en;
 logic rst_n;

 logic ackL, clk_outL;   // gate-low DUT
 logic ackH, clk_outH;   // gate-high DUT

 int errors = 0;
 int checks = 0;

 // ----------------------------------------------------------------------
 // DUTs
 // ----------------------------------------------------------------------
 clk_gate_top #(.EN_SYNC_DEPTH(2), .GATE_HIGH(1'b0)) dutL (
  .clk_in(clk_in), .en(en), .rst_n(rst_n), .ack(ackL), .clk_out(clk_outL));

 clk_gate_top #(.EN_SYNC_DEPTH(2), .GATE_HIGH(1'b1)) dutH (
  .clk_in(clk_in), .en(en), .rst_n(rst_n), .ack(ackH), .clk_out(clk_outH));

 // ----------------------------------------------------------------------
 // Free-running input clock
 // ----------------------------------------------------------------------
 initial clk_in = 1'b0;
 always #(HALF) clk_in = ~clk_in;

 // ----------------------------------------------------------------------
 // Waveform dump
 // ----------------------------------------------------------------------
 initial begin
  $dumpfile("tb_clk_gate.vcd");
  $dumpvars(0, tb_clk_gate);
  `ifdef XCELIUM
   $shm_open("tb_clk_gate.shm");
   $shm_probe("AS");
  `endif
 end

 // ----------------------------------------------------------------------
 // Mid-phase functional monitor: samples exactly between clk edges, where
 // everything is settled, and compares each gated output to its ideal value.
 // ----------------------------------------------------------------------
 logic mon_on = 1'b0;

 initial begin
  #(HALF/2.0);           // first sample at PERIOD/4, i.e. mid-phase
  forever begin
   if (mon_on) begin
    logic expL, expH;
    expL = clk_in & ackL;         // gate-low ideal
    expH = clk_in | ~ackH;        // gate-high ideal
    checks++;
    if (clk_outL !== expL) begin
     $error("[FAIL] gate-low: t=%0t clk_in=%b ackL=%b clk_outL=%b exp=%b",
            $realtime, clk_in, ackL, clk_outL, expL);
     errors++;
    end
    if (clk_outH !== expH) begin
     $error("[FAIL] gate-high: t=%0t clk_in=%b ackH=%b clk_outH=%b exp=%b",
            $realtime, clk_in, ackH, clk_outH, expH);
     errors++;
    end
   end
   #(HALF);              // one sample every half period, always mid-phase
  end
 end

 // ----------------------------------------------------------------------
 // Runt-pulse (glitch) monitors: the interval between two consecutive edges
 // of a gated clock output must never be shorter than one half-period.
 // ----------------------------------------------------------------------
 real tL_prev; logic armL = 1'b0;
 real tH_prev; logic armH = 1'b0;

 always @(clk_outL) begin
  if (mon_on) begin
   if (armL && ((($realtime) - tL_prev) < (HALF - 0.01))) begin
    $error("[FAIL] gate-low RUNT: edge at t=%0t only %0.2f ns after previous",
           $realtime, ($realtime) - tL_prev);
    errors++;
   end
   tL_prev = $realtime;
   armL    = 1'b1;
  end
 end

 always @(clk_outH) begin
  if (mon_on) begin
   if (armH && ((($realtime) - tH_prev) < (HALF - 0.01))) begin
    $error("[FAIL] gate-high RUNT: edge at t=%0t only %0.2f ns after previous",
           $realtime, ($realtime) - tH_prev);
    errors++;
   end
   tH_prev = $realtime;
   armH    = 1'b1;
  end
 end

 // ----------------------------------------------------------------------
 // Helpers
 // ----------------------------------------------------------------------
 task automatic expect_ack(input string phase, input logic exp);
  begin
   checks++;
   if (ackL !== exp) begin
    $error("[FAIL] %s: ackL=%b expected %b", phase, ackL, exp); errors++;
   end
   if (ackH !== exp) begin
    $error("[FAIL] %s: ackH=%b expected %b", phase, ackH, exp); errors++;
   end
   if (ackL === exp && ackH === exp)
    $display("[PASS] %s: ackL=ackH=%b", phase, exp);
  end
 endtask

 // confirm the enabled clock actually toggles (both a 0 and a 1 observed)
 task automatic expect_toggling(input string phase);
  logic seen0L, seen1L, seen0H, seen1H;
  begin
   seen0L = 1'b0; seen1L = 1'b0; seen0H = 1'b0; seen1H = 1'b0;
   repeat (4) begin
    @(clk_in);
    #(HALF/4.0);
    if (clk_outL) seen1L = 1'b1; else seen0L = 1'b1;
    if (clk_outH) seen1H = 1'b1; else seen0H = 1'b1;
   end
   checks++;
   if (!(seen0L && seen1L)) begin
    $error("[FAIL] %s: gate-low output not toggling", phase); errors++;
   end else if (!(seen0H && seen1H)) begin
    $error("[FAIL] %s: gate-high output not toggling", phase); errors++;
   end else
    $display("[PASS] %s: both outputs toggling with clk_in", phase);
  end
 endtask

 // ----------------------------------------------------------------------
 // Main stimulus
 // ----------------------------------------------------------------------
 initial begin
  $display("=========================================================");
  $display(" clk_gate testbench");
  $display("=========================================================");

  // --- reset, enable deasserted ---
  rst_n = 1'b0;
  en    = 1'b0;
  #(PERIOD*2.0 + 1.3);       // deassert reset off any clk edge
  rst_n = 1'b1;
  mon_on = 1'b1;             // start the always-on monitors after reset

  // --- disabled: gated, ack low ---
  #(PERIOD*3.0);
  $display("\n--- enable deasserted: clocks gated ---");
  expect_ack("disabled", 1'b0);

  // --- assert enable asynchronously (mid-phase, not on a clk edge) ---
  #(2.7);
  en = 1'b1;
  #(PERIOD*5.0);             // allow synchronizer + latch to settle
  $display("\n--- enable asserted: clocks propagating ---");
  expect_ack("enabled", 1'b1);
  expect_toggling("enabled");

  // --- deassert enable asynchronously ---
  #(3.4);
  en = 1'b0;
  #(PERIOD*5.0);
  $display("\n--- enable removed: clocks gated again ---");
  expect_ack("re-disabled", 1'b0);

  // --- stress: toggle enable at assorted off-edge offsets ---
  $display("\n--- asynchronous enable stress (glitch monitors active) ---");
  en = 1'b1; #(PERIOD*2.0 + 1.1);
  en = 1'b0; #(PERIOD*1.0 + 4.3);
  en = 1'b1; #(PERIOD*3.0 + 0.7);
  en = 1'b0; #(PERIOD*2.0 + 2.9);
  en = 1'b1; #(PERIOD*4.0 + 3.6);
  expect_ack("post-stress enabled", 1'b1);
  expect_toggling("post-stress enabled");
  en = 1'b0; #(PERIOD*3.0);
  expect_ack("post-stress disabled", 1'b0);

  $display("\n=========================================================");
  if (errors == 0)
   $display(" RESULT: ALL TESTS PASSED (%0d checks)", checks);
  else
   $display(" RESULT: %0d ERROR(S) over %0d checks", errors, checks);
  $display("=========================================================");
  $finish;
 end

 initial begin
  #500_000;
  $error("[FAIL] global timeout");
  $finish;
 end

endmodule
