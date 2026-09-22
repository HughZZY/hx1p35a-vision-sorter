//========================================================================
// blob_feature.v  --  掩码区域统计：面积 / 外接框 / 质心（对齐 _describe）
//
// 对齐 OpenCV vision_reference.py 的 _describe（cv2.boundingRect +
// cv2.moments 质心）。对一帧内的二值掩码逐像素统计：
//   area  = 掩码为 1 的像素数
//   bbox  = {x_min, y_min, x_max, y_max}（外接矩形）
//   cx    = sum(x) / area  （质心 x，取整）
//   cy    = sum(y) / area  （质心 y，取整）
//
// 这是一个"帧级单区域"统计器（等价于对整幅掩码做一次连通，若画面里
// 只有一个 ROI 或一个目标即精确；多目标需上层按 ROI/颜色分区各实例化）。
// 计数与矩累加在流水中进行，帧末（I_frame_end）锁存结果并给出 O_valid。
//
// 位宽：支持 640x480 级分辨率，像素计数与一阶矩用 32bit 累加。
//========================================================================

module blob_feature #(
    parameter integer IMG_W    = 1024,
    parameter integer IMG_H    = 600,
    parameter integer PIX_W    = 32,   // 面积/矩累加位宽
    parameter integer COORD_W  = 11,   // 坐标位宽（>= log2(IMG_W/H)）
    parameter integer FAST_CENTROID = 0
)(
    input  wire            I_clk,
    input  wire            I_rst_n,
    input  wire            I_de,
    input  wire            I_mask,       // 二值掩码（1=前景）
    input  wire [COORD_W-1:0] I_x,
    input  wire [COORD_W-1:0] I_y,
    input  wire            I_frame_end,  // 帧结束脉冲（锁存统计）
    input  wire            I_frame_start,// 帧起始（清零累加器）

    output reg  [PIX_W-1:0]    O_area,
    output reg  [COORD_W-1:0]  O_x_min, O_y_min, O_x_max, O_y_max,
    output reg  [COORD_W-1:0]  O_cx, O_cy,
    output reg                 O_valid   // 帧末锁存后置位一帧
);

    reg [PIX_W-1:0] acc_area, acc_sumx, acc_sumy;
    reg [COORD_W-1:0] x_min, y_min, x_max, y_max;
    reg any;

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            acc_area <= 0; acc_sumx <= 0; acc_sumy <= 0;
            x_min <= {COORD_W{1'b1}}; y_min <= {COORD_W{1'b1}};
            x_max <= 0; y_max <= 0;
            any <= 0;
        end
        else if (I_frame_start) begin
            acc_area <= 0; acc_sumx <= 0; acc_sumy <= 0;
            x_min <= {COORD_W{1'b1}}; y_min <= {COORD_W{1'b1}};
            x_max <= 0; y_max <= 0;
            any <= 0;
        end
        else if (I_de && I_mask) begin
            acc_area <= acc_area + 1'b1;
            acc_sumx <= acc_sumx + { {(PIX_W-COORD_W){1'b0}}, I_x };
            acc_sumy <= acc_sumy + { {(PIX_W-COORD_W){1'b0}}, I_y };
            if (!any || I_x < x_min) x_min <= I_x;
            if (!any || I_y < y_min) y_min <= I_y;
            if (!any || I_x > x_max) x_max <= I_x;
            if (!any || I_y > y_max) y_max <= I_y;
            any <= 1'b1;
        end
    end

    // 帧末锁存结果，计算质心
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            O_area <= 0; O_cx <= 0; O_cy <= 0;
            O_x_min <= 0; O_y_min <= 0; O_x_max <= 0; O_y_max <= 0;
            O_valid <= 0;
        end
        else if (I_frame_end) begin
            if (any && acc_area != 0) begin
                O_area  <= acc_area;
                O_x_min <= x_min; O_y_min <= y_min;
                O_x_max <= x_max; O_y_max <= y_max;
                if (FAST_CENTROID) begin
                    O_cx <= x_min + ((x_max - x_min) >> 1);
                    O_cy <= y_min + ((y_max - y_min) >> 1);
                end
                else begin
                    O_cx <= acc_sumx[PIX_W-1:0] / acc_area;
                    O_cy <= acc_sumy[PIX_W-1:0] / acc_area;
                end
                O_valid <= 1;
            end
            else begin
                O_area <= 0; O_cx <= 0; O_cy <= 0;
                O_x_min <= 0; O_y_min <= 0; O_x_max <= 0; O_y_max <= 0;
                O_valid <= 1;   // 空区域也是有效结果（面积 0）
            end
        end
        else
            O_valid <= 0;
    end

endmodule
