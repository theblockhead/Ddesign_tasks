
// -----------------------------------------------------------------------------
// Testbench : tb_data_filter
// Author    : varshith
// Created   : 18-06-2026
// Description: Testbench for data_filter (SYNC, FILTER_DEPTH, filter_sel,
//              RESET_POLARITY, RESET_VALUE).
//
// -----------------------------------------------------------------------------
module tb_data_filter;

 localparam time CLK_PERIOD_NS = 10;
 localparam int  WIDTH         = 8;

 localparam logic [WIDTH-1:0] A = 8'hA5;   // baseline value
 localparam logic [WIDTH-1:0] B = 8'h5A;   // stable replacement value
 localparam logic [WIDTH-1:0] C = 8'h3C;   // value for the small-filter_sel test
 localparam logic [WIDTH-1:0] D = 8'hF0;   // 1-cycle glitch value

 logic             clk;
 logic [3:0]       rst;
 logic [WIDTH-1:0] din  [3:0];
 logic [2:0]       fsel [3:0];
 wire  [WIDTH-1:0] dout [3:0];

 int errors = 0;
 int checks = 0;

 // ----------------------------------------------------------------------
 // DUTs
 // ----------------------------------------------------------------------
 data_filter #(.WIDTH(WIDTH), .SYNC(0), .FILTER_DEPTH(4),
               .RESET_POLARITY(1'b1), .RESET_VALUE(8'h00)) dut0 (
  .clk(clk), .rst(rst[0]), .data_in(din[0]), .filter_sel(fsel[0]), .data_out(dout[0]));

 data_filter #(.WIDTH(WIDTH), .SYNC(0), .FILTER_DEPTH(4),
               .RESET_POLARITY(1'b0), .RESET_VALUE(8'hFF)) dut1 (
  .clk(clk), .rst(rst[1]), .data_in(din[1]), .filter_sel(fsel[1]), .data_out(dout[1]));

 data_filter #(.WIDTH(WIDTH), .SYNC(1), .DEPTH(2), .FILTER_DEPTH(4),
               .RESET_POLARITY(1'b1), .RESET_VALUE(8'h00)) dut2 (
  .clk(clk), .rst(rst[2]), .data_in(din[2]), .filter_sel(fsel[2]), .data_out(dout[2]));

 data_filter #(.WIDTH(WIDTH), .SYNC(1), .DEPTH(3), .FILTER_DEPTH(3),
               .RESET_POLARITY(1'b0), .RESET_VALUE(8'h00)) dut3 (
  .clk(clk), .rst(rst[3]), .data_in(din[3]), .filter_sel(fsel[3]), .data_out(dout[3]));

 // ----------------------------------------------------------------------
 // Clock
 // ----------------------------------------------------------------------
 initial clk = 1'b0;
 always #(CLK_PERIOD_NS/2) clk = ~clk;

 initial begin
  $dumpfile("tb_data_filter.vcd");
  $dumpvars(0, tb_data_filter);
  `ifdef XCELIUM
   $shm_open("tb_data_filter.shm");
   $shm_probe("AS");
  `endif
 end

 // ----------------------------------------------------------------------
 // Checker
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

 // advance n posedges (with a settle delay after the last)
 task automatic step(input int idx, input int n);
  begin
   repeat (n) @(posedge clk);
   #1;
  end
 endtask

 // ----------------------------------------------------------------------
 // Per-config test sequence.
 //   idx        : DUT index
 //   sync_depth : DEPTH of the sync stage (0 if SYNC=0)
 //   filt_depth : FILTER_DEPTH of the DUT
 //   rst_asrt   : asserted   level of rst
 //   rst_deasrt : deasserted level
 //   rstval     : RESET_VALUE of the DUT
 //
 // settle = filt_depth + sync_depth + 4  (more than enough to flush + accept)
 // ----------------------------------------------------------------------
 task automatic run_config(input int idx,
                           input int sync_depth,
                           input int filt_depth,
                           input logic rst_asrt, input logic rst_deasrt,
                           input logic [WIDTH-1:0] rstval,
                           input string name);
  int settle;
  begin
   settle = filt_depth + sync_depth + 4;
   $display("\n--- %s (filt_depth=%0d, sync_depth=%0d) ---", name, filt_depth, sync_depth);

   // 1) RESET VALUE: assert reset, output must present RESET_VALUE
   din[idx]  = A;
   fsel[idx] = filt_depth[2:0];
   #2; rst[idx] = rst_asrt; #1;
   check_data({name, " async rst -> RESET_VALUE"}, dout[idx], rstval);
   step(idx, 2);
   check_data({name, " held rst -> RESET_VALUE"},  dout[idx], rstval);

   // 2) ACCEPTANCE: release reset, drive A steadily -> output settles to A
   @(posedge clk); #1;
   rst[idx] = rst_deasrt;
   din[idx] = A;
   step(idx, settle);
   check_data({name, " stable A accepted"}, dout[idx], A);

   // 3) GLITCH REJECTION (filter_sel = filt_depth): B held for filt_depth-1
   //    cycles (one short of the window) must NOT reach the output.
   din[idx] = B;
   step(idx, filt_depth - 1);
   check_data({name, " narrow glitch: output still A (mid)"}, dout[idx], A);
   din[idx] = A;                    // return to baseline before window closes
   step(idx, settle);
   check_data({name, " narrow glitch rejected: output A"}, dout[idx], A);

   // 4) ACCEPTANCE of a wide change: drive B steadily -> output becomes B
   din[idx] = B;
   step(idx, settle);
   check_data({name, " stable B accepted"}, dout[idx], B);

   // 5) filter_sel SELECTABILITY: shrink window to 2.
   //    5a) value C held >= 2 cycles must pass.
   fsel[idx] = 3'd2;
   din[idx]  = C;
   step(idx, settle);
   check_data({name, " filter_sel=2: stable C accepted"}, dout[idx], C);

   //    5b) a single-cycle glitch D must still be rejected (needs 2 in a row).
   din[idx] = D;
   step(idx, 1);
   din[idx] = C;
   step(idx, settle);
   check_data({name, " filter_sel=2: 1-cycle glitch rejected"}, dout[idx], C);

   // restore window for next config reuse
   fsel[idx] = filt_depth[2:0];
  end
 endtask

 // ----------------------------------------------------------------------
 // Main
 // ----------------------------------------------------------------------
 initial begin
  // initial reset: AH asserted=1, AL asserted=0
  rst     = 4'b0101;   // {idx3(AL=0), idx2(AH=1), idx1(AL=0), idx0(AH=1)}
  din[0]  = '0; din[1]  = '0; din[2]  = '0; din[3]  = '0;
  fsel[0] = '0; fsel[1] = '0; fsel[2] = '0; fsel[3] = '0;
  repeat (4) @(posedge clk); #1;

  $display("=========================================================");
  $display(" data_filter testbench");
  $display("=========================================================");

  // idx, sync_depth, filt_depth, rst_asrt, rst_deasrt, rstval, name
  run_config(0, 0, 4, 1'b1, 1'b0, 8'h00, "SYNC=0 filt=4 AH rstval=00");
  run_config(1, 0, 4, 1'b0, 1'b1, 8'hFF, "SYNC=0 filt=4 AL rstval=FF");
  run_config(2, 2, 4, 1'b1, 1'b0, 8'h00, "SYNC=1 depth=2 filt=4 AH");
  run_config(3, 3, 3, 1'b0, 1'b1, 8'h00, "SYNC=1 depth=3 filt=3 AL");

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
