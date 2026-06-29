
// -----------------------------------------------------------------------------
// Testbench : tb_timer
// Author    : varshith
// Created   : 04-06-2026
// Description: Testbench for down_counter_timer.
//
//   RTL behavior under test:
//     - Reset: count = 0, done = 0.
//     - load (level): count <= load_val on the next posedge. Clears done.
//     - Countdown is gated by start: while start is high (and load low)
//       count decrements every cycle until it reaches 0. While start is low
//       the counter freezes and holds count (pause/resume).
//     - done asserts when count is 0 or 1 (provided start is high and load
//       is low). Held while start stays high.
//     - !start clears done AND freezes the counter (count holds).
//     - btb runs require an explicit load before each start, since
//       count parks at 0 once the run completes.
//
// -----------------------------------------------------------------------------
module tb_timer;

localparam int WIDTH         = 8;
localparam time CLK_PERIOD_NS = 10;

logic             clk;
logic             rst_n;
logic             load;
logic [WIDTH-1:0] load_val;
logic             start;
logic             done;

int errors = 0;
int checks = 0;

down_counter_timer #(.WIDTH(WIDTH)) dut (
 .clk      (clk),
 .rst_n    (rst_n),
 .load     (load),
 .load_val (load_val),
 .start    (start),
 .done     (done)
);

// WIDTH=1 parameter boundary instance
logic       w1_load;
logic [0:0] w1_load_val;
logic       w1_start;
logic       w1_done;

down_counter_timer #(.WIDTH(1)) dut_w1 (
 .clk      (clk),
 .rst_n    (rst_n),
 .load     (w1_load),
 .load_val (w1_load_val),
 .start    (w1_start),
 .done     (w1_done)
);

// 100 MHz clock
initial clk = 1'b0;
always #(CLK_PERIOD_NS/2) clk = ~clk;

initial begin
 $dumpfile("tb_timer.vcd");
 $dumpvars(0, tb_timer);
 `ifdef XCELIUM
  $shm_open("tb_timer.shm");
  $shm_probe("AS");
 `endif
end

task automatic check(input logic exp, input string tag);
 checks++;
 if (done !== exp) begin
  $display("[%0t] FAIL (%s): done=%0b exp=%0b", $time, tag, done, exp);
  errors++;
 end
endtask


task automatic load_and_run(input int unsigned N,
       input int unsigned expected_cycles,
       input string       tag);
 int  cycles;
 bit  timed_out;
 cycles    = 0;
 timed_out = 1'b0;
 @(posedge clk); #1 load_val = N[WIDTH-1:0]; load = 1'b1;
 @(posedge clk); #1 load     = 1'b0;         start = 1'b1;
 while (!done && !timed_out) begin
  @(posedge clk);
  cycles++;
  #1;
  if (cycles > (1<<WIDTH) + 16) begin
   $display("[%0t] FAIL (%s): done never asserted (timeout)",
     $time, tag);
   errors++;
   timed_out = 1'b1;
  end
 end
 checks++;
 if (!timed_out && cycles !== expected_cycles) begin
  $display("[%0t] FAIL (%s): latency=%0d expected=%0d",
    $time, tag, cycles, expected_cycles);
  errors++;
 end
endtask

initial begin
 // ---- init / reset ----
 rst_n       = 1'b0;
 load        = 1'b0;
 load_val    = '0;
 start       = 1'b0;
 w1_load     = 1'b0;
 w1_load_val = 1'b0;
 w1_start    = 1'b0;
 repeat (2) @(posedge clk);
 #1 check(1'b0, "reset_done");
 @(posedge clk); #1 rst_n = 1'b1;

 // ---- basic latency: load_val = 3 -> 3-cycle latency ----
 load_and_run(3, 3, "lat_N3");

 // done stays high while start held (level)
 repeat (3) @(posedge clk); #1 check(1'b1, "done_level_held");

 // drop start -> done clears
 @(posedge clk); #1 start = 1'b0;
 @(posedge clk); #1 check(1'b0, "done_clears_on_!start");

 // ---- re-asserting start without load gives instant
 //      done because count is parked at 0 from the previous run.
 //      This documents the load-only-no-latch limitation. ----
 @(posedge clk); #1 start = 1'b1;
 @(posedge clk); #1 check(1'b1, "no_load_instant_done_post_park");
 @(posedge clk); #1 start = 1'b0;
 @(posedge clk); #1 check(1'b0, "ghost_done_clears");

 // ---- load_val = 1 boundary -> 1-cycle latency ----
 load_and_run(1, 1, "lat_N1");
 @(posedge clk); #1 start = 1'b0;
 @(posedge clk); #1 check(1'b0, "n1_clears");

 // ---- load_val = 0 corner -> 1-cycle latency (count==0 triggers done) ----
 load_and_run(0, 1, "lat_N0");
 @(posedge clk); #1 start = 1'b0;
 @(posedge clk); #1 check(1'b0, "n0_clears");

 // ---- pause / resume: dropping start mid-count freezes the counter----

 @(posedge clk); #1 load_val = 8'd6; load = 1'b1;   // arm count <= 6
 @(posedge clk); #1 load     = 1'b0; start = 1'b1;  // begin counting
 @(posedge clk); #1;                                // 6 -> 5
 @(posedge clk); #1 start    = 1'b0;                // 5 -> 4, then pause
 // counter frozen at 4 while start is low; done stays low
 repeat (3) @(posedge clk); #1 check(1'b0, "pause_done_low");
 @(posedge clk); #1 start    = 1'b1;                // resume from 4
 // remaining 4 -> 3 -> 2 -> 1 -> 0 takes 4 cycles (proves no drain)
 repeat (3) @(posedge clk);
 @(posedge clk); #1 check(1'b1, "resume_done");
 @(posedge clk); #1 start    = 1'b0;
 @(posedge clk); #1 check(1'b0, "resume_done_clears");

 // ---- pause + new load + resume: loading a new value while paused
 //      overrides the frozen count, so the next run uses the new
 //      load_val ----
 @(posedge clk); #1 load_val = 8'd6; load = 1'b1;   // arm count <= 6
 @(posedge clk); #1 load     = 1'b0; start = 1'b1;  // begin counting
 @(posedge clk); #1 start    = 1'b0;                // 6 -> 5, then pause
 @(posedge clk); #1 load_val = 8'd3; load = 1'b1;   // load new value (paused)
 @(posedge clk); #1 load     = 1'b0;                // count <= 3
 #1 check(1'b0, "pauseload_done_low");
 @(posedge clk); #1 start    = 1'b1;                // run new 3-cycle interval
 repeat (2) @(posedge clk);                         // 3 -> 2 -> 1
 @(posedge clk); #1 check(1'b1, "pauseload_done");  // 1 -> 0
 @(posedge clk); #1 start    = 1'b0;
 @(posedge clk); #1 check(1'b0, "pauseload_done_clears");

 // ---- active-count load priority: a load pulse overrides the in-flight
 //      countdown and the new value sets the next latency ----
 @(posedge clk); #1 load_val = 8'd5; load = 1'b1; start = 1'b1;
 @(posedge clk); #1 load     = 1'b0;
 @(posedge clk); #1;
 @(posedge clk); #1 load_val = 8'd2; load = 1'b1;
 @(posedge clk); #1 load     = 1'b0;
 #1 check(1'b0, "active_load_clears_done");
 @(posedge clk); #1 check(1'b0, "active_load_wait_1");
 @(posedge clk); #1 check(1'b1, "active_load_wait_2");
 @(posedge clk); #1 start    = 1'b0;
 @(posedge clk); #1 check(1'b0, "active_load_done_clears");

 // ---- load mid-run clears done & reloads while start held ----
 load_and_run(2, 2, "lat_N2");                 // done now high
 // pulse load with new load_val while start still high
 @(posedge clk); #1 load_val = 8'd5; load = 1'b1;
 @(posedge clk); #1 load     = 1'b0;           // count<=5, done<=0
 #1 check(1'b0, "done_cleared_by_load");
 // continue counting: 5 -> 4 -> 3 -> 2 -> 1 -> 0 over 5 cycles
 repeat (4) @(posedge clk);
 @(posedge clk); #1 check(1'b1, "done_after_reload_5cyc");
 @(posedge clk); #1 start = 1'b0;

 // ---- start gates the countdown: load N=4 with start low, wait
 //      several cycles - count must NOT advance while start is low
 //      (frozen). After asserting start it takes the full N cycles to
 //      done. Documents that start freezes the counter.
 @(posedge clk); #1 load_val = 8'd4; load = 1'b1; start = 1'b0;
 @(posedge clk); #1 load     = 1'b0;           // count<=4, start still 0
 repeat (5) @(posedge clk);                    // count stays frozen at 4
 @(posedge clk); #1 start = 1'b1;              // begin counting now
 // 4 -> 3 -> 2 -> 1 -> 0 over 4 cycles, done on the 4th
 repeat (3) @(posedge clk);
 @(posedge clk); #1 check(1'b1, "frozen_then_run_N4");
 @(posedge clk); #1 start = 1'b0;

 // ---- async reset mid-run ----
 @(posedge clk); #1 load_val = 8'd4; load = 1'b1;
 @(posedge clk); #1 load     = 1'b0; start = 1'b1;
 repeat (2) @(posedge clk);
 rst_n = 1'b0;                                  // async, off-clock
 @(posedge clk); #1 check(1'b0, "rst_clears_done");
 @(posedge clk); #1 rst_n = 1'b1; start = 1'b0;
 // count was reset to 0. Re-load and re-run.
 load_and_run(4, 4, "post_rst_run_N4");
 @(posedge clk); #1 start = 1'b0;

 // ---- max value: load 255 -> 255-cycle latency ----
 load_and_run(255, 255, "lat_Nmax");
 @(posedge clk); #1 start = 1'b0;

 // ---- restart gap using load (no drop start): with load to clear done
 //      and re-arm count, gap between two consecutive done assertions
 //      is exactly (1 + N) cycles - 1 load cycle + N countdown cycles.
 begin
  time         t_done1, t_done2;
  int unsigned gap_cycles;
  localparam int unsigned N = 4;

  // first run
  @(posedge clk); #1 load_val = N[WIDTH-1:0]; load = 1'b1;
  @(posedge clk); #1 load     = 1'b0; start = 1'b1;
  repeat (N - 1) @(posedge clk);
  @(posedge clk); #1;
  t_done1 = $time;
  check(1'b1, "gap_first_done");
  // re-arm with load while keeping start high
  load = 1'b1;
  @(posedge clk); #1 load = 1'b0;
  // N cycles to next done
  repeat (N - 1) @(posedge clk);
  @(posedge clk); #1;
  t_done2 = $time;
  check(1'b1, "gap_second_done");
  gap_cycles = (t_done2 - t_done1) / CLK_PERIOD_NS;
  checks++;
  if (gap_cycles !== (1 + N)) begin
   $display("[%0t] FAIL (gap_1plusN): observed=%0d expected=%0d",
     $time, gap_cycles, 1 + N);
   errors++;
  end
  $display("[%0t] gap done1->done2 = %0d ns = %0d cycles (expect 1+N=%0d, N=%0d)",
    $time, t_done2 - t_done1, gap_cycles, 1 + N, N);
  @(posedge clk); #1 start = 1'b0;
 end

 // ---- WIDTH=1 parameter boundary instance ----
 // Exercises the 1-bit timer across many cycles: single-shot for both
 // load_val values, level-held done, three back-to-back runs (each
 // requires its own load), load mid-run reload, and a 1+N gap measurement.

 // load_val=0 -> 1-cycle done
 @(posedge clk); #1 w1_load_val = 1'b0; w1_load = 1'b1;
 @(posedge clk); #1 w1_load     = 1'b0; w1_start = 1'b1;
 @(posedge clk); #1;
 checks++;
 if (w1_done !== 1'b1) begin
  $display("[%0t] FAIL (w1_lv0_done): w1_done=%0b expected 1",
    $time, w1_done);
  errors++;
 end
 @(posedge clk); #1 w1_start = 1'b0;

 // load_val=1 -> 1-cycle done
 @(posedge clk); #1 w1_load_val = 1'b1; w1_load = 1'b1;
 @(posedge clk); #1 w1_load     = 1'b0; w1_start = 1'b1;
 @(posedge clk); #1;
 checks++;
 if (w1_done !== 1'b1) begin
  $display("[%0t] FAIL (w1_lv1_done): w1_done=%0b expected 1",
    $time, w1_done);
  errors++;
 end

 // done level-held: keep w1_start high for several cycles, done stays high
 for (int i = 0; i < 5; i++) begin
  @(posedge clk); #1;
  checks++;
  if (w1_done !== 1'b1) begin
   $display("[%0t] FAIL (w1_done_held i=%0d): w1_done=%0b expected 1",
     $time, i, w1_done);
   errors++;
  end
 end
 @(posedge clk); #1 w1_start = 1'b0;
 @(posedge clk); #1;
 checks++;
 if (w1_done !== 1'b0) begin
  $display("[%0t] FAIL (w1_done_clears): w1_done=%0b expected 0",
    $time, w1_done);
  errors++;
 end

 // three back-to-back runs, each with explicit load (no auto re-arm).
 //     Alternate load_val between 1 and 0 to exercise both branches.
 for (int run = 0; run < 3; run++) begin
  logic exp_lv;
  exp_lv = run[0];                          // 0,1,0
  @(posedge clk); #1 w1_load_val = exp_lv; w1_load = 1'b1;
  @(posedge clk); #1 w1_load     = 1'b0;   w1_start = 1'b1;
  @(posedge clk); #1;
  checks++;
  if (w1_done !== 1'b1) begin
   $display("[%0t] FAIL (w1_btb run=%0d lv=%0b): w1_done=%0b expected 1",
     $time, run, exp_lv, w1_done);
   errors++;
  end
  @(posedge clk); #1 w1_start = 1'b0;
 end

 //load mid-run: assert start with load_val=1, then while start is
 //     still high pulse load again - done must clear, count reloads,
 //     done fires again next cycle.
 @(posedge clk); #1 w1_load_val = 1'b1; w1_load = 1'b1;
 @(posedge clk); #1 w1_load     = 1'b0; w1_start = 1'b1;
 @(posedge clk); #1;                              // done now high
 checks++;
 if (w1_done !== 1'b1) begin
  $display("[%0t] FAIL (w1_pre_midload): w1_done=%0b expected 1",
    $time, w1_done);
  errors++;
 end
 // pulse load mid-run -> done<=0, count<=1
 @(posedge clk); #1 w1_load = 1'b1;
 @(posedge clk); #1 w1_load = 1'b0;
 #1;
 checks++;
 if (w1_done !== 1'b0) begin
  $display("[%0t] FAIL (w1_midload_clears): w1_done=%0b expected 0",
    $time, w1_done);
  errors++;
 end
 @(posedge clk); #1;                              // count was 1 -> done<=1
 checks++;
 if (w1_done !== 1'b1) begin
  $display("[%0t] FAIL (w1_midload_redone): w1_done=%0b expected 1",
    $time, w1_done);
  errors++;
 end
 @(posedge clk); #1 w1_start = 1'b0;

 // 1+N gap measurement for the 1-bit timer with N=1 -> expect 2 cycles.
 begin
  time t_d1, t_d2;
  int unsigned gap;
  @(posedge clk); #1 w1_load_val = 1'b1; w1_load = 1'b1;
  @(posedge clk); #1 w1_load     = 1'b0; w1_start = 1'b1;
  @(posedge clk); #1;
  t_d1 = $time;
  checks++;
  if (w1_done !== 1'b1) begin
   $display("[%0t] FAIL (w1_gap_d1): w1_done=%0b expected 1",
     $time, w1_done);
   errors++;
  end
  // re-arm via load (keep start high)
  w1_load = 1'b1;
  @(posedge clk); #1 w1_load = 1'b0;
  @(posedge clk); #1;
  t_d2 = $time;
  checks++;
  if (w1_done !== 1'b1) begin
   $display("[%0t] FAIL (w1_gap_d2): w1_done=%0b expected 1",
     $time, w1_done);
   errors++;
  end
  gap = (t_d2 - t_d1) / CLK_PERIOD_NS;
  checks++;
  if (gap !== 2) begin
   $display("[%0t] FAIL (w1_gap): observed=%0d expected=2", $time, gap);
   errors++;
  end
  $display("[%0t] w1 gap = %0d ns = %0d cycles (expect 1+N=2, N=1)",
    $time, t_d2 - t_d1, gap);
  @(posedge clk); #1 w1_start = 1'b0;
 end

 repeat (2) @(posedge clk);
 if (errors == 0)
  $display("[%0t] tb_timer: PASS (%0d checks)", $time, checks);
 else
  $display("[%0t] tb_timer: FAIL (%0d/%0d errors)",
    $time, errors, checks);
 $finish;
end

endmodule : tb_timer

