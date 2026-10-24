//========================================================================
// vision_sorter.v -- 颜色分拣控制器
//
// 功能：监控 vision 流水线输出的"按颜色计数"（红/绿/蓝），当被选中的
// 颜色计数发生跳变（表示检测到一件对应颜色工件，且已通过计数线）时，
// 驱动舵机：
//
//   空闲(IDLE)  : 舵机停在通过角度 (PASS_ANGLE)
//   分拣(SORT)  : 舵机转到分拣角度 (SORT_ANGLE)，保持 SORT_HOLD_MS
//   回位(RETURN): 舵机回到通过角度，保持 RETURN_MS 让机械臂完全复位
//
// 计数在 HDMI 像素时钟域内每帧发布一次，因此用"寄存器旧值 !="即可得到
// 上升沿事件，无跨时钟域。SORT 与 RETURN 期间收到的新计数被锁存为
// pending，回到 IDLE 后再执行一轮，避免快速连续来件丢失分拣。
//
// 端口：
//   I_clk            : HDMI 像素时钟 52.002 MHz
//   I_rst_n          : 异步低有效复位
//   I_enable         : 分拣使能（1 有效）
//   I_sort_color     : 分拣目标颜色 01=红 10=绿 11=蓝（与 vision 颜色编码一致）
//   I_red_count      : 红色累计计数（vision_objects 输出）
//   I_green_count    : 绿色累计计数
//   I_blue_count     : 蓝色累计计数
//   O_pulse_cycles   : 目标脉冲宽度（时钟周期数），送 servo_controller
//   O_sorting        : 1=正在执行分拣动作（SORT 或 RETURN）
//   O_sort_count     : 已执行的分拣次数（累计，供显示/调试/验收）
//
// 参数：
//   CLK_HZ        : 时钟频率
//   SORT_COLOR    : 默认分拣颜色 1=红 2=绿 3=蓝
//   PASS_ANGLE    : 通过角度（度），默认 0
//   SORT_ANGLE    : 分拣角度（度），默认 100
//   SORT_HOLD_MS  : 分拣角度保持时间，默认 1200 ms
//   RETURN_MS     : 回位时间，默认 500 ms
//   MIN_PULSE_CYCLES : 0 度对应脉冲（0.5 ms @CLK_HZ）
//   MAX_PULSE_CYCLES : 180 度对应脉冲（2.5 ms @CLK_HZ）
//========================================================================

module vision_sorter #(
    parameter integer CLK_HZ          = 52002000,
    parameter integer SORT_COLOR      = 1,           // 1=red 2=green 3=blue
    parameter integer PASS_ANGLE      = 0,
    parameter integer SORT_ANGLE      = 100,
    parameter integer SORT_HOLD_MS    = 1200,
    parameter integer RETURN_MS       = 500,
    parameter integer MIN_PULSE_CYCLES = CLK_HZ / 2000,  // 0.5 ms
    parameter integer MAX_PULSE_CYCLES = CLK_HZ / 400,   // 2.5 ms
    parameter integer PULSE_W         = 20
)(
    input  wire              I_clk,
    input  wire              I_rst_n,
    input  wire              I_enable,
    input  wire              I_inhibit,
    input  wire [1:0]        I_sort_color,
    input  wire [31:0]       I_red_count,
    input  wire [31:0]       I_green_count,
    input  wire [31:0]       I_blue_count,
    output reg  [PULSE_W-1:0] O_pulse_cycles,
    output reg               O_sorting,
    output reg  [31:0]       O_sort_count,
    output wire [1:0]        O_state
);

    // 角度 -> 脉冲宽度（线性映射）
    localparam integer PULSE_RANGE  = MAX_PULSE_CYCLES - MIN_PULSE_CYCLES;
    localparam integer PASS_PULSE   = MIN_PULSE_CYCLES + PULSE_RANGE * PASS_ANGLE / 180;
    localparam integer SORT_PULSE   = MIN_PULSE_CYCLES + PULSE_RANGE * SORT_ANGLE / 180;
    // 保持/回位时间折算成周期数
    localparam integer HOLD_CYCLES  = (CLK_HZ / 1000) * SORT_HOLD_MS;
    localparam integer RETURN_CYCLES= (CLK_HZ / 1000) * RETURN_MS;

    localparam integer MAX_CYCLES = HOLD_CYCLES > RETURN_CYCLES ? HOLD_CYCLES : RETURN_CYCLES;
    localparam integer CNT_W = MAX_CYCLES > 1 ? $clog2(MAX_CYCLES) : 1;

    reg [1:0] state;
    localparam [1:0] IDLE=2'd0, SORT=2'd1, RETURN=2'd2;
    assign O_state = state;

    reg [CNT_W-1:0] timer;
    reg             pending;
    reg [31:0]      prev_red, prev_green, prev_blue;

    // Each color tracks its own previous count, so switching I_sort_color at
    // runtime cannot fabricate a false edge: only a real increment on the
    // currently selected color asserts count_changed (one cycle wide).
    wire count_changed = I_enable && !I_inhibit &&
        ((I_sort_color==2'd1) ? (I_red_count   != prev_red) :
         (I_sort_color==2'd2) ? (I_green_count != prev_green) :
         (I_sort_color==2'd3) ? (I_blue_count  != prev_blue) : 1'b0);

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            prev_red   <= 32'd0;
            prev_green <= 32'd0;
            prev_blue  <= 32'd0;
        end else begin
            prev_red   <= I_red_count;
            prev_green <= I_green_count;
            prev_blue  <= I_blue_count;
        end
    end

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            state        <= IDLE;
            timer        <= {CNT_W{1'b0}};
            pending      <= 1'b0;
            O_sorting    <= 1'b0;
            O_sort_count <= 32'd0;
            O_pulse_cycles <= PASS_PULSE[PULSE_W-1:0];
        end else begin
            case (state)
                IDLE: begin
                    O_sorting <= 1'b0;
                    if (count_changed) begin
                        O_sorting      <= 1'b1;
                        O_sort_count   <= O_sort_count + 1'b1;
                        O_pulse_cycles <= SORT_PULSE[PULSE_W-1:0];
                        timer          <= HOLD_CYCLES - 1;
                        state          <= SORT;
                    end else begin
                        O_pulse_cycles <= PASS_PULSE[PULSE_W-1:0];
                    end
                end
                SORT: begin
                    // Alarm blocks queued work but lets the active sweep finish.
                    if (I_inhibit || !I_enable) pending <= 1'b0;
                    else if (count_changed) pending <= 1'b1;
                    if (timer == 0) begin
                        O_pulse_cycles <= PASS_PULSE[PULSE_W-1:0];
                        timer          <= RETURN_CYCLES - 1;
                        state          <= RETURN;
                    end else begin
                        timer <= timer - 1'b1;
                    end
                end
                RETURN: begin
                    if (I_inhibit || !I_enable) pending <= 1'b0;
                    else if (count_changed) pending <= 1'b1;
                    if (timer == 0) begin
                        if (I_inhibit || !I_enable) begin
                            pending        <= 1'b0;
                            O_sorting      <= 1'b0;
                            O_pulse_cycles <= PASS_PULSE[PULSE_W-1:0];
                            state          <= IDLE;
                        end else if (pending || count_changed) begin
                            // 立即执行下一轮分拣
                            pending        <= 1'b0;
                            O_sort_count   <= O_sort_count + 1'b1;
                            O_pulse_cycles <= SORT_PULSE[PULSE_W-1:0];
                            timer          <= HOLD_CYCLES - 1;
                            state          <= SORT;
                        end else begin
                            O_sorting      <= 1'b0;
                            O_pulse_cycles <= PASS_PULSE[PULSE_W-1:0];
                            state          <= IDLE;
                        end
                    end else begin
                        timer <= timer - 1'b1;
                    end
                end
                default: begin
                    state        <= IDLE;
                    timer        <= {CNT_W{1'b0}};
                    pending      <= 1'b0;
                    O_sorting    <= 1'b0;
                    O_pulse_cycles <= PASS_PULSE[PULSE_W-1:0];
                end
            endcase
        end
    end

endmodule
