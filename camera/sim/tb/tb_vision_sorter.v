`timescale 1ns/1ps
// tb_vision_sorter.v -- verifies color-count edge -> servo sweep FSM.
// Uses the real 52.002 MHz clock but short HOLD/RETURN times so the state
// machine can be observed in simulation. Pulse values are checked directly
// on O_pulse_cycles; the PWM waveform timing is covered by tb_servo_controller.
module tb_vision_sorter;
 reg clk=0;always #9.615 clk=~clk;
 reg rst_n=0;
 reg enable=1;
 reg [1:0] sort_color=2'd1;   // red
 reg [31:0] red=0,green=0,blue=0;
 wire [19:0] pulse;
 wire sorting;
 wire [31:0] sort_count;
 // Short times: HOLD 2 ms, RETURN 2 ms. Angle 0 -> pass(0.5ms), 100 -> sort.
 vision_sorter #(
   .CLK_HZ(52002000),
   .SORT_COLOR(1),
   .PASS_ANGLE(0),
   .SORT_ANGLE(100),
   .SORT_HOLD_MS(2),
   .RETURN_MS(2)
 ) dut(clk,rst_n,enable,sort_color,red,green,blue,pulse,sorting,sort_count);
 localparam integer PASS_PULSE=26001;             // 0.5 ms
 localparam integer SORT_PULSE=26001+104004*100/180; // ~83781
 integer errors=0,k,ticks;
 task tick;begin @(posedge clk);#1;end endtask
 task check;input ok;input[255:0] msg;
   begin if(!ok) begin $display("FAIL: %0s",msg); errors=errors+1; end end
 endtask
 // Wait until O_sorting has the requested value, bounded to catch hangs.
 task wait_sorting;input want;
   begin
     ticks=0;
     while(sorting!==want && ticks<2000000) begin tick; ticks=ticks+1; end
     if(ticks>=2000000) begin $display("FAIL: wait_sorting(%0b) timeout",want); errors=errors+1; end
   end
 endtask
 // Pulse should settle to the requested cycle target within a few cycles.
 task check_pulse;input integer want;input[255:0] msg;
   begin
     for(k=0;k<8;k=k+1) tick;
     check(pulse===want[19:0],msg);
   end
 endtask
 initial begin
   repeat(4) tick; rst_n=1;
   // Reset/idle: pass angle, not sorting
   check_pulse(PASS_PULSE,"idle holds pass-angle pulse");
   check(sorting===1'b0,"idle is not sorting");
   // A green or blue object must NOT trigger red sorting
   @(negedge clk); green=1; repeat(16) tick;
   check(sorting===1'b0,"green count increments do not trigger red sort");
   check(sort_count===32'd0,"no sort count for green");
   @(negedge clk); blue=5; repeat(16) tick;
   check(sorting===1'b0,"blue count increments do not trigger red sort");
   // Now a red object triggers the sweep
   @(negedge clk); red=1;
   wait_sorting(1'b1);
   check_pulse(SORT_PULSE,"sort angle applied after red count edge");
   check(sort_count===32'd1,"sort count incremented once");
   // While sorting, a new red object is latched as pending; the second sweep
   // is chained directly after the first (no idle gap), then returns to pass.
   @(negedge clk); red=2;
   wait_sorting(1'b0);
   check(sort_count===32'd2,"two red objects -> two chained sort counts");
   check_pulse(PASS_PULSE,"returns to pass angle after both sweeps");
   // Disable: no further sorting
   @(negedge clk); enable=0;
   @(negedge clk); red=3; repeat(32) tick;
   check(sorting===1'b0,"disabled sorter ignores new counts");
   check(sort_count===32'd2,"disabled sorter does not count");
   @(negedge clk); enable=1;
   // Blue target: blue count triggers, others don't
   @(negedge clk); sort_color=2'd3;
   repeat(8) tick;
   @(negedge clk); green=9; repeat(16) tick;
   check(sorting===1'b0,"green ignored for blue target");
   @(negedge clk); blue=6;
   wait_sorting(1'b1);
   check_pulse(SORT_PULSE,"blue count edge triggers blue sort");
   wait_sorting(1'b0);
   check(sort_count===32'd3,"blue object counted as third sort");
   // Reset returns to idle + pass
   @(negedge clk); rst_n=0; #50;
   check(sorting===1'b0,"reset clears sorting state");
   check(pulse===PASS_PULSE,"reset returns pulse to pass angle");
   if(errors==0) $display("PASS tb_vision_sorter color-edge sort FSM (pending, disable, color select)");
   else $display("FAIL tb_vision_sorter with %0d error(s)",errors);
   $finish;
 end
endmodule