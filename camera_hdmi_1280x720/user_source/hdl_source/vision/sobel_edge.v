//========================================================================
// sobel_edge.v  --  3x3 Sobel 边缘检测（参考 OpenCV primitives.sobel_edges，
//                  边界采用官方 edge_detect_96 的"屏蔽"策略而非 replicate）
//
// 数学（对齐 primitives.py）：
//   gx = Sobel(3, dx=1, dy=0)  核 [-1,0,1; -2,0,2; -1,0,1]
//   gy = Sobel(3, dx=0, dy=1)  核 [-1,-2,-1; 0,0,0; 1,2,1]
//   mag = |gx| + |gy|           （L1 幅值，12bit）
//   edge = (mag > threshold) ? 255 : 0
//
// 窗口与坐标（本模块内部维护，不再依赖上层喂坐标）：
//   - 两段行延迟 RAM（line1 存上一行，line2 存上上行）+ 3 级列移位，
//     窗口中心 r1c1 的输入坐标 = (x-1, y-1)（相对当前输入 (x,y)）。
//   - 边界屏蔽：x<1 / y<1 / x>=IMG_W-1 / y>=IMG_H-1 时输出 0（无有效邻域）。
//     （OpenCV 用 BORDER_REPLICATE，硬件用屏蔽更省资源；黄金比对只取内部
//       区域，见 sim/scripts/golden_check.py。）
//
// 输出语义：O_edge / O_mag 相对输入 (x,y) 的延迟固定为 1 拍（输出对齐
// 当前输入坐标，内部区域之外固定为 0）。I_de 为像素有效。
//========================================================================

module sobel_edge #(
    parameter integer DATA_W     = 8,
    parameter integer IMG_W      = 1024,   // 图像宽（每行像素数）
    parameter integer IMG_H      = 600     // 图像高（每帧行数）
)(
    input  wire               I_clk,
    input  wire               I_rst_n,
    input  wire               I_de,        // 像素有效（含帧同步）
    input  wire               I_frame_start, // 帧起始（清坐标）
    input  wire [DATA_W-1:0]  I_gray,
    input  wire [9:0]         I_threshold,
    output reg  [DATA_W-1:0]  O_edge,
    output reg  [9:0]         O_mag
);

    //------------------ 坐标计数（连续计数，单帧内 x∈[0,W-1], y∈[0,H-1]） ----
    localparam XW = 11, YW = 11;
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
            if (x == IMG_W-1) begin
                x <= 0; y <= (y == IMG_H-1) ? 0 : y + 1;
            end
            else
                x <= x + 1;
        end
    end

    //------------------ 两段行缓存（读旧值 = 上一行 / 上上行） ------------
    reg [DATA_W-1:0] line1 [0:IMG_W-1];
    reg [DATA_W-1:0] line2 [0:IMG_W-1];

    // 行读值（与写同址，读旧值）
    reg [DATA_W-1:0] row1_c;   // 上一行·当前列
    reg [DATA_W-1:0] row2_c;   // 上上行·当前列

    always @(posedge I_clk) begin
        if (I_de) begin
            line2[x] <= line1[x];     // line1 旧值 移入 line2
            line1[x] <= I_gray;       // 当前像素 写入 line1
            row1_c  <= line1[x];      // 读旧 = 上一行同列
            row2_c  <= line2[x];      // 读旧 = 上上行同列
        end
    end

    //------------------ 3 列移位寄存器（3 行各自的列滑动） ----------------
    reg [DATA_W-1:0] r0c0, r0c1, r0c2;   // 行0（上上行）
    reg [DATA_W-1:0] r1c0, r1c1, r1c2;   // 行1（上一行）
    reg [DATA_W-1:0] r2c0, r2c1, r2c2;   // 行2（当前行）

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            r0c0<=0; r0c1<=0; r0c2<=0;
            r1c0<=0; r1c1<=0; r1c2<=0;
            r2c0<=0; r2c1<=0; r2c2<=0;
        end
        else if (I_de) begin
            r0c0 <= r0c1; r0c1 <= r0c2; r0c2 <= row2_c;
            r1c0 <= r1c1; r1c1 <= r1c2; r1c2 <= row1_c;
            r2c0 <= r2c1; r2c1 <= r2c2; r2c2 <= I_gray;
        end
    end

    //------------------ Sobel 卷积（中心 r1c1） ---------------------------
    wire signed [12:0] gx =
        - $signed({1'b0,r0c0}) + $signed({1'b0,r0c2})
        - ($signed({1'b0,r1c0}) <<< 1) + ($signed({1'b0,r1c2}) <<< 1)
        - $signed({1'b0,r2c0}) + $signed({1'b0,r2c2});
    wire signed [12:0] gy =
          $signed({1'b0,r0c0}) + ($signed({1'b0,r0c1}) <<< 1) + $signed({1'b0,r0c2})
        - $signed({1'b0,r2c0}) - ($signed({1'b0,r2c1}) <<< 1) - $signed({1'b0,r2c2});

    wire [12:0] abs_gx = gx[12] ? (~gx + 1'b1) : gx[12:0];
    wire [12:0] abs_gy = gy[12] ? (~gy + 1'b1) : gy[12:0];
    wire [13:0] mag    = {1'b0,abs_gx} + {1'b0,abs_gy};

    // 窗口中心 = r1c1，其输入坐标 = (x-1, y-1)（行缓存 1 行 + 列滑动 1 级到中心）。
    // 仅当中心拥有完整 3x3 邻域（中心距图像边界至少 1 像素）时输出有效。
    //   中心 (x-1,y-1) 需 1 <= x-1 <= IMG_W-2 且 1 <= y-1 <= IMG_H-2
    //   即 x ∈ [2, IMG_W-1]，y ∈ [2, IMG_H-1]。
    wire center_valid = (x >= 2) && (y >= 2) &&
                        (x <= IMG_W-1) && (y <= IMG_H-1);

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            O_edge <= 0; O_mag <= 0;
        end
        else if (I_de) begin
            O_edge <= (center_valid && (mag > {4'b0,I_threshold})) ? {DATA_W{1'b1}} : 0;
            O_mag  <= center_valid ? mag[9:0] : 0;
        end
    end

endmodule