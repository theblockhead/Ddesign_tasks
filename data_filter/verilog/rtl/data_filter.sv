// -----------------------------------------------------------------------------
// Module    : data_filter
// Author    : varshith
// Created   : 18-06-2026
// Description: filter module, filters input data based on its stability over a programmable number of clock cycles.
// -----------------------------------------------------------------------------

module data_filter #(
 parameter       WIDTH          = 8,
 parameter       DEPTH          = 2,  
 parameter       SYNC           = 0,  
 parameter       FILTER_DEPTH   = 4,  // expected to be at least 1
 parameter logic RESET_POLARITY = 1'b1,
 parameter logic [WIDTH-1:0] RESET_VALUE = '0
)(
 input  logic                   clk,
 input  logic                   rst,
 input  logic [WIDTH-1:0]       data_in,
 input  logic [$clog2(FILTER_DEPTH + 1)-1:0] filter_sel,
 output logic [WIDTH-1:0]       data_out
);

 localparam int FILT_EFF = FILTER_DEPTH;
 localparam int SEL_W     = $clog2(FILTER_DEPTH + 1);

 logic [WIDTH-1:0]                 sync_data;
 logic [FILT_EFF-1:0][WIDTH-1:0]   filt_reg;
 logic                             stable;

 generate
  if (SYNC) begin : gen_sync
   data_sync #(.WIDTH(WIDTH), .DEPTH(DEPTH), .RESET_POLARITY(RESET_POLARITY)) u_sync (
    .clk(clk), .rst(rst), .data_in(data_in), .data_out(sync_data));
  end else begin : gen_no_sync
   assign sync_data = data_in;
  end
 endgenerate

 always_comb begin
  stable = 1'b1;
  for (int i = 1; i < FILT_EFF; i++)
   if ((i < filter_sel) && (filt_reg[i] != filt_reg[0])) begin
     stable = 1'b0;
   end
 end

 generate
  if (RESET_POLARITY) begin : gen_filt_ah

   always_ff @(posedge clk or posedge rst) begin
    if (rst) 
     filt_reg[0] <= RESET_VALUE;
    else     
     filt_reg[0] <= sync_data;
   end
   always_ff @(posedge clk or posedge rst) begin
    if (rst) 
     for (int i = 1; i < FILT_EFF; i++) 
      filt_reg[i] <= RESET_VALUE;
    else     
     for (int i = 1; i < FILT_EFF; i++) 
      filt_reg[i] <= filt_reg[i-1];
   end
   always_ff @(posedge clk or posedge rst) begin
    if (rst)         
     data_out <= RESET_VALUE;
    else if (stable) 
     data_out <= filt_reg[0];
   end
  end else begin : gen_filt_al
   always_ff @(posedge clk or negedge rst) begin
    if (!rst) 
     filt_reg[0] <= RESET_VALUE;
    else      
     filt_reg[0] <= sync_data;
   end
   always_ff @(posedge clk or negedge rst) begin
    if (!rst) 
     for (int i = 1; i < FILT_EFF; i++) 
      filt_reg[i] <= RESET_VALUE;
    else      
     for (int i = 1; i < FILT_EFF; i++) 
      filt_reg[i] <= filt_reg[i-1];
   end
   always_ff @(posedge clk or negedge rst) begin
    if (!rst)        
     data_out <= RESET_VALUE;
    else if (stable) 
     data_out <= filt_reg[0];
   end
  end
 endgenerate

endmodule : data_filter
