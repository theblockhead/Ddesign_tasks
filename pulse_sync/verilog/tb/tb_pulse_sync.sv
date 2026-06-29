// -----------------------------------------------------------------------------
// Testbench : tb_pulse_sync
// Author    : varshith
// Created   : 17-06-2026
// Description: Testbench for pulse_sync.
// -----------------------------------------------------------------------------

module tb_pulse_sync;

 localparam time CLK1_PERIOD_NS = 10;
 localparam time CLK2_PERIOD_NS = 13;
 localparam int  N_PULSES       = 4;

 logic clk1, clk2;
 logic [1:0] rst1_n, rst2_n;
 logic [1:0] pulse_in;
 wire  [1:0] pulse_out;

 int errors = 0;
 int checks = 0;

 // -------------------------------------------------------------------------
 // Clocks
 // -------------------------------------------------------------------------
 initial clk1 = 1'b0;
 always #(CLK1_PERIOD_NS / 2) clk1 = ~clk1;

 initial clk2 = 1'b0;
 always #(CLK2_PERIOD_NS / 2) clk2 = ~clk2;

 // -------------------------------------------------------------------------
 // Waveform dump
 // -------------------------------------------------------------------------
 initial begin
  $dumpfile("tb_pulse_sync.vcd");
  $dumpvars(0, tb_pulse_sync);
  `ifdef XCELIUM
   $shm_open("tb_pulse_sync.shm");
   $shm_probe("AS");
  `endif
 end

 // -------------------------------------------------------------------------
 // DUTs
 // -------------------------------------------------------------------------
 pulse_sync #(.DEPTH(2)) dut0 (
  .clk1(clk1), .clk2(clk2),
  .rst1_n(rst1_n[0]), .rst2_n(rst2_n[0]),
  .pulse_in(pulse_in[0]), .pulse_out(pulse_out[0]));

 pulse_sync #(.DEPTH(3)) dut1 (
  .clk1(clk1), .clk2(clk2),
  .rst1_n(rst1_n[1]), .rst2_n(rst2_n[1]),
  .pulse_in(pulse_in[1]), .pulse_out(pulse_out[1]));

 // -------------------------------------------------------------------------
 // Continuous clk2-domain pulse_out monitors.
 //   pulse_rise_cnt : number of distinct pulses received (rising-edge count)
 //   pulse_cyc_cnt  : total clk2 cycles where pulse_out=1 (checks width)
 //   If every pulse is exactly 1 cycle, rise_cnt == cyc_cnt.
 // -------------------------------------------------------------------------
 logic [1:0] pulse_out_prev;
 int         pulse_rise_cnt [1:0];
 int         pulse_cyc_cnt  [1:0];

 initial begin
  pulse_out_prev    = 2'b00;
  pulse_rise_cnt[0] = 0; pulse_rise_cnt[1] = 0;
  pulse_cyc_cnt[0]  = 0; pulse_cyc_cnt[1]  = 0;
 end

 always @(posedge clk2) begin
  for (int i = 0; i < 2; i++) begin
   if (pulse_out[i] && !pulse_out_prev[i]) pulse_rise_cnt[i]++;
   if (pulse_out[i])                        pulse_cyc_cnt[i]++;
  end
  pulse_out_prev <= pulse_out;
 end

 // -------------------------------------------------------------------------
 // White-box `level` toggle counters (clk1 domain, deterministic).
 //   Counts every change of the DUT's internal toggle FF — one increment per
 //   clk1 edge that samples pulse_in=1.  Used to prove that a held pulse_in
 //   keeps toggling `level` regardless of how the clk2 side captures it.
 // -------------------------------------------------------------------------
 int level_tgl_cnt [1:0];

 initial begin
  level_tgl_cnt[0] = 0;
  level_tgl_cnt[1] = 0;
 end

 always @(dut0.level) level_tgl_cnt[0]++;
 always @(dut1.level) level_tgl_cnt[1]++;

 // -------------------------------------------------------------------------
 // Checkers
 // -------------------------------------------------------------------------
 task automatic check_int(input string name, input int got, input int exp);
  begin
   checks++;
   if (got !== exp) begin
    $error("[FAIL] %s: got %0d, expected %0d", name, got, exp);
    errors++;
   end else
    $display("[PASS] %s: %0d", name, got);
  end
 endtask

 task automatic check_zero(input string name, input logic sig);
  begin
   checks++;
   if (sig !== 1'b0) begin
    $error("[FAIL] %s: expected 0, got %b", name, sig);
    errors++;
   end else
    $display("[PASS] %s: 0", name);
  end
 endtask

 task automatic check_int_range(input string name, input int got,
                                 input int lo, input int hi);
  begin
   checks++;
   if (got < lo || got > hi) begin
    $error("[FAIL] %s: got %0d, expected [%0d..%0d]", name, got, lo, hi);
    errors++;
   end else
    $display("[PASS] %s: %0d (in [%0d..%0d])", name, got, lo, hi);
  end
 endtask

 // -------------------------------------------------------------------------
 // Helpers
 // -------------------------------------------------------------------------

 // Reset pulse_out monitor counters (and the white-box level-toggle counter).
 task automatic reset_monitor(input int idx);
  begin
   pulse_rise_cnt[idx] = 0;
   pulse_cyc_cnt[idx]  = 0;
   level_tgl_cnt[idx]  = 0;
  end
 endtask

 // Apply exactly 1 clk1-cycle pulse on pulse_in[idx].
 // pulse_in is driven with a non-blocking assignment ON the clk1 edge, so it
 // transitions exactly in step with clk1 (zero skew, fully clk1-synchronous).
 // NBA ordering means the DUT samples the OLD value at the driving edge and the
 // new value from the next edge — race-free, exactly as the DUT assumes.
 task automatic drive_pulse(input int idx);
  begin
   @(posedge clk1); pulse_in[idx] <= 1'b1;
   @(posedge clk1); pulse_in[idx] <= 1'b0;
  end
 endtask

 // Drive `n` single-cycle pulses, each followed by `gap` extra low clk1 cycles.
 // Every transition lands on a clk1 edge (NBA), so pulse_in stays fully
 // clk1-synchronous (zero skew).
 //   Each pulse is 1 clk1 cycle high; successive pulses are separated by
 //   (1 + gap) idle clk1 cycles, so the DUT `level` toggle period is
 //   (2 + gap) clk1 cycles.  gap=0 → 1 idle cycle between pulses (tightest
 //   back-to-back); gap=2 → 3 idle cycles.
 task automatic drive_pulse_seq(input int idx, input int n, input int gap);
  begin
   for (int p = 0; p < n; p++) begin
    @(posedge clk1); pulse_in[idx] <= 1'b1;
    @(posedge clk1); pulse_in[idx] <= 1'b0;
    repeat (gap) @(posedge clk1);
   end
  end
 endtask

 // Bring one DUT to a known-clean state: both domains reset, chain flushed,
 // level=0, monitors zeroed.
 task automatic clean_start(input int idx, input int depth);
  begin
   rst1_n[idx] = 1'b0;
   rst2_n[idx] = 1'b0;
   wait_prop(depth);
   rst1_n[idx] = 1'b1;
   rst2_n[idx] = 1'b1;
   wait_prop(depth);
   reset_monitor(idx);
  end
 endtask

 // Wait long enough for level_sync to settle and pulse_out to fire and clear.
 // Non-CX_SIMONLY: data_sync latency = DEPTH (exact) + 1 async capture + 3 margin.
 // CX_SIMONLY    : data_sync latency ∈ [DEPTH-1, DEPTH] (random tap) → use DEPTH
 //               as max, then +1 async capture + 1 CX_SIMONLY worst-case + 3 margin.
 task automatic wait_prop(input int depth);
  int wait_cyc;
  begin
`ifdef CX_SIMONLY
   wait_cyc = depth + 1 + 3;   // DEPTH + 1 CX_SIMONLY tap + 3 margin
`else
   wait_cyc = depth + 3;        // DEPTH + 1 async + 2 margin
`endif
   repeat (wait_cyc) @(posedge clk2);
  end
 endtask

 // -------------------------------------------------------------------------
 // Per-config test sequence
 // -------------------------------------------------------------------------
 task automatic run_config(input int idx, input int depth, input string name);
  int saved_rise;
  begin
   $display("\n--- %s ---", name);

   rst1_n[idx] = 1'b1;
   rst2_n[idx] = 1'b1;
   wait_prop(depth);   // settle after reset

   // 1) SINGLE PULSE — count=1, width=1 clk2 cycle
   reset_monitor(idx);
   drive_pulse(idx);
   wait_prop(depth);
   check_int({name, " single: pulse_out count (rising edges)"},  pulse_rise_cnt[idx], 1);
   check_int({name, " single: pulse_out width (clk2 cycles)"},   pulse_cyc_cnt[idx],  1);

   // 2) NO SPURIOUS AFTER — no extra pulses in an extra window
   saved_rise = pulse_rise_cnt[idx];
   wait_prop(depth);
   check_int({name, " no spurious after single"}, pulse_rise_cnt[idx], saved_rise);

   // 3) MULTIPLE PULSES — N_PULSES pulse_ins → N_PULSES pulse_outs, each 1 cycle wide
   //    Inter-pulse gap: (depth+2) clk2 cycles in time >> max propagation.
   //    CX_SIMONLY adds +1 clk2 cycle to the gap for the random-tap worst case.
   reset_monitor(idx);
   for (int p = 0; p < N_PULSES; p++) begin
    drive_pulse(idx);
`ifdef CX_SIMONLY
    repeat (depth + 3) @(posedge clk2);
`else
    repeat (depth + 2) @(posedge clk2);
`endif
   end
   wait_prop(depth);
   check_int({name, " multi: pulse_out count"},              pulse_rise_cnt[idx], N_PULSES);
   check_int({name, " multi: total clk2 cycles high (width check)"}, pulse_cyc_cnt[idx], N_PULSES);

   // 4) PULSE DURING RST1_N — toggle FF in reset, level stays 0 → no pulse_out.
   //    Dual-reset first to clear level and sync chain to 0 before the test.
   //    Without this, if level=1 from prior toggles, asserting rst1_n forces
   //    level→0 while the sync chain is still live (rst2_n untouched), causing
   //    a 1→0 transition to propagate and fire a spurious pulse_out.
   rst1_n[idx] = 1'b0;
   rst2_n[idx] = 1'b0;
   wait_prop(depth);         // flush and hold until chain clears to 0
   rst1_n[idx] = 1'b1;
   rst2_n[idx] = 1'b1;
   wait_prop(depth);         // settle — level=0, chain=0, sig_d1=0; no spurious pulses
   reset_monitor(idx);       // start fresh from clean state

   rst1_n[idx] = 1'b0;
   @(posedge clk1); #1;     // ensure reset is captured by toggle FF
   drive_pulse(idx);         // pulse_in fires but rst1_n=0 → level stays 0
   // drive_pulse returns ON a clk1 edge with pulse_in still high (NBA pending).
   // Release rst1_n only AFTER pulse_in has gone low and #1 OFF the sampling
   // edge, otherwise deasserting rst1_n races the DUT's posedge-clk1 sample and
   // can spuriously toggle level (passes on some sims, fails on others).
   @(posedge clk1); #1;     // pulse_in now low; clear of the sampling edge
   rst1_n[idx] = 1'b1;
   wait_prop(depth);
   check_int({name, " pulse during rst1_n: no output"},      pulse_rise_cnt[idx], 0);
   check_zero({name, " pulse during rst1_n: pulse_out=0"},   pulse_out[idx]);

   // 5) DUAL RESET — assert rst1_n + rst2_n: clears level and sync chain.
   //    After release, level=0, chain=0, sig_d1=0 → no transition → no spurious pulse_out.
   drive_pulse(idx);          // level 0→1
   wait_prop(depth);          // let pulse_out fire and clear
   rst1_n[idx] = 1'b0;
   rst2_n[idx] = 1'b0;
   wait_prop(depth);          // hold reset long enough to flush chain
   reset_monitor(idx);
   rst1_n[idx] = 1'b1;
   rst2_n[idx] = 1'b1;
   wait_prop(depth);
   check_int({name, " dual rst release: no spurious output"},  pulse_rise_cnt[idx], 0);
   check_zero({name, " dual rst release: pulse_out=0"},        pulse_out[idx]);

   // cleanup
   pulse_in[idx] = 1'b0;
   rst1_n[idx]   = 1'b1;
   rst2_n[idx]   = 1'b1;
  end
 endtask

 // -------------------------------------------------------------------------
 // Corner: BACK-TO-BACK at a comfortably *reliable* spacing.
 //   gap=2 → level toggles every 4 clk1 cycles (40 ns) ≈ 3 clk2 periods, well
 //   clear of the clk2 synchronizer, so all N pulses reach the output as
 //   distinct events, each exactly 1 clk2 cycle wide (rise count == high cycles == N).
 // -------------------------------------------------------------------------
 task automatic test_b2b_min(input int idx, input int depth, input string name);
  begin
   $display("\n--- %s : back-to-back (comfortable reliable spacing) ---", name);
   clean_start(idx, depth);
   drive_pulse_seq(idx, N_PULSES, 2);
   wait_prop(depth);
   check_int({name, " b2b-min: pulse_out count == N"},      pulse_rise_cnt[idx], N_PULSES);
   check_int({name, " b2b-min: each pulse 1 clk2 wide"},    pulse_cyc_cnt[idx],  pulse_rise_cnt[idx]);
   pulse_in[idx] = 1'b0;
  end
 endtask

 // -------------------------------------------------------------------------
 // Corner: TRUE BACK-TO-BACK — pulses separated by a single idle clk1 cycle.
 //   gap=0 → `level` toggles every 2 clk1 cycles (20 ns).
 //
 //   Deterministic build (non-CX_SIMONLY): data_sync is an exact DEPTH-deep
 //   shift, so every 20 ns toggle (> clk2 13 ns) is captured and NO pulse is
 //   dropped → total clk2 high-cycle count == N.  But 20 ns straddles 1–2 clk2
 //   periods, so two consecutive captured toggles can land on ADJACENT clk2
 //   edges; edge_detect holds pulse_out high across both and the neighbouring
 //   pulses MERGE → distinct rising-edge count may be < N (∈ [1..N]).
 //
 //   CX_SIMONLY build: the per-bit random-tap metastability model adds ±1-cycle
 //   jitter, so at this 20 ns spacing toggles can be not just merged but
 //   genuinely DROPPED (a captured value masked by the random tap).  high cycles
 //   == N no longer holds — we only require graceful behaviour: no spurious
 //   pulses (high/rise ≤ N) and a quiescent chain afterwards.  (This is the
 //   CDC throughput limit at over-Nyquist input, not a bug.)
 // -------------------------------------------------------------------------
 task automatic test_b2b_tight(input int idx, input int depth, input string name);
  begin
   $display("\n--- %s : true back-to-back (1 idle clk1 cycle between pulses) ---", name);
   clean_start(idx, depth);
   drive_pulse_seq(idx, N_PULSES, 0);
   wait_prop(depth);
`ifdef CX_SIMONLY
   // random-tap jitter can drop/merge fast toggles → only bound the activity
   check_int_range({name, " b2b-tight: high cycles bounded [0..N]"}, pulse_cyc_cnt[idx], 0, N_PULSES);
   check_int_range({name, " b2b-tight: rise count bounded [0..N]"},  pulse_rise_cnt[idx], 0, N_PULSES);
`else
   // deterministic shift: no pulse lost (high == N); adjacent pulses may merge
   check_int      ({name, " b2b-tight: no pulse lost (high cycles == N)"}, pulse_cyc_cnt[idx], N_PULSES);
   check_int_range({name, " b2b-tight: rise count graceful [1..N]"},       pulse_rise_cnt[idx], 1, N_PULSES);
`endif
   // must settle quiet
   reset_monitor(idx);
   wait_prop(depth);
   check_int ({name, " b2b-tight: quiescent after"},      pulse_rise_cnt[idx], 0);
   check_zero({name, " b2b-tight: pulse_out=0 at rest"},  pulse_out[idx]);
   pulse_in[idx] = 1'b0;
  end
 endtask

 // -------------------------------------------------------------------------
 // Corner: 2-clk1-cycle pulse_in.  Holding pulse_in high for two consecutive
 //   clk1 edges toggles `level` TWICE (10 ns apart) — net level returns to its
 //   start value.  This proves the toggle FF keeps flipping for every high
 //   cycle of pulse_in (white-box check below is deterministic in the clk1
 //   domain).  On the clk2 side the intermediate `level` plateau is only 10 ns,
 //   shorter than the clk2 period (13 ns), so whether the synchronizer captures
 //   the mid-state — and therefore whether pulse_out actually fires — is
 //   phase-dependent.  We assert the deterministic part (level toggled twice)
 //   and bound the non-deterministic part (pulse_out activity in [0..2]).
 // -------------------------------------------------------------------------
 task automatic test_two_cycle_pulse(input int idx, input int depth, input string name);
  begin
   $display("\n--- %s : 2-clk1-cycle pulse_in (level toggles twice) ---", name);
   clean_start(idx, depth);            // also zeroes level_tgl_cnt[idx]

   // hold pulse_in high across exactly two clk1 sampling edges
   @(posedge clk1); pulse_in[idx] <= 1'b1;
   @(posedge clk1);                    // 1st edge sees pulse_in=1 → level toggles
   @(posedge clk1); pulse_in[idx] <= 1'b0;  // 2nd edge sees pulse_in=1 → level toggles again
   wait_prop(depth);

   // deterministic: `level` flipped once per high clk1 cycle
   check_int({name, " 2cyc: level toggled twice"}, level_tgl_cnt[idx], 2);
   // phase-dependent clk2 capture → bounded, never runaway
   check_int_range({name, " 2cyc: pulse_out rise count [0..2]"},  pulse_rise_cnt[idx], 0, 2);
   check_int_range({name, " 2cyc: pulse_out high cycles [0..2]"}, pulse_cyc_cnt[idx],  0, 2);

   // must settle quiet
   reset_monitor(idx);
   wait_prop(depth);
   check_int ({name, " 2cyc: quiescent after"},     pulse_rise_cnt[idx], 0);
   check_zero({name, " 2cyc: pulse_out=0 at rest"}, pulse_out[idx]);
   pulse_in[idx] = 1'b0;
  end
 endtask

 // -------------------------------------------------------------------------
 // Corner: OVERRUN — pulse_in held high for KHOLD clk1 cycles.
 //   `level` toggles every clk1 edge (period 20 ns, 10 ns plateau < clk2 13 ns),
 //   so the clk2 synchronizer physically cannot capture every toggle. The
 //   toggle-pulse-sync topology then DROPS pulses by design. While overrunning,
 //   level_sync can change on consecutive clk2 cycles, so edge_detect (XOR) may
 //   hold pulse_out high for several cycles — i.e. the output is legitimately
 //   MALFORMED (wide) during the overrun. We only require graceful behaviour:
 //     - no spurious/runaway activity : rise count ∈ [0, KHOLD], high cycles bounded
 //     - the chain returns quiescent afterwards (no hang, pulse_out=0)
 // -------------------------------------------------------------------------
 task automatic test_overrun(input int idx, input int depth, input int khold,
                              input string name);
  int cnt;
  begin
   $display("\n--- %s : overrun (pulse_in high %0d clk1 cycles) ---", name, khold);
   clean_start(idx, depth);

   @(posedge clk1); pulse_in[idx] <= 1'b1;
   repeat (khold) @(posedge clk1);
   pulse_in[idx] <= 1'b0;
   wait_prop(depth);

   cnt = pulse_rise_cnt[idx];
   // level toggled `khold` times → clk2 can reproduce at most `khold` rising edges,
   // and total high-cycle activity stays bounded (no runaway oscillation).
   check_int_range({name, " overrun: rise count graceful [0..khold]"},  cnt, 0, khold);
   check_int_range({name, " overrun: high cycles bounded [0..2*khold]"}, pulse_cyc_cnt[idx], 0, 2*khold);

   // must settle quiet
   reset_monitor(idx);
   wait_prop(depth);
   check_int ({name, " overrun: quiescent after (no new pulses)"}, pulse_rise_cnt[idx], 0);
   check_zero({name, " overrun: pulse_out=0 at rest"},             pulse_out[idx]);
   pulse_in[idx] = 1'b0;
  end
 endtask

 // -------------------------------------------------------------------------
 // Corner: pulse arriving on the exact clk1 cycle that rst1_n is released.
 //   The toggle FF leaves reset and sees pulse_in on the same edge; level must
 //   toggle once and exactly one pulse_out must appear (no loss, no double).
 // -------------------------------------------------------------------------
 task automatic test_pulse_at_reset_release(input int idx, input int depth,
                                             input string name);
  begin
   $display("\n--- %s : pulse coincident with rst1_n release ---", name);
   // hold clk1 domain in reset, clk2 domain live and settled
   rst2_n[idx] = 1'b1;
   rst1_n[idx] = 1'b0;
   wait_prop(depth);
   reset_monitor(idx);

   // release reset and present the pulse on the same clk1 edge (both NBA)
   @(posedge clk1);
   rst1_n[idx]   <= 1'b1;
   pulse_in[idx] <= 1'b1;
   @(posedge clk1);
   pulse_in[idx] <= 1'b0;
   wait_prop(depth);

   check_int({name, " pulse@rst-release: exactly 1 pulse_out"}, pulse_rise_cnt[idx], 1);
   check_int({name, " pulse@rst-release: 1 clk2 wide"},         pulse_cyc_cnt[idx],  1);
   pulse_in[idx] = 1'b0;
  end
 endtask

 // -------------------------------------------------------------------------
 // Corner: SIMULTANEOUS pulses on both DUTs.  Both share clk1/clk2 but have
 //   independent reset/pulse/state, so pulsing them on the same clk1 edge must
 //   produce exactly one clean pulse_out on each — no cross-talk, no loss.
 // -------------------------------------------------------------------------
 task automatic test_simultaneous(input int depth0, input int depth1);
  int settle;
  begin
   $display("\n--- simultaneous pulse on both DUTs ---");
   clean_start(0, depth0);
   clean_start(1, depth1);
   settle = (depth1 > depth0) ? depth1 : depth0;

   @(posedge clk1); pulse_in[0] <= 1'b1; pulse_in[1] <= 1'b1;
   @(posedge clk1); pulse_in[0] <= 1'b0; pulse_in[1] <= 1'b0;
   wait_prop(settle);

   check_int("simultaneous: DUT0 count",     pulse_rise_cnt[0], 1);
   check_int("simultaneous: DUT0 1 clk2 wide", pulse_cyc_cnt[0], 1);
   check_int("simultaneous: DUT1 count",     pulse_rise_cnt[1], 1);
   check_int("simultaneous: DUT1 1 clk2 wide", pulse_cyc_cnt[1], 1);
   pulse_in[0] = 1'b0;
   pulse_in[1] = 1'b0;
  end
 endtask

 // -------------------------------------------------------------------------
 // Main
 // -------------------------------------------------------------------------
 initial begin
  rst1_n   = 2'b00;
  rst2_n   = 2'b00;
  pulse_in = 2'b00;
  #(5 * CLK2_PERIOD_NS);
  rst1_n = 2'b11;
  rst2_n = 2'b11;

  $display("=========================================================");
  $display(" pulse_sync testbench  clk1=%0dns  clk2=%0dns", CLK1_PERIOD_NS, CLK2_PERIOD_NS);
  $display("=========================================================");

  run_config(0, 2, "DEPTH=2");
  run_config(1, 3, "DEPTH=3");

  $display("\n========== CORNER CASES ==========");
  test_b2b_min            (0, 2, "DEPTH=2");
  test_b2b_min            (1, 3, "DEPTH=3");
  test_b2b_tight          (0, 2, "DEPTH=2");
  test_b2b_tight          (1, 3, "DEPTH=3");
  test_two_cycle_pulse    (0, 2, "DEPTH=2");
  test_two_cycle_pulse    (1, 3, "DEPTH=3");
  test_overrun            (0, 2, 8, "DEPTH=2");
  test_overrun            (1, 3, 8, "DEPTH=3");
  test_pulse_at_reset_release(0, 2, "DEPTH=2");
  test_pulse_at_reset_release(1, 3, "DEPTH=3");
  test_simultaneous       (2, 3);

  $display("\n=========================================================");
  if (errors == 0)
   $display(" RESULT: ALL TESTS PASSED (%0d checks)", checks);
  else
   $display(" RESULT: %0d of %0d CHECK(S) FAILED", errors, checks);
  $display("=========================================================");
  $finish;
 end

 initial begin
  #500_000;
  $error("[FAIL] global timeout");
  $finish;
 end

endmodule
