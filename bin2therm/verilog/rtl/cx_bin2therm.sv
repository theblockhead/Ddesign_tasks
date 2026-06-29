
/*
cx_bin2therm #(
.BIN_WIDTH  (3),
.OUT_WIDTH  (8)
) u_ (
.en    (),
.bin   (),
.therm ()
);
*/

module cx_bin2therm #(

parameter BIN_WIDTH  = 3,
parameter OUT_WIDTH  = 8

) (

input                        en,
input        [BIN_WIDTH-1:0] bin,

output logic [OUT_WIDTH-1:0] therm

);

//--------------------------------
// Declarations
//--------------------------------

logic [(1 << BIN_WIDTH)-1:0] gates [1:BIN_WIDTH];

//--------------------------------
// Logic
//--------------------------------

generate
  assign gates[1][0] = bin[0] | en;
  assign gates[1][1] = bin[0] & en;
endgenerate

generate
 if(BIN_WIDTH > 1) begin

  for(genvar i=2; i<=BIN_WIDTH; i=i+1) begin

     for(genvar j=0; j<(1<<i); j=j+1) begin

        if(j < (1 << (i-1)))
          assign gates[i][j] = gates[i-1][j%(1 << (i-1))] | bin[i-1];
        else
          assign gates[i][j] = gates[i-1][j%(1 << (i-1))] & bin[i-1];

     end

  end

 end
endgenerate

assign therm = gates[BIN_WIDTH][OUT_WIDTH-1:0];

endmodule
