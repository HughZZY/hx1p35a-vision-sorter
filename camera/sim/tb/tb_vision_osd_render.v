`timescale 1ns/1ps
module tb_vision_osd_render;
 reg [10:0] x=0,y=0;reg [23:0] rgb=0;reg [2:0] mode=0;
 wire [23:0] pix;integer m,xx,yy,fd;
 reg [80*8-1:0] filename;
 vision_text_osd dut(.I_digits({16'h0042,16'h0016,16'h0008,16'h0096,16'h0004,16'h0003,16'h0002,16'h0001,16'h0080,16'h2244,16'h0027}),.I_de(1'b1),.I_x(x),.I_y(y),.I_rgb(rgb),
  .I_mode(mode),.I_algorithm(2'd0),.I_invert(1'b0),.I_scharr(1'b1),.I_edge_binary(1'b1),
  .I_threshold(8'd96),.I_threshold_valid(1'b1),.I_threshold_timeout(1'b0),
  .I_objects_valid(4'b1111),
  .I_x_min({11'd760,11'd530,11'd300,11'd70}),.I_y_min({11'd170,11'd180,11'd180,11'd190}),
  .I_x_max({11'd930,11'd680,11'd450,11'd220}),.I_y_max({11'd400,11'd350,11'd350,11'd350}),
  .I_cx({11'd845,11'd605,11'd375,11'd145}),.I_cy({11'd300,11'd265,11'd265,11'd270}),
  .I_color(8'b01111001),.I_shape(8'b00111001),.I_id(32'h04030201),.I_alarm(12'd0),
  .I_clipped(4'd0),.I_deadline_miss(1'b0),.I_target_overflow(1'b0),.I_result_frame(32'd42),
  .I_edge_low(8'd8),.I_edge_high(8'd16),.I_analysis_valid(1'b1),.I_overflow(1'b0),.I_count(32'd27),
  .I_ae_state(3'd2),.I_exposure(16'd2244),.I_gain(16'd80),.I_ae_fault(1'b0),.O_rgb(pix));
 initial begin
  for(m=0;m<5;m=m+1) begin
   mode=m;$sformat(filename,"osd_mode%0d.ppm",m);fd=$fopen(filename,"wb");
   $fwrite(fd,"P6\n1024 600\n255\n");
   for(yy=0;yy<600;yy=yy+1) for(xx=0;xx<1024;xx=xx+1) begin
    x=xx;y=yy;rgb=24'h34383c;
    if(m==3)rgb=xx<512?24'hffffff:0;
    if(m==4)rgb=(xx==512||yy==300)?24'hffffff:0;
    #1;$fwrite(fd,"%c%c%c",pix[23:16],pix[15:8],pix[7:0]);
   end
   $fclose(fd);
  end
  $display("OSD RENDER PASS five modes");$finish;
 end
endmodule
