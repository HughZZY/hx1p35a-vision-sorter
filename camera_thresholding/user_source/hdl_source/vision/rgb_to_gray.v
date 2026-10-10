//========================================================================
// rgb_to_gray.v  --  整数亮度转换（与 OpenCV primitives.py 的 to_gray 对齐）
//
// 参照实现（Project/OpenCV/primitives.py）:
//     luma = (R*77 + G*150 + B*29) >> 8
// 权重和 77+150+29 = 256，因此 >>8 等价于除以 256，无截断偏差。
//
// 本模块用"移位+加法"实现固定常乘（常数乘法综合为加法器树），
// 便于在 PH1P35 上获得良好时序，不占用 DSP。
//
// 端口：
//   I_clk / I_rst_n : 时钟与低有效复位
//   I_de            : 数据有效（像素流门控）
//   I_r / I_g / I_b : 各 8bit 通道
//   O_gray[7:0]     : 亮度输出（滞后 I_de 一拍）
//
// 位宽：R/G/B 各乘常数后 <= 15bit，三项和 <= 17bit，右移 8 位后 8bit。
//========================================================================

module rgb_to_gray #(
    parameter integer WIDTH = 8      // 每通道位宽
)(
    input  wire              I_clk,
    input  wire              I_rst_n,
    input  wire              I_de,
    input  wire [WIDTH-1:0]  I_r,
    input  wire [WIDTH-1:0]  I_g,
    input  wire [WIDTH-1:0]  I_b,
    output reg  [WIDTH-1:0]  O_gray
);

    // R*77 = R*(64+8+4+1)
    wire [WIDTH+7:0] r_term = ({8'd0, I_r} << 6)
                            + ({8'd0, I_r} << 3)
                            + ({8'd0, I_r} << 2)
                            +  {8'd0, I_r};
    // G*150 = G*(128+16+4+2)
    wire [WIDTH+7:0] g_term = ({8'd0, I_g} << 7)
                            + ({8'd0, I_g} << 4)
                            + ({8'd0, I_g} << 2)
                            + ({8'd0, I_g} << 1);
    // B*29  = B*(16+8+4+1)
    wire [WIDTH+7:0] b_term = ({8'd0, I_b} << 4)
                            + ({8'd0, I_b} << 3)
                            + ({8'd0, I_b} << 2)
                            +  {8'd0, I_b};

    wire [WIDTH+7:0] luma_sum = r_term + g_term + b_term;   // <= 65280

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n)
            O_gray <= {WIDTH{1'b0}};
        else if (I_de)
            O_gray <= luma_sum[WIDTH+7 : 8];   // >>8
    end

endmodule