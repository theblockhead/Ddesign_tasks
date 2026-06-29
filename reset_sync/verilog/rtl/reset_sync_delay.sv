// -----------------------------------------------------------------------------
// Module    : reset_sync (Edge-Sampled Random Resolution Variant)
// Author    : varshith
// Created   : 11-06-2026
// Description: Reset synchronizer with parameterizable depth and polarity.
//              CX_SIMONLY model uses a single delay to model when metastability occurs and wrong resolutions occurs.
// -----------------------------------------------------------------------------
module reset_sync #(
 parameter int   DEPTH    = 2,
 parameter logic POLARITY = 1'b0   // 1'b0 for Active-High, 1'b1 for Active-Low
)(
 input  logic clk,
 input  logic reset_in,
 output logic reset_out
);

 // Polarity encodings for local use
 localparam logic ACTIVE_HIGH = 1'b0;
 localparam logic ACTIVE_LOW  = 1'b1;

 localparam int DEPTH_EFF = (DEPTH < 2) ? 2 : DEPTH;

 // Declarations
 logic [DEPTH_EFF-1:0] d;
 logic                 sync_out;
 
 // RTL Synthesis Logic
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


//sim only
`ifdef CX_SIMONLY
 localparam logic ASSERT_LVL   = (POLARITY == ACTIVE_HIGH) ? 1'b1 : 1'b0;
 localparam logic DEASSERT_LVL = ~ASSERT_LVL;

 logic sync_out_prev;
 logic extend;

 initial begin
  sync_out_prev = DEASSERT_LVL;
  extend        = 1'b0;
 end

 always @(posedge clk) begin
  sync_out_prev <= sync_out;
  extend <= (sync_out == ASSERT_LVL) ? $urandom_range(0,1) : 1'b0;
 end
 assign reset_out = (sync_out == ASSERT_LVL)                       ? ASSERT_LVL :
        (sync_out_prev == ASSERT_LVL && extend)        ? ASSERT_LVL :
                  DEASSERT_LVL;
`else
 assign reset_out = sync_out;
`endif

endmodule