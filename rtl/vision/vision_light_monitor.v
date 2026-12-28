// Scene validity is independent of colour/shape detection. Sample a 4x4 grid
// inside the inspection ROI; status 0=usable, 1=dark, 2=clipped white, 3=warmup.
module vision_light_monitor #(parameter integer COORD_W=11)(
 input wire I_clk,I_rst_n,I_de,I_frame_start,I_frame_end,I_roi,
 input wire [COORD_W-1:0] I_x,I_y,input wire [23:0] I_rgb,
 output reg [1:0] O_status);
 reg [15:0] samples,dark,bright;
 reg [1:0] previous;
 wire take=I_de && I_roi && I_x[1:0]==0 && I_y[1:0]==0;
 wire low=(I_rgb[23:16]<=3 && I_rgb[15:8]<=3 && I_rgb[7:0]<=3);
 wire high=(I_rgb[23:16]>=252 && I_rgb[15:8]>=252 && I_rgb[7:0]>=252);
 wire [1:0] measured=samples==0 ? 2'd3 : dark*100>=samples*98 ? 2'd1 : bright*100>=samples*98 ? 2'd2 : 2'd0;
 always @(posedge I_clk or negedge I_rst_n) begin
  if(!I_rst_n) begin samples<=0;dark<=0;bright<=0;O_status<=3;previous<=3;end
  else begin
   if(I_frame_start) begin samples<=take;dark<=take&&low;bright<=take&&high;end
   else if(take) begin samples<=samples+1'b1;if(low) dark<=dark+1'b1;if(high) bright<=bright+1'b1;end
   if(I_frame_end) begin
    previous<=measured;
    // Faults take effect immediately; recovery requires two usable frames.
    if(measured!=0 || previous==0) O_status<=measured;
   end
  end
 end
endmodule
