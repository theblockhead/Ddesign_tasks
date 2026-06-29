// -----------------------------------------------------------------------------
// Testbench : tb_reset_sync
// Author    : varshith
// Created   : 09-06-2026
// Description: Testbench for reset_sync (parameterizable depth + polarity).
//
// Under `ifdef CX_SIMONLY the RTL uses a DEPTH+1-stage FF model (ff[0]→…→ff[DEPTH]).
// reset_out is randomly tapped from ff[DEPTH-1] or ff[DEPTH] each clock to mimic
// the variable resolution time of metastability.
//
// Latency is counted from ff[0]'s capture edge (cycle 0 — the immediate
// posedge after reset releases; not counted as delay):
//   cycle 0      : ff[0] captures DEASSERT_LVL (not counted)
//   delay DEPTH-1: DEASSERT first reaches ff[DEPTH-1]; if tapped → deasserts
//   delay DEPTH  : DEASSERT reaches ff[DEPTH]; both stages DEASSERT → must deassert
// Semantic latency ∈ [DEPTH-1, DEPTH] (cnt in TB = delay+1).
// When delay=DEPTH, the extra cycle must be explained by ff[DEPTH] having been
// the tapped stage at the min-delay point; a dedicated task verifies this.
// -----------------------------------------------------------------------------

module tb_reset_sync;

 localparam time CLK_PERIOD_NS = 10;

 logic       clk;
 logic [3:0] rin;
 wire  [3:0] rout;

 int errors = 0;
 int checks = 0;

 // ----------------------------------------------------------------------
 // DUTs : one per (DEPTH, POLARITY) combination under test
 //        POLARITY: 1'b0 = active-high, 1'b1 = active-low
 // ----------------------------------------------------------------------
 reset_sync #(.DEPTH(2), .POLARITY(1'b0)) dut_ah2 (
  .clk(clk), .reset_in(rin[0]), .reset_out(rout[0]));
 reset_sync #(.DEPTH(3), .POLARITY(1'b0)) dut_ah3 (
  .clk(clk), .reset_in(rin[1]), .reset_out(rout[1]));
 reset_sync #(.DEPTH(2), .POLARITY(1'b1)) dut_al2 (
  .clk(clk), .reset_in(rin[2]), .reset_out(rout[2]));
 reset_sync #(.DEPTH(4), .POLARITY(1'b1)) dut_al4 (
  .clk(clk), .reset_in(rin[3]), .reset_out(rout[3]));

 // ----------------------------------------------------------------------
 // Clock
 // ----------------------------------------------------------------------
 initial clk = 1'b0;
 always #(CLK_PERIOD_NS/2) clk = ~clk;

 initial begin
  $dumpfile("tb_reset_sync.vcd");
  $dumpvars(0, tb_reset_sync);
  `ifdef XCELIUM
   $shm_open("tb_reset_sync.shm");
   $shm_probe("AS");
  `endif
 end

 // ----------------------------------------------------------------------
 // CX_SIMONLY: tap each DUT's ff3 for the meta-tap verification task
 // ----------------------------------------------------------------------
`ifdef CX_SIMONLY
 // last FF of each DUT's DEPTH_EFF+1-stage chain: ff[DEPTH_EFF]
 wire [3:0] dut_fflast;
 assign dut_fflast[0] = dut_ah2.ff[2];  // DEPTH=2 → DEPTH_EFF=2
 assign dut_fflast[1] = dut_ah3.ff[3];  // DEPTH=3
 assign dut_fflast[2] = dut_al2.ff[2];  // DEPTH=2
 assign dut_fflast[3] = dut_al4.ff[4];  // DEPTH=4
`endif

 // ----------------------------------------------------------------------
 // Checkers
 // ----------------------------------------------------------------------
 task automatic check_level(input string name, input logic got, input logic exp);
  begin
   checks++;
   if (got !== exp) begin
    $error("[FAIL] %s: got %b, expected %b", name, got, exp);
    errors++;
   end else begin
    $display("[PASS] %s: %b", name, got);
   end
  end
 endtask

 task automatic check_int(input string name, input int got, input int exp);
  begin
   checks++;
   if (got !== exp) begin
    $error("[FAIL] %s: got %0d, expected %0d", name, got, exp);
    errors++;
   end else begin
    $display("[PASS] %s: %0d", name, got);
   end
  end
 endtask

 task automatic check_int_range(input string name, input int got,
                                input int lo, input int hi);
  begin
   checks++;
   if (got < lo || got > hi) begin
    $error("[FAIL] %s: got %0d, expected [%0d..%0d]", name, got, lo, hi);
    errors++;
   end else begin
    $display("[PASS] %s: %0d (in [%0d..%0d])", name, got, lo, hi);
   end
  end
 endtask

 // ----------------------------------------------------------------------
 // Per-config sequence.
 //   idx    : which DUT (index into rin/rout)
 //   depth  : DEPTH parameter of that DUT
 //   asrt   : asserted   level of reset_in/reset_out for this polarity
 //   deasrt : deasserted level
 // ----------------------------------------------------------------------
 task automatic run_config(input int idx, input int depth,
                           input logic asrt, input logic deasrt,
                           input string name);
  int cnt;
  begin
   $display("\n--- %s (depth=%0d) ---", name, depth);

   // 1) settle to a known deasserted state
   rin[idx] = deasrt;
   repeat (depth + 3) @(posedge clk); #1;
   check_level({name, " idle deasserted"}, rout[idx], deasrt);

   // 2) ASYNC ASSERT: drive asserted mid-cycle; no posedge before the check,
   //    so a pass proves the assertion path is asynchronous.
   @(posedge clk); #2;
   rin[idx] = asrt;
   #1;
   check_level({name, " async assert (no clk edge)"}, rout[idx], asrt);

   // 3) HELD ASSERTED: stays asserted across several clocks
   repeat (depth + 2) @(posedge clk); #1;
   check_level({name, " held asserted"}, rout[idx], asrt);

   // 4) SYNC DEASSERT: release just after a posedge, then count posedges
   //    until reset_out deasserts.
   @(posedge clk); #1;
   rin[idx] = deasrt;
   cnt = 0;
   begin : count_deassert
    logic done_lat;
    done_lat = 1'b0;
    for (int g = 0; g < 2*depth + 2; g++) begin
     if (!done_lat) begin
      @(posedge clk); #1;
      cnt++;
      if (rout[idx] === deasrt) done_lat = 1'b1;
      // before the earliest deassert point the output must still be asserted
      else if (cnt < depth)
       check_level({name, $sformatf(" still asserted @clk %0d", cnt)},
                   rout[idx], asrt);
     end
    end
   end
`ifdef CX_SIMONLY
   // cycle 0 (ff[0] capture) not counted; DEPTH_EFF+1 stages → delay ∈ [depth-1, depth]
   check_int_range({name, $sformatf(" deassert latency (cycles∈[%0d,%0d])", depth-1, depth)},
                   cnt - 1, depth - 1, depth);
`else
   check_int({name, " deassert latency (clks)"}, cnt, depth);
`endif

   // 5) stays deasserted afterwards
   repeat (depth + 2) @(posedge clk); #1;
   check_level({name, " stays deasserted"}, rout[idx], deasrt);

   // 6) ABORT IN-FLIGHT DEASSERT: re-assert after exactly 1 deassert clock so
   //    the chain is still propagating (safe since depth >= 2 always).
   @(posedge clk); #1;
   rin[idx] = asrt;
   repeat (depth + 2) @(posedge clk); #1;  // settle fully asserted

   @(posedge clk); #1;
   rin[idx] = deasrt;                       // begin deassert: CDC now in-flight

   @(posedge clk); #2;                      // 1 clock later, mid-cycle
   rin[idx] = asrt;                         // abort: re-assert asynchronously
   #1;
   check_level({name, " abort deassert: async re-assert priority"},
               rout[idx], asrt);

   repeat (2) @(posedge clk); #1;
   check_level({name, " abort deassert: held re-asserted"}, rout[idx], asrt);

   // cleanup to deasserted state for next configuration
   @(posedge clk); #1;
   rin[idx] = deasrt;
   repeat (depth + 3) @(posedge clk); #1;
   check_level({name, " abort deassert: recovers to deasserted"},
               rout[idx], deasrt);
  end
 endtask

 // ----------------------------------------------------------------------
 // Mid-CDC assert test.
 //   Releases reset so the deassert bubble propagates depth-1 clocks into
 //   the chain (all flops except the output have deasserted), then drives
 //   reset asserted asynchronously mid-cycle and verifies:
 //   (a) reset_out is asserted immediately without a clock edge, and
 //   (b) reset_out remains asserted through the posedge that would otherwise
 //       have deasserted the output flop, proving CDC propagation was frozen.
 // ----------------------------------------------------------------------
 task automatic run_assert_mid_cdc(input int idx, input int depth,
                                    input logic asrt, input logic deasrt,
                                    input string name);
  begin
   $display("\n--- %s (depth=%0d) ASSERT MID-CDC ---", name, depth);

   // Settle to fully asserted state
   rin[idx] = asrt;
   repeat (depth + 3) @(posedge clk); #1;
   check_level({name, " mid-cdc: settled asserted"}, rout[idx], asrt);

   // Release reset — deassert bubble begins propagating from d[0] toward output
   @(posedge clk); #1;
   rin[idx] = deasrt;

   // Wait for the deassert bubble to be in-flight but not yet at the output.
   // Non-sim: depth-1 posedges (last flop still asserted).
   // CX_SIMONLY 3-stage model: min deassert is 2 cycles, so only 1 posedge is
   // safe — after 1 posedge ff2/ff3 still carry ASSERT_LVL.
`ifdef CX_SIMONLY
   // DEPTH_EFF+1-stage model: earliest deassert after depth-1 clocks; depth-2 is safe
   repeat (depth - 2) @(posedge clk); #1;
`else
   repeat (depth - 1) @(posedge clk); #1;
`endif
   check_level({name, " mid-cdc: output still asserted (bubble in-flight)"}, rout[idx], asrt);

   // Assert reset asynchronously mid-cycle — the next posedge would have deasserted
   // the output flop; the async assert must freeze the chain before that can happen
   #2;
   rin[idx] = asrt;
   #1;
   check_level({name, " mid-cdc: async assert, no clk edge"}, rout[idx], asrt);

   // Posedge that would have deasserted the output without the reset: must stay asserted
   @(posedge clk); #1;
   check_level({name, " mid-cdc: held asserted through deassert posedge"}, rout[idx], asrt);

   repeat (depth + 1) @(posedge clk); #1;
   check_level({name, " mid-cdc: stays asserted"}, rout[idx], asrt);

   // Cleanup
   @(posedge clk); #1;
   rin[idx] = deasrt;
   repeat (depth + 3) @(posedge clk); #1;
   check_level({name, " mid-cdc: cleanup deasserted"}, rout[idx], deasrt);
  end
 endtask

 // ----------------------------------------------------------------------
 // CX_SIMONLY: Meta-tap check.
 //
 // Latency counted from ff[0]'s capture edge (cycle 0, not a delay cycle):
 //   delay=depth-1 (cnt=depth)  : ff[DEPTH-1] tapped; reset_out deasserts
 //   delay=depth   (cnt=depth+1): ff[DEPTH] tapped; ff[DEPTH] still=ASSERT at
 //                                the depth-1 point, causing one extra cycle
 //
 // When delay=depth (cnt=depth+1), we confirm ff[DEPTH] was ASSERT_LVL at
 // cnt==depth (the min-delay point). If it were already DEASSERT there and
 // reset_out still hadn't deasserted, that is a bug.
 //
 // Runs n_runs iterations to observe both outcomes and report the distribution.
 // ----------------------------------------------------------------------
`ifdef CX_SIMONLY
 task automatic run_meta_tap_check(
  input int   idx,
  input int   n_runs,
  input int   depth,
  input logic asrt,
  input logic deasrt,
  input string name
 );
  int   cnt, r, runs_min, runs_max;
  logic fflast_at_mindelay, done_mc;
  begin
   $display("\n--- %s META TAP CHECK (%0d runs) ---", name, n_runs);
   runs_min = 0;
   runs_max = 0;

   for (r = 0; r < n_runs; r++) begin
    // drive fully asserted so all DEPTH_EFF+1 FFs are at ASSERT_LVL, then release
    rin[idx] = asrt;
    repeat(depth + 2) @(posedge clk); #1;
    @(posedge clk); #1;
    rin[idx] = deasrt;

    // count posedges until rout deasserts, or use depth+2 as structural timeout.
    // at cnt==depth, ff[DEPTH_EFF-1]=DEASSERT but ff[DEPTH_EFF] may still=ASSERT.
    // capture fflast at that point to verify the extra cycle if delay=depth.
    cnt                = 0;
    done_mc            = 1'b0;
    fflast_at_mindelay = asrt;
    for (int g = 0; g < depth + 2; g++) begin
     if (!done_mc) begin
      @(posedge clk); #1;
      cnt++;
      if (cnt == depth) fflast_at_mindelay = dut_fflast[idx];
      if (rout[idx] === deasrt) done_mc = 1'b1;
     end
    end

    // cnt=depth+2 is structurally impossible; !done_mc here means delay > depth
    checks++;
    if (!done_mc) begin
     $error("[FAIL] %s run %0d: delay exceeded %0d (rout still asserted at cnt=%0d)",
            name, r, depth, cnt);
     errors++;
    end

    if (cnt == depth) begin
     runs_min++;              // delay=depth-1: penultimate FF tapped
    end else if (cnt == depth + 1) begin
     runs_max++;              // delay=depth: last FF tapped
     // valid only if ff[DEPTH_EFF] was still ASSERT_LVL at the min-delay point,
     // confirming the last stage was the tapped one and hadn't deasserted yet
     check_level(
      $sformatf("%s run%0d: fflast=asrt@min-delay (explains delay=%0d)", name, r, depth),
      fflast_at_mindelay, asrt);
    end
   end

   $display("[INFO] %s: delay=%0d seen %0d×, delay=%0d seen %0d× (%0d runs)",
            name, depth-1, runs_min, depth, runs_max, n_runs);
  end
 endtask
`endif

 // ----------------------------------------------------------------------
 // Main
 // ----------------------------------------------------------------------
 initial begin
  rin = 4'b0000;

  $display("=========================================================");
  $display(" reset_sync testbench");
  $display("=========================================================");

  // ACTIVE_HIGH: asserted = 1, deasserted = 0
  run_config(0, 2, 1'b1, 1'b0, "ACTIVE_HIGH depth2");
  run_config(1, 3, 1'b1, 1'b0, "ACTIVE_HIGH depth3");

  // ACTIVE_LOW: asserted = 0, deasserted = 1
  run_config(2, 2, 1'b0, 1'b1, "ACTIVE_LOW  depth2");
  run_config(3, 4, 1'b0, 1'b1, "ACTIVE_LOW  depth4");

  // Mid-CDC assert: verify async assertion immediately freezes in-flight deassert
  run_assert_mid_cdc(0, 2, 1'b1, 1'b0, "ACTIVE_HIGH depth2");
  run_assert_mid_cdc(1, 3, 1'b1, 1'b0, "ACTIVE_HIGH depth3");
  run_assert_mid_cdc(2, 2, 1'b0, 1'b1, "ACTIVE_LOW  depth2");
  run_assert_mid_cdc(3, 4, 1'b0, 1'b1, "ACTIVE_LOW  depth4");

`ifdef CX_SIMONLY
  // Meta-tap: over N deassert runs, when delay=2 (ff3 path) confirm ff3 was
  // ASSERT_LVL at the delay-1 point — the only valid cause of the extra cycle
  $display("\n========== META TAP CHECKS ==========");
  run_meta_tap_check(0, 20, 2, 1'b1, 1'b0, "ACTIVE_HIGH depth2");
  run_meta_tap_check(1, 20, 3, 1'b1, 1'b0, "ACTIVE_HIGH depth3");
  run_meta_tap_check(2, 20, 2, 1'b0, 1'b1, "ACTIVE_LOW  depth2");
  run_meta_tap_check(3, 20, 4, 1'b0, 1'b1, "ACTIVE_LOW  depth4");
`endif

  $display("\n=========================================================");
  if (errors == 0)
   $display(" RESULT: ALL TESTS PASSED (%0d checks)", checks);
  else
   $display(" RESULT: %0d of %0d CHECK(S) FAILED", errors, checks);
  $display("=========================================================");

  $finish;
 end

 // global watchdog
 initial begin
  #100_000;
  $error("[FAIL] global timeout");
  $finish;
 end

endmodule
