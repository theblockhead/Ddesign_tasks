// -----------------------------------------------------------------------------
// Testbench : tb_bin2gray
// Author    : varshith
// Created   : 24-06-2026
// Description: Testbench for bin2gray (combinational converter).
//
// Two DUT configurations:
//   dut0 : WIDTH=4   — the worked example
//   dut1 : WIDTH=8   — wider
//
// For each config the full bin range is swept and the result is checked two
// ways: (1) against the behavioural reference gray = bin ^ (bin>>1), and
// (2) the defining Gray property — consecutive codes differ in exactly one bit.
// -----------------------------------------------------------------------------

module tb_bin2gray;

 localparam int MAXW = 8;   // widest WIDTH under test (for the model vector)

 logic [3:0] bin0;  logic [3:0] g0;
 logic [7:0] bin1;  logic [7:0] g1;

 int errors = 0;
 int checks = 0;

 // ----------------------------------------------------------------------
 // DUTs
 // ----------------------------------------------------------------------
 bin2gray #(.WIDTH(4)) dut0 (.bin(bin0), .gray(g0));
 bin2gray #(.WIDTH(8)) dut1 (.bin(bin1), .gray(g1));

 // ----------------------------------------------------------------------
 // Waveform dump
 // ----------------------------------------------------------------------
 initial begin
  $dumpfile("tb_bin2gray.vcd");
  $dumpvars(0, tb_bin2gray);
  `ifdef XCELIUM
   $shm_open("tb_bin2gray.shm");
   $shm_probe("AS");
  `endif
 end

 // ----------------------------------------------------------------------
 // Reference model.
 // ----------------------------------------------------------------------
 function automatic logic [MAXW-1:0] gray_model(input int width, input int binv);
  logic [MAXW-1:0] b;
  begin
   b = binv[MAXW-1:0] & ((1 << width) - 1);
   return b ^ (b >> 1);
  end
 endfunction

 // popcount helper for the one-bit-change property.
 function automatic int popcount(input logic [MAXW-1:0] v);
  int n;
  begin
   n = 0;
   for (int i = 0; i < MAXW; i++) n += v[i];
   return n;
  end
 endfunction

 // ----------------------------------------------------------------------
 // Checker: compare width-bit result against the model.
 // ----------------------------------------------------------------------
 task automatic check(input string name, input int width,
                      input int binv, input logic [MAXW-1:0] got);
  logic [MAXW-1:0] exp;
  begin
   checks++;
   exp = gray_model(width, binv);
   if (got !== exp) begin
    $error("[FAIL] %s bin=%0d: got %h, expected %h", name, binv, got, exp);
    errors++;
   end else
    $display("[PASS] %s bin=%0d: %h", name, binv, got);
  end
 endtask

 // ----------------------------------------------------------------------
 // Main
 // ----------------------------------------------------------------------
 initial begin
  logic [MAXW-1:0] prev;

  $display("=========================================================");
  $display(" bin2gray testbench");
  $display("=========================================================");

  // --- dut0: WIDTH=4, full sweep + adjacency property ---
  $display("\n--- dut0: WIDTH=4 ---");
  for (int v = 0; v < 16; v++) begin
   bin0 = v[3:0]; #1;
   check("dut0(4)", 4, v, g0);
   if (v > 0 && popcount(g0 ^ prev) != 1) begin
    $error("[FAIL] dut0 adjacency: bin %0d->%0d changed %0d bits (%b->%b)",
           v-1, v, popcount(g0 ^ prev), prev[3:0], g0);
    errors++;
   end
   checks++;
   prev = g0;
  end

  // --- dut1: WIDTH=8, full sweep + adjacency property ---
  $display("\n--- dut1: WIDTH=8 ---");
  for (int v = 0; v < 256; v++) begin
   bin1 = v[7:0]; #1;
   check("dut1(8)", 8, v, g1);
   if (v > 0 && popcount(g1 ^ prev) != 1) begin
    $error("[FAIL] dut1 adjacency: bin %0d->%0d changed %0d bits",
           v-1, v, popcount(g1 ^ prev));
    errors++;
   end
   checks++;
   prev = g1;
  end

  // --- spot-check the worked example explicitly ---
  bin0 = 4'b0110; #1;   // 6 -> gray 0101
  check("dut0 example bin=6 -> 4'b0101", 4, 6, g0);
  if (g0 !== 4'b0101) begin
   $error("[FAIL] example mismatch: g0=%b", g0); errors++;
  end
  checks++;
  if (g0 === 4'b0101) $display("[PASS] example exact: g0=%b", g0);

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
