// Display-domain adapter for the verified single-pixel vision pipeline.
// The DDR read request remains in the original HDMI active-video timing;
// only the pixel and timing presented to the mixer follow the pipeline delay.
module vision_hdmi_adapter #(
    parameter integer IMG_W = 1024,
    parameter integer IMG_H = 600,
    parameter integer COORD_W = 11,
    parameter integer PIPE_DELAY = 6
)(
    input  wire I_clk,
    input  wire I_rst_n,
    input  wire I_de,
    input  wire I_frame_start,
    input  wire I_line_end,
    input  wire I_frame_end,
    input  wire I_hsync,
    input  wire I_vsync,
    input  wire [23:0] I_rgb,
    output wire O_rd_req,
    output wire O_de,
    output wire O_frame_start,
    output wire O_line_end,
    output wire O_frame_end,
    output wire O_hsync,
    output wire O_vsync,
    output wire [23:0] O_rgb,
    output wire [31:0] O_area,
    output wire O_track_present,
    output wire [31:0] O_count
);
    reg [COORD_W-1:0] x;
    reg [COORD_W-1:0] y;
    reg [PIPE_DELAY:0] hsync_pipe;
    reg [PIPE_DELAY:0] vsync_pipe;
    reg [PIPE_DELAY:0] line_end_pipe;
    reg [PIPE_DELAY:0] frame_end_pipe;
    reg [PIPE_DELAY:0] de_pipe;
    integer i;

    wire [COORD_W-1:0] px = x;
    wire [COORD_W-1:0] py = y;
    wire pipeline_de;
    wire pipeline_fs;
    wire pipeline_fe;
    wire frame_end_token = I_line_end && (y == IMG_H-1);
    wire [COORD_W-1:0] pipeline_x;
    wire [COORD_W-1:0] pipeline_y;
    wire [23:0] pipeline_rgb;
    wire [COORD_W-1:0] line_x_const = IMG_W / 2;

    vision_pipeline #(
        .IMG_W(IMG_W), .IMG_H(IMG_H), .COORD_W(COORD_W), .MORPH_DELAY(PIPE_DELAY),
        .FAST_CENTROID(1), .DISPLAY_MASK(1), .INVERT_BINARY(1)
    ) u_pipeline (
        .I_clk(I_clk), .I_rst_n(I_rst_n), .I_de(I_de),
        .I_frame_start(I_frame_start), .I_frame_end(frame_end_token),
        // Gray threshold detection build: use grayscale mask instead of RGB
        // color segmentation while preserving the camera image on HDMI.
        .I_x(px), .I_y(py), .I_rgb(I_rgb), .I_color_mode(1'b0),
        .I_gray_threshold(8'd96), .I_line_x(line_x_const), .I_line_en(1'b1),
        .O_de(pipeline_de), .O_frame_start(pipeline_fs), .O_frame_end(pipeline_fe),
        .O_x(pipeline_x), .O_y(pipeline_y), .O_rgb(pipeline_rgb),
        .O_area(O_area), .O_x_min(), .O_y_min(), .O_x_max(), .O_y_max(),
        .O_cx(), .O_cy(), .O_feature_valid(), .O_track_present(O_track_present),
        .O_count(O_count), .O_stationary()
    );

    assign O_rd_req = I_de;
    assign O_de = pipeline_de;
    assign O_frame_start = pipeline_fs;
    assign O_line_end = line_end_pipe[PIPE_DELAY];
    assign O_frame_end = pipeline_fe;
    assign O_hsync = hsync_pipe[PIPE_DELAY];
    assign O_vsync = vsync_pipe[PIPE_DELAY];
    assign O_rgb = pipeline_rgb;

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            x <= 0;
            y <= 0;
            hsync_pipe <= 0;
            vsync_pipe <= 0;
            line_end_pipe <= 0;
            frame_end_pipe <= 0;
            de_pipe <= 0;
        end else begin
            hsync_pipe[0] <= I_hsync;
            vsync_pipe[0] <= I_vsync;
            line_end_pipe[0] <= I_line_end;
            frame_end_pipe[0] <= I_frame_end;
            de_pipe[0] <= I_de;
            for (i = 1; i <= PIPE_DELAY; i = i + 1) begin
                hsync_pipe[i] <= hsync_pipe[i-1];
                vsync_pipe[i] <= vsync_pipe[i-1];
                line_end_pipe[i] <= line_end_pipe[i-1];
                frame_end_pipe[i] <= frame_end_pipe[i-1];
                de_pipe[i] <= de_pipe[i-1];
            end
            if (I_frame_start) begin
                x <= 0;
                y <= 0;
            end else if (I_de) begin
                if (I_line_end) begin
                    x <= 0;
                    y <= (y == IMG_H-1) ? 0 : y + 1'b1;
                end else begin
                    x <= (x == IMG_W-1) ? 0 : x + 1'b1;
                end
            end
        end
    end
endmodule
