`timescale 1ns/1ps
module tb_color_lighting_objects;
 reg clk=0;always #5 clk=~clk;
 reg rst=0,de=0,fs=0,fe=0;reg [8:0] x=0,y=0;reg [23:0] rgb=0;
 wire [3:0] valid;wire [7:0] colours,shapes;wire analysis,overflow;
 integer c,light,f,xx,yy,k,serial=0,deadline,rects,circles,triangles;
 wire [31:0] result_frame;
 vision_objects #(.IMG_W(256),.IMG_H(160),.COORD_W(9),.MIN_RUN(8),.ROI_CLIP_ENABLE(1)) dut(
 .I_clk(clk),.I_rst_n(rst),.I_de(de),.I_frame_start(fs),.I_frame_end(fe),.I_x(x),.I_y(y),.I_rgb(rgb),.I_roi_edge(y==152),
 .O_valid(valid),.O_color(colours),.O_shape(shapes),.O_analysis_valid(analysis),.O_overflow(overflow),.O_result_frame(result_frame));
 function [23:0] pixel(input integer px,py,col,lighting,frame);
  integer dx,dy,r,g,b,dominant,other,pedestal,noise;reg workpiece;
  begin
   dx=px-125;dy=py-75;
   workpiece=(px>=15&&px<65&&py>=40&&py<110)||(dx*dx+dy*dy<=30*30)||
          (py>=40&&py<=110&&2*((px-210)<0?210-px:px-210)<=py-40);
   noise=(px*13+py*7+frame*11)%5;
   r=25+noise;g=20+noise;b=28+noise; // measured dark, slightly blue belt
   dominant=180;other=35;
   if(lighting==1)begin dominant=30;other=8;end
   if(lighting==2)begin dominant=245;other=215;end
   if(lighting==3)begin
    // Additive spatial flashlight gradient, still containing recoverable hue.
    pedestal=px/2;dominant=105+pedestal;other=20+pedestal;
   end
   if(workpiece)begin r=(col==1?dominant:other)+noise;g=(col==2?dominant:other)+noise;b=(col==3?dominant:other)+noise;end
   pixel={8'(r),8'(g),8'(b)};
   // Strongly blue reflective strip at ROI edge, large enough to pass area
   // and size filters. Must not displace a real object or appear as Unknown.
   if(py>=130&&py<=152&&px<240)pixel=24'h4070c0;
  end
 endfunction
 initial begin
  for(c=1;c<=3;c=c+1)begin
   @(negedge clk);rst=0;de=0;fs=0;fe=0;repeat(5)@(negedge clk);rst=1;serial=0;
   for(light=0;light<4;light=light+1)for(f=0;f<3;f=f+1)begin
    serial=serial+1;
    for(yy=0;yy<160;yy=yy+1)for(xx=0;xx<288;xx=xx+1)begin
     @(negedge clk);de=xx<256;fs=xx==0&&yy==0;fe=xx==255&&yy==159;x=xx;y=yy;
     rgb=de?pixel(xx,yy,c,light,f):0;
    end
    @(negedge clk);de=0;fs=0;fe=0;deadline=0;
    while(result_frame!=serial&&deadline<600000)begin @(negedge clk);deadline=deadline+1;end
    if(deadline==600000)$fatal(1,"analysis timeout");
    if(f==2)begin
     rects=0;circles=0;triangles=0;
     for(k=0;k<4;k=k+1)if(valid[k])begin
      if(colours[k*2+:2]!=c)$fatal(1,"colour changed under lighting");
      if(shapes[k*2+:2]==1)rects=rects+1;
      if(shapes[k*2+:2]==2)circles=circles+1;
      if(shapes[k*2+:2]==3)triangles=triangles+1;
     end
     if(!analysis||overflow||rects!=1||circles!=1||triangles!=1)
      $fatal(1,"production run8 shapes c=%d light=%d valid=%b shapes=%h",c,light,valid,shapes);
    end
   end
  end
  $display("PASS production MIN_RUN8: nine colour/shapes, dim, bright, additive flashlight gradient and blue-biased belt noise");$finish;
 end
endmodule
