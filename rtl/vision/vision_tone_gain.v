// Frame-held display gain from visible colour samples. Sensor AE still works
// on raw RGB; this supplies shadow visibility while exposure settles/limits.
module vision_tone_gain #(parameter integer COORD_W=11)(
 input wire I_clk,I_rst_n,I_de,I_frame_start,I_frame_end,I_roi,
 input wire [COORD_W-1:0] I_x,I_y,input wire [23:0] I_rgb,input wire [1:0] I_color,
 output reg [2:0] O_gain, output reg [6:0] O_gain_q4);
 reg [15:0] total,below64,below85,below128;
 reg [2:0] candidate,confirm;
 wire [7:0] threshold4=O_gain==4?72:56;
 wire [7:0] threshold3=O_gain>=3?96:76;
 wire [7:0] threshold2=O_gain>=2?144:112;
 wire [2:0] desired=below64*10>=total*9?4:below85*10>=total*9?3:below128*10>=total*9?2:1;
 wire [7:0] rg=I_rgb[23:16]>I_rgb[15:8]?I_rgb[23:16]:I_rgb[15:8];
 wire [7:0] v=rg>I_rgb[7:0]?rg:I_rgb[7:0];
 wire take=I_de&&I_roi&&I_color!=0&&I_x[1:0]==0&&I_y[1:0]==0;
 always @(posedge I_clk or negedge I_rst_n)begin
  if(!I_rst_n)begin total<=0;below64<=0;below85<=0;below128<=0;O_gain<=1;O_gain_q4<=16;candidate<=1;confirm<=0;end
  else begin
   // Change only at frame boundaries, by at most 1/16 gain per frame.
   // Confirmation alone prevents chatter but still permits a visible 1x->4x step.
   if(I_frame_start)begin
    if(O_gain_q4<{O_gain,4'b0})O_gain_q4<=O_gain_q4+1'b1;
    else if(O_gain_q4>{O_gain,4'b0})O_gain_q4<=O_gain_q4-1'b1;
   end
   if(I_frame_start)begin total<=take;below64<=take&&v<threshold4;below85<=take&&v<threshold3;below128<=take&&v<threshold2;end
   else if(take)begin total<=total+1'b1;if(v<threshold4)below64<=below64+1'b1;if(v<threshold3)below85<=below85+1'b1;if(v<threshold2)below128<=below128+1'b1;end
   if(I_frame_end && total>=16)begin
    if(desired==O_gain)confirm<=0;
    else if(desired!=candidate)begin candidate<=desired;confirm<=1;end
    else if(confirm==7)begin O_gain<=candidate;confirm<=0;end
    else confirm<=confirm+1'b1;
   end
  end
 end
endmodule
