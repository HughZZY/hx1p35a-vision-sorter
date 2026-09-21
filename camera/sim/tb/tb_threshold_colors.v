`timescale 1ns/1ps
module tb_threshold_colors;
  reg clk=0,rst_n=0,de=0,inv=0,roi=0; reg [10:0] x=0,y=0; reg [7:0] gray=0,thr=50;
  reg [7:0] r=0,g=0,b=0; wire [7:0] bin; wire hit,red,green,blue; wire [1:0] color;
  integer err=0;
  always #5 clk=~clk;
  color_seg cs(.I_r(r),.I_g(g),.I_b(b),.O_red(red),.O_green(green),.O_blue(blue),.O_hit(hit),.O_color(color));
  binary_threshold #(.X0(2),.Y0(1),.X1(5),.Y1(3)) bt(.I_clk(clk),.I_rst_n(rst_n),.I_de(de),.I_x(x),.I_y(y),.I_gray(gray),.I_threshold(thr),.I_roi_en(roi),.I_invert(inv),.O_binary(bin));
  task check_bin; input [7:0] v; begin @(posedge clk); #1 if(bin!==v) begin $display("threshold got=%0d exp=%0d",bin,v);err=err+1;end end endtask
  initial begin
    #20 rst_n=1;
    r=8'd91;g=8'd50;b=8'd50; #1 if(!red||!hit) err=err+1;
    r=8'd50;g=8'd90;b=8'd50; #1 if(!green) err=err+1;
    r=8'd50;g=8'd50;b=8'd100; #1 if(!blue) err=err+1;
    r=8'd50;g=8'd50;b=8'd50; #1 if(hit) err=err+1;
    roi=1;de=1;gray=50;x=2;y=1;check_bin(255); // threshold equality is inclusive
    gray=49;check_bin(0); // below threshold
    x=6;gray=255;check_bin(0); // outside ROI
    inv=1;x=3;gray=49;check_bin(255); // inverted below threshold
    de=0; #10;
    if(err!=0) $fatal(1,"threshold/colors errors=%0d",err);
    $display("tb_threshold_colors PASS"); $finish;
  end
endmodule
