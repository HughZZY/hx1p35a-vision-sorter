`timescale 1ns/1ps
module pixel_chain #(parameter logic [7:0] THRESHOLD = 8'd50) (
    input logic clk, input logic rst, input logic in_valid, input logic in_sof,
    input logic in_eol, input logic in_eof, input logic [23:0] in_rgb,
    output logic out_valid, output logic out_sof, output logic out_eol,
    output logic out_eof, output logic out_pixel
);
    logic gray_valid, gray_sof, gray_eol, gray_eof;
    logic [7:0] gray;
    rgb_to_gray u_gray (.clk(clk), .rst(rst), .in_valid(in_valid), .in_sof(in_sof), .in_eol(in_eol), .in_eof(in_eof), .in_rgb(in_rgb), .out_valid(gray_valid), .out_sof(gray_sof), .out_eol(gray_eol), .out_eof(gray_eof), .out_gray(gray));
    threshold #(.THRESHOLD(THRESHOLD)) u_threshold (.clk(clk), .rst(rst), .in_valid(gray_valid), .in_sof(gray_sof), .in_eol(gray_eol), .in_eof(gray_eof), .in_gray(gray), .out_valid(out_valid), .out_sof(out_sof), .out_eol(out_eol), .out_eof(out_eof), .out_pixel(out_pixel));
endmodule
