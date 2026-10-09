`timescale 1ns/1ps
module tb_awb_frame;
 reg clk=0;always #5 clk=~clk;
 reg rst=0,v=0,u=0,l=0;reg [95:0] data=0;
 wire ov,ou,ol;wire [95:0] out;
 reg ev=0,eu=0,el=0;reg [95:0] expected=0;
 integer kr=256,kb=256,checks=0,i,j,n;reg [23:0] pixel;
 awb_frame dut(clk,rst,l,u,data,v,,ol,ou,out,ov,1'b1);
 function [7:0] scale(input [7:0] c,input integer k);
 integer n;begin n=c*k/256;scale=n>255?255:n;end endfunction
 always @(posedge clk)begin
  #1;
  if(rst)begin
   if({ov,ou,ol}!={ev,eu,el})$fatal(1,"AWB token alignment");
   if(ov&&out!==expected)$fatal(1,"AWB data got=%h expected=%h",out,expected);
   if(ov)checks=checks+1;
   for(j=0;j<4;j=j+1)expected[j*24+:24]={scale(data[j*24+16+:8],kr),data[j*24+8+:8],scale(data[j*24+:8],kb)};
   ev=v;eu=u;el=l;
  end else begin ev=0;eu=0;el=0;end
 end
 task frame(input [23:0] p);begin
  @(negedge clk);u=1;v=0;l=0;
  @(negedge clk);u=0;
  for(i=0;i<128;i=i+1)begin
   @(negedge clk);v=1;l=i==127;data={4{p}};
  end
  @(negedge clk);v=0;l=0;repeat(100)@(negedge clk);
 end endtask
 initial begin
  repeat(4)@(negedge clk);rst=1;
  for(n=0;n<40;n=n+1)begin
   kr=n<2?256:(256+2*(n-1)>288?288:256+2*(n-1));
   kb=n<2?256:(256+2*(n-1)>318?318:256+2*(n-1));
   frame(24'h586450);
  end
  if(dut.gain_r!=288||dut.gain_b!=318)$fatal(1,"frame neutral gains");
  repeat(3)frame(24'hc81e1e);
  repeat(3)frame(24'h5a8c55);repeat(3)frame(24'h649696);
  if(dut.gain_r!=288||dut.gain_b!=318)$fatal(1,"coloured foreground must not move white point");
  repeat(3)frame(24'h19141c);
  if(dut.gain_r!=288||dut.gain_b!=318)$fatal(1,"dark blue-biased belt must not move white point");
  frame(24'hff64ff);frame(24'h000000);frame(24'hffffff);
  if(checks!=55*128)$fatal(1,"AWB pixel count %d",checks);
  $display("PASS frame AWB neutral correction, stable gains, colour preservation, saturation, blanking and token alignment");$finish;
 end
endmodule
