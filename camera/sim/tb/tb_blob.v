//========================================================================
// tb_blob.v  --  blob_feature 黄金对照 testbench
// 读入 input_binary.hex，逐像素驱动掩码 + 坐标，帧末锁存统计，
// 输出 rtl_blob.txt（area x_min y_min x_max y_max cx cy）。
//========================================================================
`timescale 1ns/1ps

module tb_blob;

    parameter IMG_W    = 32;
    parameter IMG_H    = 24;
    parameter N        = IMG_W * IMG_H;
    parameter COORD_W  = 11;
    parameter PIX_W    = 32;

    reg                      clk, rst_n, de;
    reg                      mask, frame_start, frame_end;
    reg  [COORD_W-1:0]       x, y;

    wire [PIX_W-1:0]         area;
    wire [COORD_W-1:0]       x_min, y_min, x_max, y_max, cx, cy;
    wire                     valid;

    blob_feature #(.IMG_W(IMG_W), .IMG_H(IMG_H),
                   .PIX_W(PIX_W), .COORD_W(COORD_W)) u_dut (
        .I_clk(clk), .I_rst_n(rst_n), .I_de(de), .I_mask(mask),
        .I_x(x), .I_y(y),
        .I_frame_end(frame_end), .I_frame_start(frame_start),
        .O_area(area), .O_x_min(x_min), .O_y_min(y_min),
        .O_x_max(x_max), .O_y_max(y_max),
        .O_cx(cx), .O_cy(cy), .O_valid(valid)
    );

    reg [0:0]  mem [0:N-1];
    integer    fout, i;

    initial clk = 0;
    always #5 clk = ~clk;

    initial begin
        rst_n = 0; de = 0; mask = 0;
        frame_start = 0; frame_end = 0; x = 0; y = 0;
        $readmemh("data/input_binary.hex", mem);
        fout = $fopen("data/rtl_blob.txt", "w");

        #20 rst_n = 1;
        #20;

        // frame_start 脉冲清零累加器
        frame_start = 1; @(posedge clk); frame_start = 0;

        // 逐像素送掩码 + 坐标
        de = 1;
        for (i = 0; i < N; i = i + 1) begin
            x = i % IMG_W;
            y = i / IMG_W;
            mask = mem[i][0];
            @(posedge clk);
        end
        de = 0;

        // frame_end 脉冲锁存统计
        frame_end = 1; @(posedge clk); frame_end = 0;
        #1;
        $fwrite(fout, "%0d %0d %0d %0d %0d %0d %0d\n",
                area, x_min, y_min, x_max, y_max, cx, cy);
        $fclose(fout);
        $display("tb_blob done: area=%0d bbox=(%0d,%0d)-(%0d,%0d) c=(%0d,%0d) valid=%0d",
                 area, x_min, y_min, x_max, y_max, cx, cy, valid);
        $stop;
    end

endmodule