// All modes have a common latency of 6*H_TOTAL+16 clocks including blanking. Thresholding uses the 1280x720 HDMI raster H_TOTAL=1650.
module vision_pipeline #(parameter integer IMG_W=1024,IMG_H=600,H_TOTAL=1650,COORD_W=11,MIN_AREA=256,EDGE_LOW=8,EDGE_HIGH=16, BELT_ENABLE=1, PIXEL_CLK_HZ=75000000, COLOR_ONLY=0, THRESHOLD_ROI=0, ITERATIVE_ONLY=0, KEEP_OTSU=0)(
 input wire I_clk,I_rst_n,I_de,I_frame_start,I_frame_end,
 input wire [COORD_W-1:0] I_x,I_y,input wire [23:0] I_rgb,
 input wire [2:0] I_mode,input wire [1:0] I_algorithm,
 input wire I_invert,I_scharr,I_edge_binary,
 input wire [2:0] I_ae_state,input wire [15:0] I_exposure,I_gain,input wire I_ae_fault,
 input wire [43:0] I_wb,
 output reg O_de,O_frame_start,O_frame_end,
 output reg [COORD_W-1:0] O_x,O_y,output reg [23:0] O_rgb,
 output wire O_track_present,output wire [31:0] O_count,
 output wire [31:0] O_red_count,O_green_count,O_blue_count,
 output wire O_alarm,O_ae_fg_valid,O_ae_target_valid,O_ae_roi_valid
);
 localparam integer EDGE_LAT=6*H_TOTAL+13,GAUSS_LAT=H_TOTAL+2;
 wire [7:0] request_cfg={I_mode,I_algorithm,I_invert,I_scharr,I_edge_binary};
 reg [7:0] frame_cfg,display_cfg;
 wire [7:0] input_cfg=I_frame_start ? request_cfg : frame_cfg;
 wire [15:0] luma=I_rgb[23:16]*16'd77+I_rgb[15:8]*16'd150+I_rgb[7:0]*16'd29;
 wire [7:0] gray=I_de ? luma[15:8] : 8'd0;
 wire edge_de,edge_bit;wire [COORD_W-1:0] ex,ey;wire [7:0] edge_mag;
 wire output_sof=edge_de&&ex==0&&ey==0;
 // Only the mode bits need a first-pixel select. All other frame metadata is
 // held below, so the SOF fanout is kept out of the wider pixel datapath.
 wire [7:0] cfg=output_sof ? frame_cfg : display_cfg;
 wire [2:0] mode=COLOR_ONLY ? 3'd1 : ITERATIVE_ONLY ? 3'd3 : cfg[7:5];wire [1:0] algorithm=cfg[4:3];
 wire [23:0] rgb_aligned;wire [7:0] gauss,gauss_aligned;
 wire [2*COORD_W+1:0] gauss_token;
 wire [1:0] pixel_color;
 wire threshold_sample_enable;
 // Keep dark neutral belt samples, but reject bright neutral paper/reflections.
 // This mask affects histogram sampling only; the complete binary image remains visible.
 wire workpiece_x=I_x<(IMG_W*4)/5-16;
 wire threshold_sample_input=O_ae_roi_valid && workpiece_x && !(pixel_color==0 && gray>=64);
 wire [15:0] aligned_luma=rgb_aligned[23:16]*16'd77+rgb_aligned[15:8]*16'd150+rgb_aligned[7:0]*16'd29;
 wire [7:0] otsu,iterative;wire threshold_valid,threshold_timeout;
 wire [7:0] rgb_hi=I_rgb[23:16]>I_rgb[15:8]?(I_rgb[23:16]>I_rgb[7:0]?I_rgb[23:16]:I_rgb[7:0]):(I_rgb[15:8]>I_rgb[7:0]?I_rgb[15:8]:I_rgb[7:0]);
 wire [7:0] rgb_lo=I_rgb[23:16]<I_rgb[15:8]?(I_rgb[23:16]<I_rgb[7:0]?I_rgb[23:16]:I_rgb[7:0]):(I_rgb[15:8]<I_rgb[7:0]?I_rgb[15:8]:I_rgb[7:0]);
 wire [7:0] foreground_feature=ITERATIVE_ONLY?(rgb_hi-rgb_lo):gray;
 // Green/blue shadow noise needs a stronger floor. Keep the lower red floor
 // because its luma weight is small and the current red card is very dim.
 wire raw_signal_visible=(I_rgb[15:8]>=8 || I_rgb[7:0]>=8 ||
  (I_rgb[23:16]>=4 && I_rgb[23:16]>=I_rgb[15:8] && I_rgb[23:16]>=I_rgb[7:0]));
 wire aligned_signal_visible;
 generate if(ITERATIVE_ONLY) begin : gray_only_delay
  wire [7:0] delayed_gray;
  // Gray retains the fixed96 reference; adaptive paths use chroma contrast.
  vision_delay #(.WIDTH(9),.CYCLES(EDGE_LAT)) u_gray(I_clk,I_rst_n,{raw_signal_visible,gray},{aligned_signal_visible,delayed_gray});
  assign rgb_aligned={3{delayed_gray}};
 end else begin : rgb_delay
  assign aligned_signal_visible=1'b1;
  vision_delay #(.WIDTH(24),.CYCLES(EDGE_LAT)) u_rgb(I_clk,I_rst_n,I_rgb,rgb_aligned);
 end endgenerate
 generate if(COLOR_ONLY) begin : color_only_path
  // Dedicated Color build retains the documented latency without synthesizing
  // inactive Sobel/Scharr/Otsu datapaths. Other builds retain the five-mode path.
  vision_delay #(.WIDTH(2*COORD_W+1),.CYCLES(EDGE_LAT)) u_token(
   I_clk,I_rst_n,{I_de,I_x,I_y},{edge_de,ex,ey});
  assign edge_bit=0;assign edge_mag=0;assign gauss=0;assign gauss_aligned=0;assign gauss_token=0;
  assign otsu=96;assign iterative=96;assign threshold_valid=0;assign threshold_timeout=0;
 end else begin : five_mode_path
 if(ITERATIVE_ONLY) begin : threshold_token_path
  // Delay only DE/SOF; raster counters reconstruct the 1024x600 coordinates.
  // Storing two bits per clock avoids a full 23-bit coordinate delay RAM.
  wire delayed_sof;
  reg [COORD_W-1:0] tx,ty;
  vision_delay #(.WIDTH(2),.CYCLES(EDGE_LAT)) u_token(
   I_clk,I_rst_n,{I_de,I_frame_start},{edge_de,delayed_sof});
  assign ex=delayed_sof?{COORD_W{1'b0}}:tx;
  assign ey=delayed_sof?{COORD_W{1'b0}}:ty;
  always @(posedge I_clk or negedge I_rst_n)begin
   if(!I_rst_n)begin tx<=0;ty<=0;end
   else if(edge_de)begin
    if(ex==IMG_W-1)begin tx<=0;ty<=ey==IMG_H-1?0:ey+1'b1;end
    else begin tx<=ex+1'b1;ty<=ey;end
   end else if(delayed_sof)begin tx<=0;ty<=0;end
  end
  assign edge_bit=0;assign edge_mag=0;
 end else begin : edge_path
 vision_edge_stream #(.IMG_W(IMG_W),.IMG_H(IMG_H),.H_TOTAL(H_TOTAL),.COORD_W(COORD_W),.LOW_THRESHOLD(EDGE_LOW),.HIGH_THRESHOLD(EDGE_HIGH)) u_edge(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_de(I_de),.I_x(I_x),.I_y(I_y),.I_gray(gray),.I_scharr(input_cfg[1]),
  .O_de(edge_de),.O_x(ex),.O_y(ey),.O_magnitude(edge_mag),.O_edge(edge_bit));
 end
 // Suppress weak sensor noise before histogram estimation as well as output.
 // Keep its pixels as zero-valued background samples, not missing samples.
 vision_threshold_gauss3 #(.H_TOTAL(H_TOTAL)) u_gauss(I_clk,I_rst_n,(ITERATIVE_ONLY && !raw_signal_visible)?8'd0:foreground_feature,gauss);
 vision_delay #(.WIDTH(2*COORD_W+2),.CYCLES(GAUSS_LAT)) u_gtoken(
  I_clk,I_rst_n,{I_de,I_frame_start,I_x,I_y},gauss_token);
 vision_delay #(.WIDTH(8),.CYCLES(EDGE_LAT-GAUSS_LAT)) u_gauss_align(I_clk,I_rst_n,gauss,gauss_aligned);
 vision_delay #(.WIDTH(1),.CYCLES(GAUSS_LAT)) u_sample_mask(
  I_clk,I_rst_n,threshold_sample_input,threshold_sample_enable);
 if(ITERATIVE_ONLY) begin : iterative_path
  wire iter_valid,iter_timeout;
  vision_iterative_threshold #(.IMG_W(IMG_W),.IMG_H(IMG_H),.COORD_W(COORD_W)) u_threshold(
   .I_clk(I_clk),.I_rst_n(I_rst_n),.I_de(gauss_token[2*COORD_W+1]),.I_frame_start(gauss_token[2*COORD_W]),
   .I_x(gauss_token[COORD_W+:COORD_W]),.I_y(gauss_token[0+:COORD_W]),.I_gray(gauss),
   .I_sample_enable(threshold_sample_enable),.O_threshold(iterative),.O_valid(iter_valid),.O_timeout(iter_timeout),.O_latency_cycles());
  if(KEEP_OTSU) begin : otsu_reference
   wire otsu_valid,otsu_timeout;
   vision_auto_threshold #(.IMG_W(IMG_W),.IMG_H(IMG_H),.COORD_W(COORD_W),.USE_SAMPLE_MASK(THRESHOLD_ROI)) u_otsu(
    .I_clk(I_clk),.I_rst_n(I_rst_n),.I_de(gauss_token[2*COORD_W+1]),.I_frame_start(gauss_token[2*COORD_W]),
    .I_x(gauss_token[COORD_W+:COORD_W]),.I_y(gauss_token[0+:COORD_W]),.I_gray(gauss),
    .I_sample_enable(threshold_sample_enable),.O_otsu(otsu),.O_iterative(),.O_valid(otsu_valid),.O_timeout(otsu_timeout));
   assign threshold_valid=algorithm==0 ? otsu_valid : iter_valid;
   assign threshold_timeout=algorithm==0 ? otsu_timeout : iter_timeout;
  end else begin : no_otsu
   assign otsu=iterative;
   assign threshold_valid=iter_valid;
   assign threshold_timeout=iter_timeout;
  end
 end else begin : reference_threshold_path
 vision_auto_threshold #(.IMG_W(IMG_W),.IMG_H(IMG_H),.COORD_W(COORD_W),.USE_SAMPLE_MASK(THRESHOLD_ROI)) u_threshold(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_de(gauss_token[2*COORD_W+1]),.I_frame_start(gauss_token[2*COORD_W]),
  .I_x(gauss_token[COORD_W+:COORD_W]),.I_y(gauss_token[0+:COORD_W]),.I_gray(gauss),
  .I_sample_enable(threshold_sample_enable),
  .O_otsu(otsu),.O_iterative(iterative),.O_valid(threshold_valid),.O_timeout(threshold_timeout));
 end
 end endgenerate
 reg [7:0] display_threshold;reg display_tv,display_tt;
 wire [7:0] selected_threshold=algorithm==0 ? otsu : algorithm==1 ? iterative : 8'd96;
 wire [7:0] t=display_threshold;
 wire tv=display_tv;
 wire tt=display_tt;
 wire binary_pixel=(((algorithm==2 ? aligned_luma[15:8] : gauss_aligned)>t)&&aligned_signal_visible)^cfg[2];

 vision_color_classifier u_color(.I_rgb(I_rgb),.O_color(pixel_color));
 wire signed [15:0] bt,bb,bts,bbs;
 wire belt_valid,belt_locked;
 vision_belt_lines #(.IMG_W(IMG_W),.IMG_H(IMG_H),.COORD_W(COORD_W)) u_belt(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_de(I_de),.I_frame_start(I_frame_start),.I_frame_end(I_frame_end),
  .I_x(I_x),.I_y(I_y),.I_gray(gray),.I_color(pixel_color),
  .O_top_origin(bt),.O_bottom_origin(bb),.O_top_slope(bts),.O_bottom_slope(bbs),.O_valid(belt_valid),.O_locked(belt_locked));
 wire [1:0] light_status;
 reg [67:0] input_scene,display_scene;
 wire [67:0] scene=I_frame_start ? {bt,bb,bts,bbs,belt_valid,belt_locked,light_status}:input_scene;
 wire signed [15:0] it,ib,its,ibs;
 wire iv,il;wire [1:0] lighting;
 assign {it,ib,its,ibs,iv,il,lighting}=scene;
 wire signed [15:0] roi_top,roi_bottom;
 vision_line_raster #(.COORD_W(COORD_W)) roi_t(I_clk,I_rst_n,I_de,I_x,it,its,roi_top);
 vision_line_raster #(.COORD_W(COORD_W)) roi_b(I_clk,I_rst_n,I_de,I_x,ib,ibs,roi_bottom);
 // Exclude the demosaic/reflection fringe plus line-fit tolerance at rails.
 localparam integer BELT_MARGIN=16;
 wire in_belt=iv && $signed({1'b0,I_y})>=roi_top+BELT_MARGIN && $signed({1'b0,I_y})<=roi_bottom-BELT_MARGIN;
 wire fallback_roi=I_x>=16 && I_x<IMG_W-16 && I_y>=IMG_H/4 && I_y<IMG_H*3/4;
 assign O_ae_roi_valid=iv ? in_belt:fallback_roi;
 // User disabled outside-belt inspection: exclude reflective rails/background.
 wire inspect_roi=O_ae_roi_valid;
 wire roi_cut=in_belt && ($signed({1'b0,I_y})<=roi_top+BELT_MARGIN+1 || $signed({1'b0,I_y})>=roi_bottom-BELT_MARGIN-1);
 wire signed [16:0] slope_sum=$signed(its)+$signed(ibs);
 wire signed [16:0] slope_mean=slope_sum>>>1;
 wire signed [12:0] inspection_slope=iv ? (slope_mean>4095?13'sd4095:slope_mean< -4096?-13'sd4096:slope_mean[12:0]):13'sd0;
 vision_light_monitor #(.COORD_W(COORD_W)) u_light(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_de(I_de),.I_frame_start(I_frame_start),.I_frame_end(I_frame_end),
  .I_roi(O_ae_roi_valid),.I_x(I_x),.I_y(I_y),.I_rgb(I_rgb),.O_status(light_status));
 wire count_enable=lighting==0 && !I_ae_fault;
 wire [67:0] shown_scene=display_scene;
 wire signed [15:0] dt,db,dts,dbs;
 wire dv,dl;wire [1:0] dlight;
 assign {dt,db,dts,dbs,dv,dl,dlight}=shown_scene;
 wire signed [15:0] draw_top,draw_bottom;
 vision_line_raster #(.COORD_W(COORD_W)) draw_t(I_clk,I_rst_n,edge_de,ex,dt,dts,draw_top);
 vision_line_raster #(.COORD_W(COORD_W)) draw_b(I_clk,I_rst_n,edge_de,ex,db,dbs,draw_bottom);

 wire [3:0] object_valid,clipped;wire [4*COORD_W-1:0] xmin,ymin,xmax,ymax,cx,cy;
 wire [7:0] colors,shapes;wire [31:0] ids,result_frame;wire [35:0] angle;
 wire [11:0] alarms;wire analysis_valid,overflow,deadline,target_overflow;
 wire [3:0] color_present;
 wire [31:0] red_count,green_count,blue_count,measured_cycles;
 // Reuse the existing run/component/shape engine for binary foreground.
 // Constant colour encodes membership only; no extra component engine is added.
 // Keep analysis independent of the display inversion setting.
 wire [7:0] object_threshold=input_cfg[4:3]==0?otsu:input_cfg[4:3]==1?iterative:8'd96;
 wire [7:0] object_feature=input_cfg[4:3]==2?gray:foreground_feature;
 wire [23:0] object_rgb=ITERATIVE_ONLY ? ((workpiece_x && raw_signal_visible && object_feature>object_threshold)?24'hff0000:24'd0) : I_rgb;
 vision_objects #(.IMG_W(IMG_W),.IMG_H(IMG_H),.COORD_W(COORD_W),.MIN_AREA(MIN_AREA),.MIN_RUN(8),.COUNT_GATED(1),.ROI_CLIP_ENABLE(BELT_ENABLE),.INSPECTION_ENABLE(1),.BELT_BOUNDARY_ENABLE(0),.UNKNOWN_HOLD(2),.TRACK_IDS(0),.LINE_X((IMG_W*4)/5)) u_objects(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_de(I_de),.I_frame_start(I_frame_start),.I_frame_end(I_frame_end),
  .I_x(I_x),.I_y(I_y),.I_rgb((!BELT_ENABLE || inspect_roi) ? object_rgb : 24'd0),.I_count_enable(count_enable),
  // Thresholding targets are intentionally inside the belt; roi_cut is a
  // fitting tolerance for Color inspection and must not raise a false alarm.
  .I_roi_edge(BELT_ENABLE&&roi_cut&&mode==3'd1),.I_belt_slope(inspection_slope),.O_valid(object_valid),.O_x_min(xmin),.O_y_min(ymin),
  .O_x_max(xmax),.O_y_max(ymax),.O_cx(cx),.O_cy(cy),.O_color(colors),.O_shape(shapes),
  .O_id(ids),.O_angle(angle),.O_alarm(alarms),.O_alarm_any(),.O_buzzer_alarm(O_alarm),.O_count(O_count),.O_latency_cycles(measured_cycles),
  .O_color_present(color_present),.O_red_count(red_count),.O_green_count(green_count),.O_blue_count(blue_count),
  .O_analysis_valid(analysis_valid),.O_overflow(overflow),.O_result_frame(result_frame),
  .O_clipped(clipped),.O_deadline_miss(deadline),.O_target_overflow(target_overflow));
 assign O_track_present=|object_valid;
 assign O_red_count=red_count;
 assign O_green_count=green_count;
 assign O_blue_count=blue_count;
 assign O_ae_target_valid=analysis_valid&&!overflow&&!deadline&&!target_overflow&&|object_valid;
 reg reliable_fg;integer k;
 always @* begin
  reliable_fg=0;
  for(k=0;k<4;k=k+1)
   if(object_valid[k]&&!clipped[k]&&shapes[k*2+:2]!=0&&pixel_color==colors[k*2+:2]&&pixel_color!=0&&
      I_x>=xmin[k*COORD_W+:COORD_W]&&I_x<=xmax[k*COORD_W+:COORD_W]&&
      I_y>=ymin[k*COORD_W+:COORD_W]&&I_y<=ymax[k*COORD_W+:COORD_W]) reliable_fg=1;
 end
 assign O_ae_fg_valid=O_ae_roi_valid && pixel_color!=0;
 // Atomic previous-frame results, never mix geometry and classifications.
 localparam integer OBJECT_BITS=24*COORD_W+172;
 wire [OBJECT_BITS-1:0] object_packet={angle,xmin,ymin,xmax,ymax,cx,cy,object_valid,colors,shapes,ids,alarms,
  analysis_valid,overflow,O_count,clipped,deadline,target_overflow,result_frame};
 reg [OBJECT_BITS-1:0] held_packet;
 wire [OBJECT_BITS-1:0] packet=held_packet;
 wire [4*COORD_W-1:0] sx0,sy0,sx1,sy1,scx,scy;wire [3:0] sv;
 wire [7:0] scol,sshape;wire [31:0] sid,scount;wire [11:0] sa;wire sav,sov;wire [3:0] sclip;wire sdeadline,starget;wire [31:0] sframe;
 wire [35:0] sangle;
 assign {sangle,sx0,sy0,sx1,sy1,scx,scy,sv,scol,sshape,sid,sa,sav,sov,scount,sclip,sdeadline,starget,sframe}=packet;
 reg [35:0] held_ae;wire [35:0] ae=held_ae;
 reg [31:0] held_red_count,held_green_count,held_blue_count;
 wire [31:0] display_red_count=held_red_count;
 wire [31:0] display_green_count=held_green_count;
 wire [31:0] display_blue_count=held_blue_count;
 wire [2:0] tone_gain;
 wire [6:0] tone_gain_q4;
 reg [6:0] frame_gain,shown_gain;
 vision_tone_gain #(.COORD_W(COORD_W)) u_tone(
  I_clk,I_rst_n,I_de,I_frame_start,I_frame_end,O_ae_roi_valid,I_x,I_y,I_rgb,pixel_color,tone_gain,tone_gain_q4);
 wire [6:0] gain=shown_gain;
 wire [2:0] displayed_gain=gain[6:4];
 function [7:0] lift;
  input [7:0] value;input [6:0] g;reg [14:0] lifted;
  begin
   lifted=value*g+15'd8;
   lift=lifted>=4096?8'd255:lifted[11:4];
  end
 endfunction
 wire [39:0] latency_bcd;
 localparam [15:0] CLOCKS_PER_US=PIXEL_CLK_HZ/1000000;
 wire [31:0] latency_us;
 wire latency_done;
 vision_unsigned_divider #(.NUM_W(32),.DEN_W(16)) u_latency_divider(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_start(output_sof),.I_numerator(measured_cycles),
  .I_denominator(CLOCKS_PER_US),.O_busy(),.O_done(latency_done),.O_zero(),.O_quotient(latency_us));
 wire [39:0] frame_bcd;
 vision_bcd32 u_frame_digits(.I_clk(I_clk),.I_rst_n(I_rst_n),.I_start(output_sof),.I_value(sframe),.O_digits(frame_bcd));
 vision_bcd32 u_latency_digits(.I_clk(I_clk),.I_rst_n(I_rst_n),.I_start(latency_done),.I_value(latency_us),.O_digits(latency_bcd));
 wire [39:0] total_bcd;
 vision_bcd32 u_total_digits(.I_clk(I_clk),.I_rst_n(I_rst_n),.I_start(output_sof),.I_value(scount),.O_digits(total_bcd));
 wire [175:0] decimal_digits;
 wire [15:0] decimal_count=scount>9999 ? 16'd9999 : scount[15:0];
 vision_osd_numbers u_numbers(.I_clk(I_clk),.I_rst_n(I_rst_n),.I_start(output_sof),
  .I_values({sframe[15:0],EDGE_HIGH[15:0],EDGE_LOW[15:0],8'd0,t,
    32'd0,6'd0,I_wb[19:10],6'd0,I_wb[9:0],ae[15:0],ae[31:16],decimal_count}),
  .O_digits(decimal_digits));
 wire [4*COORD_W-1:0] label_x,label_y;
 wire [3:0] visible_objects;
 wire [63:0] angle_values,angle_digits;
 genvar vis;
 generate for(vis=0;vis<4;vis=vis+1)begin : confirmed_shape_display
  assign visible_objects[vis]=sv[vis] && sshape[vis*2+:2]!=0;
  wire signed [8:0] signed_angle=sangle[vis*9+:9];
  assign angle_values[vis*16+:16]=signed_angle<0?-signed_angle:signed_angle;
 end endgenerate
 vision_osd_numbers #(.FIELDS(4)) u_angle_digits(I_clk,I_rst_n,output_sof,angle_values,angle_digits);
 vision_label_layout #(.IMG_W(IMG_W),.IMG_H(IMG_H),.COORD_W(COORD_W)) u_labels(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_start(output_sof),.I_valid(visible_objects),.I_xmin(sx0),.I_ymin(sy0),.O_x(label_x),.O_y(label_y));
 reg [23:0] background;wire [23:0] composited;
 always @* case(mode)
  2:background={3{aligned_luma[15:8]}};
  3:background={24{binary_pixel}};
  4:background=cfg[0] ? {24{edge_bit}} : {3{edge_mag}};
  default:background=mode==1 ? {lift(rgb_aligned[23:16],gain),lift(rgb_aligned[15:8],gain),lift(rgb_aligned[7:0],gain)}:rgb_aligned;
 endcase
 // Cut the high-fanout coordinate/RGB path before overlay composition.
 // Scene and object metadata are already held for the complete output frame.
 reg osd_de;reg [COORD_W-1:0] osd_x,osd_y;
 reg [23:0] osd_rgb;reg signed [15:0] osd_top,osd_bottom;
 always @(posedge I_clk or negedge I_rst_n)begin
  if(!I_rst_n)begin osd_de<=0;osd_x<=0;osd_y<=0;osd_rgb<=0;osd_top<=0;osd_bottom<=0;end
  else begin osd_de<=edge_de;osd_x<=ex;osd_y<=ey;osd_rgb<=background;osd_top<=draw_top;osd_bottom<=draw_bottom;end
 end
 vision_text_osd #(.IMG_W(IMG_W),.IMG_H(IMG_H),.COORD_W(COORD_W),.PROC_CYCLES(EDGE_LAT+3),.PIXEL_CLK_HZ(PIXEL_CLK_HZ)) u_osd(
  .I_clk(I_clk),.I_rst_n(I_rst_n),.I_belt_top(osd_top),.I_belt_bottom(osd_bottom),.I_belt_valid(dv),.I_belt_locked(dl),.I_light_status(dlight),
  .I_label_x(label_x),.I_label_y(label_y),.I_angle(sangle),.I_angle_digits(angle_digits),.I_frame_bcd(frame_bcd),.I_latency_bcd(latency_bcd),.I_tone_gain(displayed_gain),.I_total_bcd(total_bcd),.I_digits(decimal_digits),.I_de(osd_de),.I_x(osd_x),.I_y(osd_y),.I_rgb(osd_rgb),.I_mode(mode),.I_algorithm(algorithm),
  .I_raw_mean(I_wb[43:20]),
  .I_invert(cfg[2]),.I_scharr(cfg[1]),.I_edge_binary(cfg[0]),.I_threshold(t),.I_threshold_valid(tv),.I_threshold_timeout(tt),
  .I_objects_valid(visible_objects),.I_x_min(sx0),.I_y_min(sy0),.I_x_max(sx1),.I_y_max(sy1),.I_cx(scx),.I_cy(scy),
  .I_color(scol),.I_shape(sshape),.I_id(sid),.I_alarm(sa),.I_analysis_valid(sav),.I_overflow(sov),.I_count(scount),
  .I_red_count(display_red_count),.I_green_count(display_green_count),.I_blue_count(display_blue_count),
  .I_clipped(sclip),.I_deadline_miss(sdeadline),.I_target_overflow(starget),.I_result_frame(sframe),
  .I_edge_low(EDGE_LOW[7:0]),.I_edge_high(EDGE_HIGH[7:0]),.I_ae_state(ae[34:32]),.I_exposure(ae[31:16]),.I_gain(ae[15:0]),.I_ae_fault(ae[35]),.O_rgb(composited));
 wire [2*COORD_W+2:0] final_token;
 vision_delay #(.WIDTH(2*COORD_W+3),.CYCLES(3)) u_osd_token(
  I_clk,I_rst_n,{edge_de,output_sof,(edge_de&&ex==IMG_W-1&&ey==IMG_H-1),ex,ey},final_token);
 always @(posedge I_clk or negedge I_rst_n) begin
  if(!I_rst_n) begin
   frame_cfg<=8'b00000011;display_cfg<=8'b00000011;display_threshold<=96;display_tv<=0;display_tt<=0;
   frame_gain<=16;shown_gain<=16;input_scene<=0;display_scene<=0;held_packet<=0;held_ae<=0;held_red_count<=0;held_green_count<=0;held_blue_count<=0;
   O_de<=0;O_frame_start<=0;O_frame_end<=0;O_x<=0;O_y<=0;O_rgb<=0;
  end else begin
   if(I_frame_start) begin frame_gain<=tone_gain_q4;frame_cfg<=request_cfg;input_scene<=scene;end
    if(output_sof) begin
     shown_gain<=frame_gain;display_scene<=input_scene;display_cfg<=frame_cfg;display_threshold<=selected_threshold;display_tv<=threshold_valid;display_tt<=threshold_timeout;
     held_packet<=object_packet;held_ae<={I_ae_fault,I_ae_state,I_exposure,I_gain};
     held_red_count<=red_count;held_green_count<=green_count;held_blue_count<=blue_count;
   end
    {O_de,O_frame_start,O_frame_end,O_x,O_y}<=final_token;O_rgb<=composited;
  end
 end
endmodule
