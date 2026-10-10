//========================================================================
// tracker.v  --  单目标质心跟踪 + 检测线计数（对齐 OpenCV tracking.py 简化）
//
// 对齐 Project/OpenCV/tracking.py 的核心思想：把每帧检测到的目标质心关联到
// 轨迹，维护位置、丢失帧数，目标跨越检测线时计数一次，以连续命中/丢失
// 帧数对状态消抖（StreakGate）。
//
// 本模块为"每 ROI / 每颜色一个目标"的单轨迹跟踪器（多目标时上层按分区
// 分别实例化，这也与 OpenCV 参考模型的固定槽位思路一致），保证可综合、
// 行为确定性。
//
// 帧级接口：
//   - 帧内检测阶段用 I_det_vld/I_det_x/I_det_y 送入本帧检测到的质心
//     （可多次送入，最后一次为最终质心；本模块只保留最近一次）。
//   - I_frame_end 时：更新轨迹、消抖、越线计数，O_updated 脉冲。
// 输出：
//   O_track_x/O_track_y : 当前轨迹质心
//   O_present           : 轨迹存活（消抖后）
//   O_count             : 越线累计
//   O_stationary        : 静止帧数（供堵塞判断）
//========================================================================

module tracker #(
    parameter integer LINE_X    = 512,   // 检测线 x 坐标
    parameter integer MATCH_DIST = 80,   // 失联判定半径（曼哈顿）
    parameter integer ON_FRAMES  = 3,    // 连续命中几帧确认（StreakGate.on_frames）
    parameter integer OFF_FRAMES = 3,    // 连续丢失几帧清除（StreakGate.off_frames）
    parameter integer COORD_W    = 11
)(
    input  wire I_clk,
    input  wire I_rst_n,
    // 检测输入（本帧质心，I_det_vld 个）
    input  wire I_det_vld,
    input  wire [COORD_W-1:0] I_det_x,
    input  wire [COORD_W-1:0] I_det_y,
    input  wire I_frame_end,

    output reg  [COORD_W-1:0] O_track_x,
    output reg  [COORD_W-1:0] O_track_y,
    output reg  O_present,
    output reg  [31:0]        O_count,
    output reg  [7:0]         O_stationary,
    output reg  O_updated
);

    // 本帧最近一次检测
    reg                det_valid;
    reg [COORD_W-1:0]  det_x, det_y;

    // 轨迹状态
    reg                track_valid;
    reg [COORD_W-1:0]  trk_x, trk_y, trk_px;
    reg [7:0]          hits, misses;
    reg [7:0]          stationary;

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            det_valid <= 0; det_x <= 0; det_y <= 0;
            track_valid <= 0; trk_x <= 0; trk_y <= 0; trk_px <= 0;
            hits <= 0; misses <= 0; stationary <= 0;
            O_track_x <= 0; O_track_y <= 0; O_present <= 0;
            O_count <= 0; O_stationary <= 0; O_updated <= 0;
        end
        else if (I_det_vld) begin
            // 记录本帧检测（保留最近一次）
            det_valid <= 1;
            det_x <= I_det_x;
            det_y <= I_det_y;
        end
        else if (I_frame_end) begin
            if (det_valid) begin
                // 有检测
                if (track_valid) begin
                    // 判断静止
                    if (trk_x == det_x && trk_y == det_y)
                        stationary <= stationary + 1;
                    else
                        stationary <= 0;
                    // 越线判断
                    if (trk_px < LINE_X && det_x >= LINE_X)
                        O_count <= O_count + 1;
                end
                trk_px <= det_x;
                trk_x <= det_x;
                trk_y <= det_y;
                hits <= hits + 1;
                misses <= 0;
                if (hits + 1 >= ON_FRAMES)
                    track_valid <= 1;
            end
            else begin
                // 无检测
                hits <= 0;
                misses <= misses + 1;
                if (misses + 1 >= OFF_FRAMES)
                    track_valid <= 0;
            end
            // 输出
            O_track_x   <= trk_x;
            O_track_y   <= trk_y;
            O_present   <= track_valid;
            O_stationary <= stationary;
            O_updated   <= 1;
            det_valid   <= 0;
        end
        else begin
            O_updated <= 0;
        end
    end

endmodule