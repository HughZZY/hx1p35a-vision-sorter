//========================================================================
// vision_mode_ctrl.v  --  按键消抖与算法模式循环控制器
//
// 用途：把原先分散在多个 bitstream 里的视觉算法合并到单一镜像中，通过
// 按键在现场循环切换。本模块负责按键消抖和模式寄存器的增减，模式值的
// 实际生效时机由下游 vision_hdmi_adapter 在帧首锁存，避免半帧混合。
//
// 按键分配（I_key 上拉、低有效，见 constraints_source/pin.adc）：
//   I_key[0] : 切到上一个算法（prev）
//   I_key[1] : 切到下一个算法（next）
//   I_key[2] : 预留，建议阈值 +
//   I_key[3] : 预留，建议阈值 -
// O_key_trig 为 4 路单周期脉冲，[2]/[3] 直接引出供后续阈值逻辑使用。
//
// 消抖复用板卡现有模块 key_remove_shakes（打四拍同步 + 延时消抖 +
// 单周期脉冲）。在约 52 MHz 的 HDMI 像素时钟下消抖时长约 1.9 ms。
//
// 上电默认模式 0（RGB 彩色），与 9.24 烧录记录中板卡最终恢复的
// camera_color_logo_stable 版本保持一致。
//========================================================================

module vision_mode_ctrl #(
    parameter integer MODE_MAX = 5            // 模式总数（循环上界）
)(
    input  wire        I_clk,                 // HDMI 像素时钟
    input  wire        I_rst_n,               // 低有效复位

    input  wire [3:0]  I_key,                 // 4 个按键，上拉低有效

    output reg  [2:0]  O_mode,                // 当前算法模式
    output wire [3:0]  O_key_trig             // 4 路单周期按键脉冲
);

    // 模式寄存器只有 3 bit，超过 8 个模式时截断，避免回绕到非法值
    localparam integer MODE_CNT  = (MODE_MAX > 8) ? 8 : MODE_MAX;
    localparam [2:0]   MODE_LAST = MODE_CNT[2:0] - 3'd1;

    genvar k;
    generate
        for (k = 0; k < 4; k = k + 1) begin : gen_key_debounce
            key_remove_shakes u_key_remove_shakes (
                .I_clk          ( I_clk            ),
                .I_rst_n        ( I_rst_n          ),
                .I_key_in       ( I_key[k]         ),
                .O_key_trig_out ( O_key_trig[k]    )
            );
        end
    endgenerate

    // next 优先于 prev：两个键同时按下时按前进处理
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            O_mode <= 3'd0;
        end else if (O_key_trig[1]) begin
            O_mode <= (O_mode == MODE_LAST) ? 3'd0 : (O_mode + 3'd1);
        end else if (O_key_trig[0]) begin
            O_mode <= (O_mode == 3'd0) ? MODE_LAST : (O_mode - 3'd1);
        end
    end

endmodule
