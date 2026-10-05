//========================================================================
// osd_mixer.v  --  屏幕叠加（OSD）：检测框 / 十字 / 检测线
//
// 在视频像素流上叠加检测结果的可视化。输入 RGB 像素流（带坐标），根据
// 配置的检测框与检测线坐标，输出叠加后的像素值。
//
// 叠加对象：
//   - 检测框：框的边界像素替换为框颜色（I_box_color_xx）
//   - 十字：质心处的十字标记（O_cross）
//   - 检测线：垂直检测线 I_line
//
// 这是 hdmi_mixer（lab_ex_3）的通用简化版：保留坐标计数与像素替换，
// 把"文字/Logo"等复杂 OSD 留给官方 IP，本模块只做几何叠加（框/十字/线）。
//
// 接口：
//   - I_de / I_x / I_y : 像素流有效 + 坐标
//   - I_pix[23:0]      : {R,G,B} 输入像素
//   - O_pix[23:0]      : 叠加后的像素
//========================================================================

module osd_mixer #(
    parameter integer IMG_W = 1024,
    parameter integer IMG_H = 600,
    parameter integer COORD_W = 11
)(
    input  wire I_clk,
    input  wire I_rst_n,
    input  wire I_de,
    input  wire [COORD_W-1:0] I_x,
    input  wire [COORD_W-1:0] I_y,
    input  wire [23:0] I_pix,            // {R,G,B}

    // 检测框（最多 4 个），各带有效位
    input  wire [COORD_W-1:0] I_box0_x0, I_box0_y0, I_box0_x1, I_box0_y1,
    input  wire [COORD_W-1:0] I_box1_x0, I_box1_y0, I_box1_x1, I_box1_y1,
    input  wire [COORD_W-1:0] I_box2_x0, I_box2_y0, I_box2_x1, I_box2_y1,
    input  wire [COORD_W-1:0] I_box3_x0, I_box3_y0, I_box3_x1, I_box3_y1,
    input  wire [3:0]         I_box_vld,

    // 质心十字（最多 4 个）
    input  wire [COORD_W-1:0] I_cross0_x, I_cross0_y,
    input  wire [COORD_W-1:0] I_cross1_x, I_cross1_y,
    input  wire [COORD_W-1:0] I_cross2_x, I_cross2_y,
    input  wire [COORD_W-1:0] I_cross3_x, I_cross3_y,
    input  wire [3:0]         I_cross_vld,

    // 检测线
    input  wire [COORD_W-1:0] I_line_x,
    input  wire               I_line_en,

    output reg  [23:0] O_pix
);

    localparam [23:0] C_BOX    = 24'h00FF00;   // 绿色框
    localparam [23:0] C_CROSS  = 24'hFF0000;   // 红色十字
    localparam [23:0] C_LINE   = 24'hFFFF00;   // 黄色检测线
    localparam [23:0] C_LOGO   = 24'h18264A;
    localparam [23:0] C_LOGO_RED = 24'hE5232F;
    wire logo_hit;
    logo_osd u_logo(.I_x(I_x), .I_y(I_y), .O_hit(logo_hit));
    wire logo_red = logo_hit && (I_x >= 16+26) && (I_x < 16+50) &&
                    (I_y >= IMG_H-50) && (I_y < IMG_H-34);

    // 框命中（任意框的边界）
    wire on_box0 = I_box_vld[0] &&
        ( (I_y == I_box0_y0 || I_y == I_box0_y1) && (I_x >= I_box0_x0 && I_x <= I_box0_x1) ||
          (I_x == I_box0_x0 || I_x == I_box0_x1) && (I_y >= I_box0_y0 && I_y <= I_box0_y1) );
    wire on_box1 = I_box_vld[1] &&
        ( (I_y == I_box1_y0 || I_y == I_box1_y1) && (I_x >= I_box1_x0 && I_x <= I_box1_x1) ||
          (I_x == I_box1_x0 || I_x == I_box1_x1) && (I_y >= I_box1_y0 && I_y <= I_box1_y1) );
    wire on_box2 = I_box_vld[2] &&
        ( (I_y == I_box2_y0 || I_y == I_box2_y1) && (I_x >= I_box2_x0 && I_x <= I_box2_x1) ||
          (I_x == I_box2_x0 || I_x == I_box2_x1) && (I_y >= I_box2_y0 && I_y <= I_box2_y1) );
    wire on_box3 = I_box_vld[3] &&
        ( (I_y == I_box3_y0 || I_y == I_box3_y1) && (I_x >= I_box3_x0 && I_x <= I_box3_x1) ||
          (I_x == I_box3_x0 || I_x == I_box3_x1) && (I_y >= I_box3_y0 && I_y <= I_box3_y1) );
    wire on_box = on_box0 || on_box1 || on_box2 || on_box3;

    // 十字命中（±3 像素的十字）
    wire on_cross0 = I_cross_vld[0] &&
        ( (I_x >= I_cross0_x-3 && I_x <= I_cross0_x+3 && I_y == I_cross0_y) ||
          (I_y >= I_cross0_y-3 && I_y <= I_cross0_y+3 && I_x == I_cross0_x) );
    wire on_cross1 = I_cross_vld[1] &&
        ( (I_x >= I_cross1_x-3 && I_x <= I_cross1_x+3 && I_y == I_cross1_y) ||
          (I_y >= I_cross1_y-3 && I_y <= I_cross1_y+3 && I_x == I_cross1_x) );
    wire on_cross2 = I_cross_vld[2] &&
        ( (I_x >= I_cross2_x-3 && I_x <= I_cross2_x+3 && I_y == I_cross2_y) ||
          (I_y >= I_cross2_y-3 && I_y <= I_cross2_y+3 && I_x == I_cross2_x) );
    wire on_cross3 = I_cross_vld[3] &&
        ( (I_x >= I_cross3_x-3 && I_x <= I_cross3_x+3 && I_y == I_cross3_y) ||
          (I_y >= I_cross3_y-3 && I_y <= I_cross3_y+3 && I_x == I_cross3_x) );
    wire on_cross = on_cross0 || on_cross1 || on_cross2 || on_cross3;

    // 检测线
    wire on_line = I_line_en && (I_x == I_line_x);

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n)
            O_pix <= 24'd0;
        else if (I_de) begin
            if (on_box)      O_pix <= C_BOX;
            else if (on_cross) O_pix <= C_CROSS;
            else if (on_line)  O_pix <= C_LINE;
            else if (logo_hit) O_pix <= logo_red ? C_LOGO_RED : C_LOGO;
            else             O_pix <= I_pix;
        end
    end

endmodule
