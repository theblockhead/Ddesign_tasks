// -----------------------------------------------------------------------------
// Testbench : tb_prbs_gen
// Author    : varshith
// Created   : 02-07-2026
// Description: Testbench for prbs_gen (configurable-polynomial LFSR).
//
// Five DUT configurations, each using a primitive polynomial so the sequence
// is maximal length (period 2^WIDTH - 1):
//   dut0 : WIDTH=3, POLY=x^3+x^2+1     (3'h6),  XOR  -> period 7
//   dut1 : WIDTH=4, POLY=x^4+x^3+1     (4'hC),  XOR  -> period 15
//   dut2 : WIDTH=5, POLY=x^5+x^3+1     (5'h14), XOR  -> period 31
//   dut3 : WIDTH=7, POLY=x^7+x^6+1     (7'h60), XOR  -> period 127  (PRBS7)
//   dut4 : WIDTH=4, POLY=x^4+x^3+1     (4'hC),  XNOR, SEED=1 -> period 15
//
// Checks per DUT:
//   * reset loads SEED
//   * maximal-length period == 2^WIDTH - 1
//   * lock state never visited (all-zero for XOR, all-one for XNOR)
//   * serial_out always equals the state MSB
//   * balance: ones in the serial stream over one period
//       = 2^(WIDTH-1)   (XOR)   /   2^(WIDTH-1)-1 (XNOR)
//   * en=0 holds the state
// -----------------------------------------------------------------------------

module tb_prbs_gen;

 localparam time CLK_PERIOD_NS = 10;
 localparam int  NDUT          = 5;
 localparam int  NCYC          = 130;   // >= longest period under test (127)

 logic clk;
 logic rst;
 logic en;

 // per-DUT observation
 wire [2:0] p0;  wire s0;
 wire [3:0] p1;  wire s1;
 wire [4:0] p2;  wire s2;
 wire [6:0] p3;  wire s3;
 wire [3:0] p4;  wire s4;

 int errors = 0;
 int checks = 0;

 // config tables (indexed by DUT)
 int WVEC   [NDUT];
 int SEEDV  [NDUT];
 int EXPPER [NDUT];   // expected period
 int EXPONE [NDUT];   // expected ones-per-period in the serial stream
 int LOCKV  [NDUT];   // forbidden lock state

 initial begin
  // WVEC / SEEDV / EXPPER / EXPONE / LOCKV per DUT (element-wise: Icarus has no
  // whole-array assignment). EXPONE = 2^(W-1) for XOR, 2^(W-1)-1 for XNOR.
  WVEC[0]=3; SEEDV[0]=7;   EXPPER[0]=7;   EXPONE[0]=4;  LOCKV[0]=0;
  WVEC[1]=4; SEEDV[1]=15;  EXPPER[1]=15;  EXPONE[1]=8;  LOCKV[1]=0;
  WVEC[2]=5; SEEDV[2]=31;  EXPPER[2]=31;  EXPONE[2]=16; LOCKV[2]=0;
  WVEC[3]=7; SEEDV[3]=127; EXPPER[3]=127; EXPONE[3]=64; LOCKV[3]=0;
  WVEC[4]=4; SEEDV[4]=1;   EXPPER[4]=15;  EXPONE[4]=7;  LOCKV[4]=15;
 end

 // sampled histories: st[d][k] = state, sr[d][k] = serial bit
 int st [NDUT][0:NCYC];
 int sr [NDUT][0:NCYC];

 // ----------------------------------------------------------------------
 // DUTs
 // ----------------------------------------------------------------------
 prbs_gen #(.WIDTH(3), .POLY(3'h6),  .SEED(3'h7),  .INV(1'b0)) dut0 (.clk(clk), .rst(rst), .en(en), .prbs(p0), .serial_out(s0));
 prbs_gen #(.WIDTH(4), .POLY(4'hC),  .SEED(4'hF),  .INV(1'b0)) dut1 (.clk(clk), .rst(rst), .en(en), .prbs(p1), .serial_out(s1));
 prbs_gen #(.WIDTH(5), .POLY(5'h14), .SEED(5'h1F), .INV(1'b0)) dut2 (.clk(clk), .rst(rst), .en(en), .prbs(p2), .serial_out(s2));
 prbs_gen #(.WIDTH(7), .POLY(7'h60), .SEED(7'h7F), .INV(1'b0)) dut3 (.clk(clk), .rst(rst), .en(en), .prbs(p3), .serial_out(s3));
 prbs_gen #(.WIDTH(4), .POLY(4'hC),  .SEED(4'h1),  .INV(1'b1)) dut4 (.clk(clk), .rst(rst), .en(en), .prbs(p4), .serial_out(s4));

 // ----------------------------------------------------------------------
 // Clock
 // ----------------------------------------------------------------------
 initial clk = 1'b0;
 always #(CLK_PERIOD_NS/2) clk = ~clk;

 // ----------------------------------------------------------------------
 // Waveform dump
 // ----------------------------------------------------------------------
 initial begin
  $dumpfile("tb_prbs_gen.vcd");
  $dumpvars(0, tb_prbs_gen);
  `ifdef XCELIUM
   $shm_open("tb_prbs_gen.shm");
   $shm_probe("AS");
  `endif
 end

 // snapshot every DUT's outputs into the history arrays at index k
 task automatic snap(input int k);
  begin
   st[0][k] = p0; sr[0][k] = s0;
   st[1][k] = p1; sr[1][k] = s1;
   st[2][k] = p2; sr[2][k] = s2;
   st[3][k] = p3; sr[3][k] = s3;
   st[4][k] = p4; sr[4][k] = s4;
  end
 endtask

 // ----------------------------------------------------------------------
 // Main
 // ----------------------------------------------------------------------
 initial begin
  int period, ones, d, k, lock_hit, msb_bad;

  $display("=========================================================");
  $display(" prbs_gen testbench");
  $display("=========================================================");

  // reset (active-high), deasserted between edges to avoid a sample race
  en  = 1'b1;
  rst = 1'b1;
  repeat (3) @(posedge clk);
  #2 rst = 1'b0;

  // sample the seed state, then advance and sample NCYC cycles
  #1 snap(0);
  for (k = 1; k <= NCYC; k++) begin
   @(posedge clk); #1;
   snap(k);
  end

  // --- reset-load / seed check ---
  $display("\n--- seed load after reset ---");
  for (d = 0; d < NDUT; d++) begin
   checks++;
   if (st[d][0] !== SEEDV[d]) begin
    $error("[FAIL] dut%0d seed: got %0d expected %0d", d, st[d][0], SEEDV[d]); errors++;
   end else
    $display("[PASS] dut%0d seed = %0d", d, SEEDV[d]);
  end

  // --- per-DUT sequence checks ---
  for (d = 0; d < NDUT; d++) begin
   // maximal-length period: first return to SEED after k>0
   period = 0;
   for (k = 1; k <= NCYC; k++)
    if (period == 0 && st[d][k] == SEEDV[d]) period = k;

   checks++;
   if (period != EXPPER[d]) begin
    $error("[FAIL] dut%0d period: got %0d expected %0d", d, period, EXPPER[d]); errors++;
   end else
    $display("[PASS] dut%0d maximal-length period = %0d", d, period);

   // lock state must never be visited; serial_out must equal state MSB
   lock_hit = 0; msb_bad = 0; ones = 0;
   for (k = 0; k < period; k++) begin
    if (st[d][k] == LOCKV[d]) lock_hit = 1;
    if (sr[d][k] !== ((st[d][k] >> (WVEC[d]-1)) & 1)) msb_bad = 1;
    ones += sr[d][k];
   end

   checks++;
   if (lock_hit) begin
    $error("[FAIL] dut%0d visited lock state %0d", d, LOCKV[d]); errors++;
   end else
    $display("[PASS] dut%0d never entered lock state", d);

   checks++;
   if (msb_bad) begin
    $error("[FAIL] dut%0d serial_out != state MSB somewhere", d); errors++;
   end else
    $display("[PASS] dut%0d serial_out tracks state MSB", d);

   checks++;
   if (ones != EXPONE[d]) begin
    $error("[FAIL] dut%0d balance: %0d ones/period, expected %0d", d, ones, EXPONE[d]); errors++;
   end else
    $display("[PASS] dut%0d serial balance = %0d ones / %0d bits", d, ones, period);
  end

  // --- en=0 holds the state ---
  $display("\n--- en=0 holds state ---");
  begin
   int held0, held3;
   held0 = p0; held3 = p3;
   en = 1'b0;
   repeat (5) @(posedge clk); #1;
   checks++;
   if (p0 !== held0 || p3 !== held3) begin
    $error("[FAIL] state advanced while en=0 (dut0 %0d->%0d, dut3 %0d->%0d)",
           held0, p0, held3, p3); errors++;
   end else
    $display("[PASS] state frozen while en=0");
   en = 1'b1;
   @(posedge clk); #1;
   checks++;
   if (p0 === held0) begin
    $error("[FAIL] dut0 did not resume advancing after en=1"); errors++;
   end else
    $display("[PASS] sequence resumes after en=1");
  end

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
