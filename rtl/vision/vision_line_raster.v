// Incremental Q12 line rasterization. Eliminates per-pixel multiplication.
// The origin is used at every line's x=0, including a coincident frame start.
module vision_line_raster #(parameter integer COORD_W=11)(
 input wire I_clk,I_rst_n,I_de,input wire [COORD_W-1:0] I_x,
 input wire signed [15:0] I_origin,I_slope,
 output wire signed [15:0] O_y);
 reg signed [27:0] accumulator;
 wire signed [27:0] current=I_x==0 ? {I_origin,12'b0}:accumulator;
 assign O_y=current[27:12];
 always @(posedge I_clk or negedge I_rst_n)
  if(!I_rst_n) accumulator<=0;
  else if(I_de) accumulator<=current+{{12{I_slope[15]}},I_slope};
endmodule
