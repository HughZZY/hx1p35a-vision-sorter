//========================================================================
// morphology.v  --  二值形态学（开-闭-开，3x3 结构元）
//
// 对齐 OpenCV vision_reference.py 的 _clean_mask：
//   mask = OPEN(mask, k); mask = CLOSE(mask, k); mask = OPEN(mask, k);
// 结构元 kernel 为 3x3 矩形（cv2.getStructuringElement(MORPH_RECT, (3,3))）。
//
// 二值形态学定义（输入 0/255 掩码，本模块按 1bit 处理）：
//   erode  : 输出 1 当且仅当 3x3 窗口内所有像素为 1
//   dilate : 输出 1 当 3x3 窗口内任一像素为 1
//   open   = erode 后 dilate（去除孤立噪点）
//   close  = dilate 后 erode（填补小空洞）
//
// 级联坐标同步：每级 morph_op_3x3 内部独立维护 x/y 计数器，并各自在
// I_frame_start 时清零。I_frame_start 沿流水逐级延迟传播（与数据同拍），
// 保证各级行缓存索引与其输入数据流同步，避免级联累积错位。
//
// 边界：窗口越界视为 0（零填充），与 OpenCV BORDER_CONSTANT(0) 一致。
//========================================================================

module morphology #(
    parameter integer IMG_W = 1024,   // 图像宽
    parameter integer IMG_H = 600     // 图像高
)(
    input  wire        I_clk,
    input  wire        I_rst_n,
    input  wire        I_de,
    input  wire        I_frame_start, // 帧起始（逐级传播，同步各级坐标）
    input  wire        I_mask,        // 输入二值掩码（1bit，255->1）
    output wire        O_mask         // 开-闭-开后的掩码（1bit）
);

    localparam N_STAGE = 6;   // OPEN(erode,dilate) CLOSE(dilate,erode) OPEN(erode,dilate)

    genvar s;
    generate
        // 级间掩码 / 帧起始信号（帧起始逐级延迟传递，与数据同拍）
        wire stage_mask [0:N_STAGE];
        wire stage_fs   [0:N_STAGE];
        assign stage_mask[0] = I_mask;
        assign stage_fs[0]   = I_frame_start;

        for (s = 0; s < N_STAGE; s = s + 1) begin : gen_stage
            // 各级操作：0=erode, 1=dilate。序列 = E,D,D,E,E,D
            localparam integer STAGE_ERODE = (s == 0 || s == 3 || s == 4) ? 1 : 0;
            morph_op_3x3 #(
                .IMG_W(IMG_W), .IMG_H(IMG_H), .OP_ERODE(STAGE_ERODE)
            ) u_stage (
                .I_clk(I_clk), .I_rst_n(I_rst_n),
                .I_de(I_de), .I_frame_start(stage_fs[s]),
                .I_mask(stage_mask[s]),
                .O_mask(stage_mask[s+1]),
                .O_frame_start(stage_fs[s+1])
            );
        end
    endgenerate

    assign O_mask = stage_mask[N_STAGE];

endmodule

//------------------------------------------------------------------------
// morph_op_3x3.v  --  单级 3x3 二值形态学（erode 或 dilate）
//------------------------------------------------------------------------
module morph_op_3x3 #(
    parameter integer IMG_W     = 1024,
    parameter integer IMG_H     = 600,
    parameter integer OP_ERODE  = 1    // 1=erode, 0=dilate
)(
    input  wire I_clk,
    input  wire I_rst_n,
    input  wire I_de,
    input  wire I_frame_start,      // 帧起始：清零本级坐标
    input  wire I_mask,
    output reg  O_mask,
    output reg  O_frame_start       // 帧起始随输出同步一拍
);

    localparam XW = 11, YW = 11;

    // 坐标：帧起始清零，随后按像素递增（与 sobel_edge 同风格）
    reg [XW-1:0] x;
    reg [YW-1:0] y;
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            x <= 0; y <= 0;
        end
        else if (I_frame_start) begin
            x <= 0; y <= 0;
        end
        else if (I_de) begin
            if (x == IMG_W-1) begin x <= 0; y <= (y == IMG_H-1) ? 0 : y+1; end
            else x <= x + 1;
        end
    end

    // 两段行缓存（1bit）
    reg line1 [0:IMG_W-1];
    reg line2 [0:IMG_W-1];
    reg row1_c, row2_c;

    always @(posedge I_clk) begin
        if (I_de) begin
            line2[x] <= line1[x];
            line1[x] <= I_mask;
            row1_c   <= line1[x];
            row2_c   <= line2[x];
        end
    end

    // 3 列滑动
    reg r0c0, r0c1, r0c2;
    reg r1c0, r1c1, r1c2;
    reg r2c0, r2c1, r2c2;
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            r0c0<=0;r0c1<=0;r0c2<=0; r1c0<=0;r1c1<=0;r1c2<=0; r2c0<=0;r2c1<=0;r2c2<=0;
        end
        else if (I_de) begin
            r0c0<=r0c1; r0c1<=r0c2; r0c2<=row2_c;
            r1c0<=r1c1; r1c1<=r1c2; r1c2<=row1_c;
            r2c0<=r2c1; r2c1<=r2c2; r2c2<=I_mask;
        end
    end

    // 3x3 窗口按位 AND（erode）或 OR（dilate）
    wire all9 = r0c0&r0c1&r0c2 & r1c0&r1c1&r1c2 & r2c0&r2c1&r2c2;
    wire any9 = r0c0|r0c1|r0c2 | r1c0|r1c1|r1c2 | r2c0|r2c1|r2c2;

    // 显式边界零填充：窗口中心坐标 = (x-1, y-1)。仅当中心拥有完整 3x3
    // 邻域（中心距边界至少 1 像素，且中心坐标在帧内）时才有意义；否则
    // 按 BORDER_CONSTANT(0) 语义，erode 输出 0（越界补 0），并屏蔽跨帧
    // 旧数据被窗口读入造成的边缘脏点。
    wire center_valid = (x >= 2) && (y >= 2) &&
                        (x <= IMG_W-1) && (y <= IMG_H-1);
    wire win_result = OP_ERODE ? all9 : any9;

    //------------------------------------------------------------------
    // 数据延迟对齐：输入在 (x,y) 的像素，经行缓存(IMG_W 拍) + 3 列滑动
    // + 1 输出寄存，约 IMG_W+2 拍后才作为窗口结果 O_mask 输出。为使
    // O_frame_start 与 O_mask 同相（下一级能在其数据帧头清坐标），
    // frame_start 用同深度移位寄存器延迟传播。
    //------------------------------------------------------------------
    wire [IMG_W+1:0] fs_in;      // 定宽，供移位访问
    reg  [IMG_W+1:0] fs_dly;
    assign fs_in = {fs_dly[IMG_W:0], I_frame_start};

    reg O_mask_r;
    reg O_fs_r;
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            O_mask_r <= 0; O_fs_r <= 0; fs_dly <= 0;
        end
        else if (I_de) begin
            O_mask_r <= center_valid ? win_result : 1'b0;
            fs_dly   <= fs_in;
            O_fs_r   <= fs_dly[IMG_W];   // 第 IMG_W+1 个延迟元素 -> 与 O_mask 同拍
        end
        else begin
            O_fs_r   <= 0;
        end
    end
    assign O_mask       = O_mask_r;
    assign O_frame_start = O_fs_r;

endmodule