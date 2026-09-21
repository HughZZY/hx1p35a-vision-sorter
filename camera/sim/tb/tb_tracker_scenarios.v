`timescale 1ns/1ps
module tb_tracker_scenarios;
  reg clk=0,rst_n=0,det_vld=0,frame_end=0;
  reg [10:0] dx=0,dy=0;
  wire [10:0] tx,ty; wire present; wire [31:0] count; wire [7:0] stationary; wire updated;
  integer i;
  always #5 clk=~clk;
  tracker #(.LINE_X(16),.ON_FRAMES(3),.OFF_FRAMES(3),.COORD_W(11)) dut(
    .I_clk(clk),.I_rst_n(rst_n),.I_det_vld(det_vld),.I_det_x(dx),.I_det_y(dy),.I_frame_end(frame_end),
    .O_track_x(tx),.O_track_y(ty),.O_present(present),.O_count(count),.O_stationary(stationary),.O_updated(updated));
  task send;
    input v; input [10:0] x; input [10:0] y;
    begin det_vld=v;dx=x;dy=y; @(posedge clk); det_vld=0; frame_end=1; @(posedge clk); frame_end=0; #1; end
  endtask
  initial begin
    #20 rst_n=1;
    // Confirmation, one crossing, stationary frames, then short loss and recovery.
    send(1,4,4); send(1,8,4); send(1,12,4);
    send(1,20,4); // exactly one crossing
    for(i=0;i<5;i=i+1) send(1,20,4);
    send(0,0,0); send(0,0,0); // below OFF_FRAMES: retain track
    send(1,22,4);              // recover
    for(i=0;i<120;i=i+1) send(1,22,4); // long stationary run
    send(0,0,0); send(0,0,0); send(0,0,0); send(0,0,0); // clear after threshold and output update
    if(count != 1) $fatal(1,"tracker count=%0d expected 1",count);
    if(present !== 0) $fatal(1,"tracker did not clear after loss");
    if(^stationary === 1'bx || ^tx === 1'bx || ^ty === 1'bx) $fatal(1,"tracker X output");
    $display("tb_tracker_scenarios PASS count=%0d stationary=%0d present=%0d",count,stationary,present);
    $finish;
  end
endmodule
