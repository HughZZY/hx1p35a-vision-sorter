`timescale 1ns/1ps
module tb_color_stability;
 reg clk=0;always #5 clk=~clk;
 reg rst=0,v=0,u=0,l=0;reg [95:0] data=0;
 wire ov,ou,ol;wire [95:0] out;
 reg [95:0] expected[0:47];integer sent=0,received=0,f,y,x,c,k,a,b,d,e,lo,hi;
 vision_smooth4 #(.IMG_W(16)) smooth(clk,rst,v,u,l,data,ov,ou,ol,out);
 function integer p(input integer frame,row,col,channel);
  p=frame==1?(row*3+col*2+channel*51)%256:(frame*73+row*37+col*19+channel*51)%256;
 endfunction
 always @(negedge clk)if(rst&&ov)begin
  if(out!==expected[received])$fatal(1,"smooth arithmetic word=%d got=%h expected=%h",received,out,expected[received]);
  if(ou!==(received%16==0)||ol!==(received%4==3))$fatal(1,"smooth token alignment");
  received=received+1;
 end
 reg de=0,fs=0,fe=0;reg [23:0] rgb=0;wire [2:0] gain;wire [6:0] gain_q4;
 integer last_q4=16;reg last_fs=0;
 vision_tone_gain tone(clk,rst,de,fs,fe,1'b1,11'd0,11'd0,rgb,2'd1,gain,gain_q4);
 always @(posedge clk)if(rst)begin
  #1;
  if(gain_q4!=last_q4 && !fs)$fatal(1,"tone changes inside frame");
  if(gain_q4>last_q4+1 || gain_q4+1<last_q4)$fatal(1,"tone gain visible step");
  if(gain_q4<16 || gain_q4>64)$fatal(1,"tone gain out of range");
  last_q4=gain_q4;
 end
 task frame(input integer value,input integer count);
  integer n;begin
   @(negedge clk);fs=1;de=1;rgb={8'(value),8'(value),8'(value)};
   for(n=0;n<count;n=n+1)begin @(negedge clk);fs=0;end
   de=0;fe=1;@(negedge clk);fe=0;@(negedge clk);
  end
 endtask
 initial begin
  repeat(4)@(negedge clk);rst=1;
  for(f=0;f<3;f=f+1)for(y=0;y<4;y=y+1)for(x=0;x<16;x=x+4)begin
   @(posedge clk);#1;v=1;u=y==0&&x==0;l=x==12;
   for(k=0;k<4;k=k+1)for(c=0;c<3;c=c+1)begin
    data[(3-k)*24+c*8+:8]=p(f,y,x+k,c);
    a=p(f,y,x+k,c);b=p(f,y,x+k==0?0:x+k-1,c);
    d=p(f,y==0?0:y-1,x+k,c);e=p(f,y==0?0:y-1,x+k==0?0:x+k-1,c);
    lo=a;hi=a;
    if(b<lo)lo=b;if(d<lo)lo=d;if(e<lo)lo=e;
    if(b>hi)hi=b;if(d>hi)hi=d;if(e>hi)hi=e;
    expected[sent][(3-k)*24+c*8+:8]=hi-lo>16?a:(a+b+d+e+2)/4;
   end
   sent=sent+1;
   if(x==4||x==12)begin @(posedge clk);#1;v=0;u=0;l=0;repeat(3)@(posedge clk);end
  end
  @(posedge clk);#1;v=0;u=0;l=0;repeat(8)@(posedge clk);
  if(received!=48)$fatal(1,"smooth pixel count %d",received);
  repeat(7)frame(50,32);if(gain!=1)$fatal(1,"gain changed before confirmation");
  frame(50,32);if(gain!=4)$fatal(1,"sustained dark adaptation");
  if(gain_q4!=16)$fatal(1,"confirmation must not jump display gain");
  repeat(48)frame(50,32);if(gain_q4!=64)$fatal(1,"dark ramp did not converge");
  for(k=0;k<24;k=k+1)begin frame(k%2?60:68,32);if(gain!=4)$fatal(1,"gain threshold flicker");end
  frame(200,32);if(gain!=4)$fatal(1,"single-frame flashlight spike");
  repeat(2)frame(64,32);repeat(8)frame(200,32);if(gain!=1)$fatal(1,"sustained bright adaptation");
  repeat(48)frame(200,32);if(gain_q4!=16)$fatal(1,"bright ramp did not converge");
  repeat(10)frame(20,4);if(gain!=1)$fatal(1,"insufficient sample drift");
  $display("PASS 2x2 numerical borders/gaps/frame tokens; tone hysteresis, flashlight transient, sustained adaptation");$finish;
 end
endmodule
