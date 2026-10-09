`timescale 1ns/1ps
module tb_vision_inspection #(parameter BOUNDARY=1);
 reg clk=0;always #5 clk=~clk;
 reg rst=0,de=0,fs=0,fe=0;reg [8:0] x=0,y=0;reg [23:0] rgb=0;
 reg signed [12:0] belt=0;
 wire [3:0] valid,clipped;wire [7:0] shapes;wire [35:0] angles;wire [11:0] alarms;wire [31:0] frame_no;
 wire buzzer_alarm;
 integer kind=1,co=1000,si=0,center_y=110,near_gap=20,serial=0,xx,yy,n,watch;
 reg boundary=0,disturb=0;
 vision_objects #(.IMG_W(320),.IMG_H(240),.COORD_W(9),.MIN_RUN(8),.MIN_AREA(256),
  .ROI_CLIP_ENABLE(1),.INSPECTION_ENABLE(1),.BELT_BOUNDARY_ENABLE(BOUNDARY),.UNKNOWN_HOLD(2)) dut(
  .I_clk(clk),.I_rst_n(rst),.I_de(de),.I_frame_start(fs),.I_frame_end(fe),.I_x(x),.I_y(y),.I_rgb(rgb),
  .I_roi_edge(boundary&&(y<78||y>172)),.I_belt_slope(belt),
  .O_valid(valid),.O_clipped(clipped),.O_shape(shapes),.O_angle(angles),.O_alarm(alarms),.O_buzzer_alarm(buzzer_alarm),.O_result_frame(frame_no));
 function [23:0] pixel(input integer px,py);
  integer qx,qy;reg hit;begin
   qx=co*(px-160)+si*(py-center_y);qy=-si*(px-160)+co*(py-center_y);
   case(kind)
    0:hit=0;
    1:hit=qx>=-48000&&qx<=48000&&qy>=-20000&&qy<=20000;
    2:hit=(px-160)*(px-160)+(py-center_y)*(py-center_y)<=1600;
    3:hit=qy>=0&&qy<=50000&&qx*5>=-350000+3*qy&&qx*5<=350000-11*qy;
    5:hit=qy>=0&&qy<=60000&&qx*6+qy*7<=426000&&-qx*6+qy*7<=420000;
    default:hit=py>=95&&py<=135&&((px>=50&&px<=100)||(px>=100+near_gap&&px<=150+near_gap));
   endcase
   if(disturb&&px>145&&px<175&&py<center_y+30)hit=0;
   pixel=hit?24'h3048c0:24'h202020;
  end
 endfunction
 task reset;begin @(negedge clk);rst=0;de=0;fs=0;fe=0;repeat(5)@(negedge clk);rst=1;serial=0;end endtask
 task frame;begin
  serial=serial+1;
  for(yy=0;yy<240;yy=yy+1)for(xx=0;xx<352;xx=xx+1)begin
   @(negedge clk);de=xx<320;fs=xx==0&&yy==0;fe=xx==319&&yy==239;x=xx;y=yy;rgb=de?pixel(xx,yy):0;
  end
  @(negedge clk);de=0;fs=0;fe=0;watch=0;
  while(frame_no!=serial&&watch<800000)begin @(negedge clk);watch=watch+1;end
  if(watch==800000)$fatal(1,"inspection analysis timeout");
  $display("INSPECT kind=%d valid=%b shape=%h angle=%d alarm=%h",kind,valid,shapes,$signed(angles[8:0]),alarms);
 end endtask
 task settle;begin repeat(3)frame;end endtask
 task check(input bit ok,input string message);if(!ok)$fatal(1,"%s",message);endtask
 initial begin
  reset;settle;check(valid[0]&&shapes[1:0]==1&&!alarms[1],"horizontal rectangle normal");
  co=0;si=1000;reset;settle;check(shapes[1:0]==1&&alarms[1]&&($signed(angles[8:0])>=88||$signed(angles[8:0])<= -88),"vertical long edge is 90deg, not zero");
  co=940;si=342;belt=1491;reset;settle;check(shapes[1:0]==1&&!alarms[1]&&$signed(angles[8:0])<3&&$signed(angles[8:0])> -3,"angle relative to sloped belt");
  belt=0;kind=3;co=1000;si=0;reset;settle;check(shapes[1:0]==3&&!alarms[1],"triangle acute tip right, longest side parallel");
  co=-1000;reset;settle;check(shapes[1:0]==3&&!alarms[1]&&$signed(angles[8:0])>=-2&&$signed(angles[8:0])<=2,"horizontal reversed triangle has zero geometric tilt");
  if(!BOUNDARY)check(alarms[2],"reliable reverse heading is separate from Tilt");
  kind=5;co=1000;si=0;reset;settle;check(shapes[1:0]==3&&!alarms[1]&&!alarms[2],"near isosceles horizontal triangle has no false Tilt or Reverse");
  kind=3;
  co=866;si=500;reset;settle;check(shapes[1:0]==3&&alarms[1]&&$signed(angles[8:0])>=27&&$signed(angles[8:0])<=33,"triangle 30 degree tilt");
  kind=2;reset;settle;check(shapes[1:0]==2&&!alarms[1],"circle excludes tilt");
  kind=1;co=1000;si=0;center_y=160;boundary=1;reset;settle;
  if(BOUNDARY)check(shapes[1:0]==1&&alarms[2]&&!clipped[0],"crossing physical belt retains rectangle and raises Edge");
  else check(clipped[0]&&!alarms[2],"production outside-belt inspection disabled");
  boundary=0;center_y=110;kind=4;near_gap=20;reset;settle;check(alarms==0,"20 pixel contour gap is not near");
  near_gap=19;reset;settle;check(alarms[0]&&alarms[3],"19 pixel contour gap raises Near on both");
  kind=3;reset;settle;disturb=1;frame;check(shapes[1:0]==3,"one uncertain shape frame held");
  frame;check(shapes[1:0]==3,"two uncertain frames held");frame;check(shapes[1:0]==0,"sustained uncertainty becomes Unknown");
  disturb=0;settle;check(shapes[1:0]==3,"triangle classification recovery");
  kind=4;near_gap=19;reset;
  repeat(4)begin frame;check(!buzzer_alarm,"Near cannot sound before five consecutive frames");end
  frame;check(buzzer_alarm,"Near sounds on the fifth frame");
  repeat(2)begin frame;check(buzzer_alarm,"sustained Near saturates without wrapping");end
  near_gap=20;frame;check(!buzzer_alarm&&alarms[0],"clear frame stops sound while visual alarm is retained");
  near_gap=19;repeat(4)begin frame;check(!buzzer_alarm,"Near must requalify after one clear frame");end
  frame;check(buzzer_alarm,"Near requalifies on fifth frame");
  kind=0;frame;check(!buzzer_alarm,"missing target breaks sound confirmation");
  kind=4;repeat(4)begin frame;check(!buzzer_alarm,"held track alarm cannot qualify a missing frame");end
  frame;check(buzzer_alarm,"Near requalifies after missing target");
  kind=1;co=0;si=1000;reset;
  repeat(4)begin frame;check(!buzzer_alarm,"Tilt cannot sound before five consecutive frames");end
  frame;check(buzzer_alarm&&alarms[1],"Tilt sounds on the fifth frame");
  co=1000;si=0;frame;check(!buzzer_alarm,"horizontal frame breaks Tilt confirmation");
  co=0;si=1000;repeat(4)begin frame;check(!buzzer_alarm,"Tilt must requalify after interruption");end
  frame;check(buzzer_alarm,"Tilt requalifies on fifth frame");
  if(!BOUNDARY)begin
   kind=3;co=-1000;si=0;reset;
   repeat(4)begin frame;check(!buzzer_alarm,"Reverse cannot sound before five consecutive frames");end
   frame;check(buzzer_alarm&&alarms[2],"Reverse sounds on the fifth frame");
  end
  reset;check(!buzzer_alarm,"reset silences a confirmed alarm");
  $display("PASS inspection: directed tilt, belt slope, circle exclusion, near threshold, belt crossing and unknown hold");$finish;
 end
endmodule

module tb_inspection_production;
 tb_vision_inspection #(.BOUNDARY(0)) test();
endmodule
