`timescale 1ns/1ps
module tb_awb_reference #(parameter BLACK_LEVEL=0);
 reg clk=0;always #5 clk=~clk;
 reg rst=0,v=0,u=0,l=0;reg [95:0] data=0;wire [43:0] wb;
 integer f,x,y;reg [19:0] held;
 localparam KR=(100-BLACK_LEVEL)*256/(70-BLACK_LEVEL);
 localparam KB=(100-BLACK_LEVEL)*256/(75-BLACK_LEVEL);
 awb_frame #(.IMG_WIDTH(800),.IMG_HEIGHT(252),.REFERENCE_FRAMES(128),
  .BLACK_LEVEL_R(BLACK_LEVEL),.BLACK_LEVEL_G(BLACK_LEVEL),.BLACK_LEVEL_B(BLACK_LEVEL)) dut(
  .I_clk(clk),.I_rst_n(rst),.I_tlast(l),.I_tuser(u),.I_tdata(data),.I_tvalid(v),.O_tready(1'b1),.O_wb(wb));
 initial begin
  repeat(4)@(negedge clk);rst=1;
  for(f=0;f<136;f=f+1)begin
   for(y=0;y<252;y=y+1)for(x=0;x<800;x=x+4)begin
    @(negedge clk);v=1;u=(x==0&&y==0);l=x==796;
    data={4{f<130&&x>=672&&x<772&&y>=160&&y<250 ? 24'h46644b:24'h208030}};
   end
   @(negedge clk);v=0;u=0;l=0;repeat(128)@(negedge clk);
   if(f==129)begin
    if(wb[19:10]<KR-2||wb[19:10]>KR||wb[9:0]<KB-2||wb[9:0]>KB)$fatal(1,"reference failed %h",wb);
    held=wb[19:0];
    if(wb[43:20]!==24'h46644b)$fatal(1,"raw reference mean incorrect %h",wb[43:20]);
   end
   if(f>129&&wb[19:0]!==held)$fatal(1,"workpiece changed frozen reference");
   if(f>130&&wb[43:20]!==24'h208030)$fatal(1,"raw meter did not follow scene");
  end
  $display("PASS paper reference corrects initial green cast and freezes after removal R=%d B=%d",wb[19:10],wb[9:0]);$finish;
 end
endmodule

module tb_awb_black_reference;
 tb_awb_reference #(.BLACK_LEVEL(16)) test();
endmodule
