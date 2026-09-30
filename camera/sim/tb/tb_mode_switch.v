`timescale 1ns/1ps

// 按键切换视觉算法的回归 testbench
//
// 覆盖三件事：
//   1. 键 1(next) 与键 0(prev) 能在 5 个算法模式之间循环，并在两端回绕；
//   2. 模式只在帧首生效，帧中间按按键不会改变当前帧（避免半帧混合）；
//   3. 5 种模式都能产出合法像素流，且左下角状态色块颜色与模式一一对应。
//
// 说明：vision_mode_ctrl 复用板卡现有的 key_remove_shakes，其消抖延时为
// 100000 个时钟周期，因此每次按键需要保持约 1e5 拍；仿真里用 repeat 推进。
module tb_mode_switch;

    localparam W = 32;
    localparam H = 24;
    localparam N = W * H;
    localparam COORD_W = 11;
    localparam PIPE_DELAY = 6;

    // 消抖模块内部计数到 100000，多留一些余量
    localparam integer DEBOUNCE_WAIT = 100010;

    reg clk, rst_n;
    reg [3:0] key;
    wire [2:0] ctrl_mode;
    wire [3:0] key_trig;

    // ---- DUT A: 按键与模式循环 ----
    vision_mode_ctrl #(.MODE_MAX(5)) dut_ctrl (
        .I_clk      ( clk       ),
        .I_rst_n    ( rst_n     ),
        .I_key      ( key       ),
        .O_mode     ( ctrl_mode ),
        .O_key_trig ( key_trig  )
    );

    // ---- DUT B: 显示域适配（帧首锁存 + 状态色块）----
    reg de, fs, last, hsync, vsync;
    reg [23:0] rgb_in;
    reg [2:0] mode_in;
    wire        adp_de, adp_fs, adp_last, adp_fe, adp_hsync, adp_vsync, adp_rd_req;
    wire [23:0] adp_rgb;
    wire [31:0] adp_area, adp_count;
    wire        adp_present;

    // 状态色块默认位置按 1024x600 画面设定，本 TB 用 32x24，需要覆盖到画面内
    vision_hdmi_adapter #(
        .IMG_W(W), .IMG_H(H), .COORD_W(COORD_W), .PIPE_DELAY(PIPE_DELAY),
        .STS_X0(8), .STS_Y0(8), .STS_W(32), .STS_H(16)
    ) dut_adp (
        .I_clk          ( clk        ),
        .I_rst_n        ( rst_n      ),
        .I_de           ( de         ),
        .I_frame_start  ( fs         ),
        .I_line_end     ( last       ),
        .I_frame_end    ( last       ),
        .I_hsync        ( hsync      ),
        .I_vsync        ( vsync      ),
        .I_rgb          ( rgb_in     ),
        .I_mode         ( mode_in    ),
        .I_threshold    ( 8'd96      ),
        .O_rd_req       ( adp_rd_req ),
        .O_de           ( adp_de     ),
        .O_frame_start  ( adp_fs     ),
        .O_line_end     ( adp_last   ),
        .O_frame_end    ( adp_fe     ),
        .O_hsync        ( adp_hsync  ),
        .O_vsync        ( adp_vsync  ),
        .O_rgb          ( adp_rgb    ),
        .O_area         ( adp_area   ),
        .O_track_present( adp_present),
        .O_count        ( adp_count  )
    );

    initial clk = 0;
    always #5 clk = ~clk;

    // ---- 输出像素索引与状态色块统计 ----
    reg [15:0] out_idx;
    reg [15:0] patch_hit;
    reg [15:0] out_valid;
    wire [15:0] out_x = out_idx % W;
    wire [15:0] out_y = out_idx / W;
    wire in_patch = (out_x >= 16'd8) && (out_x <= 16'd31) &&
                    (out_y >= 16'd8) && (out_y <= 16'd23);

    reg [23:0] expect_color;
    reg        check_patch;

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_idx     <= 0;
            patch_hit   <= 0;
            out_valid   <= 0;
        end else if (adp_de) begin
            if (adp_fs) begin
                out_idx <= 0;
            end else begin
                out_idx <= out_idx + 1;
            end
            out_valid <= out_valid + 1;
            if (check_patch && in_patch && (adp_rgb == expect_color))
                patch_hit <= patch_hit + 1;
            if (^adp_rgb === 1'bx) $fatal(1, "tb_mode_switch: X on output pixel");
        end
    end

    // ---- 按键激励：保持低电平直到消抖完成 ----
    task press_key(input integer idx);
        begin
            key[idx] = 1'b0;
            repeat (DEBOUNCE_WAIT) @(posedge clk);
            key[idx] = 1'b1;
            repeat (20) @(posedge clk);
        end
    endtask

    // ---- 送一帧固定灰度的像素流 ----
    task send_frame;
        integer k;
        begin
            for (k = 0; k < N; k = k + 1) begin
                @(negedge clk);
                de      = 1'b1;
                fs      = (k == 0);
                last    = ((k % W) == (W - 1));
                rgb_in  = 24'h808080;
            end
            @(negedge clk);
            de = 1'b0; fs = 1'b0; last = 1'b0;
            // 等待流水线排空
            repeat (PIPE_DELAY + 4) @(posedge clk);
        end
    endtask

    // 继续送半帧像素，但不再给出帧起始信号，用于验证帧中间改模式不生效
    task send_half_frame;
        integer k;
        begin
            for (k = 0; k < N/2; k = k + 1) begin
                @(negedge clk);
                de      = 1'b1;
                fs      = 1'b0;
                last    = ((k % W) == (W - 1));
                rgb_in  = 24'h808080;
            end
        end
    endtask

    reg [2:0] expected [0:4];
    integer i;
    integer err;

    initial begin
        err = 0;
        // ---- Part A: 按键循环 ----
        rst_n = 0; key = 4'b1111;
        de = 0; fs = 0; last = 0; hsync = 0; vsync = 0;
        rgb_in = 24'h000000; mode_in = 3'd0;
        check_patch = 1'b0; expect_color = 24'h000000;
        #25 rst_n = 1;
        repeat (10) @(posedge clk);

        if (ctrl_mode !== 3'd0) begin
            $display("tb_mode_switch FAIL: reset mode=%0d, expect 0", ctrl_mode);
            err = err + 1;
        end

        // next: 0 -> 1 -> 2 -> 3 -> 4 -> 0
        expected[0] = 3'd1; expected[1] = 3'd2; expected[2] = 3'd3;
        expected[3] = 3'd4; expected[4] = 3'd0;
        for (i = 0; i < 5; i = i + 1) begin
            press_key(1);
            if (ctrl_mode !== expected[i]) begin
                $display("tb_mode_switch FAIL: next step %0d mode=%0d, expect %0d",
                         i, ctrl_mode, expected[i]);
                err = err + 1;
            end
        end

        // prev: 0 -> 4 -> 3 -> 2 -> 1 -> 0
        expected[0] = 3'd4; expected[1] = 3'd3; expected[2] = 3'd2;
        expected[3] = 3'd1; expected[4] = 3'd0;
        for (i = 0; i < 5; i = i + 1) begin
            press_key(0);
            if (ctrl_mode !== expected[i]) begin
                $display("tb_mode_switch FAIL: prev step %0d mode=%0d, expect %0d",
                         i, ctrl_mode, expected[i]);
                err = err + 1;
            end
        end

        // 预留键不应影响模式
        press_key(2);
        press_key(3);
        if (ctrl_mode !== 3'd0) begin
            $display("tb_mode_switch FAIL: reserved key changed mode to %0d", ctrl_mode);
            err = err + 1;
        end

        // ---- Part B: 帧首锁存 ----
        mode_in = 3'd0;
        send_frame;
        if (dut_adp.mode_r !== 3'd0) begin
            $display("tb_mode_switch FAIL: after frame mode_r=%0d, expect 0", dut_adp.mode_r);
            err = err + 1;
        end

        // 帧中间改模式，当前帧不应受影响
        mode_in = 3'd3;
        send_half_frame;
        if (dut_adp.mode_r !== 3'd0) begin
            $display("tb_mode_switch FAIL: mid-frame switch leaked, mode_r=%0d",
                     dut_adp.mode_r);
            err = err + 1;
        end
        // 下一帧帧首才生效
        send_frame;
        if (dut_adp.mode_r !== 3'd3) begin
            $display("tb_mode_switch FAIL: frame-start latch failed, mode_r=%0d, expect 3",
                     dut_adp.mode_r);
            err = err + 1;
        end

        // ---- Part C: 5 种模式的输出与状态色块 ----
        expected[0] = 3'd0; expected[1] = 3'd1; expected[2] = 3'd2;
        expected[3] = 3'd3; expected[4] = 3'd4;
        for (i = 0; i < 5; i = i + 1) begin
            mode_in = expected[i];
            send_frame;                       // 让模式在帧首生效
            case (expected[i])
                3'd0: expect_color = 24'h00FF00;
                3'd1: expect_color = 24'h0000FF;
                3'd2: expect_color = 24'hFF00FF;
                3'd3: expect_color = 24'hFF0000;
                3'd4: expect_color = 24'hFFFF00;
            endcase
            patch_hit   = 0;
            out_valid   = 0;
            check_patch = 1'b1;
            send_frame;                       // 统计这一帧
            check_patch = 1'b0;
            if (out_valid < N) begin
                $display("tb_mode_switch FAIL: mode %0d emitted %0d valid pixels, expect >= %0d",
                         expected[i], out_valid, N);
                err = err + 1;
            end
            if (patch_hit < 50) begin
                $display("tb_mode_switch FAIL: mode %0d status patch hits %0d, expect >= 50",
                         expected[i], patch_hit);
                err = err + 1;
            end
        end

        if (err != 0) $fatal(1, "tb_mode_switch FAILED with %0d error(s)", err);
        $display("tb_mode_switch PASS modes=5 debounce=%0d", DEBOUNCE_WAIT);
        $finish;
    end

endmodule
