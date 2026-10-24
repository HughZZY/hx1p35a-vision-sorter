`timescale 1ns/1ps
// Filled by run_proc_timer.ps1 from the production top-level source.
module tb_proc_timer;
 reg I_sys_clk=0,S_hdmi_pixel_clk=0,S_csi_rx_clk=0;
 reg S_rst_n=0,S_hdmi_rst_n=0,capture_toggle=0,check_gray=0;
 always #10 I_sys_clk=~I_sys_clk;
 always #9.615 S_hdmi_pixel_clk=~S_hdmi_pixel_clk;
 always #4.444 S_csi_rx_clk=~S_csi_rx_clk;
 // INSERT_PRODUCTION_TIMER
 reg [31:0] previous_gray=0,changed,lag,previous_stamp;
 integer checks=0;
 always @(posedge I_sys_clk) begin
  #1;
  if(S_rst_n && check_gray) begin
   if(S_proc_ticks_gray !== (S_proc_ticks ^ (S_proc_ticks>>1)))
    $fatal(1,"registered Gray and binary counters disagree");
   changed=S_proc_ticks_gray^previous_gray;
   if(changed==0 || (changed & (changed-1))!=0) $fatal(1,"Gray did not change exactly one bit");
   checks=checks+1;
  end
  previous_gray=S_proc_ticks_gray;
 end
 always @(posedge S_hdmi_pixel_clk) begin
  #2;
  if(S_rst_n && check_gray && S_proc_ticks>10 && S_proc_ticks<32'hfffffff0) begin
   lag=S_proc_ticks-S_proc_ticks_hdmi;
   if(lag>3) $fatal(1,"incoherent sampled timer lag=%0d",lag);
  end
 end
 initial begin
  repeat(4)@(negedge I_sys_clk);S_rst_n=1;S_hdmi_rst_n=1;check_gray=1;
  repeat(10000)@(negedge I_sys_clk);
  previous_stamp=S_proc_capture_stamp;capture_toggle=~capture_toggle;
  repeat(8)@(negedge I_sys_clk);
  if(S_proc_capture_stamp<=previous_stamp || S_proc_stamp_csi!==S_proc_capture_stamp)
   $fatal(1,"capture stamp transfer failed");
  // Deposit a near-wrap state, then exercise the actual increment/encoder.
  check_gray=0;
  S_proc_ticks=32'hfffffffc;S_proc_ticks_gray=32'h80000002;
  @(negedge I_sys_clk);check_gray=1;
  repeat(8)@(negedge I_sys_clk);
  if(S_proc_ticks>8) $fatal(1,"counter failed to wrap");
  check_gray=0;S_rst_n=0;S_hdmi_rst_n=0;
  repeat(4)@(negedge I_sys_clk);
  if(S_proc_ticks!==0 || S_proc_ticks_gray!==0 || S_proc_ticks_hdmi!==0)
   $fatal(1,"timer reset failed");
  $display("PROC TIMER PASS checks=%0d registered Gray, asynchronous sampling, capture, wrap, reset",checks);
  $finish;
 end
endmodule
