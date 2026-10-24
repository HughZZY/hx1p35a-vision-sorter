`timescale 1ns/1ps
module tb_smooth_equivalence;
 parameter W=1024;
 reg clk=0,rst=0,valid=0,user=0,last=0;reg [95:0] data=0;
 wire ov,ou,ol,rv,ru,rl;wire [95:0] od,rd;
 integer f,y,x,c,seed=91425,n=0,v;
 always #5 clk=~clk;
 vision_smooth4 #(.IMG_W(W)) dut(clk,rst,valid,user,last,data,ov,ou,ol,od);
 vision_smooth4_reference #(.IMG_W(W)) refdut(clk,rst,valid,user,last,data,rv,ru,rl,rd);
 always @(posedge clk) begin #1;if(rst)begin
  n=n+1;if({ov,ou,ol,od}!=={rv,ru,rl,rd})$fatal(1,"SMOOTH mismatch cycle=%0d",n);
 end end
 initial begin
  repeat(4)@(negedge clk);rst=1;
  for(f=0;f<24;f=f+1)begin
   for(y=0;y<32;y=y+1)for(x=0;x<W/4;x=x+1)begin
    @(negedge clk);valid=1;user=x==0&&y==0;last=x==W/4-1;
    for(c=0;c<12;c=c+1)begin
     case(f%6)
      0:v=0;1:v=255;2:v=((x+y+c)%2)?0:255;
      3:v=100+($unsigned($random(seed))%17);
      4:v=100+($unsigned($random(seed))%18);
      default:v=$random(seed);
     endcase
     data[c*8+:8]=v;
    end
    if(x%13==0)begin @(negedge clk);valid=0;user=0;last=0;end
   end
   @(negedge clk);valid=0;user=0;last=0;repeat(8)@(negedge clk);
   if(f==12)begin rst=0;repeat(4)@(negedge clk);rst=1;end
  end
  $display("SMOOTH EQUIVALENCE PASS W=%0d cycles=%0d",W,n);$finish;
 end
endmodule
