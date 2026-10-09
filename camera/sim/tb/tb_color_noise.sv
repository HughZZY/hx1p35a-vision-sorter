`timescale 1ns/1ps
module tb_color_noise;
 reg clk=0;always #5 clk=~clk;
 reg rst=0,v=0,u=0,l=0;reg [95:0] data=0;
 wire v1,u1,l1,vo,uo,lo;wire [95:0] d1,dout;
 vision_smooth4 #(.IMG_W(32)) s1(clk,rst,v,u,l,data,v1,u1,l1,d1);
 assign vo=v1;assign uo=u1;assign lo=l1;assign dout=d1;
 integer f,y,x,k,c,n=0,rx,ry,value,base,err,input_energy=0,output_energy=0;
 reg [31:0] seed=32'h73017301;
 function integer level(input integer column,channel);
  level=(column<16?60:170)+channel*12;
 endfunction
 always @(negedge clk)if(rst&&vo)begin
  rx=(n%8)*4;ry=(n/8)%16;
  if(uo!==(n%128==0)||lo!==(n%8==7))$fatal(1,"two-pass frame/line alignment");
  for(integer p=0;p<4;p=p+1)for(integer ch=0;ch<3;ch=ch+1)begin
   err=int'(dout[(3-p)*24+ch*8+:8])-level(rx+p,ch);
   if(err>5||err< -5)$fatal(1,"filter smeared high-contrast edge or shifted color");
   if(ry>=2 && rx+p>=2 && rx+p!=16 && rx+p!=17)output_energy=output_energy+err*err;
  end
  n=n+1;
 end
 initial begin
  repeat(4)@(posedge clk);#1;rst=1;
  for(f=0;f<2;f=f+1)for(y=0;y<16;y=y+1)for(x=0;x<32;x=x+4)begin
   @(posedge clk);#1;v=1;u=(y==0&&x==0);l=(x==28);
   for(k=0;k<4;k=k+1)for(c=0;c<3;c=c+1)begin
    seed=seed*1664525+1013904223;err=int'(seed[31:16]%9)-4;
    data[(3-k)*24+c*8+:8]=level(x+k,c)+err;
    if(y>=2 && x+k>=2 && x+k!=16 && x+k!=17)input_energy=input_energy+err*err;
   end
   if(x==28)begin @(posedge clk);#1;v=0;u=0;l=0;repeat(3)@(posedge clk);end
  end
  @(posedge clk);#1;v=0;u=0;l=0;repeat(12)@(posedge clk);
  if(n!=256)$fatal(1,"two-pass pixel count %d",n);
  if(output_energy*2>=input_energy)$fatal(1,"insufficient noise reduction in=%d out=%d",input_energy,output_energy);
  $display("PASS two-pass noise energy in=%d out=%d, color/edge bounds, frame/gap alignment",input_energy,output_energy);$finish;
 end
endmodule
