// -----------------------------------------------------------------------------
// Testbench : tb_reset_sync_seeded
// Author    : varshith
// Created   : 11-06-2026
// Description: Seed-parameterized testbench for reset_sync.
//              Expected deassert latency is derived dynamically from the
//              randomized sim-only meta counter inside each DUT instance.
// -----------------------------------------------------------------------------

module tb_reset_sync_seeded;

 localparam time CLK_PERIOD_NS = 10;
 parameter int unsigned SEED = 32'h2026_0611;

 // The DUT randomization is driven by the global simulator RNG stream. Seeding
 // it once at time 0 makes the run reproducible for a chosen SEED.
 initial begin
  int unsigned seed_state;
  seed_state = SEED;
  void'($urandom(seed_state));
 end

 logic       clk;
 logic [3:0] rin;
 wire  [3:0] rout;

 int errors = 0;
 int checks = 0;

 // ----------------------------------------------------------------------
 // DUTs : one per (DEPTH, POLARITY) combination under test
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

 task automatic check_not_level(input string name, input logic got, input logic bad);
    begin
     checks++;
     if (got === bad) begin
        $error("[FAIL] %s: got %b, did not expect %b", name, got, bad);
        errors++;
     end else begin
        $display("[PASS] %s: %b", name, got);
     end
    end
 endtask

 // ----------------------------------------------------------------------
 // Read the randomized meta count from the selected DUT instance.
 // The value is sampled after the async assert has taken effect.
 // ----------------------------------------------------------------------
 function automatic int unsigned sample_meta_cnt(input int idx);
  case (idx)
   0: return dut_ah2.meta_cnt;
   1: return dut_ah3.meta_cnt;
   2: return dut_al2.meta_cnt;
   default: return dut_al4.meta_cnt;
  endcase
 endfunction

 // ----------------------------------------------------------------------
 // Per-config sequence.
 // ----------------------------------------------------------------------
 task automatic run_config(input int idx, input int depth,
                           input logic asrt, input logic deasrt,
                           input string name);
  int cnt;
  int unsigned meta_cnt_snap;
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

   // 4) SYNC DEASSERT: release just after a posedge, then count posedges until
   //    reset_out deasserts. meta_cnt>0 means x was injected so latency may be
   //    depth+1; meta_cnt==0 means no injection so latency is exactly depth.
   @(posedge clk); #1;
   rin[idx] = deasrt;
   #1;

   meta_cnt_snap = sample_meta_cnt(idx);
   $display("%s meta_cnt=%0d -> expected latency=%0d..%0d", name,
            meta_cnt_snap, depth, (meta_cnt_snap == 0) ? depth : depth + 1);

   cnt = 0;
   begin : count_deassert
    logic done_lat;
    done_lat = 1'b0;
    for (int g = 0; g < 2*depth + 2; g++) begin
     if (!done_lat) begin
      @(posedge clk); #1;
      cnt++;
      if (rout[idx] === deasrt) done_lat = 1'b1;
      else if (cnt <= depth)
       check_not_level({name, $sformatf(" not yet deasserted @clk %0d", cnt)},
                   rout[idx], deasrt);
     end
    end
   end

   if (meta_cnt_snap == 0)
    check_int({name, " deassert latency (clks, no-meta)"},
              cnt, depth);
   else
    check_int_range({name, " deassert latency (clks,+meta)"},
                    cnt, depth, depth + 1);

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
 //   Metastability injection does not affect checks here: assertion is always
 //   immediate, and the output flop is guaranteed asserted after depth-1 clocks.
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

   // Wait depth-1 posedges: d[0..depth-2] have deasserted; output flop still asserted
   // (meta injection cannot affect the output flop within depth-1 clocks)
   repeat (depth - 1) @(posedge clk); #1;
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

   // Cleanup: generous wait to absorb any meta latency on the final deassert
   @(posedge clk); #1;
   rin[idx] = deasrt;
   repeat (depth + 3) @(posedge clk); #1;
   check_level({name, " mid-cdc: cleanup deasserted"}, rout[idx], deasrt);
  end
 endtask

 // ----------------------------------------------------------------------
 // Main
 // ----------------------------------------------------------------------
 initial begin
  rin = 4'b0000;

  $dumpfile("reset_sync_seeded.vcd");
  $dumpvars(0, tb_reset_sync_seeded);  // depth 0 = full hierarchy (captures d_meta/meta_cnt/xpos inside each DUT)
  `ifdef XCELIUM
   $shm_open("reset_sync_seeded.shm");
   $shm_probe("AS");
  `endif

  $display("=========================================================");
  $display(" reset_sync seeded testbench");
  $display(" SEED = 0x%08h", SEED);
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