`timescale 1ns/1ps
module tb_vision_buzzer;
 reg clk=0;always #5 clk=~clk;
 reg rst=0,alarm=0;
 wire buzzer;
 integer n;
 vision_buzzer #(.CLK_HZ(16000)) dut(clk,rst,alarm,buzzer);
 task tick;begin @(posedge clk);#1;end endtask
 task check(input bit ok,input string message);if(!ok)$fatal(1,"%s",message);endtask
 initial begin
  tick;check(buzzer===1,"reset is silent (active-low output)");
  @(negedge clk);rst=1;repeat(10)begin tick;check(buzzer===1,"idle is silent");end
  @(negedge clk);alarm=1;
  for(n=1;n<=3200;n=n+1)begin
   tick;check(buzzer===(((n/2)%2)==0),"4 kHz carrier has the correct half period");
  end
  for(n=3201;n<=16000;n=n+1)begin tick;check(buzzer===1,"800 ms gap is silent");end
  begin : repeat_window
   reg low_seen; low_seen=0;
   repeat(3200)begin tick;if(buzzer===0)low_seen=1;end
   check(low_seen,"persistent alarm repeats the beep");
  end
  @(negedge clk);alarm=0;#1;check(buzzer===1,"clearing alarm immediately silences output");
  repeat(4)tick;
  @(negedge clk);alarm=1;
  begin : restart_window
   reg low_seen; low_seen=0;
   repeat(3200)begin tick;if(buzzer===0)low_seen=1;end
   check(low_seen,"new confirmed alarm restarts in sounding interval");
  end
  @(negedge clk);rst=0;#1;check(buzzer===1,"reset during sound returns to silent state");
  $display("PASS tb_vision_buzzer carrier, envelope, clear, restart and reset");$finish;
 end
endmodule
