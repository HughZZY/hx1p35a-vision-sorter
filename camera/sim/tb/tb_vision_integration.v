`timescale 1ns/1ps
module tb_vision_integration;
 parameter W=256,H=128,HT=320,VT=256,NF=9;
 localparam L=6*HT+17,N=HT*VT*NF;
 reg clk=0,rst=0,de=0,fs=0,last=0,hs=0,vs=0;
 reg [23:0] rgb=0;reg [2:0] mode=0;reg [1:0] alg=2;
 reg inv=0,scharr=1,contour=1;
 reg [31:0] proc_ticks=0,capture_stamp=0;
 wire ode,ofs,olast,ofe,ohs,ovs,rd;wire [23:0] pix;
 integer i,j,f,x,y,rf,rx,ry,v,gray,errors=0,count=0,background_count=0;
 reg expected_de;reg [23:0] original,expected;
 always #5 clk=~clk;
 always @(posedge clk) begin
  proc_ticks<=proc_ticks+1'b1;
  if(fs) capture_stamp<=proc_ticks;
 end
 function [2:0] frame_mode;input integer n;begin
  case(n) 0:frame_mode=0;1:frame_mode=1;2:frame_mode=2;
   3,4,5:frame_mode=3;6,7:frame_mode=4;default:frame_mode=0;endcase
 end endfunction
 function [23:0] source;input integer a,b;integer q;begin
  q=(a*3+b*7)%200;source={8'(q),8'(q+5),8'(q+10)};
 end endfunction
 vision_hdmi_adapter #(.IMG_W(W),.IMG_H(H),.H_TOTAL(HT)) dut(
  .I_clk(clk),.I_rst_n(rst),.I_de(de),.I_frame_start(fs),.I_line_end(last),.I_frame_end(last),
  .I_hsync(hs),.I_vsync(vs),.I_rgb(rgb),.I_mode(mode),.I_algorithm(alg),.I_invert(inv),.I_scharr(scharr),.I_edge_binary(contour),
  .I_ae_state(3'd2),.I_exposure(16'd2244),.I_gain(16'd80),.I_ae_fault(1'b0),
  .I_wb({24'd0,10'd256,10'd256}),
  .I_capture_stamp(capture_stamp),.I_proc_ticks(proc_ticks),
  .I_servo_red_state(2'd0),.I_servo_green_state(2'd0),.I_servo_blue_state(2'd0),
  .O_rd_req(rd),.O_de(ode),.O_frame_start(ofs),.O_line_end(olast),.O_frame_end(ofe),
  .O_hsync(ohs),.O_vsync(ovs),.O_rgb(pix),.O_area(),.O_count(),.O_red_count(),.O_green_count(),.O_blue_count(),
  .O_track_present(),.O_alarm(),.O_ae_fg_valid(),.O_ae_target_valid(),.O_ae_roi_valid());
 initial begin
  repeat(4) @(negedge clk);
  for(i=0;i<N+L+2;i=i+1) begin
   @(negedge clk);rst=1;f=i/(HT*VT);x=i%HT;y=(i/HT)%VT;
   de=i<N&&x<W&&y<H;fs=de&&x==0&&y==0;last=de&&x==W-1;
   hs=i<N&&x>=W+8&&x<W+20;vs=i<N&&y>=H+8&&y<H+12;
   rgb=de?source(x,y):0;
   // Deliberately alter requests mid-frame. The picture must retain its settings.
   mode=y<H/2?frame_mode(f):frame_mode(f+1);inv=y<H/2?(f==4):!(f==4);
   scharr=y<H/2?(f!=7):(f==7);contour=y<H/2?(f!=7):(f==7);
   @(posedge clk);
   j=i-L;rf=j/(HT*VT);rx=j%HT;ry=(j/HT)%VT;
   expected_de=j>=0&&j<N&&rx<W&&ry<H;
   if(rd!==de||ode!==expected_de||ohs!==(j>=0&&j<N&&rx>=W+8&&rx<W+20)||ovs!==(j>=0&&j<N&&ry>=H+8&&ry<H+12)) begin
    if(errors<8)$display("TIMING FAIL i=%0d j=%0d de=%b expected=%b",i,j,ode,expected_de);errors=errors+1;
   end
   if(ode) begin
    count=count+1;
    if(dut.ox!==rx||dut.oy!==ry||ofs!==(rx==0&&ry==0)||ofe!==(rx==W-1&&ry==H-1)||olast!==(rx==W-1)) begin
     if(errors<8)$display("TOKEN FAIL %0d xy=%0d,%0d ref=%0d,%0d",i,dut.ox,dut.oy,rx,ry);errors=errors+1;
    end
    original=source(rx,ry);gray=(77*original[23:16]+150*original[15:8]+29*original[7:0])>>8;
    expected=original;
    if(frame_mode(rf)==1) expected={dut.u_pipeline.lift(original[23:16],dut.u_pipeline.gain),dut.u_pipeline.lift(original[15:8],dut.u_pipeline.gain),dut.u_pipeline.lift(original[7:0],dut.u_pipeline.gain)};
    if(frame_mode(rf)==2) expected={8'(gray),8'(gray),8'(gray)};
    if(frame_mode(rf)==3) expected={24{(gray>96)^(rf==4)}};
    // No coloured foreground. Exclude actual OSD regions and Color guide lines.
    if(!(rx>=8&&rx<1008&&rx<W-8&&ry>=8&&ry<72)&&
       !(rx>=12&&rx<188&&ry>=H-54&&ry<H-14)&&
       !(frame_mode(rf)==1&&((rx==(W*4)/5)||(ry==H/2)))) begin
     if(frame_mode(rf)!=4) begin
      background_count=background_count+1;
      if(pix!==expected) begin
       if(errors<8)$display("PIX FAIL f=%0d xy=%0d,%0d got=%h want=%h",rf,rx,ry,pix,expected);errors=errors+1;
      end
     end else if((rx<6||rx>=W-6||ry<6||ry>=H-6)&&pix!==0) begin
      if(errors<8)$display("BORDER FAIL");errors=errors+1;
     end
    end
   end
  end
  if(!dut.u_pipeline.proc_latency_valid || dut.u_pipeline.proc_latency_ticks==0)
   $fatal(1,"LAT latency was not published from capture timestamp");
  if(dut.u_pipeline.latency_ms_x100 !==
     (({1'b0,dut.u_pipeline.proc_latency_ticks}+33'd250)/33'd500))
   $fatal(1,"LAT millisecond rounding disagrees with the 50 MHz tick count");
  if(errors||count!=NF*W*H)$fatal(1,"INTEGRATION FAIL errors=%0d pixels=%0d",errors,count);
  $display("INTEGRATION PASS pixels=%0d background=%0d latency=%0d proc_ticks=%0d modes=5 midframe_changes=YES",count,background_count,L,dut.u_pipeline.proc_latency_ticks);$finish;
 end
endmodule
