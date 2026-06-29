// -----------------------------------------------------------------------------
// Module    : clk_div_top
// Author    : varshith
// Created   : 12-06-2026
// Description: Top wrapper that instantiates clk_div_ah (active-high reset)
//              or clk_div_al (active-low reset) based on ACTIVE_HIGH parameter.
//              Both rst and rst_n are present as ports; only the relevant one
//              is connected to the selected sub-module.
// -----------------------------------------------------------------------------

module clk_div_top #(
 parameter int   WIDTH         = 7,
 parameter int   EN_SYNC_DEPTH = 2,
 parameter logic ODD_DIV_DC    = 1'b1, // 1 = non-half duty for odd divisors, 0 = 50% duty
 parameter logic ACTIVE_HIGH   = 1'b1  // 1 → clk_div_ah (rst), 0 → clk_div_al (rst_n)
)(
 input  logic             clk_in,
 input  logic [WIDTH-1:0] divisor,
 input  logic             en,
 input  logic             rst,   // used when ACTIVE_HIGH = 1
 input  logic             rst_n, // used when ACTIVE_HIGH = 0
 output logic             ready,
 output logic             clk_out
);

 generate
  if (ACTIVE_HIGH) begin : gen_ah
   clk_div_ah #(
    .WIDTH        (WIDTH),
    .EN_SYNC_DEPTH(EN_SYNC_DEPTH),
    .ODD_DIV_DC   (ODD_DIV_DC)
   ) u_ah (
    .clk_in (clk_in),
    .divisor (divisor),
    .en      (en),
    .rst     (rst),
    .ready   (ready),
    .clk_out (clk_out)
   );
  end else begin : gen_al
   clk_div_al #(
    .WIDTH        (WIDTH),
    .EN_SYNC_DEPTH(EN_SYNC_DEPTH),
    .ODD_DIV_DC   (ODD_DIV_DC)
   ) u_al (
    .clk_in (clk_in),
    .divisor (divisor),
    .en      (en),
    .rst_n   (rst_n),
    .ready   (ready),
    .clk_out (clk_out)
   );
  end
 endgenerate

endmodule : clk_div_top
