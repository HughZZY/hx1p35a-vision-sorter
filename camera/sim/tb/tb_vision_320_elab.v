`timescale 1ns/1ps
module tb_vision_320_elab;
  reg clk=0,rst_n=0,de=0,fs=0,fe=0,mode=0;
  reg [10:0] x=0,y=0; reg [23:0] rgb=0;
  wire ode,ofs,ofe; wire [10:0] ox,oy; wire [23:0] opix;
  wire [31:0] area,count; wire [10:0] x0,y0,x1,y1,cx,cy; wire fv,present; wire [7:0] stationary;
  always #5 clk=~clk;
  vision_pipeline #(.IMG_W(320),.IMG_H(240),.COORD_W(11)) dut(
    .I_clk(clk),.I_rst_n(rst_n),.I_de(de),.I_frame_start(fs),.I_frame_end(fe),.I_x(x),.I_y(y),.I_rgb(rgb),
    .I_display_mode(3'd0),.I_color_mode(mode),.I_gray_threshold(8'd100),.I_line_x(11'd160),.I_line_en(1'b1),
    .O_de(ode),.O_frame_start(ofs),.O_frame_end(ofe),.O_x(ox),.O_y(oy),.O_rgb(opix),.O_area(area),
    .O_x_min(x0),.O_y_min(y0),.O_x_max(x1),.O_y_max(y1),.O_cx(cx),.O_cy(cy),.O_feature_valid(fv),
    .O_track_present(present),.O_count(count),.O_stationary(stationary));
  initial begin #20 rst_n=1; #20; $display("tb_vision_320_elab PASS"); $finish; end
endmodule
