// Display-domain adapter for the verified single-pixel vision pipeline.
// The DDR read request remains in the original HDMI active-video timing;
// only the pixel and timing presented to the mixer follow the pipeline delay.
module vision_hdmi_adapter #(
    parameter integer IMG_W = 1024,
    parameter integer IMG_H = 600,
    parameter integer COORD_W = 11,
    parameter integer PIPE_DELAY = 6,
    // 左下角模式指示色块的位置与尺寸（默认贴在 Logo 右侧）
    parameter integer STS_X0 = 152,
    parameter integer STS_Y0 = 550,
    parameter integer STS_W  = 32,
    parameter integer STS_H  = 16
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
    // 运行时算法模式（vision_mode_ctrl 输出）与灰度阈值。
    // 模式在帧首锁存后送给 vision_pipeline，保证切换不会造成半帧混合。
    input  wire [2:0] I_mode,
    input  wire [7:0] I_threshold,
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

    // 模式编码，必须与 vision_pipeline 内的定义保持一致
    localparam [2:0] MODE_COLOR = 3'd0;

    // 帧首锁存模式：按键可以在任意时刻按下，但画面只从下一帧开始切换
    reg [2:0] mode_r;
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n)
            mode_r <= MODE_COLOR;
        else if (I_frame_start)
            mode_r <= I_mode;
    end

    // 只有彩色模式使用颜色分割，其余模式使用灰度阈值作为检测源
    wire color_mode = (mode_r == MODE_COLOR);

    vision_pipeline #(
        .IMG_W(IMG_W), .IMG_H(IMG_H), .COORD_W(COORD_W), .MORPH_DELAY(PIPE_DELAY),
        .FAST_CENTROID(1)
    ) u_pipeline (
        .I_clk(I_clk), .I_rst_n(I_rst_n), .I_de(I_de),
        .I_frame_start(I_frame_start), .I_frame_end(frame_end_token),
        .I_x(px), .I_y(py), .I_rgb(I_rgb),
        .I_display_mode(mode_r), .I_color_mode(color_mode),
        .I_gray_threshold(I_threshold), .I_line_x(line_x_const), .I_line_en(1'b1),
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

    // 左下角模式指示色块：便于现场判断当前处于哪个算法档位。
    // 默认位置贴在 ALOGIC Logo 右侧、顶部对齐（Logo 占 x16~143 / y550~581），
    // 两者不重叠；在 OSD 与 Logo 之后叠加，不会被检测框覆盖。
    // 位置与尺寸做成参数，便于按实际画面布局调整。
    localparam [15:0] STS_X1 = STS_X0 + STS_W - 1;
    localparam [15:0] STS_Y1 = STS_Y0 + STS_H - 1;
    wire status_hit = pipeline_de &&
                      (pipeline_x >= STS_X0) && (pipeline_x <= STS_X1) &&
                      (pipeline_y >= STS_Y0) && (pipeline_y <= STS_Y1);
    // 色块颜色需要在各自模式的背景上都能看清：彩色/灰度背景偏中性用蓝绿，
    // 正二值化背景偏白用红色，反二值化背景偏黑用黄色。
    reg [23:0] status_color;
    always @* begin
        case (mode_r)
            3'd0:    status_color = 24'h00FF00;   // 彩色            : 绿
            3'd1:    status_color = 24'h0000FF;   // 灰度            : 蓝
            3'd2:    status_color = 24'hFF00FF;   // 彩色+灰度检测   : 品红
            3'd3:    status_color = 24'hFF0000;   // 正二值化        : 红
            3'd4:    status_color = 24'hFFFF00;   // 反二值化        : 黄
            default:  status_color = 24'hFF0000;  // 保留模式        : 红
        endcase
    end
    assign O_rgb = status_hit ? status_color : pipeline_rgb;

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
