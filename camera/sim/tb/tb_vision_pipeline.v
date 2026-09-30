`timescale 1ns/1ps

module tb_vision_pipeline;
    localparam W = 32, H = 24, N = W*H;
    reg clk, rst_n, de, frame_start, frame_end, color_mode;
    reg [2:0] display_mode;
    reg [10:0] x, y;
    reg [23:0] rgb;
    wire out_de, out_fs, out_fe;
    wire [10:0] ox, oy;
    wire [23:0] out_rgb;
    wire [31:0] area, count;
    wire [10:0] xmin, ymin, xmax, ymax, cx, cy;
    wire feature_valid, present;
    wire [7:0] stationary;
    integer i, f, valid_count, fs_count, fe_count;
    reg [23:0] mem [0:N-1];

    vision_pipeline #(.IMG_W(W), .IMG_H(H), .COORD_W(11)) dut (
        .I_clk(clk), .I_rst_n(rst_n), .I_de(de), .I_frame_start(frame_start),
        .I_frame_end(frame_end), .I_x(x), .I_y(y), .I_rgb(rgb),
        .I_display_mode(display_mode),
        .I_color_mode(color_mode), .I_gray_threshold(8'd100),
        .I_line_x(11'd16), .I_line_en(1'b1), .O_de(out_de),
        .O_frame_start(out_fs), .O_frame_end(out_fe), .O_x(ox), .O_y(oy),
        .O_rgb(out_rgb), .O_area(area), .O_x_min(xmin), .O_y_min(ymin),
        .O_x_max(xmax), .O_y_max(ymax), .O_cx(cx), .O_cy(cy),
        .O_feature_valid(feature_valid), .O_track_present(present),
        .O_count(count), .O_stationary(stationary));

    initial clk = 0;
    always #5 clk = ~clk;

    always @(posedge clk) begin
        if (out_de) begin
            valid_count = valid_count + 1;
            if (ox >= W || oy >= H) $fatal(1, "output coordinate out of range");
            if (out_fs) fs_count = fs_count + 1;
            if (out_fe) fe_count = fe_count + 1;
        end
        if (^out_rgb === 1'bx) $fatal(1, "X on output pixel");
    end

    task send_frame;
        integer k;
        begin
            for (k=0; k<N; k=k+1) begin
                @(negedge clk);
                de = 1; frame_start = (k == 0); frame_end = (k == N-1);
                x = k % W; y = k / W; rgb = mem[k];
            end
            @(negedge clk); de = 0; frame_start = 0; frame_end = 0; rgb = 0;
        end
    endtask

    initial begin
        for (i=0; i<N; i=i+1) begin
            if ((i/W >= 8) && (i/W < 16) && (i%W >= 8) && (i%W < 20))
                mem[i] = 24'hC82828;
            else mem[i] = 24'h202020;
        end
        rst_n=0; de=0; frame_start=0; frame_end=0; color_mode=1;
        display_mode=3'd0;
        x=0; y=0; rgb=0; valid_count=0; fs_count=0; fe_count=0;
        #25 rst_n=1;
        send_frame;
        send_frame;
        repeat (32) @(posedge clk);
        if (valid_count < N) $fatal(1, "pipeline emitted too few valid pixels: %0d", valid_count);
        if (fs_count < 2 || fe_count < 2) $fatal(1, "frame markers missing fs=%0d fe=%0d", fs_count, fe_count);
        $display("tb_vision_pipeline PASS valid=%0d fs=%0d fe=%0d area=%0d", valid_count, fs_count, fe_count, area);
        $finish;
    end
endmodule
