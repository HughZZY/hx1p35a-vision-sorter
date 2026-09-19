//========================================================================
// color_seg.v  --  颜色分割（RGB 通道差判据，对齐 OpenCV vision_reference.py）
//
// 参照实现（Project/OpenCV/vision_reference.py 的 RGB_RULES）：
//   red   : (R-G > 40) && (R-B > 40)
//   green : (G-R > 30) && (G-B > 30)
//   blue  : (B-R > 40) && (B-G > 30)
//
// 只使用加法器与比较器（无乘法），最适合 FPGA。输出三种颜色各自的掩码，
// 以及一个命中标志与颜色编码。多个颜色同时命中时按 red > green > blue
// 优先级归一（与 OpenCV 的逐色独立掩码叠加语义一致，由上层决定叠加）。
//
// 端口：
//   I_r/I_g/I_b : 8bit 通道
//   O_red/O_green/O_blue : 各色命中掩码（1bit）
//   O_hit   : 命中任意颜色
//   O_color : 2bit 编码 00=无 01=红 10=绿 11=蓝（多命中取 red>green>blue 优先）
//========================================================================

module color_seg #(
    parameter integer WIDTH   = 8,
    parameter integer TH_RED_GB  = 40,   // R-G, R-B 下界
    parameter integer TH_GREEN   = 30,   // G-R, G-B 下界
    parameter integer TH_BLUE_R  = 40,   // B-R 下界
    parameter integer TH_BLUE_G  = 30    // B-G 下界
)(
    input  wire [WIDTH-1:0] I_r,
    input  wire [WIDTH-1:0] I_g,
    input  wire [WIDTH-1:0] I_b,

    output wire             O_red,
    output wire             O_green,
    output wire             O_blue,
    output wire             O_hit,
    output reg  [1:0]       O_color
);

    // 无符号通道差（扩大 1bit 防下溢）
    wire [WIDTH:0] r_minus_g = {1'b0, I_r} - {1'b0, I_g};
    wire [WIDTH:0] r_minus_b = {1'b0, I_r} - {1'b0, I_b};
    wire [WIDTH:0] g_minus_r = {1'b0, I_g} - {1'b0, I_r};
    wire [WIDTH:0] g_minus_b = {1'b0, I_g} - {1'b0, I_b};
    wire [WIDTH:0] b_minus_r = {1'b0, I_b} - {1'b0, I_r};
    wire [WIDTH:0] b_minus_g = {1'b0, I_b} - {1'b0, I_g};

    // 各色判据
    wire is_red   = (r_minus_g > TH_RED_GB) && (r_minus_b > TH_RED_GB);
    wire is_green = (g_minus_r > TH_GREEN)  && (g_minus_b > TH_GREEN);
    wire is_blue  = (b_minus_r > TH_BLUE_R) && (b_minus_g > TH_BLUE_G);

    assign O_red   = is_red;
    assign O_green = is_green && !is_red;      // 红优先
    assign O_blue  = is_blue  && !is_red && !is_green;
    assign O_hit   = is_red || is_green || is_blue;

    always @(*) begin
        if (is_red)            O_color = 2'b01;
        else if (is_green)     O_color = 2'b10;
        else if (is_blue)      O_color = 2'b11;
        else                   O_color = 2'b00;
    end

endmodule