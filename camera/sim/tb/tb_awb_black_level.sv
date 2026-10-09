`timescale 1ns/1ps
module tb_awb_black_level;
 reg clk=0;always #5 clk=~clk;
 reg rst=0,v=0,u=0,l=0;reg [95:0] data=0;
 wire [95:0] out15,out16,out_channels;
 wire ov,ou,ol;wire [1:0] color;
 reg ev=0,eu=0,el=0;
 reg [95:0] expected15=0,expected16=0,expected_channels=0;
 integer i,j,checks=0;
 awb_frame #(.BLACK_LEVEL_R(15),.BLACK_LEVEL_G(15),.BLACK_LEVEL_B(15)) a15(
  clk,rst,l,u,data,v,,ol,ou,out15,ov,1'b1);
 awb_frame #(.BLACK_LEVEL_R(16),.BLACK_LEVEL_G(16),.BLACK_LEVEL_B(16)) a16(
  .I_clk(clk),.I_rst_n(rst),.I_tlast(l),.I_tuser(u),.I_tdata(data),.I_tvalid(v),.O_tready(1'b1),.O_tdata(out16));
 awb_frame #(.BLACK_LEVEL_R(14),.BLACK_LEVEL_G(15),.BLACK_LEVEL_B(16)) ac(
  .I_clk(clk),.I_rst_n(rst),.I_tlast(l),.I_tuser(u),.I_tdata(data),.I_tvalid(v),.O_tready(1'b1),.O_tdata(out_channels));
 vision_color_classifier classifier(out16[23:0],color);
 function [7:0] corrected(input integer value,input integer offset,input integer gain);
  integer n;
  begin n=value>offset?(value-offset)*gain/256:0;corrected=n>255?255:n;end
 endfunction
 always @(posedge clk)begin
  #1;
  if(rst)begin
   if({ov,ou,ol}!=={ev,eu,el})$fatal(1,"black-level token latency");
   if(ov)begin
    if(out15!==expected15||out16!==expected16||out_channels!==expected_channels)
     $fatal(1,"black-level subtraction/scaling mismatch");
    checks=checks+1;
   end
   for(j=0;j<4;j=j+1)begin
    expected15[j*24+:24]={corrected(data[j*24+16+:8],15,384),corrected(data[j*24+8+:8],15,256),corrected(data[j*24+:8],15,512)};
    expected16[j*24+:24]={corrected(data[j*24+16+:8],16,384),corrected(data[j*24+8+:8],16,256),corrected(data[j*24+:8],16,512)};
    expected_channels[j*24+:24]={corrected(data[j*24+16+:8],14,384),corrected(data[j*24+8+:8],15,256),corrected(data[j*24+:8],16,512)};
   end
   ev=v;eu=u;el=l;
  end else begin ev=0;eu=0;el=0;end
 end
 task pixel(input [23:0] p,input [1:0] wanted);
  begin
   @(negedge clk);v=1;u=0;l=1;data={4{p}};
   @(negedge clk);v=0;l=0;
   @(negedge clk);
   if(color!==wanted)$fatal(1,"corrected colour %h: %d expected %d",p,color,wanted);
  end
 endtask
 initial begin
  repeat(4)@(negedge clk);rst=1;
  // Frozen non-unity calibration proves subtraction precedes multiplication.
  a15.gain_r=384;a15.gain_b=512;
  a16.gain_r=384;a16.gain_b=512;
  ac.gain_r=384;ac.gain_b=512;
  for(i=0;i<256;i=i+1)begin
   @(negedge clk);v=i%7!=0;u=i==0;l=i%11==0;
   for(j=0;j<4;j=j+1)data[j*24+:24]={8'(i),8'(255-i),8'((i+j*19)%256)};
  end
  // Pedestal/noise samples must remain achromatic after correction.
  pixel(24'h0f0f0f,0);pixel(24'h101010,0);pixel(24'h111011,0);
  pixel(24'h301818,1);pixel(24'h183018,2);pixel(24'h181830,3);
  @(negedge clk);v=0;u=0;l=0;repeat(4)@(negedge clk);
  if(checks<200)$fatal(1,"insufficient black-level checks");
  $display("PASS black levels 15/16, per-channel offsets, all 256 input codes, non-unity WB, saturation, dark noise, colours and tokens");$finish;
 end
endmodule
