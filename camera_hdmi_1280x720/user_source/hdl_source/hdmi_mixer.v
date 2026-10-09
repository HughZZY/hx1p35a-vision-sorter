module hdmi_mixer #(
    parameter H_OFFSET = 128,
    parameter V_OFFSET = 60,
    parameter IMG_WIDTH = 1024,
    parameter IMG_HEIGHT = 600,
    parameter integer DEBUG_MODE = 0
)(
    input wire        I_clk,
    input wire        I_rst_n,

    input wire        I_video_vsync,
    input wire        I_video_hsync,
    input wire        I_video_de,
    input wire        I_video_user,
    input wire        I_video_last,
    input wire        I_video_rd_req,
    input wire        I_output_de,
    input wire        I_output_user,
    input wire        I_output_last,

    input wire[3:0]   I_debug_status,
    input wire[2:0]   I_mode,
    input wire[1:0]   I_algorithm,
    input wire        I_invert,
    input wire        I_scharr,
    input wire        I_edge_binary,

    output wire       O_video_rd_en,
    input wire[23:0]  I_video_rd_data,

    output reg        O_hdmi_vsync,
    output reg        O_hdmi_hsync,
    output reg        O_hdmi_de,
    output reg[23:0]  O_hdmi_data
);

    reg        S_video_vsync_1d;
    reg        S_video_vsync_2d;
    reg        S_video_hsync_1d;
    reg        S_video_hsync_2d;
    reg        S_video_de_1d;
    reg        S_video_de_2d;
    reg        S_window_de_1d;
    reg        S_window_de_2d;
    reg [23:0] S_video_data_1d;
    reg [23:0] S_video_data_2d;
    reg [11:0] S_x_1d;
    reg [11:0] S_x_2d;
    reg [11:0] S_y_1d;
    reg [11:0] S_y_2d;
    reg [2:0]  S_mode_frame;
    reg [1:0]  S_algorithm_frame;
    reg        S_invert_frame;
    reg        S_scharr_frame;
    reg        S_edge_binary_frame;
    reg [11:0] S_x;
    reg [11:0] S_y;

    wire [23:0] S_preview_rgb;
    wire [11:0] S_red_count;
    wire [11:0] S_green_count;
    wire [11:0] S_blue_count;
    wire        S_red_valid, S_green_valid, S_blue_valid;
    wire [11:0] S_red_x_min, S_red_y_min, S_red_x_max, S_red_y_max;
    wire [11:0] S_green_x_min, S_green_y_min, S_green_x_max, S_green_y_max;
    wire [11:0] S_blue_x_min, S_blue_y_min, S_blue_x_max, S_blue_y_max;
    wire [11:0] S_belt_y;
    wire        S_belt_valid;
    color_preview_stats #(.IMG_W(IMG_WIDTH),.IMG_H(IMG_HEIGHT)) u_color_preview_stats(
        .I_clk         ( I_clk          ),
        .I_rst_n       ( I_rst_n        ),
        .I_frame_user  ( S_window_de_2d && (S_x_2d == 12'd0) && (S_y_2d == 12'd0) ),
        .I_line_last   ( S_window_de_2d && (S_x_2d == IMG_WIDTH-1) ),
        .I_de          ( S_window_de_2d ),
        .I_x           ( S_x_2d         ),
        .I_y           ( S_y_2d         ),
        .I_rgb         ( S_video_data_2d),
        .O_red_count   ( S_red_count    ),
        .O_green_count ( S_green_count  ),
        .O_blue_count  ( S_blue_count   ),
        .O_red_valid   ( S_red_valid    ),
        .O_green_valid ( S_green_valid  ),
        .O_blue_valid  ( S_blue_valid   ),
        .O_red_x_min   ( S_red_x_min    ), .O_red_y_min ( S_red_y_min ),
        .O_red_x_max   ( S_red_x_max    ), .O_red_y_max ( S_red_y_max ),
        .O_green_x_min ( S_green_x_min  ), .O_green_y_min ( S_green_y_min ),
        .O_green_x_max ( S_green_x_max  ), .O_green_y_max ( S_green_y_max ),
        .O_blue_x_min  ( S_blue_x_min   ), .O_blue_y_min ( S_blue_y_min ),
        .O_blue_x_max  ( S_blue_x_max   ), .O_blue_y_max ( S_blue_y_max ),
        .O_belt_y      ( S_belt_y       ),
        .O_belt_valid  ( S_belt_valid   )
    );
    color_preview_osd #(.IMG_W(IMG_WIDTH),.IMG_H(IMG_HEIGHT)) u_color_preview_osd(
        .I_rgb          ( S_video_data_2d     ),
        .I_x            ( S_x_2d              ),
        .I_y            ( S_y_2d              ),
        .I_window_de    ( S_window_de_2d      ),
        .I_mode         ( S_mode_frame        ),
        .I_algorithm    ( S_algorithm_frame   ),
        .I_invert       ( S_invert_frame      ),
        .I_scharr       ( S_scharr_frame      ),
        .I_edge_binary  ( S_edge_binary_frame ),
        .I_red_count    ( S_red_count        ),
        .I_green_count  ( S_green_count      ),
        .I_blue_count   ( S_blue_count       ),
        .I_red_valid    ( S_red_valid        ),
        .I_green_valid  ( S_green_valid      ),
        .I_blue_valid   ( S_blue_valid       ),
        .I_red_x_min    ( S_red_x_min        ), .I_red_y_min ( S_red_y_min ),
        .I_red_x_max    ( S_red_x_max        ), .I_red_y_max ( S_red_y_max ),
        .I_green_x_min  ( S_green_x_min      ), .I_green_y_min ( S_green_y_min ),
        .I_green_x_max  ( S_green_x_max      ), .I_green_y_max ( S_green_y_max ),
        .I_blue_x_min   ( S_blue_x_min       ), .I_blue_y_min ( S_blue_y_min ),
        .I_blue_x_max   ( S_blue_x_max       ), .I_blue_y_max ( S_blue_y_max ),
        .I_belt_y       ( S_belt_y           ),
        .I_belt_valid   ( S_belt_valid       ),
        .O_rgb          ( S_preview_rgb       )
    );

    assign O_video_rd_en = I_video_rd_req;

    always @(posedge I_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin
            S_x <= 12'd0;
            S_y <= 12'd0;
        end
        else if(I_video_user) begin
            S_x <= 12'd0;
            S_y <= 12'd0;
        end
        else if(I_video_de) begin
            if(I_video_last) begin
                S_x <= 12'd0;
                S_y <= S_y + 12'd1;
            end
            else begin
                S_x <= S_x + 12'd1;
            end
        end
    end

    always @(posedge I_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin
            S_video_vsync_1d <= 1'b0;
            S_video_vsync_2d <= 1'b0;
            S_video_hsync_1d <= 1'b0;
            S_video_hsync_2d <= 1'b0;
            S_video_de_1d    <= 1'b0;
            S_video_de_2d    <= 1'b0;
            S_window_de_1d   <= 1'b0;
            S_window_de_2d   <= 1'b0;
            O_hdmi_vsync     <= 1'b0;
            O_hdmi_hsync     <= 1'b0;
            O_hdmi_de        <= 1'b0;
            O_hdmi_data      <= 24'd0;
            S_x_1d           <= 12'd0;
            S_x_2d           <= 12'd0;
            S_y_1d           <= 12'd0;
            S_y_2d           <= 12'd0;
            S_mode_frame     <= 3'd0;
            S_algorithm_frame <= 2'd0;
            S_invert_frame   <= 1'b0;
            S_scharr_frame   <= 1'b1;
            S_edge_binary_frame <= 1'b1;
        end
        else begin
            S_video_vsync_1d <= I_video_vsync;
            S_video_vsync_2d <= S_video_vsync_1d;
            O_hdmi_vsync     <= S_video_vsync_2d;

            S_video_hsync_1d <= I_video_hsync;
            S_video_hsync_2d <= S_video_hsync_1d;
            O_hdmi_hsync     <= S_video_hsync_2d;

            S_video_de_1d    <= I_output_de;
            S_video_de_2d    <= S_video_de_1d;
            S_window_de_1d   <= I_video_de;
            S_window_de_2d   <= S_window_de_1d;
            O_hdmi_de        <= S_video_de_2d;
            S_video_data_1d  <= I_video_rd_data;
            S_video_data_2d  <= S_video_data_1d;
            S_x_1d           <= S_x;
            S_x_2d           <= S_x_1d;
            S_y_1d           <= S_y;
            S_y_2d           <= S_y_1d;
            if(I_video_user) begin
                S_mode_frame        <= I_mode;
                S_algorithm_frame   <= I_algorithm;
                S_invert_frame      <= I_invert;
                S_scharr_frame      <= I_scharr;
                S_edge_binary_frame <= I_edge_binary;
            end

            if(DEBUG_MODE == 1) begin
                if(S_video_de_2d) begin
                    if(S_x < 12'd128)
                        O_hdmi_data <= 24'hff0000;
                    else if(S_x < 12'd256)
                        O_hdmi_data <= 24'h00ff00;
                    else if(S_x < 12'd384)
                        O_hdmi_data <= 24'h0000ff;
                    else if(S_x < 12'd512)
                        O_hdmi_data <= 24'hffff00;
                    else if(S_x < 12'd640)
                        O_hdmi_data <= 24'h00ffff;
                    else if(S_x < 12'd768)
                        O_hdmi_data <= 24'hff00ff;
                    else if(S_x < 12'd896)
                        O_hdmi_data <= 24'hffffff;
                    else
                        O_hdmi_data <= 24'h202020;
                end
                else begin
                    O_hdmi_data <= 24'd0;
                end
            end
            else if(DEBUG_MODE == 2) begin
                if(S_video_de_2d) begin
                    case (I_debug_status)
                        4'b0000: O_hdmi_data <= 24'h000000;
                        4'b0001: O_hdmi_data <= 24'hff0000;
                        4'b0011: O_hdmi_data <= 24'hffff00;
                        4'b0111: O_hdmi_data <= 24'h00ff00;
                        4'b1111: O_hdmi_data <= I_video_rd_data;
                        default: O_hdmi_data <= 24'h0000ff;
                    endcase
                end
                else begin
                    O_hdmi_data <= 24'd0;
                end
            end
            else if(DEBUG_MODE == 3) begin
                if(S_video_de_2d) begin
                    if(S_x < 12'd256)
                        O_hdmi_data <= I_debug_status[0] ? 24'hff8000 : 24'h201000;
                    else if(S_x < 12'd512)
                        O_hdmi_data <= I_debug_status[1] ? 24'hffff00 : 24'h202000;
                    else if(S_x < 12'd768)
                        O_hdmi_data <= I_debug_status[2] ? 24'hff0000 : 24'h200000;
                    else
                        O_hdmi_data <= I_debug_status[3] ? 24'h00ffff : 24'h002020;
                end
                else begin
                    O_hdmi_data <= 24'd0;
                end
            end
            else begin
                O_hdmi_data <= S_preview_rgb;
            end
        end
    end

endmodule
