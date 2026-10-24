`timescale 1ns/1ps
module tb_belt_equivalence;
 parameter W=1024,H=600,C=11;
 reg clk=0,rst=0,de=0,fs=0,fe=0;
 reg [C-1:0] x=0,y=0;reg [7:0] gray=0;
 wire signed [15:0] top,bottom,ts,bs,rtop,rbottom,rts,rbs;
 wire valid,locked,rvalid,rlocked;
 integer frames=0,checks=0,locks=0,losses=0,seed=78141;
 integer f,row,col,slope,shift,noise,top_edge,bottom_edge,pixel,missing,occluded;
 integer a,b,idx;
 reg signed [15:0] old_value,new_value;
 always #5 clk=~clk;
 vision_belt_lines #(.IMG_W(W),.IMG_H(H),.COORD_W(C)) dut(
  clk,rst,de,fs,fe,x,y,gray,2'd0,top,bottom,ts,bs,valid,locked);
 vision_belt_lines_reference #(.IMG_W(W),.IMG_H(H),.COORD_W(C)) reference(
  clk,rst,de,fs,fe,x,y,gray,2'd0,rtop,rbottom,rts,rbs,rvalid,rlocked);
 always @(posedge clk) begin
  #1;
  if(rst) begin
   checks=checks+1;
   if({top,bottom,ts,bs,valid,locked}!=={rtop,rbottom,rts,rbs,rvalid,rlocked})
    $fatal(1,"BELT mismatch W=%0d frame=%0d xy=%0d,%0d",W,frames,x,y);
  end
 end
 task tick;begin @(negedge clk);end endtask
 task frame;
 begin
  tick;fs=1;de=0;fe=0;tick;fs=0;
  // Only the five columns are observed by this module. Supply every row at
  // those columns, preserving the same per-column sample history as a raster.
  for(row=0;row<H;row=row+1) for(col=0;col<5;col=col+1) begin
   x=W/8+col*((W*3)/16);y=row;
   top_edge=H/4+(slope*$signed({1'b0,x}))/64+shift;
   bottom_edge=(H*3)/4+(slope*$signed({1'b0,x}))/64+shift;
   pixel=(row>=top_edge&&row<bottom_edge)?50:180;
   if(missing) pixel=80;
   if(occluded && (col==0||col==4)) pixel=120;
   if(noise) pixel=pixel+($unsigned($random(seed))%7)-3;
   de=1;gray=pixel;tick;
  end
  de=0;fe=1;tick;fe=0;repeat(300)tick;
  frames=frames+1;
  if(locked) locks=locks+1; else losses=losses+1;
 end endtask
 initial begin
  // Exercise every old-value bit pattern against signed endpoints and zero,
  // plus local deadband/rounding and clamp boundaries. This also covers
  // low-16-bit wrap behavior outside normal image geometry.
  for(a=-32768;a<=32767;a=a+1) begin
   old_value=a;
   for(idx=0;idx<11;idx=idx+1) begin
    case(idx)
     0:b=-32768;1:b=32767;2:b=0;3:b=a-1;4:b=a+1;
     5:b=a-8;6:b=a+8;7:b=a-15;8:b=a+15;9:b=a-257;10:b=a+257;
    endcase
    new_value=b;
    if(dut.smooth(old_value,new_value,1,4)!==reference.smooth(old_value,new_value,1,4) ||
       dut.smooth(old_value,new_value,8,64)!==reference.smooth(old_value,new_value,8,64))
     $fatal(1,"smooth mismatch old=%0d new=%0d",old_value,new_value);
   end
  end
  repeat(4)tick;rst=1;slope=0;shift=0;noise=0;missing=0;occluded=0;
  repeat(6)frame;
  if(!locked) $fatal(1,"horizontal acquisition missing");
  for(f=0;f<8;f=f+1) begin shift=(f%2)?1:-1;frame;end
  shift=0;slope=1;repeat(18)frame;
  slope=-1;repeat(18)frame;
  occluded=1;repeat(6)frame;occluded=0;
  missing=1;repeat(16)frame;
  if(valid) $fatal(1,"sustained loss retained validity");
  missing=0;slope=0;repeat(7)frame;
  if(!locked) $fatal(1,"reacquisition missing");
  noise=1;
  for(f=0;f<80;f=f+1) begin
   slope=($unsigned($random(seed))%9)-4;
   shift=($unsigned($random(seed))%17)-8;
   missing=(f%13==0);occluded=(f%7==0);frame;
   if(f==40) begin rst=0;repeat(3)tick;rst=1;end
  end
  if(locks==0||losses==0) $fatal(1,"missing lock/loss coverage");
  $display("BELT EQUIVALENCE PASS W=%0d H=%0d cycles=%0d frames=%0d smooth_checks=1441792",W,H,checks,frames);
  $finish;
 end
 initial begin #100000000;$fatal(1,"timeout");end
endmodule
