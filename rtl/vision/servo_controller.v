//========================================================================
// servo_controller.v -- 航模舵机 50 Hz PWM 信号发生器
//
// 背景： 常规舵机（SG90/MG90S）的控制接口是一根 50 Hz（周期 20 ms）的
// 脉冲信号，靠脉冲宽度映射舵机角度：
//   脉冲 0.5 ms  ->  0 度
//   脉冲 1.5 ms  ->  90 度
//   脉冲 2.5 ms  ->  180 度
//
// 本模块在 I_clk 域内对 20 ms 周期计 数，把 I_pulse_cycles 给定的高电平
// 时间（按时钟周期数表示）输出为 O_pwm。命令目标逐周期直接更新（舵机
// 本身按自己的最大速度转动），如需平滑过渡可自行在外层加入渐变逻辑。
//
// 端口：
//   I_clk           : 输入时钟（本工程取 HDMI 像素时钟 52.002 MHz）
//   I_rst_n         : 异步低有效复位
//   I_pulse_cycles  : 每周期高电平时间（时钟周期数），如 0.5 ms @52.002 MHz
//                     约 26001 拍，2.5 ms 约 130005 拍
//   O_pwm           : 舵机信号线输出
//
// 参数：
//   CLK_HZ          : 时钟频率，默认 52002000
//   PERIOD_CYCLES   : 20 ms 周期折算的时钟周期数
//   PULSE_W         : 脉冲宽度与周期计数位宽
//========================================================================

module servo_controller #(
    parameter integer CLK_HZ        = 52002000,
    parameter integer PERIOD_CYCLES = CLK_HZ / 50,   // 20 ms
    parameter integer PULSE_W       = 20
)(
    input  wire                  I_clk,
    input  wire                  I_rst_n,
    input  wire [PULSE_W-1:0]    I_pulse_cycles,
    output wire                  O_pwm
);

    reg [PULSE_W-1:0] cnt;
    reg [PULSE_W-1:0] pulse;

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            cnt   <= {PULSE_W{1'b0}};
            pulse <= {PULSE_W{1'b0}};
        end else begin
            cnt <= (cnt == PERIOD_CYCLES-1) ? {PULSE_W{1'b0}} : cnt + 1'b1;
            pulse <= I_pulse_cycles;
        end
    end

    assign O_pwm = (cnt < pulse);

endmodule