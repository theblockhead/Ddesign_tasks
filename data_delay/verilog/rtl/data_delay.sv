// -----------------------------------------------------------------------------
// Module    : data_delay
// Author    : varshith
// Created   : 17-06-2026
// Description: Delay chain with optional CDC synchronizer on the input.
//              SYNC=1 instantiates data_sync (DEPTH stages) before the delay.
//              Total latency: (SYNC ? DEPTH : 0) + DELAY_CYCLES cycles.
// -----------------------------------------------------------------------------

module data_delay #(
 parameter       WIDTH          = 8,
 parameter       DEPTH          = 2,
 parameter       SYNC           = 0,
 parameter       DELAY_CYCLES   = 2,
 parameter logic RESET_POLARITY = 1'b1   // 1'b1 = active-high rst, 1'b0 = active-low rst
)(
 input  logic             clk,
 input  logic             rst,
 input  logic [WIDTH-1:0] data_in,
 output logic [WIDTH-1:0] data_out
);

 localparam DELAY_EFF = (DELAY_CYCLES < 1) ? 1 : DELAY_CYCLES;

 logic [WIDTH-1:0]                  sync_reg;
 logic [DELAY_EFF-1:0][WIDTH-1:0]   delay_reg;

 generate
  if (SYNC) begin : gen_sync
   data_sync #(.WIDTH(WIDTH), .DEPTH(DEPTH), .RESET_POLARITY(RESET_POLARITY)) u_sync (
    .clk(clk), .rst(rst), .data_in(data_in), .data_out(sync_reg));
  end else begin : gen_no_sync
   assign sync_reg = data_in;
  end
 endgenerate


 genvar gi;
 generate
  if (RESET_POLARITY) begin : gen_delay_ah
   always_ff @(posedge clk or posedge rst) begin
    if (rst) delay_reg[0] <= '0;
    else     delay_reg[0] <= sync_reg;
   end
   for (gi = 1; gi < DELAY_EFF; gi++) begin : gen_stage
    always_ff @(posedge clk or posedge rst) begin
     if (rst) delay_reg[gi] <= '0;
     else     delay_reg[gi] <= delay_reg[gi-1];
    end
   end
  end else begin : gen_delay_al
   always_ff @(posedge clk or negedge rst) begin
    if (!rst) delay_reg[0] <= '0;
    else      delay_reg[0] <= sync_reg;
   end
   for (gi = 1; gi < DELAY_EFF; gi++) begin : gen_stage
    always_ff @(posedge clk or negedge rst) begin
     if (!rst) delay_reg[gi] <= '0;
     else      delay_reg[gi] <= delay_reg[gi-1];
    end
   end
  end
 endgenerate

 assign data_out = delay_reg[DELAY_EFF-1];

endmodule : data_delay
