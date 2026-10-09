`timescale 1ns/1ps
module tb_color_counts;
 reg clk=0;always #5 clk=~clk;
 reg rst=0,de=0,fs=0,fe=0,enable=1,roi_edge=0;reg [7:0] x=0,y=0;reg [23:0] rgb=0;
 wire [31:0] count,red,green,blue;wire [3:0] valid,clipped;wire ready;
 reg bcd_start=0;reg [31:0] bcd_input=0;wire [39:0] digits;
 integer xx,yy,position=20,width=24,height=24,objects=1,i;
 vision_bcd32 bcd(clk,rst,bcd_start,bcd_input,digits);
 vision_objects #(.IMG_W(160),.IMG_H(120),.COORD_W(8),.MIN_AREA(256),.LINE_X(100),.COUNT_GATED(1),.ROI_CLIP_ENABLE(1)) dut(
  .I_clk(clk),.I_rst_n(rst),.I_de(de),.I_frame_start(fs),.I_frame_end(fe),.I_x(x),.I_y(y),.I_rgb(rgb),.I_count_enable(enable),.I_roi_edge(roi_edge),.O_clipped(clipped),
  .O_count(count),.O_red_count(red),.O_green_count(green),.O_blue_count(blue),.O_valid(valid),.O_analysis_valid(ready));
 task check(input bit cond,input string msg);begin if(!cond)$fatal(1,"COUNT FAIL %s count=%d red=%h",msg,count,red);end endtask
 task frame;
 begin
  for(yy=0;yy<120;yy=yy+1)for(xx=0;xx<168;xx=xx+1)begin
   @(negedge clk);x=xx;y=yy;de=xx<160;fs=xx==0&&yy==0;fe=xx==159&&yy==119;rgb=0;
   if(objects>0&&xx>=position&&xx<position+width&&yy>=20&&yy<20+height)rgb=24'h602020;
   if(objects>1&&xx>=position&&xx<position+width&&yy>=70&&yy<70+height)rgb=24'h602020;
  end
  @(negedge clk);de=0;fs=0;fe=0;repeat(40000)@(negedge clk);
 end endtask
 task reset;begin rst=0;repeat(4)@(negedge clk);rst=1;end endtask
 initial begin
  reset;
  width=19;height=24;repeat(3)frame;check(valid==0,"width minimum excludes 19 pixels");
  width=24;height=19;repeat(3)frame;check(valid==0,"height minimum excludes 19 pixels");
  width=24;height=24;repeat(4)frame;check(valid!=0,"valid rectangle");
  position=70;frame;enable=0;position=95;frame;check(count==0,"paused crossing ignored");
  enable=1;frame;check(count==0,"resume on far side does not invent crossing");
  position=70;frame;position=95;frame;check(count==1&&red==1,"rearmed real crossing");
  position=88;frame;position=95;frame;repeat(3)frame;check(count==1,"jitter and dwell once");
  objects=0;frame;objects=1;frame;check(count==1,"short missed frame not duplicate");
  reset;position=20;objects=1;roi_edge=1;repeat(4)frame;
  check(clipped!=0,"ROI clipping propagated through RLE and components");
  position=70;frame;position=95;frame;check(count==0,"clipped target cannot count");roi_edge=0;
  reset;position=20;objects=2;repeat(4)frame;
  @(negedge clk);dut.O_red_count=32'h00000999;dut.O_count=999;
  position=70;frame;position=95;frame;check(red==32'h00001001&&count==1001,"two same-color crossings and BCD carry");
  reset;position=20;objects=1;repeat(4)frame;
  @(negedge clk);dut.O_red_count=32'h99999999;dut.O_count=32'hffffffff;
  position=70;frame;position=95;frame;check(red==32'h99999999&&count==32'hffffffff,"saturation");
  @(negedge clk);bcd_input=32'hffffffff;bcd_start=1;@(negedge clk);bcd_start=0;
  repeat(34)@(negedge clk);check(digits==40'h4294967295,"full 32-bit display");
  $display("PASS color_counts size limits, resume, jitter, missed frames, BCD carry, saturation");$finish;
 end
 initial begin #100000000;$fatal(1,"timeout");end
endmodule
