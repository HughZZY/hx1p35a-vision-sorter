`timescale 1ns/1ps
module tb_capture_belt;
 reg clk=0;always #5 clk=~clk;
 reg rst=0,de=0,fs=0,fe=0;reg [10:0] x=0,y=0;reg [23:0] rgb=0;
 reg [23:0] pixels[0:614399];wire [15:0] luma=rgb[23:16]*16'd77+rgb[15:8]*16'd150+rgb[7:0]*16'd29;
 wire signed [15:0] top,bottom,ts,bs;wire valid,locked;
 integer xx,yy,k;
 vision_belt_lines dut(clk,rst,de,fs,fe,x,y,luma[15:8],2'd0,top,bottom,ts,bs,valid,locked);
 initial begin
  $readmemh("capture_replay.hex",pixels);repeat(4)@(negedge clk);rst=1;
  for(yy=0;yy<600;yy=yy+1)for(xx=0;xx<1650;xx=xx+1)begin
   @(negedge clk);de=xx<1024;fs=xx==0&&yy==0;fe=xx==1023&&yy==599;x=xx;y=yy;rgb=de?pixels[yy*1024+xx]:0;
  end
  @(negedge clk);de=0;fe=0;fs=0;repeat(400)@(negedge clk);
  for(k=0;k<5;k=k+1)$display("point %d top=%d bottom=%d scores=%d %d",k,dut.top_y[k],dut.bottom_y[k],dut.top_score[k],dut.bottom_score[k]);
  $display("fit top=%d ts=%d bottom=%d bs=%d",dut.top_origin,dut.top_slope,dut.fit_origin,dut.fit_slope);
  if(dut.top_origin<130||dut.top_origin>155||dut.fit_origin<500||dut.fit_origin>530)$fatal(1,"captured signed-gradient rail regression");
  for(k=0;k<5;k=k+1)if(dut.top_score[k]>80||dut.bottom_score[k]>100)$fatal(1,"negative gradient interpreted as unsigned");
  $display("PASS captured signed-gradient rail geometry");
  $finish;
 end
endmodule
