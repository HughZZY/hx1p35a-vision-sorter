// Frame-statistics white balance. One serial divider is shared by R and B.
// Four pixels per clock still flow continuously, with a two-register latency.
// Gains are published only at SOF; no line RAM or per-pixel divider is needed.
module awb_frame #(parameter IMG_HEIGHT=600,IMG_WIDTH=1024,REFERENCE_FRAMES=0,
 parameter [7:0] BLACK_LEVEL_R=0,BLACK_LEVEL_G=0,BLACK_LEVEL_B=0)(
 input wire I_clk,I_rst_n,I_tlast,I_tuser,input wire [95:0] I_tdata,
 input wire I_tvalid,output wire I_tready,
 output reg O_tlast,O_tuser,output reg [95:0] O_tdata,output reg O_tvalid,
 input wire O_tready,output wire [43:0] O_wb);
 reg [25:0] sum_r,sum_g,sum_b,saved_g,saved_b;
 reg [17:0] samples;
 function [7:0] subtract_black;
 input [7:0] value,offset;
 begin subtract_black=value>offset ? value-offset : 8'd0;end
 endfunction
 // Subtract the measured common pedestal before both calibration and gain.
 // The diagnostic meter deliberately continues to observe uncorrected RGB.
 wire [7:0] raw_r=I_tdata[23:16],raw_g=I_tdata[15:8],raw_b=I_tdata[7:0];
 wire [7:0] r=subtract_black(raw_r,BLACK_LEVEL_R);
 wire [7:0] g=subtract_black(raw_g,BLACK_LEVEL_G);
 wire [7:0] b=subtract_black(raw_b,BLACK_LEVEL_B);
 wire [7:0] hi=r>g ? (r>b?r:b):(g>b?g:b);
 wire [7:0] lo=r<g ? (r<b?r:b):(g<b?g:b);
 // Use approximately neutral, visible, unclipped pixels for the white point.
 // Coloured workpieces cannot force the whole frame toward their complement.
 // Do not estimate the white point from near-black belt/read noise. A
 // brighter neutral reference is needed; absent one, retain the last gains.
 reg [10:0] sample_x,sample_y;
 reg [8:0] reference_frames;
 reg [17:0] meter_r,meter_g,meter_b;
 reg [23:0] raw_mean;
 wire [10:0] px=I_tuser?11'd0:sample_x,py=I_tuser?11'd0:sample_y;
 // Explicit white-paper calibration image: camera x672..771, y160..249.
 // Freeze after startup so removing paper cannot white-balance a workpiece.
 wire reference_sample=reference_frames<REFERENCE_FRAMES && px>=672&&px<772&&py>=160&&py<250 && hi>=32&&hi<240&&{lo,1'b0}>=hi;
 wire sample=I_tvalid && (REFERENCE_FRAMES!=0 ? reference_sample : (hi>=48 && hi<240 && {lo,2'b0}>=(hi*10'd3)));
 reg [9:0] gain_r,gain_b,pending_r,pending_b;
 assign O_wb={raw_mean,gain_r,gain_b};
 reg pending;
 reg [2:0] state;
 reg start;
 reg [33:0] numerator;
 reg [25:0] denominator;
 wire done,zero;wire [33:0] quotient;
 vision_unsigned_divider #(.NUM_W(34),.DEN_W(26)) divide(
 .I_clk(I_clk),.I_rst_n(I_rst_n),.I_start(start),.I_numerator(numerator),.I_denominator(denominator),
 .O_busy(),.O_done(done),.O_zero(zero),.O_quotient(quotient));
 function [9:0] clamp_gain;
 input [33:0] q;
 begin clamp_gain=q<192 ? 10'd192 : q>512 ? 10'd512 : q[9:0];end
 endfunction
 function [9:0] slew;
 input [9:0] old_gain,new_gain;
 begin
  if(new_gain>old_gain+2) slew=old_gain+2;
  else if(old_gain>new_gain+2) slew=old_gain-2;
  else slew=old_gain;
 end endfunction
 wire [9:0] use_r=I_tuser&&pending ? slew(gain_r,pending_r):gain_r;
 wire [9:0] use_b=I_tuser&&pending ? slew(gain_b,pending_b):gain_b;
 reg [17:0] product_r[0:3],product_b[0:3];reg [7:0] green[0:3];
 reg valid_d,user_d,last_d;integer i;
 assign I_tready=O_tready;
 always @(posedge I_clk or negedge I_rst_n)begin
  if(!I_rst_n)begin
   sum_r<=0;sum_g<=0;sum_b<=0;samples<=0;saved_g<=0;saved_b<=0;
   gain_r<=256;gain_b<=256;pending_r<=256;pending_b<=256;pending<=0;
   state<=0;start<=0;numerator<=0;denominator<=1;
   sample_x<=0;sample_y<=0;reference_frames<=0;
   meter_r<=0;meter_g<=0;meter_b<=0;raw_mean<=0;
   valid_d<=0;user_d<=0;last_d<=0;O_tvalid<=0;O_tuser<=0;O_tlast<=0;O_tdata<=0;
   for(i=0;i<4;i=i+1)begin product_r[i]<=0;product_b[i]<=0;green[i]<=0;end
  end else begin
   start<=0;
   if(I_tuser)begin
    raw_mean<={meter_r[17:10],meter_g[17:10],meter_b[17:10]};
    meter_r<=0;meter_g<=0;meter_b<=0;
   end else if(I_tvalid&&px>=672&&px<736&&py>=160&&py<224)begin
    // Exactly 1024 sampled pixels: raw RGB means need no divider.
    meter_r<=meter_r+raw_r;meter_g<=meter_g+raw_g;meter_b<=meter_b+raw_b;
   end
   if(I_tuser)begin sample_x<=0;sample_y<=0;if(reference_frames<REFERENCE_FRAMES)reference_frames<=reference_frames+1'b1;end
   if(I_tvalid)begin
    sample_x<=px==IMG_WIDTH-4?0:px+4;
    if(px==IMG_WIDTH-4)sample_y<=py+1'b1;
   end
   if(I_tuser)begin
    sum_r<=sample?r:0;sum_g<=sample?g:0;sum_b<=sample?b:0;samples<=sample;
    if(pending)begin gain_r<=use_r;gain_b<=use_b;pending<=0;end
    if(state==0&&samples>=64&&sum_r!=0&&sum_b!=0)begin
     numerator<={sum_g,8'd0};denominator<=sum_r;saved_g<=sum_g;saved_b<=sum_b;
     start<=1;state<=1;
    end
   end else if(sample)begin sum_r<=sum_r+r;sum_g<=sum_g+g;sum_b<=sum_b+b;samples<=samples+1'b1;end
   case(state)
    1:if(done)begin
     pending_r<=zero?gain_r:clamp_gain(quotient);
     numerator<={saved_g,8'd0};denominator<=saved_b;start<=1;state<=2;
    end
    2:if(done)begin pending_b<=zero?gain_b:clamp_gain(quotient);pending<=1;state<=0;end
   endcase
   valid_d<=I_tvalid;user_d<=I_tuser;last_d<=I_tlast;
   O_tvalid<=valid_d;O_tuser<=user_d;O_tlast<=last_d;
   for(i=0;i<4;i=i+1)begin
    product_r[i]<=subtract_black(I_tdata[i*24+16+:8],BLACK_LEVEL_R)*use_r;
    product_b[i]<=subtract_black(I_tdata[i*24+:8],BLACK_LEVEL_B)*use_b;
    green[i]<=subtract_black(I_tdata[i*24+8+:8],BLACK_LEVEL_G);
    O_tdata[i*24+:24]<=!valid_d ? 24'd0 :
     {(|product_r[i][17:16]?8'd255:product_r[i][15:8]),green[i],(|product_b[i][17:16]?8'd255:product_b[i][15:8])};
   end
  end
 end
endmodule
