`timescale 1ns/1ps
// tb_servo_controller.v -- verifies 50 Hz period and pulse width mapping.
module tb_servo_controller;
 reg clk=0;always #9.615 clk=~clk;   // ~52.002 MHz
 reg rst_n=0;
 reg [19:0] pulse_cycles;
 wire pwm;
 servo_controller #(.CLK_HZ(52002000)) dut(clk,rst_n,pulse_cycles,pwm);
 integer errors=0;
 integer pulse_500us=26001;   // 0.5 ms
 integer pulse_1500us=78003;  // 1.5 ms
 integer pulse_2500us=130005; // 2.5 ms
 integer h,p;
 task tick;begin @(posedge clk);#1;end endtask
 task check;input ok;input[255:0] msg;
   begin if(!ok) begin $display("FAIL: %0s",msg); errors=errors+1; end end
 endtask
 // Measure one full PWM period: count cycles between two rising edges of pwm.
 task measure_period;output integer hcount;output integer period_len;
   integer cnt;
   begin
     @(posedge pwm);
     hcount=0; cnt=0;
     while(pwm===1'b1) begin @(posedge clk); #1; hcount=hcount+1; cnt=cnt+1; end
     while(pwm===1'b0) begin @(posedge clk); #1; cnt=cnt+1; end
     period_len=cnt;
   end
 endtask
 initial begin
   repeat(4) tick; rst_n=1; #100;
   // Reset should hold PWM low; after release with zero target, still low
   repeat(4) tick;
   pulse_cycles=0; #50;
   check(pwm===1'b0,"zero pulse width keeps PWM low");
   // 1.5 ms center: 20ms period, 78003-cycle high time
   pulse_cycles=pulse_1500us;
   repeat(1040050) @(posedge clk);   // let the counter wrap once with the new value
   measure_period(h,p);
   $display("DBG 1.5ms: h=%0d p=%0d",h,p);
   check((p>=1039900)&&(p<=1040100),"period is 20 ms (1,040,040 cycles, 0.1% tol)");
   check((h>=pulse_1500us-10)&&(h<=pulse_1500us+10),"1.5 ms high time");
   // 0.5 ms minimum
   pulse_cycles=pulse_500us;
   repeat(1040050) @(posedge clk);
   measure_period(h,p);
   $display("DBG 0.5ms: h=%0d p=%0d",h,p);
   check((h>=pulse_500us-10)&&(h<=pulse_500us+10),"0.5 ms high time");
   // 2.5 ms maximum
   pulse_cycles=pulse_2500us;
   repeat(1040050) @(posedge clk);
   measure_period(h,p);
   $display("DBG 2.5ms: h=%0d p=%0d",h,p);
   check((h>=pulse_2500us-10)&&(h<=pulse_2500us+10),"2.5 ms high time");
   // Reset returns to safe low
   @(negedge clk); rst_n=0; #50;
   check(pwm===1'b0,"reset forces PWM low");
   if(errors==0) $display("PASS tb_servo_controller period and pulse widths");
   else $display("FAIL tb_servo_controller with %0d error(s)",errors);
   $finish;
 end
endmodule