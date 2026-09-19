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
// 流水：OPEN -> CLOSE -> OPEN，共 6 级 3x3，每级延迟约 (行宽 + 2) 拍。
// 输入用 I_mask（1bit，255->1）。边界采用"零填充"（窗口越界视为 0），
// 与 OpenCV 的 BORDER_CONSTANT(0) 语义一致。
//
// 输出 O_mask 为 1bit 结果（上层可再乘 255 转回灰度）。
//========================================================================

module morphology #(
    parameter integer IMG_W = 1024,   // 图像宽
    parameter integer IMG_H = 600     // 图像高
)(
    input  wire        I_clk,
    input  wire        I_rst_n,
    input  wire        I_de,
    input  wire        I_mask,        // 输入二值掩码（1bit，255->1）
    output wire        O_mask         // 开-闭-开后的掩码（1bit）
);

    localparam N_STAGE = 6;   // OPEN(erode,dilate) CLOSE(dilate,erode) OPEN(erode,dilate)

    genvar s;
    generate
        // 级间掩码信号
        wire stage_mask [0:N_STAGE];
        assign stage_mask[0] = I_mask;

        for (s = 0; s < N_STAGE; s = s + 1) begin : gen_stage
            // 各级操作：0=erode, 1=dilate。序列 = E,D,D,E,E,D
            localparam integer STAGE_ERODE = (s == 0 || s == 3 || s == 4) ? 1 : 0;
            morph_op_3x3 #(
                .IMG_W(IMG_W), .IMG_H(IMG_H), .OP_ERODE(STAGE_ERODE)
            ) u_stage (
                .I_clk(I_clk), .I_rst_n(I_rst_n), .I_de(I_de),
                .I_mask(stage_mask[s]),
                .O_mask(stage_mask[s+1])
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
    input  wire I_mask,
    output wire O_mask
);

    localparam XW = 11, YW = 11;

    // 坐标
    reg [XW-1:0] x;
    reg [YW-1:0] y;
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) {x, y} <= 0;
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

    // 输出寄存（对齐坐标，边界由窗口自然零填充处理）
    reg O_mask_r;
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) O_mask_r <= 0;
        else if (I_de) O_mask_r <= OP_ERODE ? all9 : any9;
    end
    assign O_mask = O_mask_r;

endmodule