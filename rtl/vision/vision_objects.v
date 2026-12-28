// Streaming colour-preserving RLE connected components.  Pixel capture and
// previous-frame analysis use separate RAM banks.  Results are transactional:
// an exhausted run/label budget or a missed next-frame deadline never publishes
// partial detections.  Coordinates/centroids refer to O_result_frame.
module vision_objects #(
    parameter integer IMG_W=1024, IMG_H=600, COORD_W=11,
    parameter integer MAX_RUNS=4096, MAX_RUNS_LINE=128, MAX_LABELS=255,
    parameter integer MIN_AREA=64, LINE_X=512, MATCH_DIST=100,
    parameter integer CLOSE_DIST=20, MIN_WIDTH=20, MIN_HEIGHT=20, MIN_RUN=3, COUNT_GATED=0, ROI_CLIP_ENABLE=0,
    parameter integer INSPECTION_ENABLE=0, BELT_BOUNDARY_ENABLE=1, UNKNOWN_HOLD=0, TILT_DEGREES=15, TRACK_IDS=1
)(
    input wire I_clk, I_rst_n, I_de, I_frame_start, I_frame_end,
    input wire [COORD_W-1:0] I_x,I_y,
    input wire [23:0] I_rgb,
    input wire I_count_enable,I_roi_edge,
    input wire signed [12:0] I_belt_slope,
    output reg [3:0] O_valid,
    output reg [4*COORD_W-1:0] O_x_min,O_y_min,O_x_max,O_y_max,O_cx,O_cy,
    output reg [7:0] O_color,O_shape,
    output reg [31:0] O_id,
    output reg [35:0] O_angle,
    output reg [11:0] O_alarm,
    output reg O_alarm_any,
    output reg O_buzzer_alarm,
    output reg [31:0] O_count,
    output reg [31:0] O_latency_cycles,
    output reg [3:0] O_color_present,
    output reg [31:0] O_red_count,
    output reg [31:0] O_green_count,
    output reg [31:0] O_blue_count,
    output reg O_analysis_valid,O_overflow,
    output reg [31:0] O_result_frame,
    output reg [3:0] O_clipped,
    output reg O_deadline_miss,O_target_overflow
);
    reg [23:0] rgb_stage;
    reg [2*COORD_W+4:0] token_stage,token_pixel;
    wire p_de,p_frame_start,p_frame_end,p_roi_edge,p_count_enable;
    wire [COORD_W-1:0] p_x,p_y;
    wire [1:0] classified;
    reg [1:0] pixel_color;
    assign {p_de,p_frame_start,p_frame_end,p_roi_edge,p_count_enable,p_x,p_y}=token_pixel;
    vision_color_classifier u_classifier(.I_rgb(rgb_stage),.O_color(classified));
    always @(posedge I_clk or negedge I_rst_n) begin
      if(!I_rst_n) begin rgb_stage<=0;token_stage<=0;token_pixel<=0;pixel_color<=0;end
      else begin
        rgb_stage<=I_rgb;
        token_stage<={I_de,I_frame_start,I_frame_end,I_roi_edge,I_count_enable,I_x,I_y};
        token_pixel<=token_stage;pixel_color<=classified;
      end
    end
    function [31:0] bcd_inc32;
        input [31:0] value;
        begin
            if (value[3:0] != 4'd9) bcd_inc32 = {value[31:4],value[3:0]+1'b1};
            else if (value[7:4] != 4'd9) bcd_inc32 = {value[31:8],value[7:4]+1'b1,4'd0};
            else if (value[11:8] != 4'd9) bcd_inc32 = {value[31:12],value[11:8]+1'b1,8'd0};
            else if (value[15:12] != 4'd9) bcd_inc32 = {value[31:16],value[15:12]+1'b1,12'd0};
            else if (value[19:16] != 4'd9) bcd_inc32 = {value[31:20],value[19:16]+1'b1,16'd0};
            else if (value[23:20] != 4'd9) bcd_inc32 = {value[31:24],value[23:20]+1'b1,20'd0};
            else if (value[27:24] != 4'd9) bcd_inc32 = {value[31:28]+1'b1,24'd0};
            else bcd_inc32 = value;
        end
    endfunction
    localparam integer RW=3*COORD_W+3;
    localparam integer SW=96+4*COORD_W+3;
    // Fixed address widths deliberately cover the documented hardware limits.
    reg [RW-1:0] runs [0:8191];
    reg runs_wr_en;
    reg [12:0] runs_wr_addr;
    reg [RW-1:0] runs_wr_data;
    reg [7:0] labels [0:4095];
    reg labels_wr_en;
    reg [11:0] labels_wr_addr;
    reg [7:0] labels_wr_data;
    reg [7:0] parent [0:255];
    reg parent_wr_en;
    reg [7:0] parent_wr_addr,parent_wr_data,parent_addr,parent_q;
    reg [SW-1:0] stats [0:255];
    reg stats_wr_en;
    reg [7:0] stats_wr_addr;
    reg [SW-1:0] stats_wr_data;
    reg [12:0] read_addr;
    reg [RW-1:0] read_q;
    reg [11:0] label_addr;
    reg [7:0] label_q;
    reg [7:0] stat_addr;
    reg [SW-1:0] stat_q;
    // A single physical write port is essential for TD ERAM inference. The
    // capture task below only queues a write; it never assigns the RAM itself.
    always @(posedge I_clk) begin
        if(runs_wr_en) runs[runs_wr_addr] <= runs_wr_data;
        if(labels_wr_en) labels[labels_wr_addr] <= labels_wr_data;
        if(stats_wr_en) stats[stats_wr_addr] <= stats_wr_data;
        if(parent_wr_en) parent[parent_wr_addr] <= parent_wr_data;
    end
    always @(posedge I_clk) begin
        read_q <= runs[read_addr];
        label_q <= labels[label_addr];
        stat_q <= stats[stat_addr];
        parent_q <= parent[parent_addr];
    end
    wire [COORD_W-1:0] q_x0=read_q[COORD_W-1:0];
    wire [COORD_W-1:0] q_x1=read_q[2*COORD_W-1:COORD_W];
    wire [COORD_W-1:0] q_y=read_q[3*COORD_W-1:2*COORD_W];
    wire [1:0] q_color=read_q[3*COORD_W+:2];
    wire [31:0] st_area=stat_q[31:0];
    wire [31:0] st_sx=stat_q[63:32],st_sy=stat_q[95:64];
    wire [COORD_W-1:0] st_x0=stat_q[96+:COORD_W];
    wire [COORD_W-1:0] st_y0=stat_q[96+COORD_W+:COORD_W];
    wire [COORD_W-1:0] st_x1=stat_q[96+2*COORD_W+:COORD_W];
    wire [COORD_W-1:0] st_y1=stat_q[96+3*COORD_W+:COORD_W];
    wire [1:0] st_color=stat_q[96+4*COORD_W+:2];
    wire q_roi_clip=read_q[RW-1];
    reg cap_roi_clip,active_roi_clip;
    wire st_clip=stat_q[SW-1];

    reg cap_count_enable,ready_count_enable,work_count_enable;
    reg signed [12:0] cap_slope,ready_slope,work_slope;
    reg [31:0] red_work,green_work,blue_work;

    reg cap_bank,cap_open,cap_bad,cap_finish,cap_commit,cap_done;
    reg [12:0] cap_count,ready_count;
    reg [7:0] cap_line_count;
    reg [COORD_W-1:0] cap_x0,cap_x1,cap_y,cap_emitted_y;
    reg [1:0] cap_color;
    reg ready_bank,ready_bad;
    reg [31:0] frame_serial,ready_frame;
    // At most one run is emitted per clock.  Frame-end drains the last run
    // during blanking, including the colour-change-at-last-pixel case.
    task emit_run;
        input [COORD_W-1:0] ex0,ex1,ey;
        input [1:0] ec;
        begin
            if(ex1-ex0+1 >= MIN_RUN) begin
            if(cap_count<MAX_RUNS) begin
                runs_wr_en<=1;
                runs_wr_addr<={cap_bank,cap_count[11:0]};
                runs_wr_data<={cap_roi_clip,ec,ey,ex1,ex0};
                cap_count <= cap_count+1'b1;
            end else cap_bad<=1;
            if(cap_count==0 || ey!=cap_emitted_y) begin
                cap_line_count<=1; cap_emitted_y<=ey;
            end else begin
                if(cap_line_count>=MAX_RUNS_LINE) cap_bad<=1;
                else cap_line_count<=cap_line_count+1'b1;
            end
            end
        end
    endtask
    always @(posedge I_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin
            cap_roi_clip<=0;cap_count_enable<=0;ready_count_enable<=0;cap_slope<=0;ready_slope<=0;
            cap_bank<=0;cap_open<=0;cap_bad<=0;cap_finish<=0;cap_commit<=0;cap_done<=0;
            cap_count<=0;cap_line_count<=0;cap_emitted_y<=0;
            cap_x0<=0;cap_x1<=0;cap_y<=0;cap_color<=0;
            ready_bank<=0;ready_count<=0;ready_bad<=0;frame_serial<=0;ready_frame<=0;
            runs_wr_en<=0;runs_wr_addr<=0;runs_wr_data<=0;
        end else begin
            cap_done<=0;
            runs_wr_en<=0;
            if(p_frame_start) begin
                cap_count_enable<=!COUNT_GATED || p_count_enable;
                cap_slope<=INSPECTION_ENABLE?I_belt_slope:13'sd0;
                cap_count<=0;cap_line_count<=0;cap_bad<=0;cap_finish<=0;cap_commit<=0;
                cap_open<=p_de && pixel_color!=0;
                cap_x0<=p_x;cap_x1<=p_x;cap_y<=p_y;cap_color<=pixel_color;
                cap_roi_clip<=ROI_CLIP_ENABLE && p_roi_edge;
                frame_serial<=frame_serial+1'b1;
            end else if(cap_finish) begin
                if(cap_open) emit_run(cap_x0,cap_x1,cap_y,cap_color);
                cap_open<=0;cap_finish<=0;cap_commit<=1;
            end else if(cap_commit) begin
                // The final queued write takes effect on this same edge. The
                // analyser observes cap_done one edge later, after RAM is valid.
                ready_count_enable<=cap_count_enable;
                ready_slope<=cap_slope;
                ready_bank<=cap_bank;ready_count<=cap_count;ready_bad<=cap_bad;
                ready_frame<=frame_serial;cap_done<=1;cap_bank<=!cap_bank;cap_commit<=0;
            end else if(p_de) begin
                if(cap_open && pixel_color==cap_color && p_y==cap_y && p_x==cap_x1+1'b1)
                    begin cap_x1<=p_x;cap_roi_clip<=cap_roi_clip || (ROI_CLIP_ENABLE && p_roi_edge);end
                else begin
                    if(cap_open) emit_run(cap_x0,cap_x1,cap_y,cap_color);
                    cap_open<=pixel_color!=0;
                    cap_x0<=p_x;cap_x1<=p_x;cap_y<=p_y;cap_color<=pixel_color;
                cap_roi_clip<=ROI_CLIP_ENABLE && p_roi_edge;
                end
            end
            if(p_frame_end) cap_finish<=1;
        end
    end

    // Direction constants are a full 32-direction support polygon, Q10.
    function signed [11:0] cos32;
        input [4:0] d;
        begin case(d)
            0:cos32=1024;1:cos32=1004;2:cos32=946;3:cos32=851;
            4:cos32=724;5:cos32=569;6:cos32=392;7:cos32=200;
            8:cos32=0;9:cos32=-200;10:cos32=-392;11:cos32=-569;
            12:cos32=-724;13:cos32=-851;14:cos32=-946;15:cos32=-1004;
            16:cos32=-1024;17:cos32=-1004;18:cos32=-946;19:cos32=-851;
            20:cos32=-724;21:cos32=-569;22:cos32=-392;23:cos32=-200;
            24:cos32=0;25:cos32=200;26:cos32=392;27:cos32=569;
            28:cos32=724;29:cos32=851;30:cos32=946;default:cos32=1004;
        endcase end
    endfunction
    function [11:0] abs12;
        input signed [11:0] a;
        begin abs12=a<0?-a:a;end
    endfunction
    function [31:0] abs32;
        input signed [31:0] a;
        begin abs32=a<0?-a:a;end
    endfunction
    // Exact squares over the only range relevant to the 20-pixel alarm.
    // A ROM table avoids synthesising 32-bit multipliers for coordinate gaps.
    function [9:0] square5;
        input [4:0] a;
        begin case(a)
            0:square5=0;1:square5=1;2:square5=4;3:square5=9;
            4:square5=16;5:square5=25;6:square5=36;7:square5=49;
            8:square5=64;9:square5=81;10:square5=100;11:square5=121;
            12:square5=144;13:square5=169;14:square5=196;15:square5=225;
            16:square5=256;17:square5=289;18:square5=324;19:square5=361;
            20:square5=400;21:square5=441;22:square5=484;23:square5=529;
            24:square5=576;25:square5=625;26:square5=676;27:square5=729;
            28:square5=784;29:square5=841;30:square5=900;default:square5=961;
        endcase end
    endfunction
    // tan(degrees) in Q10, 0..45; iterative angle encoding avoids division.
    function [10:0] tan45;
        input [5:0] d;
        begin case(d)
            0:tan45=0;1:tan45=18;2:tan45=36;3:tan45=54;4:tan45=72;
            5:tan45=90;6:tan45=108;7:tan45=126;8:tan45=144;9:tan45=162;
            10:tan45=181;11:tan45=199;12:tan45=218;13:tan45=236;14:tan45=255;
            15:tan45=274;16:tan45=294;17:tan45=313;18:tan45=333;19:tan45=353;
            20:tan45=373;21:tan45=393;22:tan45=414;23:tan45=435;24:tan45=456;
            25:tan45=478;26:tan45=499;27:tan45=522;28:tan45=544;29:tan45=568;
            30:tan45=591;31:tan45=615;32:tan45=640;33:tan45=665;34:tan45=691;
            35:tan45=717;36:tan45=744;37:tan45=772;38:tan45=800;39:tan45=829;
            40:tan45=859;41:tan45=890;42:tan45=922;43:tan45=955;44:tan45=989;
            default:tan45=1024;
        endcase end
    endfunction

    reg [7:0] state;
    localparam IDLE=0,INIT=1,C_REQ=2,C_WAIT=3,C_GET=4,C_P_REQ=5,C_P_WAIT=6,C_P_GET=7,
        C_ROOT=8,C_WRITE=9,S_REQ=10,S_WAIT=11,S_GET=12,S_ROOT=13,S_ST_WAIT=14,S_ST_GET=15,
        PICK_REQ=16,PICK_WAIT=17,PICK_GET=18,SELECT_DONE=19,DIVIDE=20,DIV_DONE=21,
        H_INIT=22,H_REQ=23,H_WAIT=24,H_GET=25,H_DOT=26,
        BOX=27,PAIR_DIAM=28,TRI_VERTEX=29,CLASSIFY=30,EDGE_SCAN=31,TRI_EDGE=32,
        ANGLE_PREP=33,ANGLE_STEP=34,ANGLE_DONE=35,
        NEAR_A_REQ=36,NEAR_A_WAIT=37,NEAR_A_GET=38,NEAR_B_REQ=39,NEAR_B_WAIT=40,NEAR_B_GET=41,
        TRACK_PREP=42,TRACK_FIND=43,TRACK_APPLY=44,PUBLISH=45,INVALID=46,
        REFINE_INIT=47,REFINE_SCAN=48,CLASS_DONE=49,TRACK_COMMIT=50,
        EDGE_AREA=51,REFINE_PERP=52,BOX_MUL0=53,BOX_MUL1=54,
        AREA_MUL0=55,AREA_MUL1=56,FILL_START=57,
        TRACK_ID_START=58,TRACK_ID_SCAN=59,C_ROOT_WAIT=60,S_ROOT_WAIT=61,
        H_DOT_REQ=66,H_DOT_WAIT=67,V_REQ_A=68,V_WAIT_A=69,V_GET_A=70,V_WAIT_B=71,V_GET_B=72,
        DIAM_LOAD=73,DIAM_CACHE=74,APEX_LOAD=75,APEX_CACHE=76,
        TRI_TIP_A=77,TRI_TIP_B=78,TILT_ROTATE=79;
    reg busy,bank,invalid_work,target_overflow;
    reg [1:0] invalid_frames;
    reg [31:0] work_frame;
    reg [12:0] total,index,prev_begin,prev_end,line_begin,scan;
    reg [COORD_W-1:0] line_y,ax0,ax1,ay;
    reg [1:0] acolor;
    reg [7:0] current_label,root,label_count,init_index,pick_index;
    reg [COORD_W:0] run_length;
    reg [2*COORD_W+1:0] run_sx,run_sy;
    reg [7:0] selected_root[0:3];
    reg [19:0] area[0:3];
    reg [31:0] sumx[0:3],sumy[0:3];
    reg [COORD_W-1:0] x0[0:3],x1[0:3],y0[0:3],y1[0:3],cx[0:3],cy[0:3];
    reg [1:0] colour[0:3],shape[0:3];
    reg clipped[0:3];
    reg outside[0:3];
    reg signed [8:0] angle[0:3];
    reg [2:0] alarm_now[0:3];
    reg [2:0] selected_count;
    reg [1:0] obj;
    reg div_y;
    reg [63:0] div_n,div_d,div_q,div_r;
    reg [6:0] div_step;
    reg div_fill,rect_fill,tri_fill,circle_fill;
    wire [64:0] div_trial={div_r,div_n[63]};
    // One extended subtract supplies both unsigned comparison and remainder.
    wire [65:0] div_difference={1'b0,div_trial}-{2'b0,div_d};
    // One synchronous RAM holds each support value and the vertex attaining
    // it. Geometry operates on a few cached vertices, never asynchronous RAM
    // ports. Each clock has at most one read and one queued write.
    localparam integer HW=24+2*COORD_W;
    reg [HW-1:0] hull_memory[0:127];
    reg hull_wr_en;
    reg [6:0] hull_wr_addr,hull_rd_addr;
    reg [HW-1:0] hull_wr_data,hull_rd_q;
    wire signed [23:0] support_q=hull_rd_q[HW-1:2*COORD_W];
    wire [COORD_W-1:0] hull_qx=hull_rd_q[COORD_W+:COORD_W],hull_qy=hull_rd_q[0+:COORD_W];
    reg [COORD_W-1:0] vertex_ax,vertex_ay,vertex_bx,vertex_by;
    reg [COORD_W-1:0] diameter_ix,diameter_iy,diameter_jx,diameter_jy,apex_x,apex_y;
    reg [4:0] vertex_a_index,vertex_b_index;
    reg [7:0] geometry_resume;
    always @(posedge I_clk) begin
        if(hull_wr_en) hull_memory[hull_wr_addr]<=hull_wr_data;
        hull_rd_q<=hull_memory[hull_rd_addr];
    end
    reg [6:0] support_init;
    reg [4:0] direction;
    wire signed [11:0] dc=cos32(direction),ds=cos32(direction-5'd8);
    wire [COORD_W-1:0] support_x=dc<0?ax0:ax1;
    wire [6:0] support_index={obj,direction};
    reg [4:0] pi,pj,diam_i,diam_j,tri_k;
    reg [2*COORD_W:0] diam_distance,longest_edge;
    reg [2*COORD_W+1:0] triangle_twice;
    reg signed [COORD_W:0] edge_dx,edge_dy;
    reg signed [31:0] hull_twice;
    reg signed [2*COORD_W+1:0] proj_min,proj_max,perp_min,perp_max;
    wire [2*COORD_W+1:0] proj_extent=proj_max-proj_min,perp_extent=perp_max-perp_min;
    wire [23:0] precise_w=proj_extent+abs32(edge_dx)+abs32(edge_dy);
    wire [23:0] precise_h=perp_extent+abs32(edge_dx)+abs32(edge_dy);
    reg [63:0] wide_acc,area_product;
    reg [47:0] precise_box;
    // Width/height tests are consumed several states after the refine scan.
    // Register the completed extents before classification so the long
    // edge-delta arithmetic is not part of the CLASSIFY timing path.
    reg [23:0] precise_w_class,precise_h_class;
    wire [23:0] area24={4'd0,area[obj]};
    wire [23:0] edge24=longest_edge;
    wire signed [COORD_W:0] pdx=$signed({1'b0,vertex_ax})-$signed({1'b0,vertex_bx});
    wire signed [COORD_W:0] pdy=$signed({1'b0,vertex_ay})-$signed({1'b0,vertex_by});
    wire signed [COORD_W:0] tx1=$signed({1'b0,diameter_jx})-$signed({1'b0,diameter_ix});
    wire signed [COORD_W:0] ty1=$signed({1'b0,diameter_jy})-$signed({1'b0,diameter_iy});
    wire signed [COORD_W:0] tx2=$signed({1'b0,vertex_ax})-$signed({1'b0,diameter_ix});
    wire signed [COORD_W:0] ty2=$signed({1'b0,vertex_ay})-$signed({1'b0,diameter_iy});
    // Exactly two shared small multipliers. All geometry states are mutually
    // exclusive; wide products use two 12-bit limbs over two clocks.
    localparam integer MUL_W=COORD_W+2>13?COORD_W+2:13;
    reg signed [MUL_W-1:0] mul0_a,mul0_b,mul1_a,mul1_b;
    reg signed [MUL_W-1:0] operand0a,operand0b,operand1a,operand1b;
    reg signed [2*MUL_W-1:0] mul0,mul1;
    reg [1:0] math_phase;
    wire math_state=state==S_GET || state==H_DOT || state==PAIR_DIAM || state==EDGE_SCAN ||
      state==TRI_VERTEX || state==EDGE_AREA || state==REFINE_SCAN || state==REFINE_PERP ||
      state==BOX_MUL0 || state==BOX_MUL1 || state==AREA_MUL0 || state==AREA_MUL1 || state==ANGLE_STEP ||
      state==TRI_TIP_A || state==TRI_TIP_B || state==TILT_ROTATE;
    // These consumers occupy mutually exclusive existing states; no new cycles.
    wire geom_negative=state==TRI_VERTEX || state==EDGE_AREA || state==REFINE_PERP;
    wire signed [2*MUL_W:0] geom_rhs={mul1[2*MUL_W-1],mul1};
    wire signed [2*MUL_W:0] geom_result=
      $signed({mul0[2*MUL_W-1],mul0}) +
      $signed(geom_rhs ^ {(2*MUL_W+1){geom_negative}}) + geom_negative;
    wire signed [2*MUL_W:0] geom_add=geom_result;
    wire signed [2*MUL_W:0] geom_sub=geom_result;
    wire [63:0] wide0={{(64-2*MUL_W){1'b0}},mul0};
    wire [63:0] wide1={{(64-2*MUL_W){1'b0}},mul1};
    wire signed [23:0] dot_value=geom_add;
    wire [2*COORD_W:0] pdistance=geom_add;
    wire signed [31:0] hull_cross=geom_sub;
    wire signed [2*COORD_W+1:0] proj_value=geom_add,perp_value=geom_sub;
    wire [2*COORD_W+1:0] cross_abs=geom_sub<0?-geom_sub:geom_sub;
    wire [31:0] area_wide={12'd0,area[obj]},triangle_wide=triangle_twice;
    wire [31:0] hull_abs=abs32(hull_twice);
    wire [31:0] area200=(area_wide<<7)+(area_wide<<6)+(area_wide<<3);
    wire [31:0] hull80=(hull_abs<<6)+(hull_abs<<4);
    wire [31:0] tri90=(triangle_wide<<6)+(triangle_wide<<4)+(triangle_wide<<3)+(triangle_wide<<1);
    wire [31:0] tri118=(triangle_wide<<6)+(triangle_wide<<5)+(triangle_wide<<4)+(triangle_wide<<2)+(triangle_wide<<1);
    wire [31:0] tri135=(triangle_wide<<7)+(triangle_wide<<2)+(triangle_wide<<1)+triangle_wide;
    wire [31:0] width_wide={8'd0,precise_w_class},height_wide={8'd0,precise_h_class};
    wire [31:0] width100=(width_wide<<6)+(width_wide<<5)+(width_wide<<2);
    wire [31:0] height85=(height_wide<<6)+(height_wide<<4)+(height_wide<<2)+height_wide;
    wire [31:0] height118=(height_wide<<6)+(height_wide<<5)+(height_wide<<4)+(height_wide<<2)+(height_wide<<1);
    reg [1:0] triangle_edge;
    wire [COORD_W-1:0] tri_ax=triangle_edge==0?diameter_ix:triangle_edge==1?diameter_jx:apex_x;
    wire [COORD_W-1:0] tri_ay=triangle_edge==0?diameter_iy:triangle_edge==1?diameter_jy:apex_y;
    wire [COORD_W-1:0] tri_bx=triangle_edge==0?diameter_jx:triangle_edge==1?apex_x:diameter_ix;
    wire [COORD_W-1:0] tri_by=triangle_edge==0?diameter_jy:triangle_edge==1?apex_y:diameter_iy;
    wire [COORD_W-1:0] tri_apex_y=triangle_edge==0?apex_y:triangle_edge==1?diameter_iy:diameter_jy;
    reg [COORD_W:0] bottom_mid;
    reg triangle_upright;
    reg triangle_direction_reliable;
    reg [2*COORD_W:0] tip_distance_a;
    reg [COORD_W:0] angle_small,angle_large;
    reg angle_negative,angle_vertical;
    reg [5:0] angle_degree;
    wire signed [8:0] axis_angle=angle_vertical ?
      (angle_negative?-(9'sd90-$signed({3'b0,angle_degree})):(9'sd90-$signed({3'b0,angle_degree}))) :
      (angle_negative?-$signed({3'b0,angle_degree}):$signed({3'b0,angle_degree}));
    wire signed [8:0] directed_angle=shape[obj]==3 && !triangle_upright ?
      (axis_angle>0?axis_angle-9'sd180:axis_angle+9'sd180):axis_angle;
    reg [12:0] near_a,near_b;
    reg [1:0] near_obj;
    reg [3:0] pair_possible[0:3];
    reg [3:0] used_slots,matched_slots;
    reg [3:0] existing_match;
    reg [2:0] match_obj;
    reg [1:0] test_slot,best_slot;
    reg best_found;
    reg [COORD_W:0] best_cost;
    reg [7:0] next_id;
    reg [7:0] id_candidate;
    reg [1:0] id_scan_slot;
    reg tr_live[0:3],tr_counted[0:3],tr_armed[0:3];
    reg [1:0] tr_colour[0:3],tr_shape0[0:3],tr_shape1[0:3],tr_shape2[0:3];
    reg [7:0] tr_id[0:3];
    reg [1:0] tr_hits[0:3],tr_misses[0:3];
    reg [1:0] tr_shape_samples[0:3];
    reg [1:0] tr_unknown[0:3];
    reg [19:0] tr_area[0:3];
    reg [COORD_W-1:0] tr_cx[0:3],tr_cy[0:3];
    reg [2:0] tr_alarm[0:3];
    reg [2:0] tr_on[0:11];
    reg [1:0] tr_off[0:11];
    reg [1:0] object_slot[0:3];
    integer i,j,k,found_obj,insert_at,chosen;
    // Coordinate differences fit signed COORD_W+1 bits, including negatives.
    reg signed [COORD_W:0] gapx,gapy;
    integer gap2;
    wire signed [COORD_W:0] track_delta_x=
      $signed({1'b0,cx[match_obj]})-$signed({1'b0,tr_cx[test_slot]});
    wire signed [COORD_W:0] track_delta_y=
      $signed({1'b0,cy[match_obj]})-$signed({1'b0,tr_cy[test_slot]});
    wire [COORD_W-1:0] track_abs_x=track_delta_x[COORD_W] ? -track_delta_x:track_delta_x;
    wire [COORD_W-1:0] track_abs_y=track_delta_y[COORD_W] ? -track_delta_y:track_delta_y;
    wire [COORD_W:0] track_cost={1'b0,track_abs_x}+{1'b0,track_abs_y};
    reg [31:0] cost_tmp;
    reg [1:0] voted_shape;
    reg [31:0] count_work,analysis_cycles;
    // Exactly one colour can increment in each TRACK_COMMIT clock.
    wire [31:0] selected_colour_count=colour[match_obj]==1 ? red_work :
      colour[match_obj]==2 ? green_work : blue_work;
    wire [31:0] incremented_colour_count=bcd_inc32(selected_colour_count);

    task load_vertices;
        input [4:0] a,b;
        input [7:0] resume_state;
        begin
            vertex_a_index<=a;vertex_b_index<=b;geometry_resume<=resume_state;state<=V_REQ_A;
        end
    endtask

    always @(*) begin
        mul0_a=0;mul0_b=0;mul1_a=0;mul1_b=0;
        case(state)
            S_GET:begin
                mul0_a={1'b0,q_x0}+{1'b0,q_x1};mul0_b={1'b0,q_x1}-{1'b0,q_x0}+1'b1;
                mul1_a={1'b0,q_y};mul1_b=mul0_b;
            end
            H_DOT:begin mul0_a={1'b0,support_x};mul0_b=dc;mul1_a={1'b0,ay};mul1_b=ds;end
            PAIR_DIAM,EDGE_SCAN:begin mul0_a=pdx;mul0_b=pdx;mul1_a=pdy;mul1_b=pdy;end
            TRI_VERTEX:begin mul0_a=tx1;mul0_b=ty2;mul1_a=ty1;mul1_b=tx2;end
            EDGE_AREA:begin
                mul0_a={1'b0,vertex_ax};mul0_b={1'b0,vertex_by};
                mul1_a={1'b0,vertex_bx};mul1_b={1'b0,vertex_ay};
            end
            REFINE_SCAN:begin
                mul0_a={1'b0,vertex_ax};mul0_b=edge_dx;
                mul1_a={1'b0,vertex_ay};mul1_b=edge_dy;
            end
            REFINE_PERP:begin
                mul0_a={1'b0,vertex_ay};mul0_b=edge_dx;
                mul1_a={1'b0,vertex_ax};mul1_b=edge_dy;
            end
            BOX_MUL0:begin mul0_a={1'b0,precise_w[11:0]};mul0_b={1'b0,precise_h[11:0]};mul1_a={1'b0,precise_w[23:12]};mul1_b=mul0_b;end
            BOX_MUL1:begin mul0_a={1'b0,precise_w[11:0]};mul0_b={1'b0,precise_h[23:12]};mul1_a={1'b0,precise_w[23:12]};mul1_b=mul0_b;end
            AREA_MUL0:begin mul0_a={1'b0,area24[11:0]};mul0_b={1'b0,edge24[11:0]};mul1_a={1'b0,area24[23:12]};mul1_b=mul0_b;end
            AREA_MUL1:begin mul0_a={1'b0,area24[11:0]};mul0_b={1'b0,edge24[23:12]};mul1_a={1'b0,area24[23:12]};mul1_b=mul0_b;end
            ANGLE_STEP:begin mul0_a={1'b0,angle_large};mul0_b={1'b0,tan45(angle_degree)}+{1'b0,tan45(angle_degree+1'b1)};end
            TRI_TIP_A,TRI_TIP_B:begin
                mul0_a=$signed({1'b0,(state==TRI_TIP_A?diameter_ix:diameter_jx)})-$signed({1'b0,apex_x});mul0_b=mul0_a;
                mul1_a=$signed({1'b0,(state==TRI_TIP_A?diameter_iy:diameter_jy)})-$signed({1'b0,apex_y});mul1_b=mul1_a;
            end
            TILT_ROTATE:begin mul0_a=edge_dx;mul0_b=work_slope;mul1_a=edge_dy;mul1_b=work_slope;end
            default:begin end
        endcase
    end

    always @(posedge I_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin
            O_latency_cycles<=0;analysis_cycles<=0;math_phase<=0;operand0a<=0;operand0b<=0;operand1a<=0;operand1b<=0;mul0<=0;mul1<=0;
            state<=IDLE;busy<=0;bank<=0;invalid_work<=0;target_overflow<=0;
            read_addr<=0;label_addr<=0;stat_addr<=0;work_frame<=0;
            labels_wr_en<=0;labels_wr_addr<=0;labels_wr_data<=0;
            stats_wr_en<=0;stats_wr_addr<=0;stats_wr_data<=0;
            parent_wr_en<=0;parent_wr_addr<=0;parent_wr_data<=0;parent_addr<=0;
            total<=0;index<=0;prev_begin<=0;prev_end<=0;line_begin<=0;line_y<=0;scan<=0;
            ax0<=0;ax1<=0;ay<=0;acolor<=0;current_label<=0;root<=0;label_count<=0;
            init_index<=0;pick_index<=0;selected_count<=0;obj<=0;
            run_length<=0;run_sx<=0;run_sy<=0;div_y<=0;div_n<=0;div_d<=0;div_q<=0;div_r<=0;div_step<=0;
            div_fill<=0;rect_fill<=0;tri_fill<=0;circle_fill<=0;
            wide_acc<=0;area_product<=0;precise_box<=0;precise_w_class<=0;precise_h_class<=0;
            support_init<=0;direction<=0;pi<=0;pj<=0;diam_i<=0;diam_j<=0;tri_k<=0;
            hull_wr_en<=0;hull_wr_addr<=0;hull_wr_data<=0;hull_rd_addr<=0;
            vertex_ax<=0;vertex_ay<=0;vertex_bx<=0;vertex_by<=0;
            diameter_ix<=0;diameter_iy<=0;diameter_jx<=0;diameter_jy<=0;apex_x<=0;apex_y<=0;
            vertex_a_index<=0;vertex_b_index<=0;geometry_resume<=IDLE;
            diam_distance<=0;triangle_twice<=0;longest_edge<=0;edge_dx<=0;edge_dy<=0;
            hull_twice<=0;proj_min<=0;proj_max<=0;perp_min<=0;perp_max<=0;
            triangle_edge<=0;bottom_mid<=0;triangle_upright<=0;triangle_direction_reliable<=0;
            angle_small<=0;angle_large<=0;angle_negative<=0;angle_vertical<=0;angle_degree<=0;
            near_a<=0;near_b<=0;near_obj<=0;used_slots<=0;matched_slots<=0;existing_match<=0;
            match_obj<=0;test_slot<=0;best_slot<=0;best_found<=0;best_cost<=0;next_id<=1;count_work<=0;
            id_candidate<=1;id_scan_slot<=0;
            O_valid<=0;O_x_min<=0;O_y_min<=0;O_x_max<=0;O_y_max<=0;O_cx<=0;O_cy<=0;
            O_color<=0;O_shape<=0;O_id<=0;O_angle<=0;O_alarm<=0;O_alarm_any<=0;O_buzzer_alarm<=0;
            active_roi_clip<=0;work_count_enable<=0;work_slope<=0;tip_distance_a<=0;red_work<=0;green_work<=0;blue_work<=0;
            O_count<=0;O_red_count<=0;O_green_count<=0;O_blue_count<=0;
            O_color_present<=0;O_analysis_valid<=0;O_overflow<=0;O_result_frame<=0;
            O_clipped<=0;O_deadline_miss<=0;O_target_overflow<=0;invalid_frames<=0;
            for(i=0;i<4;i=i+1) begin
                selected_root[i]<=0;area[i]<=0;sumx[i]<=0;sumy[i]<=0;
                x0[i]<=0;x1[i]<=0;y0[i]<=0;y1[i]<=0;cx[i]<=0;cy[i]<=0;
                colour[i]<=0;shape[i]<=0;clipped[i]<=0;outside[i]<=0;tr_unknown[i]<=0;angle[i]<=0;alarm_now[i]<=0;pair_possible[i]<=0;
                tr_live[i]<=0;tr_counted[i]<=0;tr_armed[i]<=0;tr_colour[i]<=0;tr_shape0[i]<=0;tr_shape1[i]<=0;tr_shape2[i]<=0;
                tr_id[i]<=0;tr_hits[i]<=0;tr_misses[i]<=0;tr_shape_samples[i]<=0;tr_area[i]<=0;tr_cx[i]<=0;tr_cy[i]<=0;tr_alarm[i]<=0;object_slot[i]<=0;
            end
            for(i=0;i<12;i=i+1) begin tr_on[i]<=0;tr_off[i]<=0;end
        end else begin
            labels_wr_en<=0;stats_wr_en<=0;parent_wr_en<=0;hull_wr_en<=0;
            if(busy && analysis_cycles!=32'hffffffff) analysis_cycles<=analysis_cycles+1'b1;
            math_phase<=0;
            // Capture completion is also the hard bank-reuse deadline.
            if(cap_done) begin
                analysis_cycles<=1;
                if(busy) begin
                    O_analysis_valid<=0;O_valid<=0;O_alarm<=0;O_alarm_any<=0;O_buzzer_alarm<=0;
                    for(i=0;i<12;i=i+1) tr_on[i]<=0;
                    O_overflow<=0;O_target_overflow<=0;O_clipped<=0;
                    O_deadline_miss<=1;O_result_frame<=work_frame;
                    if(state==TRACK_COMMIT||state==TRACK_ID_START||state==TRACK_ID_SCAN||state==PUBLISH) begin
                        // Never carry a partially committed track transition
                        // across an invalid frame. The public count is unchanged.
                        for(i=0;i<4;i=i+1) begin tr_live[i]<=0;tr_hits[i]<=0;tr_alarm[i]<=0;tr_shape_samples[i]<=0;end
                    end
                end
                work_count_enable<=ready_count_enable;
                work_slope<=ready_slope;
                red_work<=O_red_count;green_work<=O_green_count;blue_work<=O_blue_count;
                if(!ready_count_enable) for(i=0;i<4;i=i+1) tr_armed[i]<=0;
                bank<=ready_bank;total<=ready_count;work_frame<=ready_frame;
                invalid_work<=ready_bad;target_overflow<=0;init_index<=0;
                busy<=1;state<=INIT;index<=0;label_count<=0;
                prev_begin<=0;prev_end<=0;line_begin<=0;line_y<=0;
                selected_count<=0;
                for(i=0;i<4;i=i+1) begin
                    area[i]<=0;selected_root[i]<=0;alarm_now[i]<=0;shape[i]<=0;angle[i]<=0;clipped[i]<=0;outside[i]<=0;
                end
            end else if(math_state && math_phase!=2) begin
                // Separate operand mux, DSP multiplication, and geometry compare.
                if(math_phase==0) begin operand0a<=mul0_a;operand0b<=mul0_b;operand1a<=mul1_a;operand1b<=mul1_b;end
                else begin mul0<=operand0a*operand0b;mul1<=operand1a*operand1b;end
                math_phase<=math_phase+1'b1;
            end else case(state)
                IDLE: ;
                INIT: begin
                    parent_wr_en<=1;parent_wr_addr<=init_index;parent_wr_data<=init_index;
                    stats_wr_en<=1;stats_wr_addr<=init_index;stats_wr_data<=0;
                    if(init_index==255) begin
                        if(invalid_work) state<=INVALID;
                        else if(total==0) state<=TRACK_PREP;
                        else state<=C_REQ;
                    end else init_index<=init_index+1'b1;
                end
                C_REQ: begin read_addr<={bank,index[11:0]};state<=C_WAIT;end
                C_WAIT:state<=C_GET;
                C_GET: begin
                    ax0<=q_x0;ax1<=q_x1;ay<=q_y;acolor<=q_color;current_label<=0;
                    if(index==0 || q_y!=line_y) begin
                        if(index!=0 && q_y==line_y+1'b1) begin
                            prev_begin<=line_begin;prev_end<=index;scan<=line_begin;
                        end else begin prev_begin<=index;prev_end<=index;scan<=index;end
                        line_begin<=index;line_y<=q_y;
                    end else scan<=prev_begin;
                    state<=C_P_REQ;
                end
                C_P_REQ: begin
                    if(scan>=prev_end) state<=C_WRITE;
                    else begin read_addr<={bank,scan[11:0]};label_addr<=scan[11:0];state<=C_P_WAIT;end
                end
                C_P_WAIT:state<=C_P_GET;
                C_P_GET: begin
                    if({1'b0,q_x0}>{1'b0,ax1}+1'b1) state<=C_WRITE;
                    else if(q_color==acolor && {1'b0,q_x1}+1'b1>={1'b0,ax0}) begin
                        root<=label_q;parent_addr<=label_q;state<=C_ROOT_WAIT;
                    end else begin scan<=scan+1'b1;state<=C_P_REQ;end
                end
                C_ROOT_WAIT:state<=C_ROOT;
                C_ROOT: begin
                    if(parent_q!=root) begin root<=parent_q;parent_addr<=parent_q;state<=C_ROOT_WAIT;end
                    else begin
                        if(current_label==0) current_label<=root;
                        else if(root<current_label) begin parent_wr_en<=1;parent_wr_addr<=current_label;parent_wr_data<=root;current_label<=root;end
                        else if(root>current_label) begin parent_wr_en<=1;parent_wr_addr<=root;parent_wr_data<=current_label;end
                        scan<=scan+1'b1;state<=C_P_REQ;
                    end
                end
                C_WRITE: begin
                    if(current_label==0) begin
                        if(label_count>=MAX_LABELS) begin invalid_work<=1;state<=INVALID;end
                        else begin labels_wr_en<=1;labels_wr_addr<=index[11:0];labels_wr_data<=label_count+1'b1;label_count<=label_count+1'b1;
                            if(index+1>=total) begin index<=0;state<=S_REQ;end
                            else begin index<=index+1'b1;state<=C_REQ;end
                        end
                    end else begin
                        labels_wr_en<=1;labels_wr_addr<=index[11:0];labels_wr_data<=current_label;
                        if(index+1>=total) begin index<=0;state<=S_REQ;end
                        else begin index<=index+1'b1;state<=C_REQ;end
                    end
                end
                S_REQ:begin read_addr<={bank,index[11:0]};label_addr<=index[11:0];state<=S_WAIT;end
                S_WAIT:state<=S_GET;
                S_GET:begin
                    ax0<=q_x0;ax1<=q_x1;ay<=q_y;acolor<=q_color;active_roi_clip<=q_roi_clip;root<=label_q;
                    run_length<=q_x1-q_x0+1;
                    run_sx<=mul0>>1;
                    run_sy<=mul1;parent_addr<=label_q;state<=S_ROOT_WAIT;
                end
                S_ROOT_WAIT:state<=S_ROOT;
                S_ROOT:begin
                    if(parent_q!=root) begin root<=parent_q;parent_addr<=parent_q;state<=S_ROOT_WAIT;end
                    else begin labels_wr_en<=1;labels_wr_addr<=index[11:0];labels_wr_data<=root;stat_addr<=root;state<=S_ST_WAIT;end
                end
                S_ST_WAIT:state<=S_ST_GET;
                S_ST_GET:begin
                    stats_wr_en<=1;stats_wr_addr<=root;
                    stats_wr_data<={active_roi_clip||st_clip||(ax0==0)||(ax1==IMG_W-1)||(ay==0)||(ay==IMG_H-1),acolor,
                        ((st_area==0||ay>st_y1)?ay:st_y1),((st_area==0||ax1>st_x1)?ax1:st_x1),
                        ((st_area==0||ay<st_y0)?ay:st_y0),((st_area==0||ax0<st_x0)?ax0:st_x0),
                        (st_sy+run_sy),(st_sx+run_sx),(st_area+run_length)};
                    if(index+1>=total) begin pick_index<=1;state<=PICK_REQ;end
                    else begin index<=index+1'b1;state<=S_REQ;end
                end
                PICK_REQ:begin stat_addr<=pick_index;state<=PICK_WAIT;end
                PICK_WAIT:state<=PICK_GET;
                PICK_GET:begin
                    if(st_area>=MIN_AREA && st_x1-st_x0+1>=MIN_WIDTH && st_y1-st_y0+1>=MIN_HEIGHT &&
                       !(ROI_CLIP_ENABLE && st_clip && st_x1-st_x0+1>IMG_W/2 && st_x1-st_x0+1>(st_y1-st_y0+1)*8)) begin
                        if(selected_count==4) target_overflow<=1;
                        else selected_count<=selected_count+1'b1;
                        insert_at=4;
                        for(i=3;i>=0;i=i-1) if(st_area>area[i]) insert_at=i;
                        for(i=3;i>=0;i=i-1) begin
                            if(i>insert_at) begin
                                area[i]<=area[i-1];sumx[i]<=sumx[i-1];sumy[i]<=sumy[i-1];
                                x0[i]<=x0[i-1];x1[i]<=x1[i-1];y0[i]<=y0[i-1];y1[i]<=y1[i-1];
                                colour[i]<=colour[i-1];clipped[i]<=clipped[i-1];outside[i]<=outside[i-1];selected_root[i]<=selected_root[i-1];
                            end else if(i==insert_at) begin
                                area[i]<=st_area;sumx[i]<=st_sx;sumy[i]<=st_sy;
                                x0[i]<=st_x0;x1[i]<=st_x1;y0[i]<=st_y0;y1[i]<=st_y1;
                                colour[i]<=st_color;
                                clipped[i]<=INSPECTION_ENABLE && BELT_BOUNDARY_ENABLE ? (st_x0==0||st_y0==0||st_x1==IMG_W-1||st_y1==IMG_H-1):st_clip;
                                outside[i]<=INSPECTION_ENABLE && BELT_BOUNDARY_ENABLE && st_clip;selected_root[i]<=pick_index;
                            end
                        end
                    end
                    if(pick_index>=label_count) state<=SELECT_DONE;
                    else begin pick_index<=pick_index+1'b1;state<=PICK_REQ;end
                end
                SELECT_DONE:begin
                    // Selection has examined every component and kept the four
                    // largest. Capacity warning must not erase those objects.
                    // Counts remain frozen because an omitted object may cross.
                    if(target_overflow)begin
                        work_count_enable<=0;
                        for(i=0;i<4;i=i+1)tr_armed[i]<=0;
                    end
                    if(selected_count==0) state<=TRACK_PREP;
                    else begin obj<=0;div_y<=0;div_fill<=0;div_n<=sumx[0];div_d<=area[0];div_r<=0;div_q<=0;div_step<=0;state<=DIVIDE;end
                end
                DIVIDE:begin
                    div_n<=div_n<<1;
                    if(!div_difference[65]) begin div_r<=div_difference[63:0];div_q<={div_q[62:0],1'b1};end
                    else begin div_r<=div_trial[63:0];div_q<={div_q[62:0],1'b0};end
                    if(div_step==63) state<=DIV_DONE;else div_step<=div_step+1'b1;
                end
                DIV_DONE:begin
                    if(div_fill) begin
                        // Exact ratio limits: an inclusive upper integer bound
                        // also requires a zero remainder at that bound.
                        rect_fill<=div_q>=87 && (div_q<110 || (div_q==110 && div_r==0));
                        tri_fill<=div_q>=35 && (div_q<72 || (div_q==72 && div_r==0));
                        circle_fill<=div_q>=68 && div_q<87;
                        div_fill<=0;state<=CLASSIFY;
                    end else if(!div_y) begin
                        cx[obj]<=div_q[COORD_W-1:0];div_n<=sumy[obj];div_y<=1;
                        div_r<=0;div_q<=0;div_step<=0;state<=DIVIDE;
                    end else begin
                        cy[obj]<=div_q[COORD_W-1:0];
                        if(obj+1>=selected_count) begin support_init<=0;state<=H_INIT;end
                        else begin obj<=obj+1'b1;div_n<=sumx[obj+1'b1];div_d<=area[obj+1'b1];
                            div_y<=0;div_r<=0;div_q<=0;div_step<=0;state<=DIVIDE;end
                    end
                end
                H_INIT:begin
                    hull_wr_en<=1;hull_wr_addr<=support_init;
                    hull_wr_data<={-24'sd8388607,{(2*COORD_W){1'b0}}};
                    if(support_init==127) begin index<=0;state<=H_REQ;end
                    else support_init<=support_init+1'b1;
                end
                H_REQ:begin read_addr<={bank,index[11:0]};label_addr<=index[11:0];state<=H_WAIT;end
                H_WAIT:state<=H_GET;
                H_GET:begin
                    found_obj=-1;
                    for(i=0;i<4;i=i+1) if(i<selected_count && label_q==selected_root[i]) found_obj=i;
                    if(found_obj>=0) begin
                        obj<=found_obj;ax0<=q_x0;ax1<=q_x1;ay<=q_y;direction<=0;state<=H_DOT_REQ;
                    end else if(index+1>=total) begin obj<=0;state<=BOX;end
                    else begin index<=index+1'b1;state<=H_REQ;end
                end
                H_DOT_REQ:begin hull_rd_addr<=support_index;state<=H_DOT_WAIT;end
                H_DOT_WAIT:state<=H_DOT;
                H_DOT:begin
                    if(dot_value>support_q) begin
                        hull_wr_en<=1;hull_wr_addr<=support_index;hull_wr_data<={dot_value,support_x,ay};
                    end
                    if(direction==31) begin
                        if(index+1>=total) begin obj<=0;state<=BOX;end
                        else begin index<=index+1'b1;state<=H_REQ;end
                    end else begin direction<=direction+1'b1;state<=H_DOT_REQ;end
                end
                // Read the selected vertex pair before entering the arithmetic
                // state. The RAM's only output register is never reset.
                V_REQ_A:begin hull_rd_addr<={obj,vertex_a_index};state<=V_WAIT_A;end
                V_WAIT_A:state<=V_GET_A;
                V_GET_A:begin
                    vertex_ax<=hull_qx;vertex_ay<=hull_qy;
                    if(vertex_a_index==vertex_b_index) begin
                        vertex_bx<=hull_qx;vertex_by<=hull_qy;state<=geometry_resume;
                    end else begin hull_rd_addr<={obj,vertex_b_index};state<=V_WAIT_B;end
                end
                V_WAIT_B:state<=V_GET_B;
                V_GET_B:begin vertex_bx<=hull_qx;vertex_by<=hull_qy;state<=geometry_resume;end
                BOX:begin
                    pi<=0;pj<=1;diam_distance<=0;diam_i<=0;diam_j<=1;load_vertices(0,1,PAIR_DIAM);
                end
                PAIR_DIAM:begin
                    if(pdistance>diam_distance) begin diam_distance<=pdistance;diam_i<=pi;diam_j<=pj;end
                    if(pj==31) begin
                        if(pi==30) state<=DIAM_LOAD;
                        else begin pi<=pi+1'b1;pj<=pi+2'd2;load_vertices(pi+1'b1,pi+2'd2,PAIR_DIAM);end
                    end else begin pj<=pj+1'b1;load_vertices(pi,pj+1'b1,PAIR_DIAM);end
                end
                DIAM_LOAD:load_vertices(diam_i,diam_j,DIAM_CACHE);
                DIAM_CACHE:begin
                    diameter_ix<=vertex_ax;diameter_iy<=vertex_ay;diameter_jx<=vertex_bx;diameter_jy<=vertex_by;
                    pi<=0;triangle_twice<=0;tri_k<=0;load_vertices(0,0,TRI_VERTEX);
                end
                TRI_VERTEX:begin
                    if(cross_abs>triangle_twice) begin triangle_twice<=cross_abs;tri_k<=pi;end
                    if(pi==31) state<=APEX_LOAD;
                    else begin pi<=pi+1'b1;load_vertices(pi+1'b1,pi+1'b1,TRI_VERTEX);end
                end
                APEX_LOAD:load_vertices(tri_k,tri_k,APEX_CACHE);
                APEX_CACHE:begin
                    apex_x<=vertex_ax;apex_y<=vertex_ay;
                    pi<=0;pj<=1;longest_edge<=0;edge_dx<=0;edge_dy<=0;hull_twice<=0;load_vertices(0,1,EDGE_SCAN);
                end
                CLASSIFY:begin
                    // Filled convex card shapes. Concave/ambiguous silhouettes stay UNKNOWN.
                    if(clipped[obj] || longest_edge==0 || area200<hull80) shape[obj]<=0;
                    else if(rect_fill)
                        shape[obj]<=1;
                    else if(tri_fill && area200>=tri90 && area200<=tri118)
                        shape[obj]<=3;
                    else if(circle_fill && area200>tri135 && width100>=height85 && width100<=height118)
                        shape[obj]<=2;
                    else shape[obj]<=0;
                    state<=CLASS_DONE;
                end
                EDGE_SCAN:begin
                    if(pdistance>longest_edge) begin longest_edge<=pdistance;edge_dx<=pdx;edge_dy<=pdy;end
                    state<=EDGE_AREA;
                end
                EDGE_AREA:begin
                    hull_twice<=hull_twice+hull_cross;
                    if(pi==31) begin
                        state<=REFINE_INIT;
                    end else begin pi<=pi+1'b1;pj<=pj+1'b1;load_vertices(pi+1'b1,pj+1'b1,EDGE_SCAN);end
                end
                REFINE_INIT:begin
                    pi<=0;proj_min<={1'b0,{(2*COORD_W+1){1'b1}}};proj_max<={1'b1,{(2*COORD_W+1){1'b0}}};
                    perp_min<={1'b0,{(2*COORD_W+1){1'b1}}};perp_max<={1'b1,{(2*COORD_W+1){1'b0}}};load_vertices(0,0,REFINE_SCAN);
                end
                REFINE_SCAN:begin
                    if(proj_value<proj_min) proj_min<=proj_value;
                    if(proj_value>proj_max) proj_max<=proj_value;
                    state<=REFINE_PERP;
                end
                REFINE_PERP:begin
                    if(perp_value<perp_min) perp_min<=perp_value;
                    if(perp_value>perp_max) perp_max<=perp_value;
                    if(pi==31) state<=BOX_MUL0;else begin pi<=pi+1'b1;load_vertices(pi+1'b1,pi+1'b1,REFINE_SCAN);end
                end
                BOX_MUL0:begin
                    precise_w_class<=precise_w;precise_h_class<=precise_h;
                    wide_acc<=wide0+(wide1<<12);state<=BOX_MUL1;
                end
                BOX_MUL1:begin precise_box<=wide_acc+(wide0<<12)+(wide1<<24);state<=AREA_MUL0;end
                AREA_MUL0:begin wide_acc<=wide0+(wide1<<12);state<=AREA_MUL1;end
                AREA_MUL1:begin area_product<=wide_acc+(wide0<<12)+(wide1<<24);state<=FILL_START;end
                FILL_START:begin
                    if(precise_box==0) begin rect_fill<=0;tri_fill<=0;circle_fill<=0;state<=CLASSIFY;end
                    else begin
                        div_n<=(area_product<<6)+(area_product<<5)+(area_product<<2);
                        div_d<={16'd0,precise_box};div_q<=0;div_r<=0;div_step<=0;div_fill<=1;state<=DIVIDE;
                    end
                end
                CLASS_DONE:begin
                    if(INSPECTION_ENABLE)begin
                        alarm_now[obj][2]<=outside[obj];
                        state<=shape[obj]==3?TRI_TIP_A:TILT_ROTATE;
                    end else if(shape[obj]==3) begin triangle_edge<=0;bottom_mid<=0;triangle_upright<=0;state<=TRI_EDGE;end
                    else state<=ANGLE_PREP;
                end
                TRI_TIP_A:begin tip_distance_a<=pdistance;state<=TRI_TIP_B;end
                TRI_TIP_B:begin
                    // Near-isosceles acute corners cannot supply a stable heading.
                    triangle_direction_reliable<=tip_distance_a>pdistance ?
                      (tip_distance_a-pdistance)>(({1'b0,tip_distance_a}+{1'b0,pdistance})>>4):
                      (pdistance-tip_distance_a)>(({1'b0,tip_distance_a}+{1'b0,pdistance})>>4);
                    // Smallest angle is opposite the shorter other edge.
                    // If both acute angles tie, the rightmost tip is valid.
                    if(tip_distance_a>pdistance || (tip_distance_a==pdistance&&diameter_ix>=diameter_jx))begin
                        edge_dx<=$signed({1'b0,diameter_ix})-$signed({1'b0,diameter_jx});
                        edge_dy<=$signed({1'b0,diameter_iy})-$signed({1'b0,diameter_jy});
                    end else begin
                        edge_dx<=$signed({1'b0,diameter_jx})-$signed({1'b0,diameter_ix});
                        edge_dy<=$signed({1'b0,diameter_jy})-$signed({1'b0,diameter_iy});
                    end
                    state<=TILT_ROTATE;
                end
                TILT_ROTATE:begin
                    // Rotate into the belt basis without division/new DSPs.
                    edge_dx<=$signed(edge_dx)+($signed(mul1)>>>12);
                    edge_dy<=$signed(edge_dy)-($signed(mul0)>>>12);
                    state<=ANGLE_PREP;
                end
                TRI_EDGE:begin
                    if({1'b0,tri_ay}+{1'b0,tri_by}>bottom_mid) begin
                        bottom_mid<={1'b0,tri_ay}+{1'b0,tri_by};
                        edge_dx<=$signed({1'b0,tri_bx})-$signed({1'b0,tri_ax});
                        edge_dy<=$signed({1'b0,tri_by})-$signed({1'b0,tri_ay});
                        triangle_upright<=({1'b0,tri_apex_y}<<1)<({1'b0,tri_ay}+{1'b0,tri_by});
                    end
                    if(triangle_edge==2) state<=ANGLE_PREP;else triangle_edge<=triangle_edge+1'b1;
                end
                ANGLE_PREP:begin
                    if(INSPECTION_ENABLE)triangle_upright<=!edge_dx[COORD_W];
                    angle_negative<=edge_dx[COORD_W]^edge_dy[COORD_W];
                    angle_vertical<=abs32(edge_dy)>abs32(edge_dx);
                    angle_small<=abs32(edge_dy)>abs32(edge_dx)?abs32(edge_dx):abs32(edge_dy);
                    angle_large<=abs32(edge_dy)>abs32(edge_dx)?abs32(edge_dy):abs32(edge_dx);
                    angle_degree<=0;state<=ANGLE_STEP;
                end
                ANGLE_STEP:begin
                    // Nearest whole-degree measurement, not an upward-biased
                    // ceiling. Midpoint tangent interpolation has <0.01 degree
                    // error here; pixel rasterisation is a separate uncertainty.
                    if(angle_degree==45 || ({20'd0,angle_small}<<11)<=mul0) state<=ANGLE_DONE;
                    else angle_degree<=angle_degree+1'b1;
                end
                ANGLE_DONE:begin
                    if(INSPECTION_ENABLE)begin
                        // Tilt is the undirected long-edge angle, not heading.
                        alarm_now[obj][1]<=(shape[obj]==1||shape[obj]==3) && (axis_angle>TILT_DEGREES || axis_angle< -TILT_DEGREES);
                        angle[obj]<=(shape[obj]==1||shape[obj]==3)?axis_angle:9'sd0;
                        if(!BELT_BOUNDARY_ENABLE)alarm_now[obj][2]<=shape[obj]==3 && triangle_direction_reliable && !triangle_upright;
                    end else begin
                    if(shape[obj]==1) alarm_now[obj][1]<=angle_degree>15;
                    else if(shape[obj]==3) alarm_now[obj][1]<=!triangle_upright||angle_vertical||angle_degree>15;
                    else alarm_now[obj][1]<=0;
                    if(shape[obj]==2||shape[obj]==0) angle[obj]<=0;
                    else if(shape[obj]==1) angle[obj]<=(angle_negative^angle_vertical)?-$signed({3'b0,angle_degree}):$signed({3'b0,angle_degree});
                    else if(angle_vertical) angle[obj]<=angle_negative?-(9'sd90-$signed({3'b0,angle_degree})):(9'sd90-$signed({3'b0,angle_degree}));
                    else angle[obj]<=angle_negative?-$signed({3'b0,angle_degree}):$signed({3'b0,angle_degree});
                    end
                    if(obj+1>=selected_count) begin
                        for(i=0;i<4;i=i+1) for(j=0;j<4;j=j+1) begin
                            gapx=x0[i]>x1[j]?x0[i]-x1[j]:(x0[j]>x1[i]?x0[j]-x1[i]:0);
                            gapy=y0[i]>y1[j]?y0[i]-y1[j]:(y0[j]>y1[i]?y0[j]-y1[i]:0);
                            // Conservative axis checks only. Actual Euclidean
                            // contour distance is checked serially in NEAR_B_GET.
                            pair_possible[i][j]<=i!=j && i<selected_count && j<selected_count && gapx<CLOSE_DIST && gapy<CLOSE_DIST;
                        end
                        near_a<=0;state<=NEAR_A_REQ;
                    end else begin obj<=obj+1'b1;state<=BOX;end
                end
                NEAR_A_REQ:begin
                    if(near_a+1>=total) state<=TRACK_PREP;
                    else begin read_addr<={bank,near_a[11:0]};label_addr<=near_a[11:0];state<=NEAR_A_WAIT;end
                end
                NEAR_A_WAIT:state<=NEAR_A_GET;
                NEAR_A_GET:begin
                    found_obj=-1;
                    for(i=0;i<4;i=i+1) if(i<selected_count && label_q==selected_root[i]) found_obj=i;
                    if(found_obj<0 || pair_possible[found_obj]==0) begin near_a<=near_a+1'b1;state<=NEAR_A_REQ;end
                    else begin ax0<=q_x0;ax1<=q_x1;ay<=q_y;near_obj<=found_obj;near_b<=near_a+1'b1;state<=NEAR_B_REQ;end
                end
                NEAR_B_REQ:begin
                    if(near_b>=total) begin near_a<=near_a+1'b1;state<=NEAR_A_REQ;end
                    else begin read_addr<={bank,near_b[11:0]};label_addr<=near_b[11:0];state<=NEAR_B_WAIT;end
                end
                NEAR_B_WAIT:state<=NEAR_B_GET;
                NEAR_B_GET:begin
                    if(q_y>=ay+CLOSE_DIST) begin near_a<=near_a+1'b1;state<=NEAR_A_REQ;end
                    else begin
                        found_obj=-1;
                        for(i=0;i<4;i=i+1) if(i<selected_count && label_q==selected_root[i]) found_obj=i;
                        if(found_obj>=0 && pair_possible[near_obj][found_obj]) begin
                            gapx=ax0>q_x1?ax0-q_x1:(q_x0>ax1?q_x0-ax1:0);
                            gapy=q_y-ay;
                            if(gapx<CLOSE_DIST && gapy<CLOSE_DIST) begin
                                if(CLOSE_DIST<=32)
                                    gap2={1'b0,square5(gapx[4:0])}+{1'b0,square5(gapy[4:0])};
                                else
                                    gap2=gapx*gapx+gapy*gapy; // eliminated for the documented 20-pixel build
                                if(gap2<CLOSE_DIST*CLOSE_DIST) begin alarm_now[near_obj][0]<=1;alarm_now[found_obj][0]<=1;end
                            end
                            if(!INSPECTION_ENABLE && gapx<=1 && gapy<=1 && colour[near_obj]!=colour[found_obj]) begin
                                alarm_now[near_obj][2]<=1;alarm_now[found_obj][2]<=1;
                            end
                        end
                        near_b<=near_b+1'b1;state<=NEAR_B_REQ;
                    end
                end
                TRACK_PREP:begin
                    count_work<=O_count;
                    used_slots<=0;matched_slots<=0;existing_match<=0;match_obj<=0;test_slot<=0;best_found<=0;best_cost<={(COORD_W+1){1'b1}};
                    if(selected_count==0) state<=PUBLISH;else state<=TRACK_FIND;
                end
                TRACK_FIND:begin
                    cost_tmp=track_cost;
                    if(tr_live[test_slot] && !used_slots[test_slot] && tr_colour[test_slot]==colour[match_obj] &&
                        cost_tmp<=MATCH_DIST && {area[match_obj],1'b0}>=tr_area[test_slot] && {tr_area[test_slot],1'b0}>=area[match_obj] && cost_tmp<best_cost) begin
                        best_found<=1;best_slot<=test_slot;best_cost<=cost_tmp;
                    end
                    if(test_slot==3) state<=TRACK_APPLY;else test_slot<=test_slot+1'b1;
                end
                TRACK_APPLY:begin
                    chosen=-1;
                    if(best_found) chosen=best_slot;
                    else for(i=3;i>=0;i=i-1) if(!used_slots[i] && (!tr_live[i]||tr_misses[i]>=2)) chosen=i;
                    if(chosen<0) begin
                        // All four tracks are reserved: invalidate this analysis,
                        // rather than silently reassign an occluded track ID.
                        // Still age unmatched tracks, otherwise a complete
                        // replacement of all targets could reserve slots forever.
                        for(i=0;i<4;i=i+1) if(!matched_slots[i]&&tr_live[i]) begin
                            if(tr_misses[i]>=2) begin tr_live[i]<=0;tr_hits[i]<=0;tr_alarm[i]<=0;end
                            else tr_misses[i]<=tr_misses[i]+1'b1;
                        end
                        target_overflow<=1;state<=INVALID;
                    end else begin
                        object_slot[match_obj]<=chosen;used_slots[chosen]<=1;matched_slots[chosen]<=1;
                        existing_match[match_obj]<=best_found;
                        if(match_obj+1>=selected_count) begin match_obj<=0;state<=TRACK_ID_START;end
                        else begin match_obj<=match_obj+1'b1;test_slot<=0;best_found<=0;best_cost<={(COORD_W+1){1'b1}};state<=TRACK_FIND;end
                    end
                end
                TRACK_ID_START:begin
                    if(!TRACK_IDS)begin id_candidate<=0;state<=TRACK_COMMIT;end
                    else
                    if(existing_match[match_obj]) state<=TRACK_COMMIT;
                    else begin id_candidate<=next_id;id_scan_slot<=0;state<=TRACK_ID_SCAN;end
                end
                TRACK_ID_SCAN:begin
                    // One live-slot comparison per clock. Restart the scan
                    // after every collision, including the 255 -> 1 wrap, so
                    // a candidate can never reuse an earlier live slot's ID.
                    if(tr_live[id_scan_slot] && tr_id[id_scan_slot]==id_candidate) begin
                        id_candidate<=id_candidate==8'd255 ? 8'd1 : id_candidate+1'b1;
                        id_scan_slot<=0;
                    end else if(id_scan_slot==3) state<=TRACK_COMMIT;
                    else id_scan_slot<=id_scan_slot+1'b1;
                end
                TRACK_COMMIT:begin
                        // Association/allocation succeeds for the entire frame
                        // before changing any trajectory or crossing history.
                        chosen=object_slot[match_obj];
                        tr_live[chosen]<=1;tr_misses[chosen]<=0;tr_cx[chosen]<=cx[match_obj];tr_cy[chosen]<=cy[match_obj];
                        tr_colour[chosen]<=colour[match_obj];tr_area[chosen]<=area[match_obj];
                        if(existing_match[match_obj]) begin
                            // Only confident shape measurements enter the
                            // last-three-valid majority history. Brief UNKNOWN
                            // frames may hold a prior vote; they never add one.
                            if(shape[match_obj]!=0) begin
                                tr_unknown[chosen]<=0;
                                tr_shape0[chosen]<=shape[match_obj];
                                tr_shape1[chosen]<=tr_shape0[chosen];tr_shape2[chosen]<=tr_shape1[chosen];
                                if(tr_shape_samples[chosen]<3) tr_shape_samples[chosen]<=tr_shape_samples[chosen]+1'b1;
                            end else if(tr_unknown[chosen]<3)tr_unknown[chosen]<=tr_unknown[chosen]+1'b1;
                            if(tr_hits[chosen]<3) tr_hits[chosen]<=tr_hits[chosen]+1'b1;
                            if(work_count_enable && cx[match_obj]<LINE_X && !clipped[match_obj]) tr_armed[chosen]<=1;
                            if(work_count_enable && tr_armed[chosen] && !tr_counted[chosen] && tr_hits[chosen]>=2 && tr_shape_samples[chosen]>=2 && shape[match_obj]!=0 && tr_cx[chosen]<LINE_X && cx[match_obj]>=LINE_X && !clipped[match_obj]) begin
                                if(count_work!=32'hffffffff) count_work<=count_work+1'b1;tr_counted[chosen]<=1;
                                case(colour[match_obj])
                                    2'd1: red_work<=incremented_colour_count;
                                    2'd2: green_work<=incremented_colour_count;
                                    2'd3: blue_work<=incremented_colour_count;
                                    default: ;
                                endcase
                            end
                        end else begin
                            tr_id[chosen]<=id_candidate;next_id<=id_candidate==8'd255 ? 8'd1 : id_candidate+1'b1;
                            tr_armed[chosen]<=work_count_enable && cx[match_obj]<LINE_X && !clipped[match_obj];
                            tr_hits[chosen]<=1;tr_counted[chosen]<=0;tr_shape0[chosen]<=shape[match_obj];tr_unknown[chosen]<=shape[match_obj]==0?1:0;
                            tr_shape1[chosen]<=0;tr_shape2[chosen]<=0;tr_shape_samples[chosen]<=shape[match_obj]!=0?1:0;tr_alarm[chosen]<=0;
                        end
                        for(k=0;k<3;k=k+1) begin
                            if(!existing_match[match_obj]) begin
                                tr_on[chosen*3+k]<=alarm_now[match_obj][k]?1:0;tr_off[chosen*3+k]<=0;
                            end else if(alarm_now[match_obj][k] && (!clipped[match_obj] || (INSPECTION_ENABLE&&k==2))) begin
                                tr_off[chosen*3+k]<=0;
                                if(tr_on[chosen*3+k]<5) tr_on[chosen*3+k]<=tr_on[chosen*3+k]+1'b1;
                                if(tr_on[chosen*3+k]>=2) tr_alarm[chosen][k]<=1;
                            end else begin
                                tr_on[chosen*3+k]<=0;
                                if(tr_off[chosen*3+k]<3) tr_off[chosen*3+k]<=tr_off[chosen*3+k]+1'b1;
                                if(tr_off[chosen*3+k]>=2) tr_alarm[chosen][k]<=0;
                            end
                        end
                        if(match_obj+1>=selected_count) state<=PUBLISH;
                        else begin match_obj<=match_obj+1'b1;state<=TRACK_ID_START;end
                end
                PUBLISH:begin
                    invalid_frames<=0;
                    O_latency_cycles<=analysis_cycles+1'b1;
                    O_count<=count_work;O_red_count<=red_work;O_green_count<=green_work;O_blue_count<=blue_work;
                    O_color_present<=0;
                    O_valid<=0;O_alarm<=0;O_alarm_any<=0;O_buzzer_alarm<=0;
                    for(i=0;i<4;i=i+1) begin
                        found_obj=-1;
                        for(j=0;j<4;j=j+1)
                            if(j<selected_count && object_slot[j]==i) found_obj=j;
                        if(found_obj>=0) begin
                            O_valid[i]<=tr_hits[i]>=3;
                            O_x_min[i*COORD_W+:COORD_W]<=x0[found_obj];O_x_max[i*COORD_W+:COORD_W]<=x1[found_obj];
                            O_y_min[i*COORD_W+:COORD_W]<=y0[found_obj];O_y_max[i*COORD_W+:COORD_W]<=y1[found_obj];
                            O_cx[i*COORD_W+:COORD_W]<=cx[found_obj];O_cy[i*COORD_W+:COORD_W]<=cy[found_obj];
                            O_color[i*2+:2]<=colour[found_obj];O_id[i*8+:8]<=tr_id[i];
                            if (tr_hits[i]>=3 && colour[found_obj]!=0)
                                O_color_present[colour[found_obj]]<=1'b1;
                            voted_shape=0;
                            if(tr_shape0[i]==tr_shape1[i]||tr_shape0[i]==tr_shape2[i]) voted_shape=tr_shape0[i];
                            else if(tr_shape1[i]==tr_shape2[i]) voted_shape=tr_shape1[i];
                            O_shape[i*2+:2]<=(clipped[found_obj]||(shape[found_obj]==0&&tr_unknown[i]>UNKNOWN_HOLD)||tr_shape_samples[i]<3)?2'd0:voted_shape;
                            if(shape[found_obj]!=0 || tr_unknown[i]>UNKNOWN_HOLD)O_angle[i*9+:9]<=angle[found_obj];
                            O_clipped[i]<=clipped[found_obj];
                            O_alarm[i*3+:3]<=tr_alarm[i];
                            if(tr_hits[i]>=3 && tr_alarm[i]!=0) O_alarm_any<=1;
                            // Sound uses current-frame evidence, independently
                            // of the three-frame visual alarm/clear hysteresis.
                            for(k=0;k<3;k=k+1)
                                if(tr_hits[i]>=3 && tr_on[i*3+k]>=5) O_buzzer_alarm<=1;
                        end
                        if(!matched_slots[i] && tr_live[i]) begin
                            if(tr_misses[i]>=2) begin
                                tr_live[i]<=0;tr_hits[i]<=0;tr_alarm[i]<=0;O_clipped[i]<=0;
                            end else begin
                                tr_misses[i]<=tr_misses[i]+1'b1;
                                // Keep a confirmed track/alarm for the first two
                                // missing frames; the third missing frame clears it.
                                O_valid[i]<=tr_hits[i]>=3;O_alarm[i*3+:3]<=tr_alarm[i];
                                if(tr_hits[i]>=3&&tr_alarm[i]!=0) O_alarm_any<=1;
                                if(tr_hits[i]<3) tr_hits[i]<=0;
                            end
                            for(k=0;k<3;k=k+1) begin
                                tr_on[i*3+k]<=0;
                                if(tr_off[i*3+k]<3) tr_off[i*3+k]<=tr_off[i*3+k]+1'b1;
                                if(tr_off[i*3+k]>=2) tr_alarm[i][k]<=0;
                            end
                        end
                    end
                    O_analysis_valid<=1;O_overflow<=0;O_target_overflow<=target_overflow;O_deadline_miss<=0;
                    O_result_frame<=work_frame;busy<=0;state<=IDLE;
                end
                INVALID:begin
                    O_buzzer_alarm<=0;
                    for(i=0;i<12;i=i+1) tr_on[i]<=0;
                    O_latency_cycles<=analysis_cycles+1'b1;
                    for(i=0;i<4;i=i+1) tr_armed[i]<=0;
                    if(invalid_frames<3)invalid_frames<=invalid_frames+1'b1;
                    // Display only the last complete snapshot for two failures.
                    // Never publish partial geometry or count an invalid frame.
                    if(invalid_frames>=2)begin
                        O_valid<=0;O_clipped<=0;
                        for(i=0;i<4;i=i+1)begin tr_live[i]<=0;tr_hits[i]<=0;tr_alarm[i]<=0;end
                    end
                    O_analysis_valid<=0;O_overflow<=1;O_target_overflow<=target_overflow;
                    O_deadline_miss<=0;
                    O_alarm<=0;O_alarm_any<=0;O_result_frame<=work_frame;
                    busy<=0;state<=IDLE;
                end
                default:begin state<=INVALID;invalid_work<=1;end
            endcase
        end
    end
endmodule
