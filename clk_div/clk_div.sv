// -----------------------------------------------------------------------------
// Module    : clk_div
// Author    : varshith
// Created   : 08-06-2026
// Description: divides the source clk (min divisor 2). FSM sequences load,
//              run, and stops only after entire cycles.
// -----------------------------------------------------------------------------

module clk_div #(
 parameter int   WIDTH         = 7,   // counter / divisor width in bits
 parameter int   EN_SYNC_DEPTH = 2,
 parameter logic ODD_DIV_DC    = 1'b1 // 1 = non-half duty for odd divisors, 0 = 50% duty
)(
 input  logic             clk_in,
 input  logic [WIDTH-1:0] divisor,
 input  logic             en,
 input  logic             rst_n,
 output logic             ready,
 output logic             clk_out
);

 // SIM ONLY
 initial begin
  if (WIDTH < 2)
   $fatal(1, "clk_div: WIDTH must be >= 2 (min divisor is 2), got %0d", WIDTH);
 end

 // declarations
 logic             en_sync;
 logic [WIDTH-1:0] counter;
 logic [WIDTH-1:0] divisor_d;
 logic [WIDTH-1:0] half_div;
 logic             is_odd;

 // FSM
 typedef enum logic [1:0] {
  S_IDLE   = 2'b00,
  S_LOAD   = 2'b01,
  S_ACTIVE = 2'b10
 } state_t;

 state_t state_cur, state_next;
 logic   load_divisor;
 logic   active;
 logic   period_end;

 // enable sync
 generate
  if (EN_SYNC_DEPTH == 0) begin : gen_no_sync
   assign en_sync = en;
  end else begin : gen_sync_chain
   logic [EN_SYNC_DEPTH-1:0] en_sync_reg;
   always_ff @(posedge clk_in or negedge rst_n) begin
    if (!rst_n) en_sync_reg <= {EN_SYNC_DEPTH{1'b0}};
    else        en_sync_reg <= {en_sync_reg[EN_SYNC_DEPTH-2:0], en};
   end
   assign en_sync = en_sync_reg[EN_SYNC_DEPTH-1];
  end
 endgenerate

 // FSM
 assign period_end = (counter == divisor_d - 1'b1);

 always_ff @(posedge clk_in or negedge rst_n) begin
  if (!rst_n) state_cur <= S_IDLE;
  else        state_cur <= state_next;
 end

 always_comb begin
  state_next = state_cur;
  case (state_cur)
   S_IDLE:   if (en_sync) state_next = S_LOAD;
   S_LOAD:                state_next = S_ACTIVE;
   S_ACTIVE: if (!en_sync && period_end) state_next = S_IDLE;
   default:               state_next = S_IDLE;
  endcase
 end

 assign load_divisor = state_cur[0];
 assign active       = state_cur[1];

 assign ready = active;

 always_ff @(posedge clk_in or negedge rst_n) begin
  if (!rst_n)            divisor_d <= {WIDTH{1'b0}};
  else if (load_divisor) divisor_d <= divisor;
 end

 always_comb begin
  half_div = divisor_d >> 1;
  is_odd   = divisor_d[0];
 end

 always_ff @(posedge clk_in or negedge rst_n) begin
  if (!rst_n)          counter <= {WIDTH{1'b0}};
  else if (!active)    counter <= {WIDTH{1'b0}};
  else if (period_end) counter <= {WIDTH{1'b0}};
  else                 counter <= counter + 1'b1;
 end

 logic clk_out_pos;

 always_ff @(posedge clk_in or negedge rst_n) begin
  if (!rst_n)
   clk_out_pos <= 1'b0;
  else if (!active)
   clk_out_pos <= 1'b0;
  else if (counter == {WIDTH{1'b0}})
   clk_out_pos <= 1'b1;
  else if (counter == half_div)
   clk_out_pos <= 1'b0;
 end

 generate
  if (ODD_DIV_DC) begin : gen_odd_non_half
   assign clk_out = clk_out_pos;
  end else begin : gen_odd_half
   logic clk_out_neg;

   always_ff @(negedge clk_in or negedge rst_n) begin
    if (!rst_n)
     clk_out_neg <= 1'b0;
    else if (!active)
     clk_out_neg <= 1'b0;
    else
     clk_out_neg <= clk_out_pos;
   end

   always_comb begin
    if (is_odd) clk_out = clk_out_pos | clk_out_neg;
    else        clk_out = clk_out_pos;
   end
  end
 endgenerate

endmodule
