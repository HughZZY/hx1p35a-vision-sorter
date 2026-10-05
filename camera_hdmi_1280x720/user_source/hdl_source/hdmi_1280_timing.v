`timescale 1ns / 1ns

// 1280x720 timing with a centered 1024x600 image window.
// Coordinates are zero based and all timing signals are synchronous to I_clk.
module hdmi_1280_timing #(
    parameter integer H_ACTIVE = 1280,
    parameter integer H_TOTAL = 1650,
    parameter integer H_SYNC_START = 1390,
    parameter integer H_SYNC_END = 1430,
    parameter integer V_ACTIVE = 720,
    parameter integer V_TOTAL = 750,
    parameter integer V_SYNC_START = 725,
    parameter integer V_SYNC_END = 730,
    parameter integer H_OFFSET = 128,
    parameter integer V_OFFSET = 60,
    parameter integer IMG_W = 1024,
    parameter integer IMG_H = 600
)(
    input wire I_clk,
    input wire I_rst_n,
    output wire O_vsync,
    output wire O_hsync,
    output wire O_de,
    output wire O_user,
    output wire O_last,
    output wire O_window_de,
    output wire O_window_user,
    output wire O_window_last
);
    reg [11:0] hcnt;
    reg [11:0] vcnt;
    wire active = (hcnt < H_ACTIVE) && (vcnt < V_ACTIVE);
    wire window = active && (hcnt >= H_OFFSET) && (hcnt < H_OFFSET + IMG_W) &&
                  (vcnt >= V_OFFSET) && (vcnt < V_OFFSET + IMG_H);

    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin
            hcnt <= 0;
            vcnt <= 0;
        end else if (hcnt == H_TOTAL - 1) begin
            hcnt <= 0;
            vcnt <= (vcnt == V_TOTAL - 1) ? 0 : vcnt + 1'b1;
        end else begin
            hcnt <= hcnt + 1'b1;
        end
    end

    assign O_hsync = (hcnt >= H_SYNC_START) && (hcnt < H_SYNC_END);
    assign O_vsync = (vcnt >= V_SYNC_START) && (vcnt < V_SYNC_END);
    assign O_de = active;
    assign O_user = active && (hcnt == 0) && (vcnt == 0);
    assign O_last = active && (hcnt == H_ACTIVE - 1);
    assign O_window_de = window;
    assign O_window_user = window && (hcnt == H_OFFSET) && (vcnt == V_OFFSET);
    assign O_window_last = window && (hcnt == H_OFFSET + IMG_W - 1);
endmodule
