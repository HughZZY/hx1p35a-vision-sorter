// Full unsigned 32-bit count to ten decimal digits, one conversion per frame.
module vision_bcd32(input wire I_clk,I_rst_n,I_start,input wire [31:0] I_value,
 output reg [39:0] O_digits);
 reg [31:0] value;reg [39:0] digits;
 reg [5:0] remaining;reg [39:0] adjusted;integer i;
 always @* begin
  adjusted=digits;
  for(i=0;i<10;i=i+1) if(digits[i*4+:4]>=5) adjusted[i*4+:4]=digits[i*4+:4]+4'd3;
 end
 always @(posedge I_clk or negedge I_rst_n) begin
  if(!I_rst_n) begin O_digits<=0;value<=0;digits<=0;remaining<=0;end
  else if(I_start) begin value<=I_value;digits<=0;remaining<=32;end
  else if(remaining!=0) begin
   digits<={adjusted[38:0],value[31]};value<={value[30:0],1'b0};remaining<=remaining-1'b1;
   if(remaining==1) O_digits<={adjusted[38:0],value[31]};
  end
 end
endmodule
