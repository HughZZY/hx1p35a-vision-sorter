//========================================================================
// binary_threshold.v  --  固定阈值二值化（与 OpenCV primitives.py 对齐）
//
// 参照实现（Project/OpenCV/primitives.py 的 binarize）:
//     binary = (gray >= threshold) ? 255 : 0
//     roi 为 (x0,y0,x1,y1) 框，ROI 外强制为 0
//
// 本模块是像素级比较器，外加一个"ROI 窗口门控"，对应 OpenCV 里的
// x/y 坐标计数门。默认 invert=0：亮目标 -> 255，暗背景 -> 0。
// invert=1 时取反（用于深色工件在浅色台上的场景）。
//
// 端口约定：
//   I_de            : 数据有效（每像素一拍）
//   I_x / I_y       : 当前像素坐标（同步横幅有效）
//   I_gray[7:0]     : 输入灰度
//   I_threshold[7:0]: 阈值（默认 50）
//   I_roi_en        : ROI 门控使能（0=全图处理，1=仅 ROI 内有效）
//   I_invert        : 反相选择
//   O_binary        : 0/255 二值输出（组合输出，随 I_de 同步）
//========================================================================

module binary_threshold #(
    parameter integer X0 = 0,
    parameter integer Y0 = 0,
    parameter integer X1 = 1023,
    parameter integer Y1 = 599,
    parameter integer XW = 11,     // 坐标位宽
    parameter integer YW = 11
)(
    input  wire              I_clk,
    input  wire              I_rst_n,
    input  wire              I_de,
    input  wire [XW-1:0]     I_x,
    input  wire [YW-1:0]     I_y,
    input  wire [7:0]        I_gray,
    input  wire [7:0]        I_threshold,
    input  wire              I_roi_en,
    input  wire              I_invert,
    output wire [7:0]        O_binary
);

    wire in_roi = (I_x >= X0) && (I_x <= X1) && (I_y >= Y0) && (I_y <= Y1);

    reg in_roi_d;
    reg cmp_d;

    // 比较器（打一拍，与 O_binary 输出对齐）
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            in_roi_d <= 1'b0;
            cmp_d    <= 1'b0;
        end
        else if (I_de) begin
            in_roi_d <= in_roi;
            cmp_d    <= (I_gray >= I_threshold);   // OpenCV THRESH_BINARY: src>thr
        end
    end

    // 组合二值化 + ROI 门 + 反相。
    // ROI 门控语义与 OpenCV 相同：ROI 外强制输出 0，ROI 内存活比较结果。
    wire cmp_masked = (cmp_d ^ I_invert);        // 反相作用于比较结果

    assign O_binary = ((I_roi_en && !in_roi_d) || !cmp_masked) ? 8'd0 : 8'd255;

endmodule