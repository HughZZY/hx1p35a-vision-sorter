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
 reg label_selected,label_is_alarm,label_angle_negative;
 reg [1:0] label_colour,label_shape;
 reg [2:0] label_alarm;
 reg [15:0] label_angle_digits;
 reg [23:0] ink;
 reg [8*96-1:0] line_text;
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
  label_selected=0;label_is_alarm=0;label_colour=0;label_shape=0;
  label_alarm=0;label_angle_negative=0;label_angle_digits=0;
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
      label_selected=1;label_is_alarm=0;
      label_colour=I_color[k*2+:2];label_shape=I_shape[k*2+:2];
      text_hit=1;base_pixel=24'h101010;
     end
     if(I_mode==1 && |I_alarm[k*3+:3] && I_x>=lx&&I_x<lx+192&&I_y>=ly+16&&I_y<ly+32)begin
      col=(I_x-lx)>>3;xx=(I_x-lx)&7;yy=(I_y-ly-16)>>1;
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
      line_text={96{8'd32}};
      if(label_alarm[1])begin
       line_text[8*96-1-:8*5]="Tilt:";
       line_text[8*(96-9)-1-:8*3]="deg";
      end
      if(label_alarm[0])line_text[8*(96-13)-1-:8*4]="Near";
      if(label_alarm[2])line_text[8*(96-18)-1-:8*7]="Reverse";
      ch=fixed_char(line_text,col);
      if(label_alarm[1]&&col==5)ch=label_angle_negative?45:43;
      if(label_alarm[1]&&col>=6&&col<=8)ch=bcd_digit(label_angle_digits,8-col);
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
    else if(I_alarm[2]||I_alarm[5]||I_alarm[8]||I_alarm[11]) line_text[8*(96-29)-1-:8*7]="REVERSE";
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

