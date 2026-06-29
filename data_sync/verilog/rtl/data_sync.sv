// -----------------------------------------------------------------------------
// Module    : data_sync
// Author    : varshith
// Created   : 10-06-2026
// Description: data synchronizer with parameterizable depth.
// -----------------------------------------------------------------------------

module data_sync #(
 parameter       WIDTH          = 8,
 parameter       DEPTH          = 2,
 parameter logic RESET_POLARITY = 1'b1   // 1'b1 = active-high rst, 1'b0 = active-low rst
)(
 input  logic                 clk,
 input  logic                 rst,
 input  logic [WIDTH-1:0]     data_in,
 output logic [WIDTH-1:0]     data_out
);

 logic [DEPTH-1:0][WIDTH-1:0] sync_reg;

 generate
  if (!RESET_POLARITY) begin : gen_active_low
   always_ff @(posedge clk or negedge rst) begin : active_low_rst
    if (!rst) sync_reg <= {DEPTH{{WIDTH{1'b0}}}};
    else      sync_reg <= {sync_reg[DEPTH-2:0], data_in};
   end
  end else begin : gen_active_high
   always_ff @(posedge clk or posedge rst) begin : active_high_rst
    if (rst) sync_reg <= {DEPTH{{WIDTH{1'b0}}}};
    else     sync_reg <= {sync_reg[DEPTH-2:0], data_in};
   end
  end
 endgenerate

`ifdef CX_SIMONLY

 logic [DEPTH:0][WIDTH-1:0] ff;

 generate
  if (!RESET_POLARITY) begin : gen_sim_active_low
   always @(posedge clk or negedge rst) begin
    if (!rst) ff <= {DEPTH+1{{WIDTH{1'b0}}}};
    else      ff <= {ff[DEPTH-1:0], data_in};
   end
  end else begin : gen_sim_active_high
   always @(posedge clk or posedge rst) begin
    if (rst) ff <= {DEPTH+1{{WIDTH{1'b0}}}};
    else     ff <= {ff[DEPTH-1:0], data_in};
   end
  end
 endgenerate

 genvar gi;
 generate
  for (gi = 0; gi < WIDTH; gi = gi + 1) begin : gen_metatap
   always @(*) data_out[gi] = $urandom_range(0, 1) ? ff[DEPTH][gi] : ff[DEPTH-1][gi];
  end
 endgenerate
`else
 assign data_out = sync_reg[DEPTH-1];
`endif

endmodule : data_sync
