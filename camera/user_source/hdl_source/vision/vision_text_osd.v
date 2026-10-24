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
 input wire [127:0] I_coord_digits,input wire I_proc_valid,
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
 input wire [1:0] I_servo_red_state,I_servo_green_state,I_servo_blue_state,input wire I_sort_inhibit,
 input wire [15:0] I_exposure,I_gain,input wire I_ae_fault,
 output wire [23:0] O_rgb
);
 reg [23:0] base_pixel;
 reg [7:0] ch_r;
 reg [2:0] xx_r,yy_r,xx_rr;
 reg [23:0] base_r,base_rr;
 reg text_r,text_rr,de_r,de_rr;
 reg [4:0] font_row;
 reg [4:0] font_memory [0:2047];
 integer font_init;
 initial begin
  for(font_init=0;font_init<2048;font_init=font_init+1) font_memory[font_init]=5'd0;
  font_memory[280]=5'd10;
  font_memory[281]=5'd31;
  font_memory[282]=5'd10;
  font_memory[283]=5'd10;
  font_memory[284]=5'd31;
  font_memory[285]=5'd10;
  font_memory[345]=5'd4;
  font_memory[346]=5'd4;
  font_memory[347]=5'd31;
  font_memory[348]=5'd4;
  font_memory[349]=5'd4;
  font_memory[363]=5'd31;
  font_memory[373]=5'd6;
  font_memory[374]=5'd6;
  font_memory[376]=5'd1;
  font_memory[377]=5'd2;
  font_memory[378]=5'd2;
  font_memory[379]=5'd4;
  font_memory[380]=5'd8;
  font_memory[381]=5'd8;
  font_memory[382]=5'd16;
  font_memory[384]=5'd14;
  font_memory[385]=5'd17;
  font_memory[386]=5'd19;
  font_memory[387]=5'd21;
  font_memory[388]=5'd25;
  font_memory[389]=5'd17;
  font_memory[390]=5'd14;
  font_memory[392]=5'd4;
  font_memory[393]=5'd12;
  font_memory[394]=5'd4;
  font_memory[395]=5'd4;
  font_memory[396]=5'd4;
  font_memory[397]=5'd4;
  font_memory[398]=5'd14;
  font_memory[400]=5'd14;
  font_memory[401]=5'd17;
  font_memory[402]=5'd1;
  font_memory[403]=5'd2;
  font_memory[404]=5'd4;
  font_memory[405]=5'd8;
  font_memory[406]=5'd31;
  font_memory[408]=5'd30;
  font_memory[409]=5'd1;
  font_memory[410]=5'd1;
  font_memory[411]=5'd14;
  font_memory[412]=5'd1;
  font_memory[413]=5'd1;
  font_memory[414]=5'd30;
  font_memory[416]=5'd2;
  font_memory[417]=5'd6;
  font_memory[418]=5'd10;
  font_memory[419]=5'd18;
  font_memory[420]=5'd31;
  font_memory[421]=5'd2;
  font_memory[422]=5'd2;
  font_memory[424]=5'd31;
  font_memory[425]=5'd16;
  font_memory[426]=5'd16;
  font_memory[427]=5'd30;
  font_memory[428]=5'd1;
  font_memory[429]=5'd1;
  font_memory[430]=5'd30;
  font_memory[432]=5'd14;
  font_memory[433]=5'd16;
  font_memory[434]=5'd16;
  font_memory[435]=5'd30;
  font_memory[436]=5'd17;
  font_memory[437]=5'd17;
  font_memory[438]=5'd14;
  font_memory[440]=5'd31;
  font_memory[441]=5'd1;
  font_memory[442]=5'd2;
  font_memory[443]=5'd4;
  font_memory[444]=5'd8;
  font_memory[445]=5'd8;
  font_memory[446]=5'd8;
  font_memory[448]=5'd14;
  font_memory[449]=5'd17;
  font_memory[450]=5'd17;
  font_memory[451]=5'd14;
  font_memory[452]=5'd17;
  font_memory[453]=5'd17;
  font_memory[454]=5'd14;
  font_memory[456]=5'd14;
  font_memory[457]=5'd17;
  font_memory[458]=5'd17;
  font_memory[459]=5'd15;
  font_memory[460]=5'd1;
  font_memory[461]=5'd1;
  font_memory[462]=5'd14;
  font_memory[465]=5'd4;
  font_memory[466]=5'd4;
  font_memory[468]=5'd4;
  font_memory[469]=5'd4;
  font_memory[496]=5'd16;
  font_memory[497]=5'd8;
  font_memory[498]=5'd4;
  font_memory[499]=5'd2;
  font_memory[500]=5'd1;
  font_memory[501]=5'd2;
  font_memory[502]=5'd4;
  font_memory[504]=5'd14;
  font_memory[505]=5'd17;
  font_memory[506]=5'd1;
  font_memory[507]=5'd2;
  font_memory[508]=5'd4;
  font_memory[510]=5'd4;
  font_memory[520]=5'd14;
  font_memory[521]=5'd17;
  font_memory[522]=5'd17;
  font_memory[523]=5'd31;
  font_memory[524]=5'd17;
  font_memory[525]=5'd17;
  font_memory[526]=5'd17;
  font_memory[528]=5'd30;
  font_memory[529]=5'd17;
  font_memory[530]=5'd17;
  font_memory[531]=5'd30;
  font_memory[532]=5'd17;
  font_memory[533]=5'd17;
  font_memory[534]=5'd30;
  font_memory[536]=5'd14;
  font_memory[537]=5'd17;
  font_memory[538]=5'd16;
  font_memory[539]=5'd16;
  font_memory[540]=5'd16;
  font_memory[541]=5'd17;
  font_memory[542]=5'd14;
  font_memory[544]=5'd30;
  font_memory[545]=5'd17;
  font_memory[546]=5'd17;
  font_memory[547]=5'd17;
  font_memory[548]=5'd17;
  font_memory[549]=5'd17;
  font_memory[550]=5'd30;
  font_memory[552]=5'd31;
  font_memory[553]=5'd16;
  font_memory[554]=5'd16;
  font_memory[555]=5'd30;
  font_memory[556]=5'd16;
  font_memory[557]=5'd16;
  font_memory[558]=5'd31;
  font_memory[560]=5'd31;
  font_memory[561]=5'd16;
  font_memory[562]=5'd16;
  font_memory[563]=5'd30;
  font_memory[564]=5'd16;
  font_memory[565]=5'd16;
  font_memory[566]=5'd16;
  font_memory[568]=5'd14;
  font_memory[569]=5'd17;
  font_memory[570]=5'd16;
  font_memory[571]=5'd23;
  font_memory[572]=5'd17;
  font_memory[573]=5'd17;
  font_memory[574]=5'd15;
  font_memory[576]=5'd17;
  font_memory[577]=5'd17;
  font_memory[578]=5'd17;
  font_memory[579]=5'd31;
  font_memory[580]=5'd17;
  font_memory[581]=5'd17;
  font_memory[582]=5'd17;
  font_memory[584]=5'd14;
  font_memory[585]=5'd4;
  font_memory[586]=5'd4;
  font_memory[587]=5'd4;
  font_memory[588]=5'd4;
  font_memory[589]=5'd4;
  font_memory[590]=5'd14;
  font_memory[592]=5'd7;
  font_memory[593]=5'd2;
  font_memory[594]=5'd2;
  font_memory[595]=5'd2;
  font_memory[596]=5'd18;
  font_memory[597]=5'd18;
  font_memory[598]=5'd12;
  font_memory[600]=5'd17;
  font_memory[601]=5'd18;
  font_memory[602]=5'd20;
  font_memory[603]=5'd24;
  font_memory[604]=5'd20;
  font_memory[605]=5'd18;
  font_memory[606]=5'd17;
  font_memory[608]=5'd16;
  font_memory[609]=5'd16;
  font_memory[610]=5'd16;
  font_memory[611]=5'd16;
  font_memory[612]=5'd16;
  font_memory[613]=5'd16;
  font_memory[614]=5'd31;
  font_memory[616]=5'd17;
  font_memory[617]=5'd27;
  font_memory[618]=5'd21;
  font_memory[619]=5'd21;
  font_memory[620]=5'd17;
  font_memory[621]=5'd17;
  font_memory[622]=5'd17;
  font_memory[624]=5'd17;
  font_memory[625]=5'd25;
  font_memory[626]=5'd21;
  font_memory[627]=5'd19;
  font_memory[628]=5'd17;
  font_memory[629]=5'd17;
  font_memory[630]=5'd17;
  font_memory[632]=5'd14;
  font_memory[633]=5'd17;
  font_memory[634]=5'd17;
  font_memory[635]=5'd17;
  font_memory[636]=5'd17;
  font_memory[637]=5'd17;
  font_memory[638]=5'd14;
  font_memory[640]=5'd30;
  font_memory[641]=5'd17;
  font_memory[642]=5'd17;
  font_memory[643]=5'd30;
  font_memory[644]=5'd16;
  font_memory[645]=5'd16;
  font_memory[646]=5'd16;
  font_memory[648]=5'd14;
  font_memory[649]=5'd17;
  font_memory[650]=5'd17;
  font_memory[651]=5'd17;
  font_memory[652]=5'd21;
  font_memory[653]=5'd18;
  font_memory[654]=5'd13;
  font_memory[656]=5'd30;
  font_memory[657]=5'd17;
  font_memory[658]=5'd17;
  font_memory[659]=5'd30;
  font_memory[660]=5'd20;
  font_memory[661]=5'd18;
  font_memory[662]=5'd17;
  font_memory[664]=5'd15;
  font_memory[665]=5'd16;
  font_memory[666]=5'd16;
  font_memory[667]=5'd14;
  font_memory[668]=5'd1;
  font_memory[669]=5'd1;
  font_memory[670]=5'd30;
  font_memory[672]=5'd31;
  font_memory[673]=5'd4;
  font_memory[674]=5'd4;
  font_memory[675]=5'd4;
  font_memory[676]=5'd4;
  font_memory[677]=5'd4;
  font_memory[678]=5'd4;
  font_memory[680]=5'd17;
  font_memory[681]=5'd17;
  font_memory[682]=5'd17;
  font_memory[683]=5'd17;
  font_memory[684]=5'd17;
  font_memory[685]=5'd17;
  font_memory[686]=5'd14;
  font_memory[688]=5'd17;
  font_memory[689]=5'd17;
  font_memory[690]=5'd17;
  font_memory[691]=5'd17;
  font_memory[692]=5'd17;
  font_memory[693]=5'd10;
  font_memory[694]=5'd4;
  font_memory[696]=5'd17;
  font_memory[697]=5'd17;
  font_memory[698]=5'd17;
  font_memory[699]=5'd21;
  font_memory[700]=5'd21;
  font_memory[701]=5'd21;
  font_memory[702]=5'd10;
  font_memory[704]=5'd17;
  font_memory[705]=5'd17;
  font_memory[706]=5'd10;
  font_memory[707]=5'd4;
  font_memory[708]=5'd10;
  font_memory[709]=5'd17;
  font_memory[710]=5'd17;
  font_memory[712]=5'd17;
  font_memory[713]=5'd17;
  font_memory[714]=5'd10;
  font_memory[715]=5'd4;
  font_memory[716]=5'd4;
  font_memory[717]=5'd4;
  font_memory[718]=5'd4;
  font_memory[720]=5'd31;
  font_memory[721]=5'd1;
  font_memory[722]=5'd2;
  font_memory[723]=5'd4;
  font_memory[724]=5'd8;
  font_memory[725]=5'd16;
  font_memory[726]=5'd31;
  font_memory[778]=5'd14;
  font_memory[779]=5'd1;
  font_memory[780]=5'd15;
  font_memory[781]=5'd17;
  font_memory[782]=5'd15;
  font_memory[784]=5'd16;
  font_memory[785]=5'd16;
  font_memory[786]=5'd22;
  font_memory[787]=5'd25;
  font_memory[788]=5'd17;
  font_memory[789]=5'd17;
  font_memory[790]=5'd30;
  font_memory[794]=5'd15;
  font_memory[795]=5'd16;
  font_memory[796]=5'd16;
  font_memory[797]=5'd16;
  font_memory[798]=5'd15;
  font_memory[800]=5'd1;
  font_memory[801]=5'd1;
  font_memory[802]=5'd13;
  font_memory[803]=5'd19;
  font_memory[804]=5'd17;
  font_memory[805]=5'd17;
  font_memory[806]=5'd15;
  font_memory[810]=5'd14;
  font_memory[811]=5'd17;
  font_memory[812]=5'd31;
  font_memory[813]=5'd16;
  font_memory[814]=5'd15;
  font_memory[816]=5'd6;
  font_memory[817]=5'd9;
  font_memory[818]=5'd8;
  font_memory[819]=5'd28;
  font_memory[820]=5'd8;
  font_memory[821]=5'd8;
  font_memory[822]=5'd8;
  font_memory[825]=5'd15;
  font_memory[826]=5'd17;
  font_memory[827]=5'd17;
  font_memory[828]=5'd15;
  font_memory[829]=5'd1;
  font_memory[830]=5'd14;
  font_memory[832]=5'd16;
  font_memory[833]=5'd16;
  font_memory[834]=5'd22;
  font_memory[835]=5'd25;
  font_memory[836]=5'd17;
  font_memory[837]=5'd17;
  font_memory[838]=5'd17;
  font_memory[840]=5'd4;
  font_memory[842]=5'd12;
  font_memory[843]=5'd4;
  font_memory[844]=5'd4;
  font_memory[845]=5'd4;
  font_memory[846]=5'd14;
  font_memory[848]=5'd2;
  font_memory[850]=5'd6;
  font_memory[851]=5'd2;
  font_memory[852]=5'd2;
  font_memory[853]=5'd18;
  font_memory[854]=5'd12;
  font_memory[856]=5'd16;
  font_memory[857]=5'd16;
  font_memory[858]=5'd18;
  font_memory[859]=5'd20;
  font_memory[860]=5'd24;
  font_memory[861]=5'd20;
  font_memory[862]=5'd18;
  font_memory[864]=5'd12;
  font_memory[865]=5'd4;
  font_memory[866]=5'd4;
  font_memory[867]=5'd4;
  font_memory[868]=5'd4;
  font_memory[869]=5'd4;
  font_memory[870]=5'd14;
  font_memory[874]=5'd26;
  font_memory[875]=5'd21;
  font_memory[876]=5'd21;
  font_memory[877]=5'd21;
  font_memory[878]=5'd21;
  font_memory[882]=5'd22;
  font_memory[883]=5'd25;
  font_memory[884]=5'd17;
  font_memory[885]=5'd17;
  font_memory[886]=5'd17;
  font_memory[890]=5'd14;
  font_memory[891]=5'd17;
  font_memory[892]=5'd17;
  font_memory[893]=5'd17;
  font_memory[894]=5'd14;
  font_memory[897]=5'd30;
  font_memory[898]=5'd17;
  font_memory[899]=5'd17;
  font_memory[900]=5'd30;
  font_memory[901]=5'd16;
  font_memory[902]=5'd16;
  font_memory[905]=5'd15;
  font_memory[906]=5'd17;
  font_memory[907]=5'd17;
  font_memory[908]=5'd15;
  font_memory[909]=5'd1;
  font_memory[910]=5'd1;
  font_memory[914]=5'd23;
  font_memory[915]=5'd24;
  font_memory[916]=5'd16;
  font_memory[917]=5'd16;
  font_memory[918]=5'd16;
  font_memory[922]=5'd15;
  font_memory[923]=5'd16;
  font_memory[924]=5'd14;
  font_memory[925]=5'd1;
  font_memory[926]=5'd30;
  font_memory[928]=5'd8;
  font_memory[929]=5'd8;
  font_memory[930]=5'd28;
  font_memory[931]=5'd8;
  font_memory[932]=5'd8;
  font_memory[933]=5'd9;
  font_memory[934]=5'd6;
  font_memory[938]=5'd17;
  font_memory[939]=5'd17;
  font_memory[940]=5'd17;
  font_memory[941]=5'd19;
  font_memory[942]=5'd13;
  font_memory[946]=5'd17;
  font_memory[947]=5'd17;
  font_memory[948]=5'd17;
  font_memory[949]=5'd10;
  font_memory[950]=5'd4;
  font_memory[954]=5'd17;
  font_memory[955]=5'd17;
  font_memory[956]=5'd21;
  font_memory[957]=5'd21;
  font_memory[958]=5'd10;
  font_memory[962]=5'd17;
  font_memory[963]=5'd10;
  font_memory[964]=5'd4;
  font_memory[965]=5'd10;
  font_memory[966]=5'd17;
  font_memory[969]=5'd17;
  font_memory[970]=5'd17;
  font_memory[971]=5'd17;
  font_memory[972]=5'd15;
  font_memory[973]=5'd1;
  font_memory[974]=5'd14;
  font_memory[978]=5'd31;
  font_memory[979]=5'd2;
  font_memory[980]=5'd4;
  font_memory[981]=5'd8;
  font_memory[982]=5'd31;
 end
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

 // Decode only the addressed character; no dynamic 768-bit string mux.
 function [7:0] text_0;
 input integer pos;
 begin
  case(pos)
   0:text_0=8'd84;
   1:text_0=8'd105;
   2:text_0=8'd108;
   3:text_0=8'd116;
   4:text_0=8'd58;
   default:text_0=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_1;
 input integer pos;
 begin
  case(pos)
   0:text_1=8'd100;
   1:text_1=8'd101;
   2:text_1=8'd103;
   default:text_1=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_2;
 input integer pos;
 begin
  case(pos)
   0:text_2=8'd78;
   1:text_2=8'd101;
   2:text_2=8'd97;
   3:text_2=8'd114;
   default:text_2=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_3;
 input integer pos;
 begin
  case(pos)
   0:text_3=8'd82;
   1:text_3=8'd101;
   2:text_3=8'd118;
   3:text_3=8'd101;
   4:text_3=8'd114;
   5:text_3=8'd115;
   6:text_3=8'd101;
   default:text_3=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_4;
 input integer pos;
 begin
  case(pos)
   0:text_4=8'd88;
   1:text_4=8'd58;
   default:text_4=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_5;
 input integer pos;
 begin
  case(pos)
   0:text_5=8'd89;
   1:text_5=8'd58;
   default:text_5=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_6;
 input integer pos;
 begin
  case(pos)
   0:text_6=8'd77;
   1:text_6=8'd79;
   2:text_6=8'd68;
   3:text_6=8'd69;
   4:text_6=8'd58;
   5:text_6=8'd32;
   default:text_6=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_7;
 input integer pos;
 begin
  case(pos)
   0:text_7=8'd65;
   1:text_7=8'd76;
   2:text_7=8'd71;
   3:text_7=8'd58;
   4:text_7=8'd32;
   default:text_7=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_8;
 input integer pos;
 begin
  case(pos)
   0:text_8=8'd80;
   1:text_8=8'd79;
   2:text_8=8'd76;
   3:text_8=8'd58;
   4:text_8=8'd32;
   default:text_8=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_9;
 input integer pos;
 begin
  case(pos)
   0:text_9=8'd73;
   1:text_9=8'd110;
   2:text_9=8'd118;
   3:text_9=8'd101;
   4:text_9=8'd114;
   5:text_9=8'd115;
   6:text_9=8'd101;
   default:text_9=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_10;
 input integer pos;
 begin
  case(pos)
   0:text_10=8'd78;
   1:text_10=8'd111;
   2:text_10=8'd114;
   3:text_10=8'd109;
   4:text_10=8'd97;
   5:text_10=8'd108;
   default:text_10=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_11;
 input integer pos;
 begin
  case(pos)
   0:text_11=8'd84;
   1:text_11=8'd58;
   default:text_11=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_12;
 input integer pos;
 begin
  case(pos)
   0:text_12=8'd71;
   1:text_12=8'd97;
   2:text_12=8'd117;
   3:text_12=8'd115;
   4:text_12=8'd115;
   5:text_12=8'd105;
   6:text_12=8'd97;
   7:text_12=8'd110;
   8:text_12=8'd43;
   9:text_12=8'd83;
   10:text_12=8'd99;
   11:text_12=8'd104;
   12:text_12=8'd97;
   13:text_12=8'd114;
   14:text_12=8'd114;
   default:text_12=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_13;
 input integer pos;
 begin
  case(pos)
   0:text_13=8'd83;
   1:text_13=8'd111;
   2:text_13=8'd98;
   3:text_13=8'd101;
   4:text_13=8'd108;
   default:text_13=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_14;
 input integer pos;
 begin
  case(pos)
   0:text_14=8'd86;
   1:text_14=8'd73;
   2:text_14=8'd69;
   3:text_14=8'd87;
   4:text_14=8'd58;
   default:text_14=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_15;
 input integer pos;
 begin
  case(pos)
   0:text_15=8'd67;
   1:text_15=8'd111;
   2:text_15=8'd110;
   3:text_15=8'd116;
   4:text_15=8'd111;
   5:text_15=8'd117;
   6:text_15=8'd114;
   default:text_15=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_16;
 input integer pos;
 begin
  case(pos)
   0:text_16=8'd83;
   1:text_16=8'd116;
   2:text_16=8'd114;
   3:text_16=8'd101;
   4:text_16=8'd110;
   5:text_16=8'd103;
   6:text_16=8'd116;
   7:text_16=8'd104;
   default:text_16=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_17;
 input integer pos;
 begin
  case(pos)
   0:text_17=8'd84;
   1:text_17=8'd58;
   2:text_17=8'd48;
   3:text_17=8'd48;
   4:text_17=8'd56;
   5:text_17=8'd47;
   6:text_17=8'd48;
   7:text_17=8'd49;
   8:text_17=8'd54;
   9:text_17=8'd32;
   10:text_17=8'd76;
   11:text_17=8'd73;
   12:text_17=8'd78;
   13:text_17=8'd75;
   14:text_17=8'd58;
   15:text_17=8'd50;
   default:text_17=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_18;
 input integer pos;
 begin
  case(pos)
   0:text_18=8'd82;
   1:text_18=8'd71;
   2:text_18=8'd66;
   3:text_18=8'd43;
   4:text_18=8'd83;
   5:text_18=8'd104;
   6:text_18=8'd97;
   7:text_18=8'd112;
   8:text_18=8'd101;
   default:text_18=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_19;
 input integer pos;
 begin
  case(pos)
   0:text_19=8'd76;
   1:text_19=8'd117;
   2:text_19=8'd109;
   3:text_19=8'd97;
   4:text_19=8'd56;
   default:text_19=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_20;
 input integer pos;
 begin
  case(pos)
   0:text_20=8'd82;
   1:text_20=8'd71;
   2:text_20=8'd66;
   3:text_20=8'd32;
   4:text_20=8'd114;
   5:text_20=8'd97;
   6:text_20=8'd119;
   default:text_20=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_21;
 input integer pos;
 begin
  case(pos)
   0:text_21=8'd84;
   1:text_21=8'd73;
   2:text_21=8'd77;
   3:text_21=8'd69;
   4:text_21=8'd79;
   5:text_21=8'd85;
   6:text_21=8'd84;
   default:text_21=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_22;
 input integer pos;
 begin
  case(pos)
   0:text_22=8'd87;
   1:text_22=8'd65;
   2:text_22=8'd82;
   3:text_22=8'd77;
   4:text_22=8'd85;
   5:text_22=8'd80;
   default:text_22=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_23;
 input integer pos;
 begin
  case(pos)
   0:text_23=8'd82;
   1:text_23=8'd58;
   default:text_23=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_24;
 input integer pos;
 begin
  case(pos)
   0:text_24=8'd71;
   1:text_24=8'd58;
   default:text_24=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_25;
 input integer pos;
 begin
  case(pos)
   0:text_25=8'd66;
   1:text_25=8'd58;
   default:text_25=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_26;
 input integer pos;
 begin
  case(pos)
   0:text_26=8'd79;
   1:text_26=8'd66;
   2:text_26=8'd74;
   3:text_26=8'd58;
   default:text_26=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_27;
 input integer pos;
 begin
  case(pos)
   0:text_27=8'd69;
   1:text_27=8'd68;
   2:text_27=8'd71;
   3:text_27=8'd69;
   4:text_27=8'd58;
   default:text_27=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_28;
 input integer pos;
 begin
  case(pos)
   0:text_28=8'd79;
   1:text_28=8'd66;
   2:text_28=8'd74;
   3:text_28=8'd69;
   4:text_28=8'd67;
   5:text_28=8'd84;
   6:text_28=8'd83;
   7:text_28=8'd58;
   default:text_28=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_29;
 input integer pos;
 begin
  case(pos)
   0:text_29=8'd67;
   1:text_29=8'd79;
   2:text_29=8'd85;
   3:text_29=8'd78;
   4:text_29=8'd84;
   5:text_29=8'd58;
   default:text_29=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_30;
 input integer pos;
 begin
  case(pos)
   0:text_30=8'd65;
   1:text_30=8'd76;
   2:text_30=8'd65;
   3:text_30=8'd82;
   4:text_30=8'd77;
   5:text_30=8'd58;
   default:text_30=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_31;
 input integer pos;
 begin
  case(pos)
   0:text_31=8'd68;
   1:text_31=8'd69;
   2:text_31=8'd65;
   3:text_31=8'd68;
   4:text_31=8'd76;
   5:text_31=8'd73;
   6:text_31=8'd78;
   7:text_31=8'd69;
   default:text_31=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_32;
 input integer pos;
 begin
  case(pos)
   0:text_32=8'd84;
   1:text_32=8'd65;
   2:text_32=8'd82;
   3:text_32=8'd71;
   4:text_32=8'd69;
   5:text_32=8'd84;
   6:text_32=8'd62;
   7:text_32=8'd52;
   default:text_32=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_33;
 input integer pos;
 begin
  case(pos)
   0:text_33=8'd79;
   1:text_33=8'd86;
   2:text_33=8'd69;
   3:text_33=8'd82;
   4:text_33=8'd70;
   5:text_33=8'd76;
   6:text_33=8'd79;
   7:text_33=8'd87;
   default:text_33=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_34;
 input integer pos;
 begin
  case(pos)
   0:text_34=8'd67;
   1:text_34=8'd76;
   2:text_34=8'd73;
   3:text_34=8'd80;
   4:text_34=8'd80;
   5:text_34=8'd69;
   6:text_34=8'd68;
   default:text_34=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_35;
 input integer pos;
 begin
  case(pos)
   0:text_35=8'd87;
   1:text_35=8'd65;
   2:text_35=8'd73;
   3:text_35=8'd84;
   4:text_35=8'd73;
   5:text_35=8'd78;
   6:text_35=8'd71;
   default:text_35=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_36;
 input integer pos;
 begin
  case(pos)
   0:text_36=8'd82;
   1:text_36=8'd69;
   2:text_36=8'd86;
   3:text_36=8'd69;
   4:text_36=8'd82;
   5:text_36=8'd83;
   6:text_36=8'd69;
   default:text_36=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_37;
 input integer pos;
 begin
  case(pos)
   0:text_37=8'd84;
   1:text_37=8'd73;
   2:text_37=8'd76;
   3:text_37=8'd84;
   default:text_37=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_38;
 input integer pos;
 begin
  case(pos)
   0:text_38=8'd67;
   1:text_38=8'd76;
   2:text_38=8'd79;
   3:text_38=8'd83;
   4:text_38=8'd69;
   default:text_38=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_39;
 input integer pos;
 begin
  case(pos)
   0:text_39=8'd79;
   1:text_39=8'd75;
   default:text_39=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_40;
 input integer pos;
 begin
  case(pos)
   0:text_40=8'd69;
   1:text_40=8'd88;
   2:text_40=8'd80;
   3:text_40=8'd58;
   default:text_40=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_41;
 input integer pos;
 begin
  case(pos)
   0:text_41=8'd65;
   1:text_41=8'd71;
   2:text_41=8'd58;
   default:text_41=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_42;
 input integer pos;
 begin
  case(pos)
   0:text_42=8'd65;
   1:text_42=8'd69;
   2:text_42=8'd58;
   default:text_42=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_43;
 input integer pos;
 begin
  case(pos)
   0:text_43=8'd70;
   1:text_43=8'd82;
   2:text_43=8'd65;
   3:text_43=8'd77;
   4:text_43=8'd69;
   5:text_43=8'd58;
   default:text_43=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_44;
 input integer pos;
 begin
  case(pos)
   0:text_44=8'd76;
   1:text_44=8'd65;
   2:text_44=8'd84;
   3:text_44=8'd58;
   default:text_44=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_45;
 input integer pos;
 begin
  case(pos)
   0:text_45=8'd109;
   1:text_45=8'd115;
   default:text_45=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_46;
 input integer pos;
 begin
  case(pos)
   0:text_46=8'd77;
   1:text_46=8'd79;
   2:text_46=8'd68;
   3:text_46=8'd69;
   4:text_46=8'd58;
   5:text_46=8'd32;
   6:text_46=8'd67;
   7:text_46=8'd111;
   8:text_46=8'd108;
   9:text_46=8'd111;
   10:text_46=8'd114;
   11:text_46=8'd32;
   12:text_46=8'd32;
   13:text_46=8'd76;
   14:text_46=8'd65;
   15:text_46=8'd84;
   16:text_46=8'd58;
   17:text_46=8'd32;
   default:text_46=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_47;
 input integer pos;
 begin
  case(pos)
   0:text_47=8'd84;
   1:text_47=8'd79;
   2:text_47=8'd84;
   3:text_47=8'd65;
   4:text_47=8'd76;
   5:text_47=8'd58;
   default:text_47=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_48;
 input integer pos;
 begin
  case(pos)
   0:text_48=8'd66;
   1:text_48=8'd69;
   2:text_48=8'd76;
   3:text_48=8'd84;
   4:text_48=8'd58;
   default:text_48=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_49;
 input integer pos;
 begin
  case(pos)
   0:text_49=8'd76;
   1:text_49=8'd111;
   2:text_49=8'd99;
   3:text_49=8'd107;
   4:text_49=8'd101;
   5:text_49=8'd100;
   default:text_49=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_50;
 input integer pos;
 begin
  case(pos)
   0:text_50=8'd83;
   1:text_50=8'd116;
   2:text_50=8'd97;
   3:text_50=8'd108;
   4:text_50=8'd101;
   default:text_50=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_51;
 input integer pos;
 begin
  case(pos)
   0:text_51=8'd101;
   1:text_51=8'd97;
   2:text_51=8'd114;
   3:text_51=8'd99;
   4:text_51=8'd104;
   5:text_51=8'd105;
   6:text_51=8'd110;
   7:text_51=8'd103;
   default:text_51=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_52;
 input integer pos;
 begin
  case(pos)
   0:text_52=8'd65;
   1:text_52=8'd69;
   2:text_52=8'd32;
   3:text_52=8'd70;
   4:text_52=8'd97;
   5:text_52=8'd117;
   6:text_52=8'd108;
   7:text_52=8'd116;
   default:text_52=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_53;
 input integer pos;
 begin
  case(pos)
   0:text_53=8'd84;
   1:text_53=8'd111;
   2:text_53=8'd111;
   3:text_53=8'd32;
   4:text_53=8'd68;
   5:text_53=8'd97;
   6:text_53=8'd114;
   7:text_53=8'd107;
   default:text_53=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_54;
 input integer pos;
 begin
  case(pos)
   0:text_54=8'd84;
   1:text_54=8'd111;
   2:text_54=8'd111;
   3:text_54=8'd32;
   4:text_54=8'd66;
   5:text_54=8'd114;
   6:text_54=8'd105;
   7:text_54=8'd103;
   8:text_54=8'd104;
   9:text_54=8'd116;
   default:text_54=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_55;
 input integer pos;
 begin
  case(pos)
   0:text_55=8'd87;
   1:text_55=8'd97;
   2:text_55=8'd114;
   3:text_55=8'd109;
   4:text_55=8'd117;
   5:text_55=8'd112;
   default:text_55=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_56;
 input integer pos;
 begin
  case(pos)
   0:text_56=8'd76;
   1:text_56=8'd105;
   2:text_56=8'd103;
   3:text_56=8'd104;
   4:text_56=8'd116;
   5:text_56=8'd32;
   6:text_56=8'd79;
   7:text_56=8'd75;
   default:text_56=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_57;
 input integer pos;
 begin
  case(pos)
   0:text_57=8'd67;
   1:text_57=8'd111;
   2:text_57=8'd117;
   3:text_57=8'd110;
   4:text_57=8'd116;
   5:text_57=8'd32;
   6:text_57=8'd80;
   7:text_57=8'd97;
   8:text_57=8'd117;
   9:text_57=8'd115;
   10:text_57=8'd101;
   11:text_57=8'd100;
   default:text_57=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_58;
 input integer pos;
 begin
  case(pos)
   0:text_58=8'd67;
   1:text_58=8'd111;
   2:text_58=8'd117;
   3:text_58=8'd110;
   4:text_58=8'd116;
   5:text_58=8'd32;
   6:text_58=8'd69;
   7:text_58=8'd110;
   8:text_58=8'd97;
   9:text_58=8'd98;
   10:text_58=8'd108;
   11:text_58=8'd101;
   12:text_58=8'd100;
   default:text_58=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_59;
 input integer pos;
 begin
  case(pos)
   0:text_59=8'd87;
   1:text_59=8'd66;
   2:text_59=8'd58;
   3:text_59=8'd48;
   4:text_59=8'd48;
   5:text_59=8'd48;
   6:text_59=8'd47;
   7:text_59=8'd48;
   8:text_59=8'd48;
   9:text_59=8'd48;
   default:text_59=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_60;
 input integer pos;
 begin
  case(pos)
   0:text_60=8'd82;
   1:text_60=8'd65;
   2:text_60=8'd87;
   3:text_60=8'd58;
   4:text_60=8'd48;
   5:text_60=8'd48;
   6:text_60=8'd48;
   7:text_60=8'd48;
   8:text_60=8'd48;
   9:text_60=8'd48;
   default:text_60=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_61;
 input integer pos;
 begin
  case(pos)
   0:text_61=8'd83;
   1:text_61=8'd79;
   2:text_61=8'd82;
   3:text_61=8'd84;
   4:text_61=8'd32;
   5:text_61=8'd73;
   6:text_61=8'd78;
   7:text_61=8'd72;
   8:text_61=8'd73;
   9:text_61=8'd66;
   10:text_61=8'd73;
   11:text_61=8'd84;
   default:text_61=8'd32;
  endcase
 end
 endfunction
 function [7:0] text_62;
 input integer pos;
 begin
  case(pos)
   0:text_62=8'd84;
   1:text_62=8'd82;
   2:text_62=8'd65;
   3:text_62=8'd67;
   4:text_62=8'd75;
   5:text_62=8'd32;
   6:text_62=8'd79;
   7:text_62=8'd75;
   default:text_62=8'd32;
  endcase
 end
 endfunction

 function [7:0] bcd_digit;
 input [15:0] value;input integer place;
 begin bcd_digit=8'd48+((value>>(place*4))&16'hf);end endfunction
 function [7:0] latency_integer_digit;
 input [39:0] value;input integer place;
 reg prefix_nonzero;reg [3:0] digit;
 begin
  digit=0;prefix_nonzero=0;
  case(place)
   0: begin digit=value[35:32];prefix_nonzero=|value[35:32];end
   1: begin digit=value[31:28];prefix_nonzero=|value[35:28];end
   2: begin digit=value[27:24];prefix_nonzero=|value[35:24];end
   3: begin digit=value[23:20];prefix_nonzero=|value[35:20];end
   4: begin digit=value[19:16];prefix_nonzero=|value[35:16];end
   5: begin digit=value[15:12];prefix_nonzero=|value[35:12];end
   6: begin digit=value[11:8];prefix_nonzero=|value[35:8];end
   default: begin digit=0;prefix_nonzero=1'b1;end
  endcase
  if(place<6&&!prefix_nonzero)latency_integer_digit=8'd32;
  else latency_integer_digit=8'd48+digit;
 end
 endfunction
 function [7:0] fixed_char;
 input [8*96-1:0] s;input integer pos;
 begin fixed_char=(s >> (8*(95-pos)));end endfunction
 function [7:0] servo_state_word;
 input [1:0] value;input integer pos;
 reg [8*6-1:0] word;
 begin
  case(value)
   2'd1:word="SORT  ";
   2'd2:word="RETURN";
   default:word="IDLE  ";
  endcase
  servo_state_word=(word >> (8*(5-pos)));
 end
 endfunction
 integer col,row,xx,yy,k,n,ox0,oy0,ox1,oy1,cx,cy,lx,ly;
 reg [7:0] ch;
 reg [34:0] bits;
 reg panel,text_hit,box_hit,cross_hit,label_hit;
 reg label_selected,label_is_alarm,label_is_coord,label_angle_negative;
 reg [1:0] label_colour,label_shape;
 reg [2:0] label_alarm;
 reg [1:0] label_slot;
 reg [15:0] label_angle_digits;
 reg [23:0] ink;
 reg [7:0] text_char;
 always @(posedge I_clk or negedge I_rst_n) begin
  if(!I_rst_n) begin ch_r<=32;xx_r<=0;yy_r<=0;xx_rr<=0;base_r<=0;base_rr<=0;text_r<=0;text_rr<=0;de_r<=0;de_rr<=0;end
  else begin
   ch_r<=ch;xx_r<=xx[2:0];yy_r<=yy[2:0];base_r<=base_pixel;text_r<=text_hit && xx<5 && yy<7;de_r<=I_de;
   xx_rr<=xx_r;base_rr<=base_r;text_rr<=text_r;de_rr<=de_r;
   // Read is separately registered so the font maps to synchronous ERAM.
  end
 end
 always @(posedge I_clk) font_row<=font_memory[{ch_r,yy_r}];
 always @* begin
  base_pixel=I_rgb;ch=32;bits=0;panel=0;text_hit=0;box_hit=0;cross_hit=0;label_hit=0;
  col=0;row=0;xx=0;yy=0;ox0=0;oy0=0;ox1=0;oy1=0;cx=0;cy=0;lx=0;ly=0;n=0;
  label_selected=0;label_is_alarm=0;label_is_coord=0;label_colour=0;label_shape=0;
  label_alarm=0;label_slot=0;label_angle_negative=0;label_angle_digits=0;
  ink=24'hffffff;text_char=8'd32;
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
      label_selected=1;label_is_alarm=0;
      label_colour=I_color[k*2+:2];label_shape=I_shape[k*2+:2];
      text_hit=1;base_pixel=24'h101010;
     end
     if(I_mode==1 && I_x>=lx&&I_x<lx+192&&I_y>=ly+16&&I_y<ly+32)begin
      col=(I_x-lx)>>3;xx=(I_x-lx)&7;yy=(I_y-ly-16)>>1;
      label_selected=1;label_is_coord=1;
      label_slot=k[1:0];
      text_hit=1;base_pixel=24'h101820;
     end
     if(I_mode==1 && |I_alarm[k*3+:3] && I_x>=lx&&I_x<lx+192&&I_y>=ly+32&&I_y<ly+48)begin
      col=(I_x-lx)>>3;xx=(I_x-lx)&7;yy=(I_y-ly-32)>>1;
      label_selected=1;label_is_alarm=1;
      label_alarm=I_alarm[k*3+:3];label_angle_negative=I_angle[k*9+8];
      label_angle_digits=I_angle_digits[k*16+:16];
      text_hit=1;base_pixel=24'h401010;
     end
    end
   end
  end
  if(label_selected) begin
   if(label_is_alarm) begin
      text_char=8'd32;
      if(label_alarm[1])begin
       begin if(col>=0&&col<5) text_char=text_0(col-0); end
       begin if(col>=9&&col<12) text_char=text_1(col-9); end
      end
      if(label_alarm[0])begin if(col>=13&&col<17) text_char=text_2(col-13); end
      if(label_alarm[2])begin if(col>=18&&col<25) text_char=text_3(col-18); end
      ch=text_char;
      if(label_alarm[1]&&col==5)ch=label_angle_negative?45:43;
      if(label_alarm[1]&&col>=6&&col<=8)ch=bcd_digit(label_angle_digits,8-col);
   end else if(label_is_coord) begin
      text_char=8'd32;
      begin if(col>=0&&col<2) text_char=text_4(col-0); end
      begin if(col>=7&&col<9) text_char=text_5(col-7); end
      ch=text_char;
      if(col>=2&&col<6) ch=bcd_digit(I_coord_digits[label_slot*32+:16],5-col);
      if(col>=9&&col<13) ch=bcd_digit(I_coord_digits[label_slot*32+16+:16],12-col);
   end else begin
      ch=32;
      if(col==0) ch=35;
      else if(col==1||col==2) ch=48;
      else if(col==3)begin
       case(label_colour)
        1:ch=48+label_shape;
        2:ch=51+label_shape;
        3:ch=54+label_shape;
        default:ch=48;
       endcase
      end
      else if(col>=5&&col<10) ch=color_word({2'd0,label_colour},col-5);
      else if(col>=11) ch=shape_word({2'd0,label_shape},col-11);
      if(I_mode==3) ch=shape_word({2'd0,label_shape},col);
   end
  end
  if(I_x>=12 && I_x<188 && I_y>=IMG_H-54 && I_y<IMG_H-14) begin base_pixel=24'hf8f8f8;text_hit=0;end
  if(logo_hit) begin base_pixel=logo_red ? 24'he5232f : 24'h18264a;text_hit=0;end
  if(I_mode!=1&&I_x>=8&&I_x<776&&I_x<IMG_W-8&&I_y>=8&&I_y<40) begin
   panel=1;col=(I_x-8)>>3;row=(I_y-8)>>4;xx=(I_x-8)&7;yy=((I_y-8)&15)>>1;
   if(row==0) begin
    begin if(col>=0&&col<6) text_char=text_6(col-0); end
    begin if(col>=21&&col<26) text_char=text_7(col-21); end
    if(I_mode==3) begin
     begin if(col>=40&&col<45) text_char=text_8(col-40); end
     if(I_invert) begin if(col>=45&&col<52) text_char=text_9(col-45); end
     else begin if(col>=45&&col<51) text_char=text_10(col-45); end
     begin if(col>=55&&col<57) text_char=text_11(col-55); end
    end else if(I_mode==4) begin
     if(I_scharr) begin if(col>=26&&col<41) text_char=text_12(col-26); end
     else begin if(col>=26&&col<31) text_char=text_13(col-26); end
     begin if(col>=43&&col<48) text_char=text_14(col-43); end
     if(I_edge_binary) begin if(col>=49&&col<56) text_char=text_15(col-49); end
     else begin if(col>=49&&col<57) text_char=text_16(col-49); end
     begin if(col>=61&&col<77) text_char=text_17(col-61); end
    end else if(I_mode==1) begin if(col>=26&&col<35) text_char=text_18(col-26); end
    else if(I_mode==2) begin if(col>=26&&col<31) text_char=text_19(col-26); end
    else begin if(col>=26&&col<33) text_char=text_20(col-26); end
    ch=text_char;
    if(col>=6&&col<19) ch=mode_word({1'b0,I_mode},col-6);
    if(I_mode==4&&col>=63&&col<=65) ch=bcd_digit(I_digits[128+:16],65-col);
    if(I_mode==4&&col>=67&&col<=69) ch=bcd_digit(I_digits[144+:16],69-col);
    if(I_mode==3&&col>=26&&col<39) ch=threshold_word({2'd0,I_algorithm},col-26);
    if(I_mode==3&&col>=57&&col<=59) ch=bcd_digit(I_digits[112+:16],59-col);
    if(I_mode==3&&col>=64) begin
     text_char=8'd32;
     if(I_threshold_timeout) begin if(col>=64&&col<71) text_char=text_21(col-64); end
     else if(!I_threshold_valid&&I_algorithm!=2) begin if(col>=64&&col<70) text_char=text_22(col-64); end
     ch=text_char;
    end
   end else begin
    if(I_mode==1) begin
     begin if(col>=0&&col<2) text_char=text_23(col-0); end
     begin if(col>=8&&col<10) text_char=text_24(col-8); end
     begin if(col>=16&&col<18) text_char=text_25(col-16); end
     begin if(col>=25&&col<29) text_char=text_26(col-25); end
     begin if(col>=31&&col<36) text_char=text_27(col-31); end
    end else begin
    begin if(col>=0&&col<8) text_char=text_28(col-0); end
    begin if(col>=11&&col<17) text_char=text_29(col-11); end
    begin if(col>=23&&col<29) text_char=text_30(col-23); end
    if(I_deadline_miss) begin if(col>=29&&col<37) text_char=text_31(col-29); end
    else if(I_target_overflow) begin if(col>=29&&col<37) text_char=text_32(col-29); end
    else if(I_overflow) begin if(col>=29&&col<37) text_char=text_33(col-29); end
    else if(|I_clipped) begin if(col>=29&&col<36) text_char=text_34(col-29); end
    else if(!I_analysis_valid) begin if(col>=29&&col<36) text_char=text_35(col-29); end
    else if(I_alarm[2]||I_alarm[5]||I_alarm[8]||I_alarm[11]) begin if(col>=29&&col<36) text_char=text_36(col-29); end
    else if(I_alarm[1]||I_alarm[4]||I_alarm[7]||I_alarm[10]) begin if(col>=29&&col<33) text_char=text_37(col-29); end
    else if(|I_alarm) begin if(col>=29&&col<34) text_char=text_38(col-29); end
    else begin if(col>=29&&col<31) text_char=text_39(col-29); end
    begin if(col>=40&&col<44) text_char=text_40(col-40); end
    begin if(col>=50&&col<53) text_char=text_41(col-50); end
    begin if(col>=57&&col<60) text_char=text_42(col-57); end
    begin if(col>=73&&col<79) text_char=text_43(col-73); end
    end
   ch=text_char;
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
  // Thresholding uses the same measured frame-to-result latency as Color.
  // The value is shown in milliseconds with two decimal places.
  if(I_mode==3 && I_x>=8 && I_x<648 && I_x<IMG_W-8 && I_y>=40 && I_y<56) begin
   col=(I_x-8)>>3;xx=(I_x-8)&7;yy=((I_y-40)>>1);
   text_char=8'd32;
   begin if(col>=0&&col<5) text_char=text_44(col-0); end
   begin if(col>=16&&col<18) text_char=text_45(col-16); end
   begin if(col>=21&&col<27) text_char=text_43(col-21); end
   ch=text_char;
   if(!I_proc_valid&&col>=6&&col<=15)ch=fixed_char("WAIT      ",col-6);
   else if(col>=6&&col<=12)ch=latency_integer_digit(I_latency_bcd,col-6);
   if(I_proc_valid&&col==13)ch=8'd46;
   if(I_proc_valid&&col==14)ch=8'd48+I_latency_bcd[7:4];
   if(I_proc_valid&&col==15)ch=8'd48+I_latency_bcd[3:0];
   if(col>=27&&col<37) ch=48+((I_frame_bcd>>((36-col)*4))&15);
   text_hit=1;base_pixel=24'h080808;
  end
  // Dedicated Color panel: no fall-through into legacy mode digit positions.
  if(I_mode==1 && I_x>=8 && I_x<IMG_W-8 && I_x<648 && I_y>=8 && I_y<72) begin
   col=(I_x-8)>>3;row=(I_y-8)>>4;xx=(I_x-8)&7;yy=((I_y-8)&15)>>1;
   text_char=8'd32;ch=32;
   case(row)
    0:begin
     begin if(col>=0&&col<18) text_char=text_46(col-0); end
     begin if(col>=30&&col<32) text_char=text_45(col-30); end
     begin if(col>=35&&col<41) text_char=text_43(col-35); end
     ch=text_char;
     if(!I_proc_valid && col>=19&&col<=31) ch=fixed_char("WAIT         ",col-19);
     else if(col>=19&&col<=25) ch=latency_integer_digit(I_latency_bcd,col-19);
     if(I_proc_valid && col==26) ch=8'd46;
     if(I_proc_valid && col==27) ch=8'd48+I_latency_bcd[7:4];
     if(I_proc_valid && col==28) ch=8'd48+I_latency_bcd[3:0];
     if(I_proc_valid && col>=30&&col<=31) ch=text_45(col-30);
     if(col>=41&&col<51) ch=48+((I_frame_bcd>>((50-col)*4))&15);
    end
    1:begin
     begin if(col>=0&&col<2) text_char=text_23(col-0); end
     begin if(col>=8&&col<10) text_char=text_24(col-8); end
     begin if(col>=16&&col<18) text_char=text_25(col-16); end
     begin if(col>=24&&col<30) text_char=text_47(col-24); end
     begin if(col>=43&&col<47) text_char=text_26(col-43); end
     ch=text_char;
     if(col>=2&&col<5) ch=|I_red_count[31:12] ? 57 : 48+((I_red_count>>((4-col)*4))&15);
     if(col>=10&&col<13) ch=|I_green_count[31:12] ? 57 : 48+((I_green_count>>((12-col)*4))&15);
     if(col>=18&&col<21) ch=|I_blue_count[31:12] ? 57 : 48+((I_blue_count>>((20-col)*4))&15);
     if(col>=30&&col<40) ch=48+((I_total_bcd>>((39-col)*4))&15);
     if(col==47) ch=48+n;
    end
    2:begin
     begin if(col>=0&&col<5) text_char=text_48(col-0); end
     if(I_belt_locked) begin if(col>=6&&col<12) text_char=text_49(col-6); end
     else if(I_belt_valid) begin if(col>=6&&col<11) text_char=text_50(col-6); end
     else begin if(col>=6&&col<14) text_char=text_51(col-6); end
     if(I_ae_fault) begin if(col>=18&&col<26) text_char=text_52(col-18); end
     else if(I_light_status==1) begin if(col>=18&&col<26) text_char=text_53(col-18); end
     else if(I_light_status==2) begin if(col>=18&&col<28) text_char=text_54(col-18); end
     else if(I_light_status==3) begin if(col>=18&&col<24) text_char=text_55(col-18); end
     else begin if(col>=18&&col<26) text_char=text_56(col-18); end
     if(I_light_status!=0 || I_ae_fault || I_target_overflow || I_overflow || I_deadline_miss || !I_analysis_valid) begin if(col>=32&&col<44) text_char=text_57(col-32); end
     else begin if(col>=32&&col<45) text_char=text_58(col-32); end
     begin if(col>=49&&col<59) text_char=text_59(col-49); end
     begin if(col>=60&&col<70) text_char=text_60(col-60); end
     ch=text_char;
     if(col>=52&&col<=54)ch=bcd_digit(I_digits[64+:16],54-col);
     if(col>=56&&col<=58)ch=bcd_digit(I_digits[48+:16],58-col);
     if(col>=64&&col<=69)begin
      ch=(I_raw_mean>>((69-col)*4))&15;
      ch=ch<10?48+ch:65+ch-10;
     end
    end
    3:begin
     if(I_sort_inhibit) begin if(col>=0&&col<12) text_char=text_61(col-0); end
     else if(I_deadline_miss) begin if(col>=0&&col<8) text_char=text_31(col-0); end
     else if(I_target_overflow) begin if(col>=0&&col<8) text_char=text_32(col-0); end
     else if(I_overflow) begin if(col>=0&&col<8) text_char=text_33(col-0); end
     else if(|I_clipped) begin if(col>=0&&col<7) text_char=text_34(col-0); end
     else if(!I_analysis_valid) begin if(col>=0&&col<7) text_char=text_35(col-0); end
     else begin if(col>=0&&col<8) text_char=text_62(col-0); end
     begin if(col>=16&&col<18) text_char=text_23(col-16); end
     begin if(col>=25&&col<27) text_char=text_24(col-25); end
     begin if(col>=34&&col<36) text_char=text_25(col-34); end
     ch=text_char;
     if(col>=19&&col<25) ch=servo_state_word(I_servo_red_state,col-19);
     if(col>=28&&col<34) ch=servo_state_word(I_servo_green_state,col-28);
     if(col>=37&&col<43) ch=servo_state_word(I_servo_blue_state,col-37);
    end
   endcase
   text_hit=1;base_pixel=24'h101820;
  end

 end
endmodule

