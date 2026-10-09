`timescale 1ns/1ps
module tb_color_capture #(parameter EXPECT_RECT=1, EXPECT_COLOR=3,
 parameter OUTPUT_FILE=EXPECT_RECT?"capture_replay_output.hex":EXPECT_COLOR==3?"three_blue_output.hex":"three_green_output.hex");
 reg clk=0;always #5 clk=~clk;
 reg rst=0,de=0,fs=0,fe=0;reg [10:0] x=0,y=0;reg [23:0] rgb=0;
 reg [23:0] pixels[0:614399];wire ode;wire [10:0] ox,oy;wire [23:0] out;
 integer xx,yy,f,k,fd,cycles=0,measured=0,old_latency=0,changes=0,seen_shapes=0;
 vision_pipeline #(.H_TOTAL(1650),.COLOR_ONLY(1)) dut(
 .I_clk(clk),.I_rst_n(rst),.I_de(de),.I_frame_start(fs),.I_frame_end(fe),.I_x(x),.I_y(y),.I_rgb(rgb),
 .I_mode(3'd1),.I_algorithm(2'd1),.I_invert(1'b0),.I_scharr(1'b0),.I_edge_binary(1'b0),
 .I_ae_state(3'd2),.I_exposure(16'd1551),.I_gain(16'd80),.I_ae_fault(1'b0),
 .O_de(ode),.O_x(ox),.O_y(oy),.O_rgb(out));
 always @(posedge clk) if(rst)begin
  if(dut.u_objects.state==30&&f>=5)$display("GEOM slot=%d area=%d hull2=%d tri2=%d fill=%d clip=%b",dut.u_objects.obj,dut.u_objects.area[dut.u_objects.obj],dut.u_objects.hull_abs,dut.u_objects.triangle_twice,dut.u_objects.div_q,dut.u_objects.clipped[dut.u_objects.obj]);
  if(dut.u_objects.cap_done) cycles=1;
  else if(dut.u_objects.busy) cycles=cycles+1;
  if(dut.u_objects.state==45&&!dut.u_objects.cap_done)begin
   #1;if(dut.measured_cycles!==cycles)$fatal(1,"measured cycle mismatch actual=%d expected=%d",dut.measured_cycles,cycles);
   if(old_latency!=0&&old_latency!=cycles)changes=changes+1;
   old_latency=cycles;measured=measured+1;
  end
 end
 always @(negedge clk) if(f==6&&ode)$fdisplay(fd,"%06x",out);
 initial begin
  $readmemh("capture_replay.hex",pixels);fd=$fopen(OUTPUT_FILE,"w");
  repeat(4)@(negedge clk);rst=1;
  for(f=0;f<7;f=f+1)begin
   for(yy=0;yy<750;yy=yy+1)for(xx=0;xx<1650;xx=xx+1)begin
    @(negedge clk);de=xx<1024&&yy<600;fs=xx==0&&yy==0;fe=xx==1023&&yy==599;x=xx;y=yy;
    rgb=de ? (f==0?24'h101010:pixels[yy*1024+xx]):0;
   end
   $display("CAPTURE frame=%0d valid=%b colors=%h shapes=%h belt=%b top=%d bottom=%d latency=%d gain=%d",f,dut.object_valid,dut.colors,dut.shapes,dut.belt_locked,dut.bt,dut.bb,dut.measured_cycles,dut.gain);
  end
  $fclose(fd);
  if(!dut.belt_locked)$fatal(1,"real captured rails not acquired");
  k=0;for(xx=0;xx<4;xx=xx+1)if(dut.object_valid[xx])k=k+1;
  if(k!=3)$fatal(1,"expected three captured objects got %0d",k);
  for(xx=0;xx<4;xx=xx+1)if(dut.object_valid[xx])begin
   if(EXPECT_RECT&&dut.shapes[xx*2+:2]!=1)$fatal(1,"captured rectangle classified Unknown/non-rectangle");
   if(!EXPECT_RECT)begin
    if(dut.colors[xx*2+:2]!=EXPECT_COLOR||dut.shapes[xx*2+:2]==0)$fatal(1,"three same-color shapes must have reliable classification");
    seen_shapes=seen_shapes|(1<<dut.shapes[xx*2+:2]);
   end
  end
  if(!EXPECT_RECT && seen_shapes!=14)$fatal(1,"expected blue circle, triangle and rectangle");
  if(measured<5||changes==0)$fatal(1,"latency must be measured and respond to scene workload");
  $display("PASS captured three objects, belt, measured latency varying with workload");$finish;
 end
endmodule

module tb_three_blue_capture;
 tb_color_capture #(.EXPECT_RECT(0)) test();
endmodule

module tb_three_green_capture;
 tb_color_capture #(.EXPECT_RECT(0),.EXPECT_COLOR(2)) test();
endmodule
