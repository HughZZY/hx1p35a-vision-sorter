// Two-stage overlay: layout/character selection, then registered font row.
// The caller delays its complete token by two cycles and registers final RGB.
module vision_text_osd #(
 parameter integer IMG_W=1024,IMG_H=600,COORD_W=11,PROC_CYCLES=9914,PIXEL_CLK_HZ=75000000
)(
 input wire I_clk,I_rst_n,
 input wire [175:0] I_digits,
 input wire [39:0] I_total_bcd,I_latency_bcd,I_frame_bcd,
 input wire [2:0] I_tone_gain,
 input wire [23:0] I_raw_mean,
 input wire [4*COORD_W-1:0] I_label_x,I_label_y,
 input wire [35:0] I_angle,input wire [63:0] I_angle_digits,
 input wire signed [15:0] I_belt_top,I_belt_bottom,
 input wire I_belt_valid,I_belt_locked,input wire [1:0] I_light_status,
 input wire I_de,input wire [COORD_W-1:0] I_x,I_y,
 input wire [23:0] I_rgb,
 input wire [2:0] I_mode,input wire [1:0] I_algorithm,
 input wire I_invert,I_scharr,I_edge_binary,
 input wire [7:0] I_threshold,input wire I_threshold_valid,I_threshold_timeout,
 input wire [3:0] I_objects_valid,
 input wire [4*COORD_W-1:0] I_x_min,I_y_min,I_x_max,I_y_max,I_cx,I_cy,
 input wire [7:0] I_color,I_shape,input wire [31:0] I_id,
 input wire [11:0] I_alarm,input wire I_analysis_valid,I_overflow,
 input wire [3:0] I_clipped,input wire I_deadline_miss,I_target_overflow,
 input wire [31:0] I_result_frame,input wire [7:0] I_edge_low,I_edge_high,
 input wire [31:0] I_count,input wire [2:0] I_ae_state,
 input wire [31:0] I_red_count,I_green_count,I_blue_count,
 input wire [15:0] I_exposure,I_gain,input wire I_ae_fault,
 output wire [23:0] O_rgb
);
 reg [23:0] base_pixel;
 reg [7:0] ch_r;
 reg [2:0] xx_r,yy_r,xx_rr;
 reg [23:0] base_r,base_rr;
 reg text_r,text_rr,de_r,de_rr;
 reg [4:0] font_row;
 wire [34:0] font_bits=glyph(ch_r);
 assign O_rgb=!de_rr ? 24'd0 : (text_rr && xx_rr<5 && font_row[4-xx_rr]) ? 24'hffffff : base_rr;
 wire logo_hit,logo_red;
 logo_osd #(.X0(16),.Y0(IMG_H-50)) u_logo(.I_x(I_x),.I_y(I_y),.O_hit(logo_hit),.O_red(logo_red));
function [34:0] glyph;
 input [7:0] c;
 begin case(c)
 8'd97: glyph=35'h000e0be2f;
 8'd98: glyph=35'h4216cc63e;
 8'd99: glyph=35'h000f8420f;
 8'd100: glyph=35'h042d9c62f;
 8'd101: glyph=35'h000e8fe0f;
 8'd102: glyph=35'h1928e2108;
 8'd103: glyph=35'h01f18bc2e;
 8'd104: glyph=35'h4216cc631;
 8'd105: glyph=35'h100c2108e;
 8'd106: glyph=35'h080610a4c;
 8'd107: glyph=35'h4212a6292;
 8'd108: glyph=35'h30842108e;
 8'd109: glyph=35'h001aad6b5;
 8'd110: glyph=35'h0016cc631;
 8'd111: glyph=35'h000e8c62e;
 8'd112: glyph=35'h03d18fa10;
 8'd113: glyph=35'h01f18bc21;
 8'd114: glyph=35'h0017c4210;
 8'd115: glyph=35'h000f8383e;
 8'd116: glyph=35'h211c42126;
 8'd117: glyph=35'h00118c66d;
 8'd118: glyph=35'h00118c544;
 8'd119: glyph=35'h00118d6aa;
 8'd120: glyph=35'h001151151;
 8'd121: glyph=35'h02318bc2e;
 8'd122: glyph=35'h001f1111f;
 8'd48: glyph=35'h3a33ae62e;
 8'd49: glyph=35'h11842108e;
 8'd50: glyph=35'h3a211111f;
 8'd51: glyph=35'h78217043e;
 8'd52: glyph=35'h08ca97c42;
 8'd53: glyph=35'h7e10f043e;
 8'd54: glyph=35'h3a10f462e;
 8'd55: glyph=35'h7c2222108;
 8'd56: glyph=35'h3a317462e;
 8'd57: glyph=35'h3a317842e;
 8'd32: glyph=35'h000000000;
 8'd65: glyph=35'h3a31fc631;
 8'd66: glyph=35'h7a31f463e;
 8'd67: glyph=35'h3a308422e;
 8'd68: glyph=35'h7a318c63e;
 8'd69: glyph=35'h7e10f421f;
 8'd70: glyph=35'h7e10f4210;
 8'd71: glyph=35'h3a30bc62f;
 8'd72: glyph=35'h4631fc631;
 8'd73: glyph=35'h38842108e;
 8'd74: glyph=35'h1c4214a4c;
 8'd75: glyph=35'h4654c5251;
 8'd76: glyph=35'h42108421f;
 8'd77: glyph=35'h4775ac631;
 8'd78: glyph=35'h47359c631;
 8'd79: glyph=35'h3a318c62e;
 8'd80: glyph=35'h7a31f4210;
 8'd81: glyph=35'h3a318d64d;
 8'd82: glyph=35'h7a31f5251;
 8'd83: glyph=35'h3e107043e;
 8'd84: glyph=35'h7c8421084;
 8'd85: glyph=35'h46318c62e;
 8'd86: glyph=35'h46318c544;
 8'd87: glyph=35'h4631ad6aa;
 8'd88: glyph=35'h462a22a31;
 8'd89: glyph=35'h462a21084;
 8'd90: glyph=35'h7c222221f;
 8'd58: glyph=35'h008401080;
 8'd47: glyph=35'h044222110;
 8'd45: glyph=35'h0000f8000;
 8'd43: glyph=35'h0084f9080;
 8'd35: glyph=35'h2bea57d40;
 8'd46: glyph=35'h0000000c6;
 8'd62: glyph=35'h410410444;
 8'd63: glyph=35'h3a2111004;
 default:glyph=0;
 endcase end
endfunction
function [7:0] mode_word;
input [3:0] value; input integer pos;
begin mode_word=8'd32; case(value)
0:case(pos)
0:mode_word=8'd79;
1:mode_word=8'd114;
2:mode_word=8'd105;
3:mode_word=8'd103;
4:mode_word=8'd105;
5:mode_word=8'd110;
endcase
1:case(pos)
0:mode_word=8'd67;
1:mode_word=8'd111;
2:mode_word=8'd108;
3:mode_word=8'd111;
4:mode_word=8'd114;
endcase
2:case(pos)
0:mode_word=8'd71;
1:mode_word=8'd114;
2:mode_word=8'd101;
3:mode_word=8'd121;
endcase
3:case(pos)
0:mode_word=8'd84;
1:mode_word=8'd104;
2:mode_word=8'd114;
3:mode_word=8'd101;
4:mode_word=8'd115;
5:mode_word=8'd104;
6:mode_word=8'd111;
7:mode_word=8'd108;
8:mode_word=8'd100;
9:mode_word=8'd105;
10:mode_word=8'd110;
11:mode_word=8'd103;
endcase
4:case(pos)
0:mode_word=8'd69;
1:mode_word=8'd100;
2:mode_word=8'd103;
3:mode_word=8'd101;
endcase
endcase end
endfunction
function [7:0] threshold_word;
input [3:0] value; input integer pos;
begin threshold_word=8'd32; case(value)
0:case(pos)
0:threshold_word=8'd79;
1:threshold_word=8'd116;
2:threshold_word=8'd115;
3:threshold_word=8'd117;
endcase
1:case(pos)
0:threshold_word=8'd73;
1:threshold_word=8'd116;
2:threshold_word=8'd101;
3:threshold_word=8'd114;
4:threshold_word=8'd97;
5:threshold_word=8'd116;
6:threshold_word=8'd105;
7:threshold_word=8'd118;
8:threshold_word=8'd101;
endcase
2:case(pos)
0:threshold_word=8'd70;
1:threshold_word=8'd105;
2:threshold_word=8'd120;
3:threshold_word=8'd101;
4:threshold_word=8'd100;
endcase
endcase end
endfunction
function [7:0] shape_word;
input [3:0] value; input integer pos;
begin shape_word=8'd32; case(value)
0:case(pos)
0:shape_word=8'd85;
1:shape_word=8'd110;
2:shape_word=8'd107;
3:shape_word=8'd110;
4:shape_word=8'd111;
5:shape_word=8'd119;
6:shape_word=8'd110;
endcase
1:case(pos)
0:shape_word=8'd82;
1:shape_word=8'd101;
2:shape_word=8'd99;
3:shape_word=8'd116;
4:shape_word=8'd97;
5:shape_word=8'd110;
6:shape_word=8'd103;
7:shape_word=8'd108;
8:shape_word=8'd101;
endcase
2:case(pos)
0:shape_word=8'd67;
1:shape_word=8'd105;
2:shape_word=8'd114;
3:shape_word=8'd99;
4:shape_word=8'd108;
5:shape_word=8'd101;
endcase
3:case(pos)
0:shape_word=8'd84;
1:shape_word=8'd114;
2:shape_word=8'd105;
3:shape_word=8'd97;
4:shape_word=8'd110;
5:shape_word=8'd103;
6:shape_word=8'd108;
7:shape_word=8'd101;
endcase
endcase end
endfunction
function [7:0] color_word;
input [3:0] value; input integer pos;
begin color_word=8'd32; case(value)
0:case(pos)
0:color_word=8'd78;
1:color_word=8'd111;
2:color_word=8'd110;
3:color_word=8'd101;
endcase
1:case(pos)
0:color_word=8'd82;
1:color_word=8'd101;
2:color_word=8'd100;
endcase
2:case(pos)
0:color_word=8'd71;
1:color_word=8'd114;
2:color_word=8'd101;
3:color_word=8'd101;
4:color_word=8'd110;
endcase
3:case(pos)
0:color_word=8'd66;
1:color_word=8'd108;
2:color_word=8'd117;
3:color_word=8'd101;
endcase
endcase end
endfunction
function [7:0] ae_word;
input [3:0] value; input integer pos;
begin ae_word=8'd32; case(value)
0:case(pos)
0:ae_word=8'd87;
1:ae_word=8'd65;
2:ae_word=8'd82;
3:ae_word=8'd77;
4:ae_word=8'd85;
5:ae_word=8'd80;
endcase
1:case(pos)
0:ae_word=8'd78;
1:ae_word=8'd79;
2:ae_word=8'd32;
3:ae_word=8'd84;
4:ae_word=8'd65;
5:ae_word=8'd82;
6:ae_word=8'd71;
7:ae_word=8'd69;
8:ae_word=8'd84;
endcase
2:case(pos)
0:ae_word=8'd72;
1:ae_word=8'd79;
2:ae_word=8'd76;
3:ae_word=8'd68;
endcase
3:case(pos)
0:ae_word=8'd85;
1:ae_word=8'd80;
endcase
4:case(pos)
0:ae_word=8'd68;
1:ae_word=8'd79;
2:ae_word=8'd87;
3:ae_word=8'd78;
endcase
5:case(pos)
0:ae_word=8'd87;
1:ae_word=8'd65;
2:ae_word=8'd73;
3:ae_word=8'd84;
endcase
6:case(pos)
0:ae_word=8'd76;
1:ae_word=8'd73;
2:ae_word=8'd77;
3:ae_word=8'd73;
4:ae_word=8'd84;
endcase
7:case(pos)
0:ae_word=8'd70;
1:ae_word=8'd65;
2:ae_word=8'd85;
3:ae_word=8'd76;
4:ae_word=8'd84;
endcase
endcase end
endfunction

 function [7:0] bcd_digit;
 input [15:0] value;input integer place;
 begin bcd_digit=8'd48+((value>>(place*4))&16'hf);end endfunction
 function [7:0] fixed_char;
 input [8*96-1:0] s;input integer pos;
 begin fixed_char=(s >> (8*(95-pos)));end endfunction
 integer col,row,xx,yy,k,n,ox0,oy0,ox1,oy1,cx,cy,lx,ly;
 reg [7:0] ch;
 reg [34:0] bits;
 reg panel,text_hit,box_hit,cross_hit,label_hit;
 reg [23:0] ink;
 reg [8*96-1:0] line_text;
 always @(posedge I_clk or negedge I_rst_n) begin
  if(!I_rst_n) begin ch_r<=32;xx_r<=0;yy_r<=0;xx_rr<=0;base_r<=0;base_rr<=0;text_r<=0;text_rr<=0;de_r<=0;de_rr<=0;font_row<=0;end
  else begin
   ch_r<=ch;xx_r<=xx[2:0];yy_r<=yy[2:0];base_r<=base_pixel;text_r<=text_hit && xx<5 && yy<7;de_r<=I_de;
   xx_rr<=xx_r;base_rr<=base_r;text_rr<=text_r;de_rr<=de_r;
   case(yy_r)
    0:font_row<=font_bits[34:30];1:font_row<=font_bits[29:25];2:font_row<=font_bits[24:20];
    3:font_row<=font_bits[19:15];4:font_row<=font_bits[14:10];5:font_row<=font_bits[9:5];
    6:font_row<=font_bits[4:0];default:font_row<=0;
   endcase
  end
 end
 always @* begin
  base_pixel=I_rgb;ch=32;bits=0;panel=0;text_hit=0;box_hit=0;cross_hit=0;label_hit=0;
  col=0;row=0;xx=0;yy=0;ox0=0;oy0=0;ox1=0;oy1=0;cx=0;cy=0;lx=0;ly=0;n=0;
  ink=24'hffffff;line_text={96{8'd32}};
  for(k=0;k<4;k=k+1) if(I_objects_valid[k]) n=n+1;
  if(I_mode==1 || I_mode==3) begin
   // The inspection/counting line is at 4/5 of the active image width.
   if(I_mode==1 && I_x==(IMG_W*4)/5) base_pixel=24'hffff00;
   // A cyan centerline provides a stable horizontal reference in Color mode.
   if(I_mode==1 && I_y==IMG_H/2) base_pixel=24'h00ffff;
   if(I_mode==1 && I_belt_valid) begin
    if($signed({1'b0,I_y})==I_belt_top || $signed({1'b0,I_y})==I_belt_bottom) base_pixel=24'hff9000;
   end
   for(k=0;k<4;k=k+1) begin
    ox0=I_x_min[k*COORD_W+:COORD_W];oy0=I_y_min[k*COORD_W+:COORD_W];
    ox1=I_x_max[k*COORD_W+:COORD_W];oy1=I_y_max[k*COORD_W+:COORD_W];
    cx=I_cx[k*COORD_W+:COORD_W];cy=I_cy[k*COORD_W+:COORD_W];
    if(I_objects_valid[k]) begin
     box_hit=((I_y==oy0||I_y==oy1)&&I_x>=ox0&&I_x<=ox1)||((I_x==ox0||I_x==ox1)&&I_y>=oy0&&I_y<=oy1);
     cross_hit=(I_y==cy&&I_x+4>=cx&&I_x<=cx+4)||(I_x==cx&&I_y+4>=cy&&I_y<=cy+4);
     if(box_hit && I_mode==1) begin
       case(I_color[k*2+:2])
        2'd1: base_pixel=24'hff3030;
        2'd2: base_pixel=24'h20e070;
        2'd3: base_pixel=24'h4080ff;
        default: base_pixel=24'hffffff;
       endcase
        // Alarm borders use magenta so they remain distinct from a red
        // workpiece border; the buzzer carries the urgent attention cue.
        if(|I_alarm[k*3+:3]) base_pixel=24'hff00ff;
       text_hit=0;
     end
     if(cross_hit && I_mode==1) begin base_pixel=24'h00ffff;text_hit=0;end
     lx=I_label_x[k*COORD_W+:COORD_W];ly=I_label_y[k*COORD_W+:COORD_W];
     if(I_x>=lx&&I_x<lx+192&&I_y>=ly&&I_y<ly+16) begin
      col=(I_x-lx)>>3;xx=(I_x-lx)&7;yy=((I_y-ly)>>1);
      ch=32;
      if(col==0) ch=35;
      else if(col==1||col==2) ch=48;
      else if(col==3)begin
       case(I_color[k*2+:2])
        1:ch=48+I_shape[k*2+:2];
        2:ch=51+I_shape[k*2+:2];
        3:ch=54+I_shape[k*2+:2];
        default:ch=48;
       endcase
      end
      else if(col>=5&&col<10) ch=color_word({2'd0,I_color[k*2+:2]},col-5);
      else if(col>=11) ch=shape_word({2'd0,I_shape[k*2+:2]},col-11);
      if(I_mode==3) ch=shape_word({2'd0,I_shape[k*2+:2]},col);
      text_hit=1;base_pixel=24'h101010;
     end
     if(I_mode==1 && |I_alarm[k*3+:3] && I_x>=lx&&I_x<lx+192&&I_y>=ly+16&&I_y<ly+32)begin
      col=(I_x-lx)>>3;xx=(I_x-lx)&7;yy=(I_y-ly-16)>>1;
      line_text={96{8'd32}};
      if(I_alarm[k*3+1])begin
       line_text[8*96-1-:8*5]="Tilt:";
       line_text[8*(96-9)-1-:8*3]="deg";
      end
      if(I_alarm[k*3])line_text[8*(96-13)-1-:8*4]="Near";
      if(I_alarm[k*3+2])line_text[8*(96-18)-1-:8*7]="Reverse";
      ch=fixed_char(line_text,col);
      if(I_alarm[k*3+1]&&col==5)ch=I_angle[k*9+8]?45:43;
      if(I_alarm[k*3+1]&&col>=6&&col<=8)ch=bcd_digit(I_angle_digits[k*16+:16],8-col);
      text_hit=1;base_pixel=24'h401010;
     end
    end
   end
  end
  if(I_x>=12 && I_x<188 && I_y>=IMG_H-54 && I_y<IMG_H-14) begin base_pixel=24'hf8f8f8;text_hit=0;end
  if(logo_hit) begin base_pixel=logo_red ? 24'he5232f : 24'h18264a;text_hit=0;end
  if(I_mode!=1&&I_x>=8&&I_x<776&&I_x<IMG_W-8&&I_y>=8&&I_y<40) begin
   panel=1;col=(I_x-8)>>3;row=(I_y-8)>>4;xx=(I_x-8)&7;yy=((I_y-8)&15)>>1;
   if(row==0) begin
    line_text[8*96-1-:8*6]="MODE: ";
    line_text[8*(96-21)-1-:8*5]="ALG: ";
    if(I_mode==3) begin
     line_text[8*(96-40)-1-:8*5]="POL: ";
     if(I_invert) line_text[8*(96-45)-1-:8*7]="Inverse";
     else line_text[8*(96-45)-1-:8*6]="Normal";
     line_text[8*(96-55)-1-:8*2]="T:";
    end else if(I_mode==4) begin
     if(I_scharr) line_text[8*(96-26)-1-:8*15]="Gaussian+Scharr";
     else line_text[8*(96-26)-1-:8*5]="Sobel";
     line_text[8*(96-43)-1-:8*5]="VIEW:";
     if(I_edge_binary) line_text[8*(96-49)-1-:8*7]="Contour";
     else line_text[8*(96-49)-1-:8*8]="Strength";
     line_text[8*(96-61)-1-:8*16]="T:008/016 LINK:2";
    end else if(I_mode==1) line_text[8*(96-26)-1-:8*9]="RGB+Shape";
    else if(I_mode==2) line_text[8*(96-26)-1-:8*5]="Luma8";
    else line_text[8*(96-26)-1-:8*7]="RGB raw";
    ch=fixed_char(line_text,col);
    if(col>=6&&col<19) ch=mode_word({1'b0,I_mode},col-6);
    if(I_mode==4&&col>=63&&col<=65) ch=bcd_digit(I_digits[128+:16],65-col);
    if(I_mode==4&&col>=67&&col<=69) ch=bcd_digit(I_digits[144+:16],69-col);
    if(I_mode==3&&col>=26&&col<39) ch=threshold_word({2'd0,I_algorithm},col-26);
    if(I_mode==3&&col>=57&&col<=59) ch=bcd_digit(I_digits[112+:16],59-col);
    if(I_mode==3&&col>=64) begin
     line_text={96{8'd32}};
     if(I_threshold_timeout) line_text[8*96-1-:8*7]="TIMEOUT";
     else if(!I_threshold_valid&&I_algorithm!=2) line_text[8*96-1-:8*6]="WARMUP";
     ch=fixed_char(line_text,col-64);
    end
   end else begin
    if(I_mode==1) begin
     line_text[8*96-1-:8*2]="R:";
     line_text[8*(96-8)-1-:8*2]="G:";
     line_text[8*(96-16)-1-:8*2]="B:";
     line_text[8*(96-25)-1-:8*4]="OBJ:";
     line_text[8*(96-31)-1-:8*5]="EDGE:";
    end else begin
    line_text[8*96-1-:8*8]="OBJECTS:";
    line_text[8*(96-11)-1-:8*6]="COUNT:";
    line_text[8*(96-23)-1-:8*6]="ALARM:";
    if(I_deadline_miss) line_text[8*(96-29)-1-:8*8]="DEADLINE";
    else if(I_target_overflow) line_text[8*(96-29)-1-:8*8]="TARGET>4";
    else if(I_overflow) line_text[8*(96-29)-1-:8*8]="OVERFLOW";
    else if(|I_clipped) line_text[8*(96-29)-1-:8*7]="CLIPPED";
    else if(!I_analysis_valid) line_text[8*(96-29)-1-:8*7]="WAITING";
    else if(I_alarm[2]||I_alarm[5]||I_alarm[8]||I_alarm[11]) line_text[8*(96-29)-1-:8*7]="OUTSIDE";
    else if(I_alarm[1]||I_alarm[4]||I_alarm[7]||I_alarm[10]) line_text[8*(96-29)-1-:8*4]="TILT";
    else if(|I_alarm) line_text[8*(96-29)-1-:8*5]="CLOSE";
    else line_text[8*(96-29)-1-:8*2]="OK";
    line_text[8*(96-40)-1-:8*4]="EXP:";
    line_text[8*(96-50)-1-:8*3]="AG:";
    line_text[8*(96-57)-1-:8*3]="AE:";
    line_text[8*(96-73)-1-:8*6]="FRAME:";
    end
   ch=fixed_char(line_text,col);
   if(I_mode==1) begin
    if(col>=2&&col<=4) ch=bcd_digit(I_red_count[15:0],4-col);
    if(col>=10&&col<=12) ch=bcd_digit(I_green_count[15:0],12-col);
    if(col>=18&&col<=20) ch=bcd_digit(I_blue_count[15:0],20-col);
    if(col==29) ch=48+n;
    if(col>=37&&col<=39) ch=bcd_digit(I_digits[0+:16],39-col);
   end
   if(col>=79&&col<=82) ch=bcd_digit(I_digits[160+:16],82-col);
    if(col==8) ch=48+n;
    if(col>=17&&col<=20) ch=bcd_digit(I_digits[0+:16],20-col);
    if(col>=44&&col<=47) ch=bcd_digit(I_digits[16+:16],47-col);
    if(col>=53&&col<=54) ch=bcd_digit(I_digits[32+:16],54-col);
    if(col>=60&&col<70) ch=ae_word({1'b0,(I_ae_fault?3'd7:I_ae_state)},col-60);
   end
   text_hit=1;base_pixel=24'h080808;
  end
  // Thresholding uses the same measured component-analysis time as Color.
  // It is processing time in microseconds, not camera-to-display latency.
  if(I_mode==3 && I_x>=8 && I_x<648 && I_x<IMG_W-8 && I_y>=40 && I_y<56) begin
   col=(I_x-8)>>3;xx=(I_x-8)&7;yy=((I_y-40)>>1);
   line_text={96{8'd32}};
   line_text[8*96-1-:8*5]="PROC:";
   line_text[8*(96-16)-1-:8*2]="us";
   line_text[8*(96-21)-1-:8*6]="FRAME:";
   ch=fixed_char(line_text,col);
   if(col>=6&&col<16) ch=48+((I_latency_bcd>>((15-col)*4))&15);
   if(col>=27&&col<37) ch=48+((I_frame_bcd>>((36-col)*4))&15);
   text_hit=1;base_pixel=24'h080808;
  end
  // Dedicated Color panel: no fall-through into legacy mode digit positions.
  if(I_mode==1 && I_x>=8 && I_x<IMG_W-8 && I_x<648 && I_y>=8 && I_y<72) begin
   col=(I_x-8)>>3;row=(I_y-8)>>4;xx=(I_x-8)&7;yy=((I_y-8)&15)>>1;
   line_text={96{8'd32}};ch=32;
   case(row)
    0:begin
     line_text[8*96-1-:8*18]="MODE: Color  PROC:";
     line_text[8*(96-30)-1-:8*2]="us";
     line_text[8*(96-35)-1-:8*6]="FRAME:";
     ch=fixed_char(line_text,col);
     if(col>=19&&col<29) ch=48+((I_latency_bcd>>((28-col)*4))&15);
     if(col>=41&&col<51) ch=48+((I_frame_bcd>>((50-col)*4))&15);
    end
    1:begin
     line_text[8*96-1-:8*2]="R:";
     line_text[8*(96-8)-1-:8*2]="G:";
     line_text[8*(96-16)-1-:8*2]="B:";
     line_text[8*(96-24)-1-:8*6]="TOTAL:";
     line_text[8*(96-43)-1-:8*4]="OBJ:";
     ch=fixed_char(line_text,col);
     if(col>=2&&col<5) ch=|I_red_count[31:12] ? 57 : 48+((I_red_count>>((4-col)*4))&15);
     if(col>=10&&col<13) ch=|I_green_count[31:12] ? 57 : 48+((I_green_count>>((12-col)*4))&15);
     if(col>=18&&col<21) ch=|I_blue_count[31:12] ? 57 : 48+((I_blue_count>>((20-col)*4))&15);
     if(col>=30&&col<40) ch=48+((I_total_bcd>>((39-col)*4))&15);
     if(col==47) ch=48+n;
    end
    2:begin
     line_text[8*96-1-:8*5]="BELT:";
     if(I_belt_locked) line_text[8*(96-6)-1-:8*6]="Locked";
     else if(I_belt_valid) line_text[8*(96-6)-1-:8*5]="Stale";
     else line_text[8*(96-6)-1-:8*8]="Searching";
     if(I_ae_fault) line_text[8*(96-18)-1-:8*8]="AE Fault";
     else if(I_light_status==1) line_text[8*(96-18)-1-:8*8]="Too Dark";
     else if(I_light_status==2) line_text[8*(96-18)-1-:8*10]="Too Bright";
     else if(I_light_status==3) line_text[8*(96-18)-1-:8*6]="Warmup";
     else line_text[8*(96-18)-1-:8*8]="Light OK";
     if(I_light_status!=0 || I_ae_fault || I_target_overflow || I_overflow || I_deadline_miss || !I_analysis_valid) line_text[8*(96-32)-1-:8*12]="Count Paused";
     else line_text[8*(96-32)-1-:8*13]="Count Enabled";
     line_text[8*(96-49)-1-:8*10]="WB:000/000";
     line_text[8*(96-60)-1-:8*10]="RAW:000000";
     ch=fixed_char(line_text,col);
     if(col>=52&&col<=54)ch=bcd_digit(I_digits[64+:16],54-col);
     if(col>=56&&col<=58)ch=bcd_digit(I_digits[48+:16],58-col);
     if(col>=64&&col<=69)begin
      ch=(I_raw_mean>>((69-col)*4))&15;
      ch=ch<10?48+ch:65+ch-10;
     end
    end
    3:begin
     if(I_deadline_miss) line_text[8*96-1-:8*8]="DEADLINE";
     else if(I_target_overflow) line_text[8*96-1-:8*8]="TARGET>4";
     else if(I_overflow) line_text[8*96-1-:8*8]="OVERFLOW";
     else if(|I_clipped) line_text[8*96-1-:8*7]="CLIPPED";
     else if(!I_analysis_valid) line_text[8*96-1-:8*7]="WAITING";
     else line_text[8*96-1-:8*8]="TRACK OK";
     line_text[8*(96-12)-1-:8*4]="EXP:";
     line_text[8*(96-23)-1-:8*5]="GAIN:";
     line_text[8*(96-33)-1-:8*3]="AE:";
     line_text[8*(96-49)-1-:8*5]="LIFT:";
     ch=fixed_char(line_text,col);
     if(col>=16&&col<=19) ch=bcd_digit(I_digits[16+:16],19-col);
     if(col>=28&&col<=29) ch=bcd_digit(I_digits[32+:16],29-col);
     if(col>=36&&col<46) ch=ae_word({1'b0,I_ae_state},col-36);
     if(col==54) ch=48+I_tone_gain;
    end
   endcase
   text_hit=1;base_pixel=24'h101820;
  end

 end
endmodule

