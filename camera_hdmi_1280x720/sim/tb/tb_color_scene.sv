`timescale 1ns/1ps
module tb_color_scene;
 localparam W=256,H=160,C=9;
 reg clk=0;always #5 clk=~clk;
 reg rst=0,de=0,fs=0,fe=0;reg [C-1:0] x=0,y=0;
 reg [23:0] rgb=0;wire [1:0] color,light;
 wire signed [15:0] top,bottom,ts,bs;wire valid,locked;
 integer xx,yy,i,level,tilt,occlude,missing,shift=0;
 vision_color_classifier classifier(rgb,color);
 vision_belt_lines #(.IMG_W(W),.IMG_H(H),.COORD_W(C),.FIT_TOL(3)) belt(
  clk,rst,de,fs,fe,x,y,rgb[7:0],color,top,bottom,ts,bs,valid,locked);
 vision_light_monitor #(.COORD_W(C)) monitor(clk,rst,de,fs,fe,1'b1,x,y,rgb,light);
 task check(input bit cond,input string msg);begin if(!cond)$fatal(1,"SCENE FAIL %s top=%0d bottom=%0d slope=%0d lock=%b",msg,top,bottom,ts,locked);end endtask
 task frame;
  integer val,t,b;
  begin
   for(yy=0;yy<H;yy=yy+1) for(xx=0;xx<W+32;xx=xx+1) begin
    @(negedge clk);de=xx<W;fs=xx==0&&yy==0;fe=xx==W-1&&yy==H-1;x=xx;y=yy;
    t=32+tilt*xx/16+shift;b=112+tilt*xx/16+shift;
    val=(yy>=t&&yy<b)?90:180;
    if(missing!=0) val=90;
    if(level==1) val=val/8;
    if(level==2) val=val+65;
    if(level==3) val=0;
    if(level==4) val=255;
    rgb={8'(val),8'(val),8'(val)};
    // Two corrupted columns must not defeat the other three consensus points.
    if(occlude && (xx==32 || xx==224) && yy>=20&&yy<145) rgb=24'hc02020;
   end
   @(negedge clk);de=0;fs=0;fe=0;repeat(256) @(negedge clk);
  end
 endtask
 task classify(input [23:0] v,input [1:0] expected);begin rgb=v;#1;check(color===expected,"relative classifier");end endtask
 initial begin
  level=0;tilt=0;occlude=0;missing=0;repeat(4)@(negedge clk);rst=1;
  classify(24'h180909,1);classify(24'h091809,2);classify(24'h090918,3);
  classify(24'hc04848,1);classify(24'h48c048,2);classify(24'h4848c0,3);
  classify(24'hf0d8d8,1);classify(24'hd8f0d8,2);classify(24'hd8d8f0,3);
  classify(24'h0c0404,1);classify(24'h040c04,2);classify(24'h04040c,3);
  classify(24'h808080,0);classify(24'h000000,0);classify(24'hffffff,0);classify(24'hfff000,0);
  classify(24'h162d14,2);classify(24'h21110f,1);classify(24'h0f1f24,3);
  repeat(5)frame;check(valid&&locked&&top==32&&bottom==112,"horizontal acquisition");check(light==0,"normal light");
  for(i=0;i<8;i=i+1)begin shift=(i%2)?1:-1;frame;check(top==32&&bottom==112,"one-pixel edge jitter held by deadband");end
  shift=20;frame;check(top==32&&bottom==112,"single-frame edge jump rejected");
  shift=0;repeat(5)frame;check(locked&&top==32,"jump recovery without visible snap");
  tilt=1;repeat(12)frame;check(locked&&ts>180&&ts<300,"sloping belt fit");
  tilt=-1;repeat(12)frame;check(locked&&ts< -180&&ts> -300,"negative slope");
  occlude=1;repeat(4)frame;check(locked,"two occluded columns");occlude=0;
  level=1;repeat(4)frame;check(locked&&light==0,"dim but visible remains operational");
  level=2;repeat(4)frame;check(locked&&light==0,"bright but visible remains operational");
  missing=1;frame;check(valid&&!locked,"stale edge pauses counting but holds geometry");
  repeat(8)frame;check(valid&&!locked,"brief loss retains reliable geometry");
  repeat(5)frame;check(!valid&&!locked,"sustained loss hides lines");
  missing=0;level=0;repeat(5)frame;check(valid&&locked,"reacquisition");
  level=3;repeat(2)frame;check(light==1,"near-black invisible scene");
  level=4;repeat(2)frame;check(light==2,"fully clipped invisible scene");
  level=0;repeat(4)frame;check(light==0&&locked,"recovery");
  $display("PASS color_scene dark/bright visible operation, tilt, occlusion, loss/recovery");$finish;
 end
 initial begin #100000000;$fatal(1,"timeout");end
endmodule
