`timescale 1ns/1ps
module tb_color_ae_recovery;
 reg vc=0,cc=0,rst=0;always #5 vc=~vc;always #7 cc=~cc;
 reg [23:0] rgb=0;reg valid=0,fs=0,sof=0,done=1,err=0;
 wire req,fault;wire [15:0] ae,ag;wire [2:0] status;
 integer busy=0,requests=0,n;reg [15:0] prior;
 vision_auto_exposure_top #(.UPDATE_INTERVAL_CYCLES(50),.SAMPLE_LOG2(1)) dut(
  .I_video_clk(vc),.I_video_rst_n(rst),.I_rgb(rgb),.I_pixel_valid(valid),.I_frame_start(fs),
  .I_roi_valid(1'b1),.I_fg_valid(1'b0),.I_target_valid(1'b0),.I_ctrl_clk(cc),.I_ctrl_rst_n(rst),
  .I_capture_sof(sof),.I_cam_cfg_done(1'b1),.I_ae_cfg_done(done),.I_ae_cfg_error(err),
  .O_ae_req(req),.O_ae(ae),.O_ag(ag),.O_ae_state(status),.O_fault(fault));
 always @(negedge cc)begin
  if(req)begin requests=requests+1;done=0;busy=10;end
  else if(busy>0)begin busy=busy-1;if(busy==0)done=1;end
 end
 task frame(input [23:0] v);begin
  @(posedge cc);sof=1;@(posedge cc);sof=0;
  @(negedge vc);fs=1;valid=1;rgb=v;
  @(negedge vc);fs=0;repeat(512)@(negedge vc);valid=0;repeat(32)@(negedge vc);
 end endtask
 initial begin
  repeat(4)@(negedge vc);rst=1;
  repeat(20)frame(24'hffffff);
  if(requests==0 || ae>=2244)$fatal(1,"recovery must lower exposure without a detected target");
  prior=ae;repeat(20)frame(24'h080808);
  if(ae<=prior)$fatal(1,"dark recovery must raise exposure without a detected target");
  repeat(20)frame(24'h808080);
  n=requests;repeat(10)frame(24'h808080);
  if(requests!=n)$fatal(1,"neutral empty belt must settle");
  err=1;repeat(20)@(negedge cc);
  if(!fault||req||status!=7)$fatal(1,"I2C failure must freeze controller");
  $display("PASS color_ae_recovery target-free bright/dark recovery and empty belt hold");$finish;
 end
 initial begin #2000000;$fatal(1,"timeout");end
endmodule
