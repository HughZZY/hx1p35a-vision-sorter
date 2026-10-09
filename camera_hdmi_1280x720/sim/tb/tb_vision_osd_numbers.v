`timescale 1ns/1ps
module tb_vision_osd_numbers;
 reg clk=0,rst=0,start=0;reg [175:0] values=0;wire [175:0] digits;
 integer trial,field,v,actual;
 always #5 clk=~clk;
 vision_osd_numbers dut(clk,rst,start,values,digits);
 initial begin
  repeat(3)@(negedge clk);rst=1;
  for(trial=0;trial<32;trial=trial+1) begin
   for(field=0;field<11;field=field+1) values[field*16+:16]=(trial*2113+field*993)%65536;
   @(negedge clk);start=1;@(negedge clk);start=0;
   repeat(177)@(negedge clk);
   for(field=0;field<11;field=field+1) begin
    v=values[field*16+:16];
    actual=digits[field*16+:4]+10*digits[field*16+4+:4]+100*digits[field*16+8+:4]+1000*digits[field*16+12+:4];
    if(actual!=v%10000)$fatal(1,"BCD fail input=%0d got=%0d",v,actual);
   end
  end
  $display("OSD NUMBERS PASS 352 values including overflow modulo10000");$finish;
 end
endmodule
