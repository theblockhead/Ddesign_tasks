// -----------------------------------------------------------------------------
// Testbench : tb_data_sync
// Author    : varshith
// Created   : 16-06-2026
// Description: Testbench for data_sync (parameterizable depth and reset polarity).
//
// Under `ifdef CX_SIMONLY the RTL uses a DEPTH+1-stage FF model (ff[0]→…→ff[DEPTH]).
// data_out is randomly tapped from ff[DEPTH-1] or ff[DEPTH] each clock to mimic
// variable CDC resolution time due to metastability.
//
// Propagation latency from data_in stable to data_out:
//   CX_SIMONLY : ∈ [DEPTH-1, DEPTH] cycles (cnt-1 where cnt counts from the capture edge)
//   Non-SIM  : exactly DEPTH cycles
// -----------------------------------------------------------------------------

module tb_data_sync;

 localparam time CLK_PERIOD_NS = 10;
 localparam int  WIDTH         = 8;
 localparam logic [WIDTH-1:0] DVAL = 8'hA5;

 logic clk;
 logic [3:0]       rst;
 logic [WIDTH-1:0] din  [3:0];
 wire  [WIDTH-1:0] dout [3:0];

 int errors = 0;
 int checks = 0;

 // ----------------------------------------------------------------------
 // DUTs: one per (DEPTH, RESET_POLARITY) combination
 //       RESET_POLARITY: 1'b1 = active-high rst, 1'b0 = active-low rst
 // ----------------------------------------------------------------------
 data_sync #(.WIDTH(WIDTH), .DEPTH(2), .RESET_POLARITY(1'b1)) dut_ah2 (
  .clk(clk), .rst(rst[0]), .data_in(din[0]), .data_out(dout[0]));
 data_sync #(.WIDTH(WIDTH), .DEPTH(3), .RESET_POLARITY(1'b1)) dut_ah3 (
  .clk(clk), .rst(rst[1]), .data_in(din[1]), .data_out(dout[1]));
 data_sync #(.WIDTH(WIDTH), .DEPTH(2), .RESET_POLARITY(1'b0)) dut_al2 (
  .clk(clk), .rst(rst[2]), .data_in(din[2]), .data_out(dout[2]));
 data_sync #(.WIDTH(WIDTH), .DEPTH(4), .RESET_POLARITY(1'b0)) dut_al4 (
  .clk(clk), .rst(rst[3]), .data_in(din[3]), .data_out(dout[3]));

 // ----------------------------------------------------------------------
 // Clock
 // ----------------------------------------------------------------------
 initial clk = 1'b0;
 always #(CLK_PERIOD_NS/2) clk = ~clk;

 initial begin
  $dumpfile("tb_data_sync.vcd");
  $dumpvars(0, tb_data_sync);
  `ifdef XCELIUM
   $shm_open("tb_data_sync.shm");
   $shm_probe("AS");
  `endif
 end

 // ----------------------------------------------------------------------
 // CX_SIMONLY: tap last FF of each DUT's DEPTH+1-stage chain: ff[DEPTH]
 // ----------------------------------------------------------------------
`ifdef CX_SIMONLY
 wire [WIDTH-1:0] dut_fflast [3:0];
 assign dut_fflast[0] = dut_ah2.ff[2];  // DEPTH=2
 assign dut_fflast[1] = dut_ah3.ff[3];  // DEPTH=3
 assign dut_fflast[2] = dut_al2.ff[2];  // DEPTH=2
 assign dut_fflast[3] = dut_al4.ff[4];  // DEPTH=4
`endif

 // ----------------------------------------------------------------------
 // Checkers
 // ----------------------------------------------------------------------
 task automatic check_data(input string name,
                            input logic [WIDTH-1:0] got,
                            input logic [WIDTH-1:0] exp);
  begin
   checks++;
   if (got !== exp) begin
    $error("[FAIL] %s: got %0h, expected %0h", name, got, exp);
    errors++;
   end else
    $display("[PASS] %s: %0h", name, got);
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

 // ----------------------------------------------------------------------
 // Per-config test sequence.
 //   idx       : which DUT (index into rst/din/dout)
 //   depth     : DEPTH parameter of that DUT
 //   rst_asrt  : asserted   level of rst for this polarity
 //   rst_deasrt: deasserted level
 // ----------------------------------------------------------------------
 task automatic run_config(input int idx, input int depth,
                            input logic rst_asrt, input logic rst_deasrt,
                            input string name);
  int cnt;
  begin
   $display("\n--- %s (depth=%0d) ---", name, depth);

   // 1) FILL: release rst, drive DVAL long enough to fill all stages
   rst[idx] = rst_deasrt;
   din[idx] = DVAL;
   repeat (depth + 2) @(posedge clk); #1;
   check_data({name, " idle: data_out=DVAL"}, dout[idx], DVAL);

   // 2) ASYNC RESET ASSERT: mid-cycle, no clock edge → data_out must clear immediately
   @(posedge clk); #2;
   rst[idx] = rst_asrt;
   #1;
   check_data({name, " async rst assert (no clk edge)"}, dout[idx], {WIDTH{1'b0}});

   // 3) HELD RESET: output stays 0 across several clocks
   repeat (depth + 2) @(posedge clk); #1;
   check_data({name, " held rst: data_out=0"}, dout[idx], {WIDTH{1'b0}});

   // 4) PROPAGATION LATENCY: release rst, flush chain, send DVAL, count posedges to output
   @(posedge clk); #1;
   rst[idx]  = rst_deasrt;
   din[idx]  = {WIDTH{1'b0}};
   repeat (depth + 2) @(posedge clk); #1;
   check_data({name, " post-rst flush: data_out=0"}, dout[idx], {WIDTH{1'b0}});

   @(posedge clk); #1;
   din[idx] = DVAL;
   cnt = 0;
   begin : count_prop
    logic done_p;
    done_p = 1'b0;
    for (int g = 0; g < 2*depth + 2; g++) begin
     if (!done_p) begin
      @(posedge clk); #1;
      cnt++;
      if (dout[idx] === DVAL) done_p = 1'b1;
     end
    end
   end
`ifdef CX_SIMONLY
   // cycle 0 (ff[0] capture) not counted; DEPTH+1 stages → delay ∈ [DEPTH-1, DEPTH]
   check_int_range({name, $sformatf(" propagation latency (cycles∈[%0d,%0d])", depth-1, depth)},
                   cnt - 1, depth - 1, depth);
`else
   check_int_range({name, " propagation latency (cycles)"}, cnt, depth, depth);
`endif

   // 5) ABORT IN-FLIGHT: assert rst while DVAL is propagating → output stays 0
   din[idx] = {WIDTH{1'b0}};
   repeat (depth + 2) @(posedge clk); #1;   // flush to 0

   @(posedge clk); #1;
   din[idx] = DVAL;                          // start propagation
   // wait depth-1 posedges: data fills ff[0..DEPTH-2] but not at output yet
   repeat (depth - 1) @(posedge clk); #1;
   check_data({name, " mid-prop: still 0 (in-flight)"}, dout[idx], {WIDTH{1'b0}});

   #2; rst[idx] = rst_asrt;                  // async mid-cycle assert
   #1;
   check_data({name, " mid-prop: async rst clears immediately"}, dout[idx], {WIDTH{1'b0}});
   din[idx] = {WIDTH{1'b0}};

   repeat (2) @(posedge clk); #1;            // without rst, DVAL would have arrived
   check_data({name, " mid-prop: held 0 (rst prevents DVAL)"}, dout[idx], {WIDTH{1'b0}});

   // cleanup
   @(posedge clk); #1;
   rst[idx] = rst_deasrt;
   din[idx]  = {WIDTH{1'b0}};
   repeat (depth + 2) @(posedge clk); #1;
  end
 endtask

 // ----------------------------------------------------------------------
 // Corner: STREAMING distinct values + full-bit transitions.
 //   The base test only ever drives a single value (DVAL). Here we push a
 //   sequence of distinct words — including adjacent all-ones/all-zeros pairs
 //   that flip every bit at once — and verify each settles at the output.
 //   This exercises:
 //     - back-to-back distinct data (no stuck/cross-coupled bits),
 //     - the CX_SIMONLY per-bit metastability model under maximum bit toggling
 //       (each settled word must still be coherent once data is stable).
 // ----------------------------------------------------------------------
 task automatic run_stream(input int idx, input int depth,
                            input logic rst_asrt, input logic rst_deasrt,
                            input string name);
  localparam int NSEQ = 8;
  logic [WIDTH-1:0] seq [NSEQ];
  begin
   $display("\n--- %s STREAM (depth=%0d) ---", name, depth);
   seq[0]=8'hA5; seq[1]=8'h5A; seq[2]=8'hFF; seq[3]=8'h00;
   seq[4]=8'h0F; seq[5]=8'hF0; seq[6]=8'hFF; seq[7]=8'h01;

   // clean start
   rst[idx] = rst_asrt;  din[idx] = {WIDTH{1'b0}};
   repeat (depth + 2) @(posedge clk); #1;
   @(posedge clk); #1;
   rst[idx] = rst_deasrt;
   repeat (depth + 2) @(posedge clk); #1;

   // drive each word, hold long enough to settle, then check it appears
   for (int k = 0; k < NSEQ; k++) begin
    @(posedge clk); #1;
    din[idx] = seq[k];
    repeat (depth + 2) @(posedge clk); #1;   // > max latency (DEPTH, +1 in CX_SIMONLY)
    check_data({name, $sformatf(" stream[%0d]=%02h settled", k, seq[k])},
               dout[idx], seq[k]);
   end

   // return to 0
   @(posedge clk); #1;
   din[idx] = {WIDTH{1'b0}};
   repeat (depth + 2) @(posedge clk); #1;
  end
 endtask

 // ----------------------------------------------------------------------
 // Corner: PER-CYCLE ORDERING (back-to-back distinct values, one per clock).
 //   run_config/run_stream only ever check a value that has already SETTLED —
 //   they never hold two DIFFERENT words in the chain at the same time, so a
 //   mis-indexed or skipped stage could still pass them.  Here we stream a run
 //   of DISTINCT values, one per clock, and require the output to reproduce the
 //   input stream shifted by EXACTLY `depth` cycles (out@t == ins[t-depth]).
 //   A swapped/dropped stage or a stuck bit would corrupt this alignment.
 //   Non-CX_SIMONLY only: the CX_SIMONLY random-tap model adds ±1-cycle jitter that
 //   breaks strict per-cycle alignment (covered instead by the meta-tap check).
 // ----------------------------------------------------------------------
`ifndef CX_SIMONLY
 task automatic run_order(input int idx, input int depth,
                           input logic rst_asrt, input logic rst_deasrt,
                           input string name);
  localparam int NS = 12;
  logic [WIDTH-1:0] ins [NS];
  int j;
  logic [WIDTH-1:0] exp;
  begin
   $display("\n--- %s ORDER (depth=%0d) ---", name, depth);
   for (int k = 0; k < NS; k++) ins[k] = WIDTH'(8'h10 + k);  // distinct, nonzero

   // clean start: chain flushed to 0
   rst[idx] = rst_asrt; din[idx] = {WIDTH{1'b0}};
   repeat (depth + 2) @(posedge clk); #1;
   @(posedge clk); #1;
   rst[idx] = rst_deasrt;
   repeat (depth + 2) @(posedge clk); #1;

   // stream the sequence; at slot t the output reflects ins[t-depth]
   for (int t = 0; t < NS + depth + 2; t++) begin
    @(posedge clk); #1;
    din[idx] = (t < NS) ? ins[t] : {WIDTH{1'b0}};
    j   = t - depth;
    exp = (j >= 0 && j < NS) ? ins[j] : {WIDTH{1'b0}};
    check_data({name, $sformatf(" order out@t=%0d == ins[%0d]", t, j)}, dout[idx], exp);
   end

   // return to 0
   @(posedge clk); #1;
   din[idx] = {WIDTH{1'b0}};
   repeat (depth + 2) @(posedge clk); #1;
  end
 endtask
`endif

 // ----------------------------------------------------------------------
 // CX_SIMONLY: Meta-tap check.
 //
 // Propagation latency counted from ff[0]'s capture edge (cycle 0, not counted):
 //   delay=DEPTH-1 (cnt=DEPTH)  : ff[DEPTH-1] tapped; data_out=DVAL
 //   delay=DEPTH   (cnt=DEPTH+1): ff[DEPTH] tapped; ff[DEPTH] still=0 at min-delay
 //                                point so data_out stays 0 one extra cycle
 //
 // When delay=DEPTH, confirm ff[DEPTH] was still 0 at cnt==DEPTH (the min-delay
 // point). If ff[DEPTH] already had DVAL there, both tap sources had new data
 // but output didn't update — that would be a bug.
 // ----------------------------------------------------------------------
`ifdef CX_SIMONLY
 task automatic run_meta_tap_check(input int idx, input int n_runs, input int depth,
                                    input logic rst_asrt, input logic rst_deasrt,
                                    input string name);
  int cnt, r, runs_min, runs_max;
  logic [WIDTH-1:0] fflast_at_mindelay;
  logic done_mc;
  begin
   $display("\n--- %s META TAP CHECK (%0d runs) ---", name, n_runs);
   runs_min = 0;
   runs_max = 0;

   for (r = 0; r < n_runs; r++) begin
    // flush chain to 0 via reset, then release and let chain settle
    rst[idx] = rst_asrt;
    din[idx] = {WIDTH{1'b0}};
    repeat (depth + 2) @(posedge clk); #1;
    @(posedge clk); #1;
    rst[idx] = rst_deasrt;
    repeat (depth + 2) @(posedge clk); #1;

    // present DVAL — captured on the next posedge
    @(posedge clk); #1;
    din[idx] = DVAL;

    // count posedges until dout=DVAL; depth+2 is the structural timeout
    // (cnt=depth+2 impossible: at cnt=depth+1 both ff[DEPTH-1] and ff[DEPTH] carry DVAL)
    cnt                = 0;
    done_mc            = 1'b0;
    fflast_at_mindelay = {WIDTH{1'b0}};
    for (int g = 0; g < depth + 2; g++) begin
     if (!done_mc) begin
      @(posedge clk); #1;
      cnt++;
      if (cnt == depth) fflast_at_mindelay = dut_fflast[idx];
      if (dout[idx] === DVAL) done_mc = 1'b1;
     end
    end

    checks++;
    if (!done_mc) begin
     $error("[FAIL] %s run %0d: propagation exceeded %0d cycles (cnt=%0d)",
            name, r, depth, cnt);
     errors++;
    end

    if (cnt == depth) begin
     runs_min++;                 // delay=depth-1: ff[DEPTH-1] tapped
    end else if (cnt == depth + 1) begin
     runs_max++;                 // delay=depth: ff[DEPTH] tapped; verify it held old value
     check_data(
      $sformatf("%s run%0d: fflast=0@min-delay (explains delay=%0d)", name, r, depth),
      fflast_at_mindelay, {WIDTH{1'b0}});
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
  // initial reset: AH asserted=1, AL asserted=0
  rst    = 4'b0011;   // {rst[3](AL),rst[2](AL),rst[1](AH),rst[0](AH)}
  din[0] = '0; din[1] = '0; din[2] = '0; din[3] = '0;
  repeat (4) @(posedge clk); #1;

  $display("=========================================================");
  $display(" data_sync testbench");
  $display("=========================================================");

  run_config(0, 2, 1'b1, 1'b0, "ACTIVE_HIGH depth2");
  run_config(1, 3, 1'b1, 1'b0, "ACTIVE_HIGH depth3");
  run_config(2, 2, 1'b0, 1'b1, "ACTIVE_LOW  depth2");
  run_config(3, 4, 1'b0, 1'b1, "ACTIVE_LOW  depth4");

  $display("\n========== STREAMING CORNER CASES ==========");
  run_stream(0, 2, 1'b1, 1'b0, "ACTIVE_HIGH depth2");
  run_stream(1, 3, 1'b1, 1'b0, "ACTIVE_HIGH depth3");
  run_stream(2, 2, 1'b0, 1'b1, "ACTIVE_LOW  depth2");
  run_stream(3, 4, 1'b0, 1'b1, "ACTIVE_LOW  depth4");

  // Strict per-cycle shift ordering (non-CX_SIMONLY: deterministic DEPTH shift).
`ifndef CX_SIMONLY
  $display("\n========== PER-CYCLE ORDERING CORNER ==========");
  run_order(0, 2, 1'b1, 1'b0, "ACTIVE_HIGH depth2");
  run_order(1, 3, 1'b1, 1'b0, "ACTIVE_HIGH depth3");
  run_order(2, 2, 1'b0, 1'b1, "ACTIVE_LOW  depth2");
  run_order(3, 4, 1'b0, 1'b1, "ACTIVE_LOW  depth4");
`endif

`ifdef CX_SIMONLY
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

 initial begin
  #200_000;
  $error("[FAIL] global timeout");
  $finish;
 end

endmodule
