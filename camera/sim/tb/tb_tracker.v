//========================================================================
// tb_tracker.v  --  tracker 黄金对照 testbench
// 逐帧送检测质心（I_det_vld -> I_frame_end），输出 rtl_tracker.txt。
// 每帧一行：count present stationary tx ty
// 测试序列与 golden_adv.py 的 frames 完全一致。
//========================================================================
`timescale 1ns/1ps

module tb_tracker;

    parameter COORD_W = 11;

    reg                clk, rst_n;
    reg                det_vld, frame_end;
    reg  [COORD_W-1:0] det_x, det_y;

    wire [COORD_W-1:0] tx, ty;
    wire               present;
    wire [31:0]        count;
    wire [7:0]         stationary;
    wire               updated;

    tracker #(.LINE_X(16), .MATCH_DIST(80), .ON_FRAMES(3), .OFF_FRAMES(3),
              .COORD_W(COORD_W)) u_dut (
        .I_clk(clk), .I_rst_n(rst_n),
        .I_det_vld(det_vld), .I_det_x(det_x), .I_det_y(det_y),
        .I_frame_end(frame_end),
        .O_track_x(tx), .O_track_y(ty), .O_present(present),
        .O_count(count), .O_stationary(stationary), .O_updated(updated)
    );

    integer fout;

    initial clk = 0;
    always #5 clk = ~clk;

    task send_frame(input vld, input [COORD_W-1:0] ix, input [COORD_W-1:0] iy);
        begin
            det_vld = vld; det_x = ix; det_y = iy;
            @(posedge clk);          // det_vld 拍：锁存检测
            det_vld = 0;
            frame_end = 1;
            @(posedge clk);          // frame_end 拍：更新轨迹
            frame_end = 0;
            #1;                       // 读非阻塞锁存结果
            $fwrite(fout, "%0d %0d %0d %0d %0d\n",
                    count, present, stationary, tx, ty);
        end
    endtask

    initial begin
        rst_n = 0; det_vld = 0; frame_end = 0; det_x = 0; det_y = 0;
        fout = $fopen("data/rtl_tracker.txt", "w");

        #20 rst_n = 1;
        #20;

        send_frame(1, 5, 5);
        send_frame(1, 10, 5);
        send_frame(1, 15, 5);
        send_frame(1, 20, 5);   // 跨过 LINE_X=16 -> count=1
        send_frame(1, 20, 5);   // 静止
        send_frame(1, 20, 5);   // 静止
        send_frame(1, 25, 5);
        send_frame(0, 0, 0);    // 丢帧
        send_frame(0, 0, 0);
        send_frame(0, 0, 0);    // 3 帧丢失 -> track 清除

        $fclose(fout);
        $display("tb_tracker done: count=%0d present=%0d", count, present);
        $stop;
    end

endmodule