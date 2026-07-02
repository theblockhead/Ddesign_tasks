// -----------------------------------------------------------------------------
// Testbench : tb_bin2onehotcold
// Author    : varshith
// Created   : 02-07-2026
// Description: Testbench for bin2onehotcold (combinational decoder).
//
// Five DUT configurations exercise both encodings and width corners:
//   dut0 : IN=3, OUT=8,  MODE=1 (one-hot)  — the datasheet example (8 = 2^3)
//   dut1 : IN=3, OUT=8,  MODE=0 (one-cold) — same geometry, cold encoding
//   dut2 : IN=4, OUT=16, MODE=1 (one-hot)  — wider, fully-mapped
//   dut3 : IN=3, OUT=5,  MODE=0 (one-cold) — OUT < 2^IN, exercises out-of-range
//   dut4 : IN=1, OUT=2,  MODE=1 (one-hot)  — minimal width corner
//
// For every config the full bin range is swept under both en=0 (idle) and
// en=1, compared against a behavioural reference model.
// -----------------------------------------------------------------------------

module tb_bin2onehotcold;

 localparam int MAXW = 16;   // widest OUT_WIDTH under test (for the model vector)

 logic en;
 logic [2:0]  bin0;  logic [7:0]  d0;   // one-hot
 logic [2:0]  bin1;  logic [7:0]  d1;   // one-cold
 logic [3:0]  bin2;  logic [15:0] d2;   // one-hot
 logic [2:0]  bin3;  logic [4:0]  d3;   // one-cold
 logic [0:0]  bin4;  logic [1:0]  d4;   // one-hot

 int errors = 0;
 int checks = 0;

 // ----------------------------------------------------------------------
 // DUTs
 // ----------------------------------------------------------------------
 bin2onehotcold #(.IN_WIDTH(3), .OUT_WIDTH(8),  .MODE(1'b1)) dut0 (.en(en), .bin(bin0), .dout(d0));
 bin2onehotcold #(.IN_WIDTH(3), .OUT_WIDTH(8),  .MODE(1'b0)) dut1 (.en(en), .bin(bin1), .dout(d1));
 bin2onehotcold #(.IN_WIDTH(4), .OUT_WIDTH(16), .MODE(1'b1)) dut2 (.en(en), .bin(bin2), .dout(d2));
 bin2onehotcold #(.IN_WIDTH(3), .OUT_WIDTH(5),  .MODE(1'b0)) dut3 (.en(en), .bin(bin3), .dout(d3));
 bin2onehotcold #(.IN_WIDTH(1), .OUT_WIDTH(2),  .MODE(1'b1)) dut4 (.en(en), .bin(bin4), .dout(d4));

 // ----------------------------------------------------------------------
 // Waveform dump
 // ----------------------------------------------------------------------
 initial begin
  $dumpfile("tb_bin2onehotcold.vcd");
  $dumpvars(0, tb_bin2onehotcold);
  `ifdef XCELIUM
   $shm_open("tb_bin2onehotcold.shm");
   $shm_probe("AS");
  `endif
 end

 // ----------------------------------------------------------------------
 // Reference model.
 //   one-hot  base : bit[bin]=1 (0 when idle or bin out of range)
 //   one-cold      : complement of one-hot base
 // ----------------------------------------------------------------------
 function automatic logic [MAXW-1:0] dout_model(input int  width,
                                                input bit  mode,
                                                input logic en_i,
                                                input int  binv);
  logic [MAXW-1:0] onehot;
  begin
   onehot = '0;
   if (en_i)
    for (int i = 0; i < width; i++)
     if (i == binv) onehot[i] = 1'b1;
   // width-limited complement for one-cold
   return mode ? onehot : (~onehot & ((1 << width) - 1));
  end
 endfunction

 // ----------------------------------------------------------------------
 // Checker: compare width-bit result against the model.
 // ----------------------------------------------------------------------
 task automatic check(input string name, input int width, input bit mode,
                      input logic en_i, input int binv,
                      input logic [MAXW-1:0] got);
  logic [MAXW-1:0] exp;
  begin
   checks++;
   exp = dout_model(width, mode, en_i, binv);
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
  $display(" bin2onehotcold testbench");
  $display("=========================================================");

  // --- disabled: idle output for EVERY bin value ---
  $display("\n--- en=0: idle output across the full bin sweep ---");
  en = 1'b0;
  for (int v = 0; v < 8;  v++) begin bin0 = v[2:0]; #1; check("dut0(3->8,hot)  en=0", 8,  1'b1, en, v, d0); end
  for (int v = 0; v < 8;  v++) begin bin1 = v[2:0]; #1; check("dut1(3->8,cold) en=0", 8,  1'b0, en, v, d1); end
  for (int v = 0; v < 16; v++) begin bin2 = v[3:0]; #1; check("dut2(4->16,hot) en=0", 16, 1'b1, en, v, d2); end
  for (int v = 0; v < 8;  v++) begin bin3 = v[2:0]; #1; check("dut3(3->5,cold) en=0", 5,  1'b0, en, v, d3); end
  for (int v = 0; v < 2;  v++) begin bin4 = v[0:0]; #1; check("dut4(1->2,hot)  en=0", 2,  1'b1, en, v, d4); end

  // --- enabled: sweep every bin value through each DUT ---
  en = 1'b1;

  $display("\n--- dut0: IN=3 OUT=8 one-hot ---");
  for (int v = 0; v < 8; v++) begin bin0 = v[2:0]; #1; check("dut0(3->8,hot)",  8,  1'b1, en, v, d0); end

  $display("\n--- dut1: IN=3 OUT=8 one-cold ---");
  for (int v = 0; v < 8; v++) begin bin1 = v[2:0]; #1; check("dut1(3->8,cold)", 8,  1'b0, en, v, d1); end

  $display("\n--- dut2: IN=4 OUT=16 one-hot ---");
  for (int v = 0; v < 16; v++) begin bin2 = v[3:0]; #1; check("dut2(4->16,hot)", 16, 1'b1, en, v, d2); end

  $display("\n--- dut3: IN=3 OUT=5 one-cold (bin 5..7 out of range) ---");
  for (int v = 0; v < 8; v++) begin bin3 = v[2:0]; #1; check("dut3(3->5,cold)", 5,  1'b0, en, v, d3); end

  $display("\n--- dut4: IN=1 OUT=2 one-hot (minimal) ---");
  for (int v = 0; v < 2; v++) begin bin4 = v[0:0]; #1; check("dut4(1->2,hot)",  2,  1'b1, en, v, d4); end

  // --- spot-check the datasheet examples explicitly ---
  en = 1'b1; bin0 = 3'd4; bin1 = 3'd4; #1;
  check("dut0 example bin=4 -> onehot",  8, 1'b1, en, 4, d0);
  if (d0 !== 8'b0001_0000) begin $error("[FAIL] one-hot example: d0=%b",  d0); errors++; end
  else                          $display("[PASS] one-hot  example exact: d0=%b", d0);
  checks++;

  check("dut1 example bin=4 -> onecold", 8, 1'b0, en, 4, d1);
  if (d1 !== 8'b1110_1111) begin $error("[FAIL] one-cold example: d1=%b", d1); errors++; end
  else                          $display("[PASS] one-cold example exact: d1=%b", d1);
  checks++;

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
