// -----------------------------------------------------------------------------
// Module    : reset_sync
// Author    : varshith
// Created   : 08-06-2026
// Description: reset synchronizer with parameterizable depth and polarity.
// -----------------------------------------------------------------------------

module reset_sync #(
 parameter int   DEPTH    = 2, // >= 2
 parameter logic POLARITY = 1'b0   // instantiate with 1'b0 / 1'b1 only
)(
 input  logic clk,
 input  logic reset_in,
 output logic reset_out
);

 localparam logic ACTIVE_HIGH = 1'b0;
 localparam logic ACTIVE_LOW  = 1'b1;

 localparam int   DEPTH_EFF    = (DEPTH < 2) ? 2 : DEPTH;
 localparam logic ASSERT_LVL   = (POLARITY == ACTIVE_HIGH) ? 1'b1 : 1'b0;
 localparam logic DEASSERT_LVL = ~ASSERT_LVL;

 //declarations
 logic [DEPTH_EFF-1:0] d;
 logic                 sync_out;

 //rtl
 generate
  if (POLARITY == ACTIVE_HIGH) begin : gen_active_high
   always_ff @(posedge clk or posedge reset_in) begin
    if (reset_in) d <= {DEPTH_EFF{1'b1}};
    else          d <= {d[DEPTH_EFF-2:0], 1'b0};
   end
  end
  else begin : gen_active_low
   always_ff @(posedge clk or negedge reset_in) begin
    if (!reset_in) d <= {DEPTH_EFF{1'b0}};
    else           d <= {d[DEPTH_EFF-2:0], 1'b1};
   end
  end
 endgenerate

 assign sync_out = d[DEPTH_EFF-1];

//simonly
`ifdef CX_SIMONLY

 // DEPTH_EFF+1 stages: ff[0] captures first, ff[DEPTH_EFF] is the last.
 // Tapping ff[DEPTH_EFF-1] or ff[DEPTH_EFF] gives delay ∈ [DEPTH-1, DEPTH].
 logic [DEPTH_EFF:0] ff;

 generate
  if (POLARITY == ACTIVE_HIGH) begin : gen_sim_active_high
   always @(posedge clk or posedge reset_in) begin
    if (reset_in) ff <= {(DEPTH_EFF+1){ASSERT_LVL}};
    else          ff <= {ff[DEPTH_EFF-1:0], DEASSERT_LVL};
   end
  end else begin : gen_sim_active_low
   always @(posedge clk or negedge reset_in) begin
    if (!reset_in) ff <= {(DEPTH_EFF+1){ASSERT_LVL}};
    else           ff <= {ff[DEPTH_EFF-1:0], DEASSERT_LVL};
   end
  end
 endgenerate

 always @(*) reset_out = $urandom_range(0, 1) ? ff[DEPTH_EFF] : ff[DEPTH_EFF-1];
`else
 
 assign reset_out = sync_out;
`endif

endmodule