// Lightweight frame statistics for the fixed Color inspection view.
// Counts one object per color after a small streaming area/run filter. The
// filter is deliberately bounded: this is an inspection preview, while the
// full connected-component tracker remains the competition path.
module color_preview_stats #(
    parameter integer IMG_W = 1024,
    parameter integer IMG_H = 600,
    parameter integer COUNT_X = (IMG_W*4)/5,
    parameter integer EDGE_MIN_Y = IMG_H/2,
    parameter integer BLACK_MAX = 65,
    parameter integer WHITE_MIN = 120,
    parameter integer OBJECT_MIN_Y = IMG_H/4,
    parameter integer OBJECT_MAX_Y = (IMG_H*3)/4,
    parameter integer MIN_AREA = 2500,
    parameter integer MIN_WIDTH = 40,
    parameter integer MIN_HEIGHT = 25,
    parameter integer MIN_RUN = 20,
    parameter integer EDGE_MIN_SCORE = 2
)(
    input  wire        I_clk,
    input  wire        I_rst_n,
    input  wire        I_frame_user,
    input  wire        I_line_last,
    input  wire        I_de,
    input  wire [11:0] I_x,
    input  wire [11:0] I_y,
    input  wire [23:0] I_rgb,
    output reg  [11:0] O_red_count,
    output reg  [11:0] O_green_count,
    output reg  [11:0] O_blue_count,
    output reg         O_red_valid,
    output reg         O_green_valid,
    output reg         O_blue_valid,
    output reg  [11:0] O_red_x_min,
    output reg  [11:0] O_red_y_min,
    output reg  [11:0] O_red_x_max,
    output reg  [11:0] O_red_y_max,
    output reg  [11:0] O_green_x_min,
    output reg  [11:0] O_green_y_min,
    output reg  [11:0] O_green_x_max,
    output reg  [11:0] O_green_y_max,
    output reg  [11:0] O_blue_x_min,
    output reg  [11:0] O_blue_y_min,
    output reg  [11:0] O_blue_x_max,
    output reg  [11:0] O_blue_y_max,
    output reg  [11:0] O_belt_y,
    output reg         O_belt_valid
);

    wire [8:0] r9 = {1'b0,I_rgb[23:16]};
    wire [8:0] g9 = {1'b0,I_rgb[15:8]};
    wire [8:0] b9 = {1'b0,I_rgb[7:0]};
    // Keep the statistics aligned with the BALANCED Color preview preset.
    wire is_red   = (r9 > g9 + 9'd40) && (r9 > b9 + 9'd40);
    wire is_green = (g9 > r9 + 9'd30) && (g9 > b9 + 9'd30) && !is_red;
    wire is_blue  = (b9 > r9 + 9'd40) && (b9 > g9 + 9'd30) && !is_red && !is_green;

    wire [9:0] luma_sum = {2'b0,I_rgb[23:16]} +
                          ({2'b0,I_rgb[15:8]} << 1) +
                          {2'b0,I_rgb[7:0]};
    wire [7:0] luma = luma_sum[9:2];

    // The edge is vertical in the image scan: compare adjacent rows at five
    // fixed x positions. This prevents a horizontal texture change from being
    // mistaken for the conveyor boundary.
    reg [7:0] previous_sample [0:4];
    wire sample0 = I_x == IMG_W/10;
    wire sample1 = I_x == (IMG_W*3)/10;
    wire sample2 = I_x == IMG_W/2;
    wire sample3 = I_x == (IMG_W*7)/10;
    wire sample4 = I_x == (IMG_W*9)/10;
    wire edge_region = I_de && I_y >= EDGE_MIN_Y && I_y < IMG_H;
    wire [7:0] edge_previous = sample0 ? previous_sample[0] :
                                sample1 ? previous_sample[1] :
                                sample2 ? previous_sample[2] :
                                sample3 ? previous_sample[3] : previous_sample[4];
    wire edge_hit = edge_region &&
                    ((sample0 || sample1 || sample2 || sample3 || sample4) &&
                     ((luma <= BLACK_MAX && edge_previous >= WHITE_MIN) ||
                      (luma >= WHITE_MIN && edge_previous <= BLACK_MAX)));

    reg       red_line_seen, green_line_seen, blue_line_seen;
    reg       red_counted_latch, green_counted_latch, blue_counted_latch;
    reg [19:0] red_area, green_area, blue_area;
    reg [11:0] red_x_min, red_y_min, red_x_max, red_y_max;
    reg [11:0] green_x_min, green_y_min, green_x_max, green_y_max;
    reg [11:0] blue_x_min, blue_y_min, blue_x_max, blue_y_max;
    reg [11:0] red_run, green_run, blue_run;
    reg [11:0] red_max_run, green_max_run, blue_max_run;
    reg [7:0] edge_score, edge_max;
    reg [11:0] edge_candidate_y;
    reg        edge_candidate_valid;

    function [11:0] bcd_inc;
        input [11:0] value;
        begin
            if (value == 12'h999)
                bcd_inc = value;
            else if (value[3:0] != 4'd9)
                bcd_inc = {value[11:4], value[3:0] + 4'd1};
            else if (value[7:4] != 4'd9)
                bcd_inc = {value[11:8], value[7:4] + 4'd1, 4'd0};
            else
                bcd_inc = {value[11:8] + 4'd1, 8'd0};
        end
    endfunction

    wire object_row = I_de && I_y >= OBJECT_MIN_Y && I_y < OBJECT_MAX_Y;
    wire red_pixel = object_row && is_red && luma >= 8'd32;
    wire green_pixel = object_row && is_green && luma >= 8'd32;
    wire blue_pixel = object_row && is_blue && luma >= 8'd32;
    wire [12:0] red_width = red_x_max >= red_x_min ? red_x_max-red_x_min+1'b1 : 13'd0;
    wire [12:0] green_width = green_x_max >= green_x_min ? green_x_max-green_x_min+1'b1 : 13'd0;
    wire [12:0] blue_width = blue_x_max >= blue_x_min ? blue_x_max-blue_x_min+1'b1 : 13'd0;
    wire [12:0] red_height = red_y_max >= red_y_min ? red_y_max-red_y_min+1'b1 : 13'd0;
    wire [12:0] green_height = green_y_max >= green_y_min ? green_y_max-green_y_min+1'b1 : 13'd0;
    wire [12:0] blue_height = blue_y_max >= blue_y_min ? blue_y_max-blue_y_min+1'b1 : 13'd0;
    wire red_work_valid = red_area >= MIN_AREA && red_width >= MIN_WIDTH &&
                          red_height >= MIN_HEIGHT && red_max_run >= MIN_RUN;
    wire green_work_valid = green_area >= MIN_AREA && green_width >= MIN_WIDTH &&
                            green_height >= MIN_HEIGHT && green_max_run >= MIN_RUN;
    wire blue_work_valid = blue_area >= MIN_AREA && blue_width >= MIN_WIDTH &&
                           blue_height >= MIN_HEIGHT && blue_max_run >= MIN_RUN;
    wire red_work_line = red_work_valid && red_x_min <= COUNT_X && red_x_max >= COUNT_X;
    wire green_work_line = green_work_valid && green_x_min <= COUNT_X && green_x_max >= COUNT_X;
    wire blue_work_line = blue_work_valid && blue_x_min <= COUNT_X && blue_x_max >= COUNT_X;

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            O_red_count <= 12'h000;
            O_green_count <= 12'h000;
            O_blue_count <= 12'h000;
            O_red_valid <= 1'b0;
            O_green_valid <= 1'b0;
            O_blue_valid <= 1'b0;
            O_red_x_min <= 0; O_red_y_min <= 0; O_red_x_max <= 0; O_red_y_max <= 0;
            O_green_x_min <= 0; O_green_y_min <= 0; O_green_x_max <= 0; O_green_y_max <= 0;
            O_blue_x_min <= 0; O_blue_y_min <= 0; O_blue_x_max <= 0; O_blue_y_max <= 0;
            O_belt_y <= 12'd0;
            O_belt_valid <= 1'b0;
            red_line_seen <= 1'b0;
            green_line_seen <= 1'b0;
            blue_line_seen <= 1'b0;
            red_counted_latch <= 1'b0;
            green_counted_latch <= 1'b0;
            blue_counted_latch <= 1'b0;
            red_area <= 0; green_area <= 0; blue_area <= 0;
            red_x_min <= IMG_W; red_y_min <= IMG_H; red_x_max <= 0; red_y_max <= 0;
            green_x_min <= IMG_W; green_y_min <= IMG_H; green_x_max <= 0; green_y_max <= 0;
            blue_x_min <= IMG_W; blue_y_min <= IMG_H; blue_x_max <= 0; blue_y_max <= 0;
            red_run <= 0; green_run <= 0; blue_run <= 0;
            red_max_run <= 0; green_max_run <= 0; blue_max_run <= 0;
            edge_score <= 8'd0;
            edge_max <= 8'd0;
            edge_candidate_y <= 12'd0;
            edge_candidate_valid <= 1'b0;
            previous_sample[0] <= 0; previous_sample[1] <= 0; previous_sample[2] <= 0;
            previous_sample[3] <= 0; previous_sample[4] <= 0;
        end
        else begin
            // Commit the previous frame's line events and belt edge at the
            // next frame boundary. The display therefore stays stable for a
            // complete frame even while the next frame is being measured.
            if (I_frame_user) begin
                O_red_valid <= red_work_valid;
                O_green_valid <= green_work_valid;
                O_blue_valid <= blue_work_valid;
                O_red_x_min <= red_x_min; O_red_y_min <= red_y_min;
                O_red_x_max <= red_x_max; O_red_y_max <= red_y_max;
                O_green_x_min <= green_x_min; O_green_y_min <= green_y_min;
                O_green_x_max <= green_x_max; O_green_y_max <= green_y_max;
                O_blue_x_min <= blue_x_min; O_blue_y_min <= blue_y_min;
                O_blue_x_max <= blue_x_max; O_blue_y_max <= blue_y_max;

                // A valid rectangle crossing the line counts once. The latch
                // is released only after a complete frame without that object.
                red_line_seen <= red_work_line;
                green_line_seen <= green_work_line;
                blue_line_seen <= blue_work_line;
                if (!red_work_line) red_counted_latch <= 1'b0;
                else if (!red_counted_latch) begin O_red_count <= bcd_inc(O_red_count); red_counted_latch <= 1'b1; end
                if (!green_work_line) green_counted_latch <= 1'b0;
                else if (!green_counted_latch) begin O_green_count <= bcd_inc(O_green_count); green_counted_latch <= 1'b1; end
                if (!blue_work_line) blue_counted_latch <= 1'b0;
                else if (!blue_counted_latch) begin O_blue_count <= bcd_inc(O_blue_count); blue_counted_latch <= 1'b1; end

                red_area <= 0; green_area <= 0; blue_area <= 0;
                red_x_min <= IMG_W; red_y_min <= IMG_H; red_x_max <= 0; red_y_max <= 0;
                green_x_min <= IMG_W; green_y_min <= IMG_H; green_x_max <= 0; green_y_max <= 0;
                blue_x_min <= IMG_W; blue_y_min <= IMG_H; blue_x_max <= 0; blue_y_max <= 0;
                red_run <= 0; green_run <= 0; blue_run <= 0;
                red_max_run <= 0; green_max_run <= 0; blue_max_run <= 0;
                if (edge_candidate_valid) begin
                    O_belt_y <= edge_candidate_y;
                    O_belt_valid <= 1'b1;
                end
                edge_score <= 8'd0;
                edge_max <= 8'd0;
                edge_candidate_y <= 12'd0;
                edge_candidate_valid <= 1'b0;
            end

            if (I_de && I_x < IMG_W) begin
                if (red_pixel) begin
                    if (red_area != 20'hfffff) red_area <= red_area + 1'b1;
                    if (I_x < red_x_min) red_x_min <= I_x; if (I_x > red_x_max) red_x_max <= I_x;
                    if (I_y < red_y_min) red_y_min <= I_y; if (I_y > red_y_max) red_y_max <= I_y;
                    red_run <= I_line_last ? 0 : red_run + 1'b1;
                    if (red_run + 1'b1 > red_max_run) red_max_run <= red_run + 1'b1;
                end else red_run <= 0;
                if (green_pixel) begin
                    if (green_area != 20'hfffff) green_area <= green_area + 1'b1;
                    if (I_x < green_x_min) green_x_min <= I_x; if (I_x > green_x_max) green_x_max <= I_x;
                    if (I_y < green_y_min) green_y_min <= I_y; if (I_y > green_y_max) green_y_max <= I_y;
                    green_run <= I_line_last ? 0 : green_run + 1'b1;
                    if (green_run + 1'b1 > green_max_run) green_max_run <= green_run + 1'b1;
                end else green_run <= 0;
                if (blue_pixel) begin
                    if (blue_area != 20'hfffff) blue_area <= blue_area + 1'b1;
                    if (I_x < blue_x_min) blue_x_min <= I_x; if (I_x > blue_x_max) blue_x_max <= I_x;
                    if (I_y < blue_y_min) blue_y_min <= I_y; if (I_y > blue_y_max) blue_y_max <= I_y;
                    blue_run <= I_line_last ? 0 : blue_run + 1'b1;
                    if (blue_run + 1'b1 > blue_max_run) blue_max_run <= blue_run + 1'b1;
                end else blue_run <= 0;

                if (I_y >= EDGE_MIN_Y) begin
                    if (sample0) previous_sample[0] <= luma;
                    if (sample1) previous_sample[1] <= luma;
                    if (sample2) previous_sample[2] <= luma;
                    if (sample3) previous_sample[3] <= luma;
                    if (sample4) previous_sample[4] <= luma;
                    if (edge_hit && edge_score != 8'hff)
                        edge_score <= edge_score + 1'b1;
                    if (I_line_last) begin
                        if (edge_score + (edge_hit ? 1'b1 : 1'b0) >= EDGE_MIN_SCORE &&
                            edge_score + (edge_hit ? 1'b1 : 1'b0) > edge_max) begin
                            edge_max <= edge_score + (edge_hit ? 1'b1 : 1'b0);
                            edge_candidate_y <= I_y;
                            edge_candidate_valid <= 1'b1;
                        end
                        edge_score <= 8'd0;
                    end
                end
            end
        end
    end
endmodule
