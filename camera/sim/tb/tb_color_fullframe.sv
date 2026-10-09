`timescale 1ns/1ps
module tb_color_fullframe;
 localparam HT=1344,VT=635,W=1024,H=600,NF=9,L=6*HT+22,N=HT*VT*NF;
 reg clk=0;always #5 clk=~clk;
 reg rst=0;reg [4:0] token=0;reg [23:0] source_rgb=0;
 wire [4:0] read_token,full_token;wire [23:0] read_rgb,pix;
 wire ode,ofs,olast,ofe,ohs,ovs;wire [31:0] count;
 integer tick,f,x,y,rx,ry,rf,rt,fd,opixels=0,checked=0;
 reg window,expected_de;reg [23:0] original;
 vision_delay #(.WIDTH(29),.CYCLES(2)) unpack(clk,rst,{token,source_rgb},{read_token,read_rgb});
 vision_delay #(.WIDTH(5),.CYCLES(L-3)) full_raster(clk,rst,token,full_token);
 vision_hdmi_adapter #(.IMG_W(W),.IMG_H(H),.H_TOTAL(HT),.COLOR_ONLY(0),.PIXEL_CLK_HZ(52002000)) dut(
  .I_clk(clk),.I_rst_n(rst),.I_de(read_token[4]),.I_frame_start(read_token[3]),.I_line_end(read_token[2]),.I_frame_end(1'b0),
  .I_hsync(read_token[1]),.I_vsync(read_token[0]),.I_rgb(read_rgb),.I_mode(3'd1),.I_algorithm(2'd1),
  .I_invert(1'b0),.I_scharr(1'b1),.I_edge_binary(1'b1),.I_ae_state(3'd2),.I_exposure(16'd900),.I_gain(16'd32),.I_ae_fault(1'b0),
  .I_wb({24'd0,10'd256,10'd256}),
  .O_rd_req(),.O_de(ode),.O_frame_start(ofs),.O_line_end(olast),.O_frame_end(ofe),.O_hsync(ohs),.O_vsync(ovs),.O_rgb(pix),
  .O_area(),.O_count(count),.O_red_count(),.O_green_count(),.O_blue_count(),.O_track_present(),.O_alarm(),
  .O_ae_fg_valid(),.O_ae_target_valid(),.O_ae_roi_valid());
 wire mde,mhs,mvs;wire [23:0] mpix;
 hdmi_mixer #(.H_OFFSET(0),.V_OFFSET(0)) mixer(
  .I_clk(clk),.I_rst_n(rst),.I_video_de(ode),.I_video_user(ofs),.I_video_last(olast),
  .I_video_hsync(ohs),.I_video_vsync(ovs),.I_video_rd_req(token[4]),.I_debug_status(4'd0),
  .I_video_rd_data(pix),.O_hdmi_de(mde),.O_video_rd_en(),.O_hdmi_hsync(mhs),.O_hdmi_vsync(mvs),.O_hdmi_data(mpix));
 function [23:0] source(input integer xx,yy,ff);
  integer r,g,b,dx,dy,level;
  begin
   r=(yy>=150+xx/32&&yy<450+xx/32)?96:160;g=r;b=r;
   dx=xx-110;dy=yy-280;
   if(dx*dx+dy*dy<=35*35)begin r=200;g=30;b=30;end
   if(xx>=270&&xx<350&&yy>=230&&yy<310)begin r=200;g=30;b=30;end
   if(yy>=230&&yy<330&&2*(xx-480)>=-(yy-230)&&2*(xx-480)<=(yy-230))begin r=30;g=45;b=200;end
   if(xx>=670+ff*25&&xx<750+ff*25&&yy>=240&&yy<300)begin r=30;g=200;b=30;end
   if(ff>=3&&ff<6)begin r=r/4;g=g/4;b=b/4;end
   if(ff>=6)begin r=160+r*3/8;g=160+g*3/8;b=160+b*3/8;end
   source={8'(r),8'(g),8'(b)};
  end
 endfunction
 initial begin
  fd=$fopen("color_fullframe.hex","w");
  repeat(4)@(negedge clk);rst=1;
  for(tick=0;tick<N+L;tick=tick+1)begin
   x=tick%HT;y=(tick/HT)%VT;f=tick/(HT*VT);
   window=tick<N&&x<W&&y<H;
   token={window,(window&&x==0&&y==0),(window&&x==W-1),(x>=1048&&x<1184),(y>=603&&y<609)};
   source_rgb=window?source(x,y,f):0;
   @(posedge clk);#1;
   rt=tick-L+1;rx=rt%HT;ry=(rt/HT)%VT;rf=rt/(HT*VT);
   expected_de=rt>=0&&rt<N&&rx<W&&ry<H;
   if(mde!==expected_de)$fatal(1,"DE alignment tick=%d",tick);
   if(rt>=0&&(mhs!==(rx>=1048&&rx<1184)||mvs!==(ry>=603&&ry<609)))$fatal(1,"raster sync mismatch");
   if(ode && (ofs!==(dut.ox==0&&dut.oy==0)||ofe!==(dut.ox==W-1&&dut.oy==H-1)))$fatal(1,"coordinate alignment");
   if(mde)begin
    opixels=opixels+1;
    // Unobstructed corners check actual video through all brightness changes.
    if(rx>=950&&ry>=500&&ry<530)begin
     original=source(rx,ry,rf);
     original={dut.u_pipeline.lift(original[23:16],dut.u_pipeline.gain),dut.u_pipeline.lift(original[15:8],dut.u_pipeline.gain),dut.u_pipeline.lift(original[7:0],dut.u_pipeline.gain)};
     if(mpix!==original)$fatal(1,"background RGB corruption");checked=checked+1;
    end
   end
   if(rt>=0&&rf==NF-1&&rx<W&&ry<H)$fdisplay(fd,"%06x",mde?mpix:24'd0);
   @(negedge clk);
  end
  $fclose(fd);
  if(opixels!=NF*W*H)$fatal(1,"wrong pixel count");
  if(!dut.u_pipeline.belt_locked||dut.u_pipeline.light_status!=0)$fatal(1,"belt or bright visible scene not operational");
  if(count!=1)$fatal(1,"expected one green crossing during visible lighting changes, got %d",count);
  if(dut.u_pipeline.object_valid!=15)$fatal(1,"expected four stable targets");
  $display("PASS color_fullframe pixels=%0d checked_background=%0d latency=%0d count=%0d",opixels,checked,L,count);$finish;
 end
endmodule
