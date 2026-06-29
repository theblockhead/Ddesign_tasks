// -----------------------------------------------------------------------------
// Testbench : tb_clk_div_top
// Purpose   : tests clk_div_top across ACTIVE_HIGH and ACTIVE_LOW reset modes:
//             - even divisors (2,4,8)            : exact 50% duty, clean stop
//             - odd divisors, half mode (3,5,7)  : exact 50% duty
//             - odd divisors, non_half mode       : documented non-50% duty
//             - disable logic (en deassert)      : finishes in-flight period
//             - reset mid-period                 : async reset DOES clip clk_out
//             - divisor change via S_IDLE        : latch only samples in S_LOAD
//             - ready behaviour                  : asserts on first real edge
//             - reset polarity isolation         : wrong-polarity reset has no effect
//
// Four DUT instances are held live simultaneously:
//   dut_ah_nh  ACTIVE_HIGH=1, ODD_DIV_DC=1
//   dut_ah_hf  ACTIVE_HIGH=1, ODD_DIV_DC=0
//   dut_al_nh  ACTIVE_HIGH=0, ODD_DIV_DC=1
//   dut_al_hf  ACTIVE_HIGH=0, ODD_DIV_DC=0
// All share clk_in / en / divisor / rst / rst_n.  sel_ah and sel_half
// mux the probe wire and ready_probe to the DUT under test.
// -----------------------------------------------------------------------------

module tb_clk_div_top;

 localparam int  MAX_DIV  = 128;
 localparam int  WIDTH    = $clog2(MAX_DIV);
 localparam int  SYNC_D   = 2;
 localparam real CLK_PS   = 10.0;
 localparam real CLK_HALF = CLK_PS / 2.0;

 // shared stimulus
 logic             clk_in;
 logic             rst;    // active-high; wired to ah DUTs internally
 logic             rst_n;  // active-low;  wired to al DUTs internally
 logic             en;
 logic [WIDTH-1:0] divisor;

 // DUT outputs: (ah/al) x (non-half/half)
 wire ready_ah_nh, clk_out_ah_nh;
 wire ready_ah_hf, clk_out_ah_hf;
 wire ready_al_nh, clk_out_al_nh;
 wire ready_al_hf, clk_out_al_hf;

 bit sel_ah;    // 1 = probe ah DUTs, 0 = probe al DUTs
 bit sel_half;  // 1 = probe half-mode DUT, 0 = non-half

 wire probe = sel_ah ? (sel_half ? clk_out_ah_hf : clk_out_ah_nh)
                     : (sel_half ? clk_out_al_hf : clk_out_al_nh);

 wire ready_probe = sel_ah ? (sel_half ? ready_ah_hf : ready_ah_nh)
                           : (sel_half ? ready_al_hf : ready_al_nh);

 int errors;

 // -------------------------------------------------------------------------
 // Clock
 // -------------------------------------------------------------------------
 initial clk_in = 1'b0;
 always #(CLK_HALF) clk_in = ~clk_in;

 initial begin
  $dumpfile("tb_clk_div_top.vcd");
  $dumpvars(0, tb_clk_div_top);
  `ifdef XCELIUM
   $shm_open("tb_clk_div_top.shm");
   $shm_probe("AS");
  `endif
 end

 // -------------------------------------------------------------------------
 // DUTs — all four receive both rst and rst_n; each routes only the polarity
 // that matches its ACTIVE_HIGH parameter inside the generate block
 // -------------------------------------------------------------------------
 clk_div_top #(
  .WIDTH(WIDTH), .EN_SYNC_DEPTH(SYNC_D), .ODD_DIV_DC(1'b1), .ACTIVE_HIGH(1'b1)
 ) dut_ah_nh (
  .clk_in(clk_in), .divisor(divisor), .en(en),
  .rst(rst), .rst_n(rst_n),
  .ready(ready_ah_nh), .clk_out(clk_out_ah_nh)
 );

 clk_div_top #(
  .WIDTH(WIDTH), .EN_SYNC_DEPTH(SYNC_D), .ODD_DIV_DC(1'b0), .ACTIVE_HIGH(1'b1)
 ) dut_ah_hf (
  .clk_in(clk_in), .divisor(divisor), .en(en),
  .rst(rst), .rst_n(rst_n),
  .ready(ready_ah_hf), .clk_out(clk_out_ah_hf)
 );

 clk_div_top #(
  .WIDTH(WIDTH), .EN_SYNC_DEPTH(SYNC_D), .ODD_DIV_DC(1'b1), .ACTIVE_HIGH(1'b0)
 ) dut_al_nh (
  .clk_in(clk_in), .divisor(divisor), .en(en),
  .rst(rst), .rst_n(rst_n),
  .ready(ready_al_nh), .clk_out(clk_out_al_nh)
 );

 clk_div_top #(
  .WIDTH(WIDTH), .EN_SYNC_DEPTH(SYNC_D), .ODD_DIV_DC(1'b0), .ACTIVE_HIGH(1'b0)
 ) dut_al_hf (
  .clk_in(clk_in), .divisor(divisor), .en(en),
  .rst(rst), .rst_n(rst_n),
  .ready(ready_al_hf), .clk_out(clk_out_al_hf)
 );

 // -------------------------------------------------------------------------
 // Tasks
 // -------------------------------------------------------------------------

 // Reset the selected polarity and start the divider with div_val.
 task automatic do_reset_and_start(input int div_val, input bit mode_is_ah);
  begin
   en      = 1'b0;
   divisor = div_val[WIDTH-1:0];
   if (mode_is_ah) begin
    rst   = 1'b1;
    rst_n = 1'b1;          // al inactive
    repeat (3) @(posedge clk_in);
    rst   = 1'b0;
   end else begin
    rst   = 1'b0;          // ah inactive
    rst_n = 1'b0;
    repeat (3) @(posedge clk_in);
    rst_n = 1'b1;
   end
   repeat (2) @(posedge clk_in);
   #2;                      // mid-cycle assert so sync chain must capture it
   en = 1'b1;
  end
 endtask

 // Measure average high/low/period of `probe` over n_periods full cycles.
 task automatic measure_duty(
  input  int   n_periods,
  output real  avg_high_ns,
  output real  avg_low_ns,
  output real  avg_period_ns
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

 task automatic check_real(input string name, input real got, input real exp, input real tol_ns);
  begin
   if ((got > exp + tol_ns) || (got < exp - tol_ns)) begin
    $error("[FAIL] %s: got %0.3f ns, expected %0.3f ns (tol %0.3f)", name, got, exp, tol_ns);
    errors++;
   end else begin
    $display("[PASS] %s: %0.3f ns (expected %0.3f ns)", name, got, exp);
   end
  end
 endtask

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

 // Full duty/period check for a given divisor, ODD_DIV_DC mode, and reset polarity.
 task automatic test_divisor(input int div_val, input bit mode_is_half, input bit mode_is_ah);
  real hi, lo, per, exp_per, exp_hi, exp_lo;
  string tag;
  begin
   tag = $sformatf("div=%0d %s %s", div_val,
                   mode_is_half ? "half"    : "non_half",
                   mode_is_ah   ? "ah(rst)" : "al(rst_n)");
   $display("\n--- %s ---", tag);

   sel_ah   = mode_is_ah;
   sel_half = mode_is_half;
   do_reset_and_start(div_val, mode_is_ah);
   wait (ready_probe);
   $display("    ready asserted");

   exp_per = div_val * CLK_PS;
   measure_duty(6, hi, lo, per);

   if (mode_is_half || (div_val % 2 == 0)) begin
    exp_hi = exp_per / 2.0;
    exp_lo = exp_per / 2.0;
   end else begin
    exp_hi = (div_val / 2)       * CLK_PS;   // floor
    exp_lo = ((div_val + 1) / 2) * CLK_PS;   // ceil
   end

   check_real({tag, " period"}, per, exp_per, CLK_PS / 4.0);
   check_real({tag, " high"},   hi,  exp_hi,  CLK_PS / 4.0);
   check_real({tag, " low"},    lo,  exp_lo,  CLK_PS / 4.0);
  end
 endtask

 // Disable-logic test: en deassert must let the in-flight period finish at
 // full width (no clipping) before parking low. Phase swept across the period.
 task automatic test_disable(input int div_val, input bit mode_is_half, input bit mode_is_ah);
  real    exp_per, exp_hi, win_ns, cur_run, min_high;
  logic   cur_val, high_clean;
  int     phase, nsamp, i, en_drop_i, n_pulses, high_after, err0;
  string  tag;
  begin
   tag = $sformatf("disable div=%0d %s %s", div_val,
                   mode_is_half ? "half"    : "non_half",
                   mode_is_ah   ? "ah(rst)" : "al(rst_n)");
   $display("\n--- %s (phase sweep 0..%0d) ---", tag, div_val - 1);

   sel_ah   = mode_is_ah;
   sel_half = mode_is_half;
   exp_per  = div_val * CLK_PS;
   if (mode_is_half || (div_val % 2 == 0)) exp_hi = exp_per / 2.0;
   else                                    exp_hi = (div_val / 2) * CLK_PS;
   win_ns = exp_per * 4.0;
   nsamp  = int'(win_ns);
   err0   = errors;

   for (phase = 0; phase < div_val; phase++) begin
    do_reset_and_start(div_val, mode_is_ah);
    wait (ready_probe);

    repeat (div_val) @(posedge clk_in);
    @(posedge probe);

    min_high   = exp_per;
    n_pulses   = 0;
    en_drop_i  = phase * int'(CLK_PS) + 1;
    cur_val    = 1'b1;
    high_clean = 1'b1;
    cur_run    = 0.5;
    #0.5;
    for (i = 0; i < nsamp; i++) begin
     if (i == en_drop_i) en = 1'b0;
     #1.0;
     if (probe === cur_val) begin
      cur_run += 1.0;
     end else begin
      if (cur_val === 1'b1) begin
       if (high_clean) begin
        if (cur_run < min_high) min_high = cur_run;
        n_pulses++;
       end
      end else begin
       high_clean = 1'b1;
      end
      cur_val = probe; cur_run = 1.0;
     end
    end

    if (n_pulses > 0)
     check_real({tag, $sformatf(" phase %0d min-high", phase)},
                min_high, exp_hi, CLK_PS / 4.0);

    high_after = 0;
    repeat (div_val * 2) @(posedge clk_in) if (probe) high_after++;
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

 // Reset-clip test: asserting reset mid-pulse must clip clk_out immediately
 // (async), unlike en deassert which finishes the period.
 task automatic test_reset_clip(input int div_val, input bit mode_is_half, input bit mode_is_ah);
  string tag;
  begin
   tag = $sformatf("reset-clip div=%0d %s %s", div_val,
                   mode_is_half ? "half"    : "non_half",
                   mode_is_ah   ? "ah(rst)" : "al(rst_n)");
   $display("\n--- %s ---", tag);

   sel_ah   = mode_is_ah;
   sel_half = mode_is_half;
   do_reset_and_start(div_val, mode_is_ah);
   wait (ready_probe);

   @(posedge probe); #2;
   check_bit({tag, " high before reset (sanity)"}, probe, 1'b1);

   if (mode_is_ah) begin
    rst = 1'b1; #1;
    check_bit({tag, " clk_out clipped by rst"},  probe,       1'b0);
    check_bit({tag, " ready cleared by rst"},     ready_probe, 1'b0);
    rst = 1'b0;
   end else begin
    rst_n = 1'b0; #1;
    check_bit({tag, " clk_out clipped by rst_n"}, probe,       1'b0);
    check_bit({tag, " ready cleared by rst_n"},    ready_probe, 1'b0);
    rst_n = 1'b1;
   end

   en = 1'b0;
   repeat (2) @(posedge clk_in);
  end
 endtask

 // Sync-latency test: en mid-cycle → expected SYNC_D + 3 posedges to first high.
 task automatic test_sync_latency(input int div_val, input bit mode_is_ah);
  int cnt;
  string tag;
  begin
   tag = $sformatf("sync-latency div=%0d %s SYNC_D=%0d", div_val,
                   mode_is_ah ? "ah(rst)" : "al(rst_n)", SYNC_D);
   $display("\n--- %s ---", tag);
   sel_ah   = mode_is_ah;
   sel_half = 1'b0;
   do_reset_and_start(div_val, mode_is_ah);
   cnt = 0;
   begin : count_lat
    logic done_s;
    done_s = 1'b0;
    for (int g = 0; g < SYNC_D + 10; g++) begin
     if (!done_s) begin
      @(posedge clk_in); #1;
      cnt++;
      if (probe) done_s = 1'b1;
     end
    end
   end
   $display("    en asserted mid-cycle; clk_out first high after %0d posedge(s)", cnt);
   check_int({tag, " en-to-clkout posedges"}, cnt, SYNC_D + 3);
  end
 endtask

 // Divisor-change test: change divisor only after returning to IDLE (en low),
 // confirm the new divisor takes effect on the next enable.
 task automatic test_divisor_change(input int div_a, input int div_b, input bit mode_is_ah);
  real hi, lo, per;
  string tag;
  begin
   tag = $sformatf("divisor-change %0d->%0d %s", div_a, div_b,
                   mode_is_ah ? "ah(rst)" : "al(rst_n)");
   $display("\n--- %s ---", tag);

   sel_ah   = mode_is_ah;
   sel_half = 1'b0;
   do_reset_and_start(div_a, mode_is_ah);
   wait (ready_probe);
   measure_duty(4, hi, lo, per);
   check_real({tag, " first period"}, per, div_a * CLK_PS, CLK_PS / 4.0);

   @(posedge clk_in); en = 1'b0;
   repeat (div_a * 2 + 4) @(posedge clk_in);
   divisor = div_b[WIDTH-1:0];
   repeat (2) @(posedge clk_in);
   en = 1'b1;
   wait (ready_probe);
   measure_duty(4, hi, lo, per);
   check_real({tag, " second period"}, per, div_b * CLK_PS, CLK_PS / 4.0);
  end
 endtask

 // Isolation test: a running DUT must be unaffected by the wrong-polarity reset.
 //   ah DUT running  + rst_n pulsed low  → no disruption
 //   al DUT running  + rst   pulsed high → no disruption
 task automatic test_reset_isolation;
  real hi, lo, per;
  begin
   $display("\n--- reset isolation: wrong-polarity reset has no effect ---");

   // AH DUT active; assert rst_n low (should be ignored by ah DUT)
   sel_ah   = 1'b1;
   sel_half = 1'b0;
   do_reset_and_start(4, 1'b1);
   wait (ready_probe);
   @(posedge probe); #2;
   rst_n = 1'b0;                         // wrong polarity for ah DUT
   #1;
   check_bit("ah isolation: clk_out unaffected by rst_n", probe,       1'b1);
   check_bit("ah isolation: ready  unaffected by rst_n",  ready_probe, 1'b1);
   rst_n = 1'b1;
   measure_duty(4, hi, lo, per);
   check_real("ah isolation: period after rst_n pulse", per, 4 * CLK_PS, CLK_PS / 4.0);
   en = 1'b0;
   repeat (12) @(posedge clk_in);

   // AL DUT active; assert rst high (should be ignored by al DUT)
   sel_ah   = 1'b0;
   sel_half = 1'b0;
   do_reset_and_start(4, 1'b0);
   wait (ready_probe);
   @(posedge probe); #2;
   rst = 1'b1;                           // wrong polarity for al DUT
   #1;
   check_bit("al isolation: clk_out unaffected by rst",  probe,       1'b1);
   check_bit("al isolation: ready  unaffected by rst",   ready_probe, 1'b1);
   rst = 1'b0;
   measure_duty(4, hi, lo, per);
   check_real("al isolation: period after rst pulse", per, 4 * CLK_PS, CLK_PS / 4.0);
   en = 1'b0;
   repeat (12) @(posedge clk_in);
  end
 endtask

 // -------------------------------------------------------------------------
 // Main
 // -------------------------------------------------------------------------
 initial begin
  errors  = 0;
  rst     = 1'b0;
  rst_n   = 1'b1;
  en      = 1'b0;
  divisor = '0;

  $display("=========================================================");
  $display(" clk_div_top testbench");
  $display("=========================================================");

  // ---- ACTIVE_HIGH (rst) mode ----------------------------------------
  $display("\n========== ACTIVE_HIGH  rst  mode ==========");

  test_divisor(2, 0, 1); test_divisor(4, 0, 1); test_divisor(8, 0, 1);
  test_divisor(2, 1, 1); test_divisor(4, 1, 1); test_divisor(8, 1, 1);
  test_divisor(3, 0, 1); test_divisor(5, 0, 1); test_divisor(7, 0, 1);
  test_divisor(3, 1, 1); test_divisor(5, 1, 1); test_divisor(7, 1, 1);

  test_sync_latency(4, 1);
  test_sync_latency(8, 1);

  test_disable(4, 0, 1);
  test_disable(5, 0, 1);
  test_disable(5, 1, 1);

  test_reset_clip(4, 0, 1);
  test_reset_clip(5, 0, 1);
  test_reset_clip(5, 1, 1);

  test_divisor_change(4, 6, 1);
  test_divisor_change(3, 8, 1);

  // ---- ACTIVE_LOW (rst_n) mode ----------------------------------------
  $display("\n========== ACTIVE_LOW  rst_n  mode ==========");

  test_divisor(2, 0, 0); test_divisor(4, 0, 0); test_divisor(8, 0, 0);
  test_divisor(2, 1, 0); test_divisor(4, 1, 0); test_divisor(8, 1, 0);
  test_divisor(3, 0, 0); test_divisor(5, 0, 0); test_divisor(7, 0, 0);
  test_divisor(3, 1, 0); test_divisor(5, 1, 0); test_divisor(7, 1, 0);

  test_sync_latency(4, 0);
  test_sync_latency(8, 0);

  test_disable(4, 0, 0);
  test_disable(5, 0, 0);
  test_disable(5, 1, 0);

  test_reset_clip(4, 0, 0);
  test_reset_clip(5, 0, 0);
  test_reset_clip(5, 1, 0);

  test_divisor_change(4, 6, 0);
  test_divisor_change(3, 8, 0);

  // ---- Reset polarity isolation ----------------------------------------
  $display("\n========== Reset polarity isolation ==========");
  test_reset_isolation;

  $display("\n=========================================================");
  if (errors == 0)
   $display(" RESULT: ALL TESTS PASSED");
  else
   $display(" RESULT: %0d CHECK(S) FAILED", errors);
  $display("=========================================================");

  $finish;
 end

 // global watchdog (doubled vs tb_clk_div to cover 2× test count + isolation)
 initial begin
  #5_000_000;
  $error("[FAIL] global timeout");
  $finish;
 end

endmodule : tb_clk_div_top
