`timescale 1ns/1ps
module tb_vision_osd_status;
 reg clk=0,rst=0;always #5 clk=~clk;
 reg [10:0] x=0,y=0;reg [23:0] rgb=0;reg [2:0] mode=0;
 wire [23:0] pix;
 reg inhibit=0;reg [1:0] red_state=1,green_state=2,blue_state=0;integer m,xx,yy,fd;
 reg [80*8-1:0] filename;
 vision_text_osd dut(.I_clk(clk),.I_rst_n(rst),
  .I_digits({16'h0042,16'h0016,16'h0008,16'h0096,16'h0000,16'h0000,16'h0380,16'h0386,16'h0080,16'h2244,16'h0027}),
  .I_total_bcd(40'h0000000027),.I_latency_bcd(40'h0000000318),.I_frame_bcd(40'h0000000042),
  .I_tone_gain(3'd2),.I_raw_mean(24'h808080),
  .I_label_x({11'd760,11'd530,11'd300,11'd70}),.I_label_y({11'd145,11'd155,11'd155,11'd165}),
  .I_angle(36'd0),.I_angle_digits(64'd0),
  .I_coord_digits({16'h0300,16'h0845,16'h0265,16'h0605,16'h0265,16'h0375,16'h0270,16'h0145}),.I_proc_valid(1'b1),
  .I_belt_top(16'sd140),.I_belt_bottom(16'sd480),.I_belt_valid(1'b1),.I_belt_locked(1'b1),.I_light_status(2'd0),
  .I_red_count(32'h00000009),.I_green_count(32'h00000009),.I_blue_count(32'h00000009),
  .I_servo_red_state(red_state),.I_servo_green_state(green_state),.I_servo_blue_state(blue_state),.I_sort_inhibit(inhibit),
  .I_de(1'b1),.I_x(x),.I_y(y),.I_rgb(rgb),
  .I_mode(mode),.I_algorithm(2'd0),.I_invert(1'b0),.I_scharr(1'b1),.I_edge_binary(1'b1),
  .I_threshold(8'd96),.I_threshold_valid(1'b1),.I_threshold_timeout(1'b0),
  .I_objects_valid(4'b1111),
  .I_x_min({11'd760,11'd530,11'd300,11'd70}),.I_y_min({11'd170,11'd180,11'd180,11'd190}),
  .I_x_max({11'd930,11'd680,11'd450,11'd220}),.I_y_max({11'd400,11'd350,11'd350,11'd350}),
  .I_cx({11'd845,11'd605,11'd375,11'd145}),.I_cy({11'd300,11'd265,11'd265,11'd270}),
  .I_color(8'b01111001),.I_shape(8'b01111001),.I_id(32'h04030201),.I_alarm(12'h009),
  .I_clipped(4'd0),.I_deadline_miss(1'b0),.I_target_overflow(1'b0),.I_result_frame(32'd42),
  .I_edge_low(8'd8),.I_edge_high(8'd16),.I_analysis_valid(1'b1),.I_overflow(1'b0),.I_count(32'd27),
  .I_ae_state(3'd2),.I_exposure(16'd2244),.I_gain(16'd80),.I_ae_fault(1'b0),.O_rgb(pix));

 integer p,state_index;reg [47:0] expected_word;reg [55:0] expected_wb;
 task character;
 input integer px,py;input [7:0] expected_char;
 begin
  @(negedge clk);x=px;y=py;#1;
  if(dut.ch!==expected_char) $fatal(1,"OSD character (%0d,%0d) got=%h want=%h",px,py,dut.ch,expected_char);
 end
 endtask
 initial begin
  repeat(4)@(negedge clk);rst=1;mode=1;
  for(state_index=0;state_index<3;state_index=state_index+1) begin
   red_state=state_index;green_state=state_index;blue_state=state_index;
   case(state_index) 0:expected_word="IDLE  ";1:expected_word="SORT  ";2:expected_word="RETURN";endcase
   for(p=0;p<6;p=p+1) begin
    character(8+(19+p)*8,56,expected_word>>(8*(5-p)));
    character(8+(28+p)*8,56,expected_word>>(8*(5-p)));
    character(8+(37+p)*8,56,expected_word>>(8*(5-p)));
   end
  end
  inhibit=1;
  character(8,56,"S");character(48,56,"I");character(96,56,"T");
  character(136,56,"R");character(144,56,":");
  character(208,56,"G");character(280,56,"B");
  // First label: X:0145 Y:0270. Coordinate row must remain visible under alarm.
  character(70,181,"X");character(78,181,":");
  character(86,181,"0");character(94,181,"1");character(102,181,"4");character(110,181,"5");
  character(126,181,"Y");character(134,181,":");
  character(142,181,"0");character(150,181,"2");character(158,181,"7");character(166,181,"0");
  // Fourth confirmed object's independent coordinates.
  character(776,161,"0");character(784,161,"8");character(792,161,"4");character(800,161,"5");
  character(8+13*8,8,"L");character(8+14*8,8,"A");character(8+15*8,8,"T");character(8+16*8,8,":");
  character(8+25*8,8,"3");character(8+26*8,8,".");character(8+27*8,8,"1");character(8+28*8,8,"8");
  character(8+30*8,8,"m");character(8+31*8,8,"s");
  mode=3;
  character(8,40,"L");character(16,40,"A");character(24,40,"T");character(32,40,":");
  character(8+12*8,40,"3");character(8+13*8,40,".");
  character(8+14*8,40,"1");character(8+15*8,40,"8");
  character(8+16*8,40,"m");character(8+17*8,40,"s");
  $display("OSD STATUS PASS independent RGB states, alarm priority, coordinate characters");$finish;
 end
endmodule
