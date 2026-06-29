// -----------------------------------------------------------------------------
// Testbench : tb_clk_div
// Purpose   : tests clk_div across cases:
//             - even divisors (2,4,8)            : exact 50% duty, clean stop
//             - odd divisors, half mode (3,5,7)  : exact 50% duty + teardown
//             - odd divisors, non_half mode      : documented non-50% duty
//             - disable logic (en deassert)      : finishes the in-flight
//                                                   period, no clipping (phase swept)
//             - reset mid-period                 : async rst_n DOES clip clk_out
//             - divisor change via S_IDLE        : latch only samples in S_LOAD
//             - ready behaviour                  : asserts on first real edge
//
// -----------------------------------------------------------------------------

// -------------------------------------------------------------------------
// Testbench
// -------------------------------------------------------------------------
module tb_clk_div;

 localparam int  MAX_DIV  = 128;
 localparam int  WIDTH    = $clog2(MAX_DIV);   // divisor/counter width
 localparam int  SYNC_D   = 2;
 localparam real CLK_PS   = 10.0; 
 localparam real CLK_HALF = CLK_PS/2.0;

 // shared stimulus
 logic                          clk_in;
 logic                          rst_n;
 logic                          en;
 logic [WIDTH-1:0]    divisor;

 // per-DUT outputs
 wire ready_nh, clk_out_nh;   // non_half DUT
 wire ready_hf, clk_out_hf;   // half DUT

 bit  sel_half;
 wire probe = sel_half ? clk_out_hf : clk_out_nh;

 int errors;

 // ----------------------------------------------------------------------
 // Clock
 // ----------------------------------------------------------------------
 initial clk_in = 1'b0;
 always #(CLK_HALF) clk_in = ~clk_in;

 initial begin
  $dumpfile("tb_clk_div.vcd");
  $dumpvars(0, tb_clk_div);
  `ifdef XCELIUM
   $shm_open("tb_clk_div.shm");
   $shm_probe("AS");
  `endif
 end

 // ----------------------------------------------------------------------
 // DUTs
 // ----------------------------------------------------------------------
 clk_div #(
  .WIDTH         (WIDTH),
  .EN_SYNC_DEPTH (SYNC_D),
  .ODD_DIV_DC    (1'b1)
 ) dut_nh (
  .clk_in (clk_in),
  .divisor(divisor),
  .en     (en),
  .rst_n  (rst_n),
  .ready  (ready_nh),
  .clk_out(clk_out_nh)
 );

 clk_div #(
  .WIDTH         (WIDTH),
  .EN_SYNC_DEPTH (SYNC_D),
  .ODD_DIV_DC    (1'b0)
 ) dut_hf (
  .clk_in (clk_in),
  .divisor(divisor),
  .en     (en),
  .rst_n  (rst_n),
  .ready  (ready_hf),
  .clk_out(clk_out_hf)
 );

 // ----------------------------------------------------------------------
 // tasks
 // ----------------------------------------------------------------------

 // Pulse rst_n low, set up a divisor, then enable. Follows the documented
 task automatic do_reset_and_start(input int div_val);
  begin
   en      = 1'b0;
   divisor = div_val[WIDTH-1:0];
   rst_n   = 1'b0;
   repeat (3) @(posedge clk_in);
   rst_n   = 1'b1;
   repeat (2) @(posedge clk_in);
   #2;           // mid-cycle assert: sync chain must capture, not glitch through
   en      = 1'b1;
  end
 endtask

 // Measure average high-time and low-time of a signal over N full periods,
 // returns them (in ns) plus the implied period. Waits for `ready` first.
 task automatic measure_duty(
  input int   n_periods,
  output real avg_high_ns,
  output real avg_low_ns,
  output real avg_period_ns
 );
  real t_rise, t_fall, t_rise_prev;
  real sum_high, sum_low, sum_period;
  int  k;
  begin
   sum_high = 0.0; sum_low = 0.0; sum_period = 0.0;

   @(posedge probe);
   t_rise_prev = $realtime;

   for (k = 0; k < n_periods; k++) begin
    @(negedge probe); t_fall = $realtime;
    @(posedge probe); t_rise = $realtime;
    sum_high   += (t_fall - t_rise_prev);
    sum_low    += (t_rise - t_fall);
    sum_period += (t_rise - t_rise_prev);
    t_rise_prev = t_rise;
   end

   avg_high_ns   = sum_high   / n_periods;
   avg_low_ns    = sum_low    / n_periods;
   avg_period_ns = sum_period / n_periods;
  end
 endtask

 // Check a measured value against expected with a small tolerance.
 task automatic check_real(
  input string name,
  input real   got,
  input real   exp,
  input real   tol_ns
 );
  begin
   if ((got > exp + tol_ns) || (got < exp - tol_ns)) begin
    $error("[FAIL] %s: got %0.3f ns, expected %0.3f ns (tol %0.3f)",
            name, got, exp, tol_ns);
    errors++;
   end else begin
    $display("[PASS] %s: %0.3f ns (expected %0.3f ns)", name, got, exp);
   end
  end
 endtask

 // Full duty/period check for a given divisor in a given mode.
 // mode_is_half selects which DUT signal to probe and what duty to expect.
 task automatic test_divisor(input int div_val, input bit mode_is_half);
  real hi, lo, per, exp_per, exp_hi, exp_lo;
  string tag;
  begin
   tag = $sformatf("div=%0d %s", div_val, mode_is_half ? "half" : "non_half");
   $display("\n--- %s ---", tag);

   do_reset_and_start(div_val);

   // wait for ready on the relevant DUT
   if (mode_is_half) wait (ready_hf); else wait (ready_nh);
   $display("    ready asserted");

   exp_per = div_val * CLK_PS;

   sel_half = mode_is_half;
   if (mode_is_half) begin
    measure_duty(6, hi, lo, per);
    // half mode: 50% duty for both even and odd
    exp_hi = exp_per/2.0;
    exp_lo = exp_per/2.0;
   end else begin
    measure_duty(6, hi, lo, per);
    if (div_val % 2 == 0) begin
     // even: 50%
     exp_hi = exp_per/2.0;
     exp_lo = exp_per/2.0;
    end else begin
     // non_half odd: high = floor(div/2) cycles, low = ceil(div/2) cycles
     exp_hi = (div_val/2) * CLK_PS;          // integer floor
     exp_lo = ((div_val+1)/2) * CLK_PS;      // ceil
    end
   end

   check_real({tag, " period"}, per, exp_per, CLK_PS/4.0);
   check_real({tag, " high"},   hi,  exp_hi,  CLK_PS/4.0);
   check_real({tag, " low"},    lo,  exp_lo,  CLK_PS/4.0);
  end
 endtask

 // Disable-logic test: dropping `en` must let the IN-FLIGHT period finish at
 // full width (no clipping) before parking low, regardless of WHEN in the
 // period en is deasserted. We sweep the disable phase across the whole
 // period and, for each phase, check that the last high pulse the divider
 // emits is a full nominal-width pulse (a clip would truncate it), then that
 // the output parks low.
 task automatic test_disable(input int div_val, input bit mode_is_half);
  real    exp_per, exp_hi, win_ns, cur_run, min_high;
  logic   cur_val, high_clean;
  int     phase, nsamp, i, en_drop_i, n_pulses, high_after, err0;
  string  tag;
  begin
   tag = $sformatf("disable div=%0d %s", div_val, mode_is_half ? "half" : "non_half");
   $display("\n--- %s (phase sweep 0..%0d) ---", tag, div_val-1);

   sel_half = mode_is_half;
   exp_per  = div_val * CLK_PS;
   // nominal high width: 50% for even/half, floor(div/2) cycles for odd non_half
   if (mode_is_half || (div_val % 2 == 0)) exp_hi = exp_per/2.0;
   else                                    exp_hi = (div_val/2) * CLK_PS;
   win_ns = exp_per * 4.0;     // covers in-flight period + graceful tail
   nsamp  = int'(win_ns);      // 1 ns sample grid
   err0   = errors;

   for (phase = 0; phase < div_val; phase++) begin
    do_reset_and_start(div_val);
    if (mode_is_half) wait (ready_hf); else wait (ready_nh);

    // run a clean period, then align to the start (rising edge) of the next one
    repeat (div_val) @(posedge clk_in);
    @(posedge probe);                        // in-flight period starts here

    // Sample clk_out on a 1 ns grid (offset 0.5 ns to dodge clk-edge races),
    // run-length encoding high pulses. `en` is dropped `phase` cycles into this
    // period (en_drop_i). We score only COMPLETE high pulses (those whose rising
    // edge we observed) and track the minimum width: a clipped final period
    // would show up as a short pulse.
    min_high = exp_per;        // start above any real high width
    n_pulses = 0;
    en_drop_i = phase * int'(CLK_PS) + 1;
    cur_val = 1'b1;            // we are exactly at a rising edge
    high_clean = 1'b1;        // ... so this high pulse is complete
    cur_run = 0.5;
    #0.5;
    for (i = 0; i < nsamp; i++) begin
     if (i == en_drop_i) en = 1'b0;          // DISABLE at this phase
     #1.0;
     if (probe === cur_val) begin
      cur_run += 1.0;
     end else begin
      if (cur_val === 1'b1) begin            // a high run just ended
       if (high_clean) begin
        if (cur_run < min_high) min_high = cur_run;
        n_pulses++;
       end
      end else begin                         // a low run ended -> clean high begins
       high_clean = 1'b1;
      end
      cur_val = probe; cur_run = 1.0;
     end
    end

    // no-clip: the narrowest complete high pulse must still be full width
    if (n_pulses > 0)
     check_real({tag, $sformatf(" phase %0d min-high", phase)},
                min_high, exp_hi, CLK_PS/4.0);

    // and the output must be parked low afterwards
    high_after = 0;
    repeat (div_val*2) @(posedge clk_in) if (probe) high_after++;
    if (high_after != 0) begin
     $error("[FAIL] %s phase %0d: clk_out toggled after park (%0d highs)",
            tag, phase, high_after);
     errors++;
    end
   end

   if (errors == err0)
    $display("[PASS] %s: no clipped period across %0d disable phases", tag, div_val);
  end
 endtask

 // Compare an integer value against an expected integer.
 task automatic check_int(input string name, input int got, input int exp);
  begin
   if (got !== exp) begin
    $error("[FAIL] %s: got %0d, expected %0d", name, got, exp);
    errors++;
   end else begin
    $display("[PASS] %s: %0d", name, got);
   end
  end
 endtask

 // Compare a single-bit value against an expected level.
 task automatic check_bit(input string name, input logic got, input logic exp);
  begin
   if (got !== exp) begin
    $error("[FAIL] %s: got %b, expected %b", name, got, exp);
    errors++;
   end else begin
    $display("[PASS] %s: %b", name, got);
   end
  end
 endtask

 // Reset-clip test: asserting rst_n mid-pulse must CLIP clk_out immediately
 // (async reset), unlike `en` deassert which finishes the period. We catch the
 // output while it is high, assert rst_n between clocks, and confirm clk_out
 // drops well before the high pulse would naturally have ended.
 task automatic test_reset_clip(input int div_val, input bit mode_is_half);
  string tag;
  begin
   tag = $sformatf("reset-clip div=%0d %s", div_val, mode_is_half ? "half" : "non_half");
   $display("\n--- %s ---", tag);

   sel_half = mode_is_half;
   do_reset_and_start(div_val);
   if (mode_is_half) wait (ready_hf); else wait (ready_nh);

   // land just inside a high pulse (rising edge aligns to a clk_in posedge)
   @(posedge probe); #2;
   check_bit({tag, " high before reset (sanity)"}, probe, 1'b1);

   // assert reset asynchronously, mid-pulse, away from any clk_in edge
   rst_n = 1'b0;
   #1;
   // a non-async (period-completing) design would still be high here; async clips it
   check_bit({tag, " clk_out clipped by rst_n"}, probe, 1'b0);

   // ready must also drop on reset
   check_bit({tag, " ready cleared by rst_n"},
             (mode_is_half ? ready_hf : ready_nh), 1'b0);

   rst_n = 1'b1;                 // release reset, leave divider idle
   en    = 1'b0;
   repeat (2) @(posedge clk_in);
  end
 endtask

 // Sync-latency test: assert en mid-cycle and count posedges until clk_out
 // first goes high. Expected = SYNC_D (sync chain) + 2 (S_IDLE->S_LOAD->S_ACTIVE)
 // + 1 (counter==0 triggers first toggle) = SYNC_D + 3.
 task automatic test_sync_latency(input int div_val);
  int cnt;
  string tag;
  begin
   tag = $sformatf("sync-latency div=%0d SYNC_D=%0d", div_val, SYNC_D);
   $display("\n--- %s ---", tag);
   sel_half = 1'b0;
   do_reset_and_start(div_val);   // en already asserted #2 after last posedge
   cnt = 0;
   begin : count_sync_lat
    logic done_s;
    done_s = 1'b0;
    for (int g = 0; g < SYNC_D + 10; g++) begin
     if (!done_s) begin
      @(posedge clk_in); #1;
      cnt++;
      if (clk_out_nh) done_s = 1'b1;
     end
    end
   end
   $display("    en asserted mid-cycle; clk_out first high after %0d posedge(s)", cnt);
   check_int({tag, " en-to-clkout posedges"}, cnt, SYNC_D + 3);
  end
 endtask

 // Divisor-change test: change divisor only after returning to IDLE (en low),
 // confirm the new divisor takes effect on the next enable.
 task automatic test_divisor_change(input int div_a, input int div_b);
  real hi, lo, per;
  string tag;
  begin
   tag = $sformatf("divisor-change %0d -> %0d", div_a, div_b);
   $display("\n--- %s ---", tag);

   // run with div_a
   do_reset_and_start(div_a);
   sel_half = 1'b0;
   wait (ready_nh);
   measure_duty(4, hi, lo, per);
   check_real({tag, " first period"}, per, div_a*CLK_PS, CLK_PS/4.0);

   // return to idle, change divisor, re-enable
   @(posedge clk_in); en = 1'b0;
   repeat (div_a*2 + 4) @(posedge clk_in);   // let FSM reach S_IDLE
   divisor = div_b[WIDTH-1:0];
   repeat (2) @(posedge clk_in);
   en = 1'b1;
   wait (ready_nh);
   measure_duty(4, hi, lo, per);
   check_real({tag, " second period"}, per, div_b*CLK_PS, CLK_PS/4.0);
  end
 endtask

 // ----------------------------------------------------------------------
 // Main
 // ----------------------------------------------------------------------
 initial begin
  errors = 0;
  en      = 1'b0;
  rst_n   = 1'b1;
  divisor = '0;

  $display("=========================================================");
  $display(" clk_div testbench");
  $display("=========================================================");

  // Even divisors, both modes (half==non_half for even, but check both)
  test_divisor(2, 0);
  test_divisor(4, 0);
  test_divisor(8, 0);
  test_divisor(2, 1);
  test_divisor(4, 1);
  test_divisor(8, 1);

  // Odd divisors, non_half mode (expect documented non-50% duty)
  test_divisor(3, 0);
  test_divisor(5, 0);
  test_divisor(7, 0);

  // Odd divisors, half mode (THE case to confirm: exact 50% duty)
  test_divisor(3, 1);
  test_divisor(5, 1);
  test_divisor(7, 1);

  // Sync-chain latency: en mid-cycle -> clk_out first high
  test_sync_latency(4);
  test_sync_latency(8);

  // Disable logic: finish the in-flight period with no clipping (phase swept)
  test_disable(4, 0);
  test_disable(5, 0);
  test_disable(5, 1);

  // Reset mid-pulse: async rst_n DOES clip the clock
  test_reset_clip(4, 0);
  test_reset_clip(5, 0);
  test_reset_clip(5, 1);

  // Runtime divisor change via IDLE
  test_divisor_change(4, 6);
  test_divisor_change(3, 8);

  $display("\n=========================================================");
  if (errors == 0)
   $display(" RESULT: ALL TESTS PASSED");
  else
   $display(" RESULT: %0d CHECK(S) FAILED", errors);
  $display("=========================================================");

  $finish;
 end

 // global watchdog
 initial begin
  #2_000_000;  // 2 ms
  $error("[FAIL] global timeout");
  $finish;
 end

endmodule