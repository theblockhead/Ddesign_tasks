// -----------------------------------------------------------------------------
// Testbench : tb_bin2therm
// Author    : varshith
// Created   : 18-06-2026
// Description: Testbench for bin2therm (combinational decoder).
//
// Four DUT configurations:
//   dut0 : IN_WIDTH=3, OUT_WIDTH=8   — the datasheet example (8 = 2^3)
//   dut1 : IN_WIDTH=4, OUT_WIDTH=16  — wider, fully-mapped
//   dut2 : IN_WIDTH=3, OUT_WIDTH=5   — OUT < 2^IN, exercises saturation
//   dut3 : IN_WIDTH=1, OUT_WIDTH=2   — minimal width corner
//
// For every config the full bin range is swept under both en=0 (output must
// be all-zero) and en=1, compared against a behavioural reference model.
// -----------------------------------------------------------------------------

module tb_bin2therm;

 localparam int MAXW = 16;   // widest OUT_WIDTH under test (for the model vector)

 logic en;
 logic [2:0]  bin0;  logic [7:0]  th0;
 logic [3:0]  bin1;  logic [15:0] th1;
 logic [2:0]  bin2;  logic [4:0]  th2;
 logic [0:0]  bin3;  logic [1:0]  th3;

 int errors = 0;
 int checks = 0;

 // ----------------------------------------------------------------------
 // DUTs
 // ----------------------------------------------------------------------
 bin2therm #(.IN_WIDTH(3), .OUT_WIDTH(8))  dut0 (.en(en), .bin(bin0), .therm(th0));
 bin2therm #(.IN_WIDTH(4), .OUT_WIDTH(16)) dut1 (.en(en), .bin(bin1), .therm(th1));
 bin2therm #(.IN_WIDTH(3), .OUT_WIDTH(5))  dut2 (.en(en), .bin(bin2), .therm(th2));
 bin2therm #(.IN_WIDTH(1), .OUT_WIDTH(2))  dut3 (.en(en), .bin(bin3), .therm(th3));

 // ----------------------------------------------------------------------
 // Waveform dump
 // ----------------------------------------------------------------------
 initial begin
  $dumpfile("tb_bin2therm.vcd");
  $dumpvars(0, tb_bin2therm);
  `ifdef XCELIUM
   $shm_open("tb_bin2therm.shm");
   $shm_probe("AS");
  `endif
 end

 // ----------------------------------------------------------------------
 // Reference model: therm[i] = en & (i <= bin), zero when !en.
 // ----------------------------------------------------------------------
 function automatic logic [MAXW-1:0] therm_model(input int width,
                                                 input logic en_i,
                                                 input int binv);
  logic [MAXW-1:0] t;
  begin
   t = '0;
   if (en_i)
    for (int i = 0; i < width; i++)
     if (i <= binv) t[i] = 1'b1;
   return t;
  end
 endfunction

 // ----------------------------------------------------------------------
 // Checker: compare width-bit result against the model.
 // ----------------------------------------------------------------------
 task automatic check(input string name, input int width,
                      input logic en_i, input int binv,
                      input logic [MAXW-1:0] got);
  logic [MAXW-1:0] exp;
  begin
   checks++;
   exp = therm_model(width, en_i, binv);
   if (got !== exp) begin
    $error("[FAIL] %s en=%0b bin=%0d: got %h, expected %h", name, en_i, binv, got, exp);
    errors++;
   end else
    $display("[PASS] %s en=%0b bin=%0d: %h", name, en_i, binv, got);
  end
 endtask

 // ----------------------------------------------------------------------
 // Main
 // ----------------------------------------------------------------------
 initial begin
  $display("=========================================================");
  $display(" bin2therm testbench");
  $display("=========================================================");

  // --- disabled: output must be 0 for EVERY bin value ---
  $display("\n--- en=0: output must be all-zero across the full bin sweep ---");
  en = 1'b0;
  for (int v = 0; v < 8;  v++) begin bin0 = v[2:0]; #1; check("dut0(3->8)  en=0", 8,  en, v, th0); end
  for (int v = 0; v < 16; v++) begin bin1 = v[3:0]; #1; check("dut1(4->16) en=0", 16, en, v, th1); end
  for (int v = 0; v < 8;  v++) begin bin2 = v[2:0]; #1; check("dut2(3->5)  en=0", 5,  en, v, th2); end
  for (int v = 0; v < 2;  v++) begin bin3 = v[0:0]; #1; check("dut3(1->2)  en=0", 2,  en, v, th3); end

  // --- enabled: sweep every bin value through each DUT ---
  en = 1'b1;

  $display("\n--- dut0: IN_WIDTH=3 OUT_WIDTH=8 ---");
  for (int v = 0; v < 8; v++) begin
   bin0 = v[2:0]; #1;
   check("dut0(3->8)", 8, en, v, th0);
  end

  $display("\n--- dut1: IN_WIDTH=4 OUT_WIDTH=16 ---");
  for (int v = 0; v < 16; v++) begin
   bin1 = v[3:0]; #1;
   check("dut1(4->16)", 16, en, v, th1);
  end

  $display("\n--- dut2: IN_WIDTH=3 OUT_WIDTH=5 (saturating) ---");
  for (int v = 0; v < 8; v++) begin
   bin2 = v[2:0]; #1;
   check("dut2(3->5)", 5, en, v, th2);
  end

  $display("\n--- dut3: IN_WIDTH=1 OUT_WIDTH=2 (minimal) ---");
  for (int v = 0; v < 2; v++) begin
   bin3 = v[0:0]; #1;
   check("dut3(1->2)", 2, en, v, th3);
  end

  // --- spot-check the datasheet example explicitly ---
  en = 1'b1; bin0 = 3'b100; #1;
  check("dut0 example bin=4 -> 8'b00011111", 8, en, 4, th0);
  if (th0 !== 8'b0001_1111) begin
   $error("[FAIL] example mismatch: th0=%b", th0); errors++;
  end
  checks++;
  if (th0 === 8'b0001_1111) $display("[PASS] example exact: th0=%b", th0);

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
