// Convert the eleven frame-status numbers with one double-dabble datapath.
// 176 clocks after SOF, well before the text starts on raster row 8.
module vision_osd_numbers #(parameter integer FIELDS=11)(
 input wire I_clk,I_rst_n,I_start,input wire [16*FIELDS-1:0] I_values,
 output reg [16*FIELDS-1:0] O_digits
);
 reg [16*FIELDS-1:0] values;reg [15:0] binary,bcd;
 reg [3:0] field;reg [4:0] bit_count;reg busy;
 reg [15:0] corrected;wire [15:0] next_bcd={corrected[14:0],binary[15]};
 integer n;
 always @* begin
  corrected=bcd;
  for(n=0;n<4;n=n+1) if(bcd[n*4+:4]>=5) corrected[n*4+:4]=bcd[n*4+:4]+4'd3;
 end
 always @(posedge I_clk or negedge I_rst_n)
  if(!I_rst_n) begin values<=0;binary<=0;bcd<=0;field<=0;bit_count<=0;busy<=0;O_digits<=0;end
  else if(I_start) begin values<=I_values;binary<=I_values[15:0];bcd<=0;field<=0;bit_count<=0;busy<=1;end
  else if(busy) begin
   bcd<=next_bcd;binary<={binary[14:0],1'b0};
   if(bit_count==15) begin
    O_digits[field*16+:16]<=next_bcd;
    if(field==FIELDS-1) busy<=0;
    else begin field<=field+1'b1;binary<=values[(field+1)*16+:16];bcd<=0;bit_count<=0;end
   end else bit_count<=bit_count+1'b1;
  end
endmodule
