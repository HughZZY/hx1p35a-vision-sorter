`timescale 1ns/1ps
// Verifies three independent sorter channels sharing the three vision counts.
module tb_three_color_sorter;
 reg clk=0; always #9.615 clk=~clk;
 reg rst_n=0;
 reg enable=1;
 reg inhibit=0;
 reg [31:0] red=0, green=0, blue=0;
 wire [19:0] red_pulse, green_pulse, blue_pulse;
 wire red_sorting, green_sorting, blue_sorting;
 wire [31:0] red_sort_count, green_sort_count, blue_sort_count;
 wire [1:0] red_state, green_state, blue_state;

 localparam integer PASS_PULSE=26001;
 localparam integer SORT_PULSE=26001+104004*100/180;
 integer errors=0;
 integer ticks=0;

 vision_sorter #(.CLK_HZ(52002000), .SORT_COLOR(1), .SORT_HOLD_MS(2), .RETURN_MS(2)) red_sorter(
   clk, rst_n, enable, inhibit, 2'd1, red, green, blue,
   red_pulse, red_sorting, red_sort_count, red_state);
 vision_sorter #(.CLK_HZ(52002000), .SORT_COLOR(2), .SORT_HOLD_MS(2), .RETURN_MS(2)) green_sorter(
   clk, rst_n, enable, inhibit, 2'd2, red, green, blue,
   green_pulse, green_sorting, green_sort_count, green_state);
 vision_sorter #(.CLK_HZ(52002000), .SORT_COLOR(3), .SORT_HOLD_MS(2), .RETURN_MS(2)) blue_sorter(
   clk, rst_n, enable, inhibit, 2'd3, red, green, blue,
   blue_pulse, blue_sorting, blue_sort_count, blue_state);

 task check; input ok; input [255:0] msg;
   begin if(!ok) begin $display("FAIL: %0s",msg); errors=errors+1; end end
 endtask
 task wait_red; input want;
   begin ticks=0; while(red_sorting!==want && ticks<2000000) begin @(posedge clk); #1; ticks=ticks+1; end
   if(ticks>=2000000) begin $display("FAIL: wait red=%0b timeout",want); errors=errors+1; end end
 endtask
 task wait_green; input want;
   begin ticks=0; while(green_sorting!==want && ticks<2000000) begin @(posedge clk); #1; ticks=ticks+1; end
   if(ticks>=2000000) begin $display("FAIL: wait green=%0b timeout",want); errors=errors+1; end end
 endtask
 task wait_blue; input want;
   begin ticks=0; while(blue_sorting!==want && ticks<2000000) begin @(posedge clk); #1; ticks=ticks+1; end
   if(ticks>=2000000) begin $display("FAIL: wait blue=%0b timeout",want); errors=errors+1; end end
 endtask

 initial begin
   repeat(4) @(posedge clk);
   rst_n=1;
   repeat(8) @(posedge clk);
   check(red_pulse===PASS_PULSE[19:0],"red idle pass pulse");
   check(green_pulse===PASS_PULSE[19:0],"green idle pass pulse");
   check(blue_pulse===PASS_PULSE[19:0],"blue idle pass pulse");

   inhibit=1; @(negedge clk); red=1; green=1; blue=1; repeat(16) @(posedge clk);
   check(red_sorting===1'b0 && green_sorting===1'b0 && blue_sorting===1'b0,
         "shared alarm blocks all new channels");
   inhibit=0; @(negedge clk); red=2; green=2; blue=2;

   // Three colors arriving together must start three independent actions.
   wait_red(1); wait_green(1); wait_blue(1);
   check(red_pulse===SORT_PULSE[19:0],"red sort pulse");
   check(green_pulse===SORT_PULSE[19:0],"green sort pulse");
   check(blue_pulse===SORT_PULSE[19:0],"blue sort pulse");
   check(red_sort_count===32'd1,"red count one");
   check(green_sort_count===32'd1,"green count one");
   check(blue_sort_count===32'd1,"blue count one");
   wait_red(0); wait_green(0); wait_blue(0);

   // A green increment must not retrigger red or blue.
   @(negedge clk); green=3;
   wait_green(1);
   check(red_sorting===1'b0,"green event leaves red idle");
   check(blue_sorting===1'b0,"green event leaves blue idle");
   check(green_sort_count===32'd2,"green count two");
   wait_green(0);

   // Red and blue can be independent back-to-back events.
   @(negedge clk); red=3; blue=3;
   wait_red(1); wait_blue(1);
   check(red_sort_count===32'd2,"red count two");
   check(blue_sort_count===32'd2,"blue count two");
   wait_red(0); wait_blue(0);

   @(negedge clk); rst_n=0; #50;
   check(red_sorting===1'b0 && green_sorting===1'b0 && blue_sorting===1'b0,
         "reset clears all three channels");
   check(red_pulse===PASS_PULSE[19:0] && green_pulse===PASS_PULSE[19:0] && blue_pulse===PASS_PULSE[19:0],
         "reset returns all channels to pass pulse");
   if(errors==0) $display("PASS tb_three_color_sorter independent red green blue channels");
   else $display("FAIL tb_three_color_sorter with %0d error(s)",errors);
   $finish;
 end
endmodule
