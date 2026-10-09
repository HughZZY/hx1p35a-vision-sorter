`timescale 1ns/1ps
module tb_camera_write_guard #(parameter GUARD=32,BLACK_LEVEL=0);
 reg clk=0,ddr=0;always #5 clk=~clk;always #7 ddr=~ddr;
 reg rst=0,v=0,u=0,l=0;reg [95:0] data=0;
 wire av,au,al,gv,gl,pv,pu;wire [95:0] ad,gd;wire [127:0] pd;
 integer f,i,j,n,now_byte,left_byte,words=0,total=0;reg [127:0] expected;
 wire sv,su,sl;wire [95:0] sd;
 vision_smooth4 smooth(clk,rst,v,u,l,data,sv,su,sl,sd);
 function integer first_pass(input integer idx);
  integer a,b;
  begin a=idx%256;b=idx<3?a:(idx-3)%256;
   first_pass=(a-b>16||b-a>16)?a:(a+b+1)/2;
  end
 endfunction
 awb_frame #(.BLACK_LEVEL_R(BLACK_LEVEL),.BLACK_LEVEL_G(BLACK_LEVEL),.BLACK_LEVEL_B(BLACK_LEVEL)) awb(clk,rst,sl,su,sd,sv,,al,au,ad,av,1'b1);
 vision_delay #(.WIDTH(98),.CYCLES(GUARD)) guard(clk,rst,{al,av,ad},{gl,gv,gd});
 data_96bit_to_128bit pack(clk,rst,au,gv,gd,pu,pv,pd);
 video_in writer(.I_rst_n(rst),.I_camera_clk(clk),.I_camera_frame_start(pu),.I_camera_valid(pv),.I_camera_data(pd),
 .I_mipi_rx_error(1'b0),.I_ddr_clk(ddr),.I_display_pause(1'b0),.I_video_out_rd_busy(1'b1),.I_ddr_user_ready(1'b0));
 // The existing FIFO mock is not a storage model. Audit the actual write pins
 // and reset timing here, including exact byte ordering across 96/128 packing.
 always @(posedge clk)if(rst&&pv)begin
  if(writer.S_fifo_rst!==0)$fatal(1,"payload overlaps camera FIFO reset");
  for(j=0;j<16;j=j+1)begin
   n=words*16+j;now_byte=n%256;left_byte=n<3?now_byte:(n-3)%256;
   expected[127-j*8-:8]=(now_byte-left_byte>16||left_byte-now_byte>16)?now_byte:(now_byte+left_byte+1)/2;
   expected[127-j*8-:8]=expected[127-j*8-:8]>BLACK_LEVEL ? expected[127-j*8-:8]-BLACK_LEVEL : 0;
  end
  if(pd!==expected)$fatal(1,"packed byte ordering word=%0d got=%h want=%h",words,pd,expected);
  words=words+1;total=total+1;
 end
 initial begin
  repeat(8)@(negedge clk);rst=1;
  for(f=0;f<2;f=f+1)begin
   words=0;
   for(i=0;i<256;i=i+1)begin
    @(negedge clk);u=i==0;v=1;l=i==255;
    for(j=0;j<12;j=j+1)data[95-j*8-:8]=(i*12+j)%256;
   end
   @(negedge clk);u=0;v=0;l=0;repeat(100)@(negedge clk);
   if(words!=192)$fatal(1,"missing camera words %d",words);
  end
  if(total!=384)$fatal(1,"camera frame word count");
  $display("PASS camera write guard: SOF with immediate pixels, CDC reset exclusion, byte packing and full word count");$finish;
 end
endmodule

module tb_camera_black_guard;
 tb_camera_write_guard #(.BLACK_LEVEL(16)) test();
endmodule
