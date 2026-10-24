`timescale 1ns/1ps
// Inject result-publication/OSD snapshots at the pipeline module boundaries.
// The image algorithms are covered separately by the integration regression.
module tb_vision_metadata;
 reg clk=0,rst=0,fs=0,publish=0,digits_start=0;
 reg [31:0] stamp=0,ticks=0,frame=0;
 reg [43:0] xs=0,ys=0;
 reg [45:0] wb_packet=0;
 integer n;
 always #5 clk=~clk;
 vision_pipeline dut(.I_clk(clk),.I_rst_n(rst),.I_de(1'b0),
  .I_frame_start(fs),.I_frame_end(1'b0),.I_x(11'd0),.I_y(11'd0),.I_rgb(24'd0),
  .I_mode(3'd1),.I_algorithm(2'd2),.I_invert(1'b0),.I_scharr(1'b0),
  .I_ae_state(3'd0),.I_exposure(16'd0),.I_gain(16'd0),.I_ae_fault(1'b0),.I_wb(wb_packet),
  .I_capture_stamp(stamp),.I_proc_ticks(ticks),
  .I_servo_red_state(2'd0),.I_servo_green_state(2'd0),.I_servo_blue_state(2'd0),
  .O_de(),.O_frame_start(),.O_frame_end(),.O_x(),.O_y(),.O_rgb(),
  .O_track_present(),.O_count(),.O_red_count(),.O_green_count(),.O_blue_count(),
  .O_alarm(),.O_ae_fg_valid(),.O_ae_target_valid(),.O_ae_roi_valid());
 task cycle; begin @(posedge clk);#1;@(negedge clk);end endtask
 initial begin
  force dut.analysis_valid=publish;
  force dut.result_frame=frame;
  force dut.scx=xs;force dut.scy=ys;
  force dut.output_sof=digits_start;
  repeat(4) cycle;rst=1;
  for(n=0;n<4;n=n+1)begin
   wb_packet={n[1:0],24'h4a6b5c,10'd396,10'd362};cycle;
   if(dut.u_osd.I_wb_state!==n[1:0] || dut.u_osd.I_raw_mean!==24'h4a6b5c)
    $fatal(1,"AWB status/raw packet wiring");
  end
  // No valid timestamp after reset, even if an unrelated result is presented.
  publish=1;frame=99;cycle;
  if(dut.proc_latency_valid) $fatal(1,"unwritten timestamp published");
  publish=0;
  // Delayed result belongs to the previous frame, across multiple ring wraps.
  // Some frames have no result; no result may be paired with the latest stamp.
  for(n=1;n<=40;n=n+1) begin
   fs=1;stamp=n*1000;ticks=n*1000+1234;cycle;fs=0;cycle;
   if(n>1 && n%5!=0) begin
    publish=1;frame=n-1;cycle;
    if(!dut.proc_latency_update || dut.proc_latency_ticks!==32'd2234)
     $fatal(1,"wrong frame association n=%0d ticks=%0d",n,dut.proc_latency_ticks);
    ticks=ticks+100;cycle;
    if(dut.proc_latency_update || dut.proc_latency_ticks!==32'd2234)
     $fatal(1,"repeated result changed latency");
    publish=0;
   end
  end
  fs=1;stamp=32'hfffffff0;cycle;fs=0;cycle;
  ticks=32'h32;frame=41;publish=1;cycle;
  if(dut.proc_latency_ticks!==32'd66) $fatal(1,"timer wrap failed");
  publish=0;
  // Two display frames may legitimately refer to the same captured frame.
  fs=1;cycle;fs=0;cycle;frame=42;ticks=32'h64;publish=1;cycle;
  if(dut.proc_latency_ticks!==32'd116) $fatal(1,"repeated capture failed");
  publish=0;
  xs={11'd17,11'd512,11'd1023,11'd0};ys={11'd599,11'd256,11'd1,11'd0};
  digits_start=1;cycle;digits_start=0;repeat(132) cycle;
  if(dut.u_osd.I_coord_digits!==128'h05990017025605120001102300000000)
   $fatal(1,"coordinate packing/BCD failed: %h",dut.u_osd.I_coord_digits);
  rst=0;cycle;rst=1;publish=1;frame=42;cycle;
  if(dut.proc_latency_valid) $fatal(1,"reset exposed old RAM contents");
  $display("VISION METADATA PASS frame association, ring wrap, timer wrap, reset, repeated/dropped frames, four XY fields");
  $finish;
 end
endmodule
