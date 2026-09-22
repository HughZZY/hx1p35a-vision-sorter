// Streaming digital vision chain used by simulation and as the integration
// boundary for the board design.  The physical MIPI/DDR/HDMI path stays out
// of this module; it consumes and produces one RGB pixel per valid clock.
module vision_pipeline #(
    parameter integer IMG_W = 32,
    parameter integer IMG_H = 24,
    parameter integer COORD_W = 11,
    parameter integer MORPH_DELAY = 6,
    parameter integer FAST_CENTROID = 0
)(
    input  wire I_clk,
    input  wire I_rst_n,
    input  wire I_de,
    input  wire I_frame_start,
    input  wire I_frame_end,
    input  wire [COORD_W-1:0] I_x,
    input  wire [COORD_W-1:0] I_y,
    input  wire [23:0] I_rgb,
    input  wire I_color_mode,
    input  wire [7:0] I_gray_threshold,
    input  wire [COORD_W-1:0] I_line_x,
    input  wire I_line_en,
    output wire O_de,
    output wire O_frame_start,
    output reg  O_frame_end,
    output reg  [COORD_W-1:0] O_x,
    output reg  [COORD_W-1:0] O_y,
    output wire [23:0] O_rgb,
    output wire [31:0] O_area,
    output wire [COORD_W-1:0] O_x_min, O_y_min, O_x_max, O_y_max,
    output wire [COORD_W-1:0] O_cx, O_cy,
    output wire O_feature_valid,
    output wire O_track_present,
    output wire [31:0] O_count,
    output wire [7:0] O_stationary
);
    wire [7:0] gray;
    wire red, green, blue, color_hit;
    wire [7:0] thresholded;
    wire morph_mask, morph_de, morph_fs;
    reg [COORD_W-1:0] x_pipe [0:MORPH_DELAY];
    reg [COORD_W-1:0] y_pipe [0:MORPH_DELAY];
    reg [23:0] rgb_pipe [0:MORPH_DELAY];
    reg de_pipe [0:MORPH_DELAY];
    reg fs_pipe [0:MORPH_DELAY];
    reg fe_pipe [0:MORPH_DELAY];
    integer i;

    rgb_to_gray u_gray(.I_clk(I_clk), .I_rst_n(I_rst_n), .I_de(I_de),
        .I_r(I_rgb[23:16]), .I_g(I_rgb[15:8]), .I_b(I_rgb[7:0]), .O_gray(gray));
    color_seg u_color(.I_r(I_rgb[23:16]), .I_g(I_rgb[15:8]), .I_b(I_rgb[7:0]),
        .O_red(red), .O_green(green), .O_blue(blue), .O_hit(color_hit), .O_color());
    binary_threshold #(.X0(0), .Y0(0), .X1(IMG_W-1), .Y1(IMG_H-1),
        .XW(COORD_W), .YW(COORD_W)) u_threshold(
        .I_clk(I_clk), .I_rst_n(I_rst_n), .I_de(I_de), .I_x(I_x), .I_y(I_y),
        .I_gray(gray), .I_threshold(I_gray_threshold), .I_roi_en(1'b0),
        .I_invert(1'b0), .O_binary(thresholded));
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            for (i = 0; i <= MORPH_DELAY; i = i + 1) begin
                x_pipe[i] <= 0; y_pipe[i] <= 0; de_pipe[i] <= 0;
                rgb_pipe[i] <= 0;
                fs_pipe[i] <= 0; fe_pipe[i] <= 1'b0;
            end
        end else begin
            x_pipe[0] <= I_x; y_pipe[0] <= I_y; de_pipe[0] <= I_de;
            rgb_pipe[0] <= I_rgb;
            fs_pipe[0] <= I_frame_start;
            fe_pipe[0] <= I_frame_end;
            for (i = 1; i <= MORPH_DELAY; i = i + 1) begin
                x_pipe[i] <= x_pipe[i-1]; y_pipe[i] <= y_pipe[i-1];
                rgb_pipe[i] <= rgb_pipe[i-1];
                de_pipe[i] <= de_pipe[i-1]; fs_pipe[i] <= fs_pipe[i-1];
                fe_pipe[i] <= fe_pipe[i-1];
            end
        end
    end
    morphology #(.IMG_W(IMG_W), .IMG_H(IMG_H)) u_morph(
        .I_clk(I_clk), .I_rst_n(I_rst_n), .I_de(I_de),
        .I_frame_start(I_frame_start), .I_mask(I_color_mode ? color_hit : (thresholded != 0)),
        .O_mask(morph_mask), .O_de(morph_de), .O_frame_start(morph_fs));

    wire [31:0] area;
    wire [COORD_W-1:0] bx0, by0, bx1, by1, cx, cy;
    wire feature_valid;
    blob_feature #(.IMG_W(IMG_W), .IMG_H(IMG_H), .COORD_W(COORD_W),
        .FAST_CENTROID(FAST_CENTROID)) u_blob(
        .I_clk(I_clk), .I_rst_n(I_rst_n), .I_de(morph_de), .I_mask(morph_mask),
        .I_x(x_pipe[MORPH_DELAY]), .I_y(y_pipe[MORPH_DELAY]),
        .I_frame_end(fe_pipe[MORPH_DELAY]), .I_frame_start(morph_fs),
        .O_area(area), .O_x_min(bx0), .O_y_min(by0), .O_x_max(bx1), .O_y_max(by1),
        .O_cx(cx), .O_cy(cy), .O_valid(feature_valid));
    tracker #(.LINE_X(IMG_W/2), .COORD_W(COORD_W), .ON_FRAMES(1), .OFF_FRAMES(3)) u_tracker(
        .I_clk(I_clk), .I_rst_n(I_rst_n), .I_det_vld(feature_valid),
        .I_det_x(cx), .I_det_y(cy), .I_frame_end(feature_valid),
        .O_track_x(), .O_track_y(), .O_present(O_track_present), .O_count(O_count),
        .O_stationary(O_stationary), .O_updated());
    osd_mixer #(.IMG_W(IMG_W), .IMG_H(IMG_H), .COORD_W(COORD_W)) u_osd(
        .I_clk(I_clk), .I_rst_n(I_rst_n), .I_de(morph_de),
        .I_x(x_pipe[MORPH_DELAY]), .I_y(y_pipe[MORPH_DELAY]), .I_pix(rgb_pipe[MORPH_DELAY]),
        .I_box0_x0(bx0), .I_box0_y0(by0), .I_box0_x1(bx1), .I_box0_y1(by1),
        .I_box1_x0({COORD_W{1'b0}}), .I_box1_y0({COORD_W{1'b0}}), .I_box1_x1({COORD_W{1'b0}}), .I_box1_y1({COORD_W{1'b0}}),
        .I_box2_x0({COORD_W{1'b0}}), .I_box2_y0({COORD_W{1'b0}}), .I_box2_x1({COORD_W{1'b0}}), .I_box2_y1({COORD_W{1'b0}}),
        .I_box3_x0({COORD_W{1'b0}}), .I_box3_y0({COORD_W{1'b0}}), .I_box3_x1({COORD_W{1'b0}}), .I_box3_y1({COORD_W{1'b0}}),
        .I_box_vld({3'b0, feature_valid}),
        .I_cross0_x(cx), .I_cross0_y(cy), .I_cross1_x({COORD_W{1'b0}}), .I_cross1_y({COORD_W{1'b0}}),
        .I_cross2_x({COORD_W{1'b0}}), .I_cross2_y({COORD_W{1'b0}}), .I_cross3_x({COORD_W{1'b0}}), .I_cross3_y({COORD_W{1'b0}}),
        .I_cross_vld({3'b0, feature_valid}), .I_line_x(I_line_x), .I_line_en(I_line_en), .O_pix(O_rgb));
    assign O_de = morph_de;
    assign O_frame_start = morph_fs;
    assign O_area = area; assign O_x_min=bx0; assign O_y_min=by0;
    assign O_x_max=bx1; assign O_y_max=by1; assign O_cx=cx; assign O_cy=cy;
    assign O_feature_valid = feature_valid;
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin O_frame_end<=0; O_x<=0; O_y<=0; end
        else begin O_frame_end <= fe_pipe[MORPH_DELAY] & morph_de; O_x<=x_pipe[MORPH_DELAY]; O_y<=y_pipe[MORPH_DELAY]; end
    end
endmodule
