// Low-resource HDMI inspection view for color tuning.
// The module is purely per-pixel; it does not contain frame buffers,
// morphology, connected components, or long arithmetic pipelines.
module color_preview_osd #(
    parameter integer IMG_W = 1024,
    parameter integer IMG_H = 600
)(
    input  wire [23:0] I_rgb,
    input  wire [11:0] I_x,
    input  wire [11:0] I_y,
    input  wire        I_window_de,
    input  wire [2:0]  I_mode,
    input  wire [1:0]  I_algorithm,
    input  wire        I_invert,
    input  wire        I_scharr,
    input  wire        I_edge_binary,
    input  wire [11:0] I_red_count,
    input  wire [11:0] I_green_count,
    input  wire [11:0] I_blue_count,
    input  wire        I_red_valid,
    input  wire        I_green_valid,
    input  wire        I_blue_valid,
    input  wire [11:0] I_red_x_min, I_red_y_min, I_red_x_max, I_red_y_max,
    input  wire [11:0] I_green_x_min, I_green_y_min, I_green_x_max, I_green_y_max,
    input  wire [11:0] I_blue_x_min, I_blue_y_min, I_blue_x_max, I_blue_y_max,
    input  wire [11:0] I_belt_y,
    input  wire        I_belt_valid,
    output reg  [23:0] O_rgb
);

    wire [7:0] r8 = I_rgb[23:16];
    wire [7:0] g8 = I_rgb[15:8];
    wire [7:0] b8 = I_rgb[7:0];
    wire [8:0] r9 = {1'b0,r8};
    wire [8:0] g9 = {1'b0,g8};
    wire [8:0] b9 = {1'b0,b8};

    // The three presets are intentionally simple channel-difference rules.
    // They map directly to comparators and avoid multipliers or divisions.
    wire [8:0] t_rg = I_algorithm == 2'd0 ? 9'd40 :
                      I_algorithm == 2'd1 ? 9'd24 : 9'd12;
    wire [8:0] t_g  = I_algorithm == 2'd0 ? 9'd30 :
                      I_algorithm == 2'd1 ? 9'd18 : 9'd10;
    wire [8:0] t_br = I_algorithm == 2'd0 ? 9'd40 :
                      I_algorithm == 2'd1 ? 9'd24 : 9'd14;
    wire [8:0] t_bg = I_algorithm == 2'd0 ? 9'd30 :
                      I_algorithm == 2'd1 ? 9'd18 : 9'd10;
    wire red_hit = (r9 > g9 + t_rg) && (r9 > b9 + t_rg) &&
                   (r9 + g9 + b9 >= 9'd96);
    wire green_hit = (g9 > r9 + t_g) && (g9 > b9 + t_g) &&
                     (r9 + g9 + b9 >= 9'd96);
    wire blue_hit = (b9 > r9 + t_br) && (b9 > g9 + t_bg) &&
                    (r9 + g9 + b9 >= 9'd96);
    wire color_hit = red_hit || green_hit || blue_hit;

    // Approximate luma: (R + 2G + B) / 4.  The sum is exact enough for an
    // inspection display and synthesizes to adders and wiring only.
    wire [9:0] luma_sum = {2'b0,r8} + ({2'b0,g8} << 1) + {2'b0,b8};
    wire [7:0] luma = luma_sum[9:2];
    wire [7:0] threshold = I_algorithm == 2'd0 ? 8'd96 :
                           I_algorithm == 2'd1 ? 8'd128 : 8'd160;
    wire threshold_hit = (luma > threshold) ^ I_invert;

    wire [7:0] max_rgb = (r8 >= g8 && r8 >= b8) ? r8 :
                         ((g8 >= b8) ? g8 : b8);
    wire [7:0] min_rgb = (r8 <= g8 && r8 <= b8) ? r8 :
                         ((g8 <= b8) ? g8 : b8);
    wire [8:0] contrast_delta = {1'b0,max_rgb} - {1'b0,min_rgb};
    wire [8:0] contrast_threshold = I_scharr ?
                                    (I_algorithm == 2'd2 ? 9'd12 : 9'd20) :
                                    (I_algorithm == 2'd2 ? 9'd20 : 9'd32);
    wire contrast_hit = contrast_delta > contrast_threshold;

    wire [10:0] logo_x = I_x[10:0];
    wire [10:0] logo_y = I_y[10:0];
    wire logo_hit;
    logo_osd #(.X0(16),.Y0(IMG_H-50)) u_logo(
        .I_x(logo_x),.I_y(logo_y),.O_hit(logo_hit)
    );
    wire logo_red = logo_hit && (I_x >= 12'd42) && (I_x < 12'd66) &&
                    (I_y >= IMG_H-50) && (I_y < IMG_H-34);

    function [34:0] glyph;
        input [7:0] c;
        begin
            case(c)
                8'd32: glyph=35'h000000000;
                8'd48: glyph=35'h3a33ae62e;
                8'd49: glyph=35'h11842108e;
                8'd50: glyph=35'h3a211111f;
                8'd51: glyph=35'h78217043e;
                8'd52: glyph=35'h08ca97c42;
                8'd53: glyph=35'h7e10f043e;
                8'd54: glyph=35'h3a10f462e;
                8'd55: glyph=35'h7c2222108;
                8'd56: glyph=35'h3a317462e;
                8'd57: glyph=35'h3a317842e;
                8'd58: glyph=35'h008401080;
                8'd65: glyph=35'h3a31fc631;
                8'd66: glyph=35'h7a31f463e;
                8'd67: glyph=35'h3a308422e;
                8'd68: glyph=35'h7a318c63e;
                8'd69: glyph=35'h7e10f421f;
                8'd70: glyph=35'h7e10f4210;
                8'd71: glyph=35'h3a30bc62f;
                8'd72: glyph=35'h4631fc631;
                8'd73: glyph=35'h38842108e;
                8'd74: glyph=35'h1c4214a4c;
                8'd75: glyph=35'h4654c5251;
                8'd76: glyph=35'h42108421f;
                8'd77: glyph=35'h4775ac631;
                8'd78: glyph=35'h47359c631;
                8'd79: glyph=35'h3a318c62e;
                8'd80: glyph=35'h7a31f4210;
                8'd81: glyph=35'h3a318d64d;
                8'd82: glyph=35'h7a31f5251;
                8'd83: glyph=35'h3e107043e;
                8'd84: glyph=35'h7c8421084;
                8'd85: glyph=35'h46318c62e;
                8'd86: glyph=35'h46318c544;
                8'd87: glyph=35'h4631ad6aa;
                8'd88: glyph=35'h462a22a31;
                8'd89: glyph=35'h462a21084;
                8'd90: glyph=35'h7c222221f;
                default: glyph=35'h000000000;
            endcase
        end
    endfunction

    function [7:0] mode_char;
        input [2:0] mode;
        input integer pos;
        begin
            mode_char=8'd32;
            case(mode)
                3'd0: case(pos) 0:mode_char=79; 1:mode_char=82; 2:mode_char=73; 3:mode_char=71; 4:mode_char=73; 5:mode_char=78; endcase
                3'd1: case(pos) 0:mode_char=67; 1:mode_char=79; 2:mode_char=76; 3:mode_char=79; 4:mode_char=82; endcase
                3'd2: case(pos) 0:mode_char=71; 1:mode_char=82; 2:mode_char=65; 3:mode_char=89; endcase
                3'd3: case(pos) 0:mode_char=84; 1:mode_char=72; 2:mode_char=82; 3:mode_char=69; 4:mode_char=83; 5:mode_char=72; 6:mode_char=79; 7:mode_char=76; 8:mode_char=68; endcase
                3'd4: case(pos) 0:mode_char=67; 1:mode_char=79; 2:mode_char=78; 3:mode_char=84; 4:mode_char=82; 5:mode_char=65; 6:mode_char=83; 7:mode_char=84; endcase
                default: mode_char=8'd32;
            endcase
        end
    endfunction

    function [7:0] algorithm_char;
        input [1:0] algorithm;
        input integer pos;
        begin
            algorithm_char=8'd32;
            case(algorithm)
                2'd0: case(pos) 0:algorithm_char=83; 1:algorithm_char=84; 2:algorithm_char=82; 3:algorithm_char=73; 4:algorithm_char=67; 5:algorithm_char=84; endcase
                2'd1: case(pos) 0:algorithm_char=66; 1:algorithm_char=65; 2:algorithm_char=76; 3:algorithm_char=65; 4:algorithm_char=78; 5:algorithm_char=67; 6:algorithm_char=69; 7:algorithm_char=68; endcase
                2'd2: case(pos) 0:algorithm_char=76; 1:algorithm_char=79; 2:algorithm_char=79; 3:algorithm_char=83; 4:algorithm_char=69; endcase
                default: algorithm_char=8'd32;
            endcase
        end
    endfunction

    integer col;
    integer row;
    integer xx;
    integer yy;
    reg [7:0] ch;
    reg [34:0] bits;
    reg text_hit;
    reg [23:0] base_rgb;

    function [7:0] lift8;
        input [7:0] v;
        reg [9:0] t;
        begin
            // Preview-only shadow lift. Raw RGB still feeds the classifiers
            // and counters, so tuning is not changed by this display aid.
            t = {2'b0,v} + ({2'b0,v} >> 1) + 10'd16;
            lift8 = t > 10'd255 ? 8'hff : t[7:0];
        end
    endfunction

    always @(*) begin
        base_rgb = I_rgb;
        if(I_mode == 3'd1) begin
            if(red_hit) base_rgb = 24'hff3030;
            else if(green_hit) base_rgb = 24'h20e070;
            else if(blue_hit) base_rgb = 24'h4080ff;
            else base_rgb = {r8[7:2],2'b0,g8[7:2],2'b0,b8[7:2],2'b0};
        end
        else if(I_mode == 3'd2) begin
            base_rgb = {3{luma}};
        end
        else if(I_mode == 3'd3) begin
            base_rgb = threshold_hit ? 24'hf0f0f0 : 24'h101010;
        end
        else if(I_mode == 3'd4) begin
            if(I_edge_binary) base_rgb = contrast_hit ? 24'hf0f0f0 : 24'h101010;
            else if(contrast_hit) base_rgb = 24'h00d8ff;
            else base_rgb = {r8[7:2],2'b0,g8[7:2],2'b0,b8[7:2],2'b0};
        end

        O_rgb = 24'd0;
        if(I_window_de) begin
            O_rgb = {lift8(base_rgb[23:16]),lift8(base_rgb[15:8]),lift8(base_rgb[7:0])};
            text_hit = 1'b0;
            ch = 8'd32;
            bits = 35'd0;
            col = 0;
            row = 0;
            xx = 0;
            yy = 0;

            // Two compact status rows at the top of the camera image.
            if(I_x >= 12'd8 && I_x < 12'd360 && I_y >= 12'd8 && I_y < 12'd40) begin
                // Keep the fixed Color label readable against a bright scene.
                O_rgb = 24'h101820;
                col = (I_x - 12'd8) >> 3;
                row = (I_y - 12'd8) >> 4;
                xx = (I_x - 12'd8) & 7;
                yy = ((I_y - 12'd8) & 15) >> 1;
                if(row == 0) begin
                    case(col)
                        0:ch=77; 1:ch=79; 2:ch=68; 3:ch=69; 4:ch=58;
                        6,7,8,9,10,11,12,13:ch=mode_char(I_mode,col-6);
                        16:ch=65; 17:ch=76; 18:ch=71; 19:ch=58;
                        21,22,23,24,25,26,27,28:ch=algorithm_char(I_algorithm,col-21);
                        default:ch=32;
                    endcase
                end
                else begin
                    case(col)
                        0:ch=82; 1:ch=58;
                        2:ch=48+I_red_count[11:8];
                        3:ch=48+I_red_count[7:4];
                        4:ch=48+I_red_count[3:0];
                        7:ch=71; 8:ch=58;
                        9:ch=48+I_green_count[11:8];
                        10:ch=48+I_green_count[7:4];
                        11:ch=48+I_green_count[3:0];
                        14:ch=66; 15:ch=58;
                        16:ch=48+I_blue_count[11:8];
                        17:ch=48+I_blue_count[7:4];
                        18:ch=48+I_blue_count[3:0];
                        21:ch=69; 22:ch=68; 23:ch=71; 24:ch=69;
                        26:ch=I_belt_valid ? 79 : 45;
                        27:ch=I_belt_valid ? 78 : 45;
                        default:ch=32;
                    endcase
                end
                text_hit = 1'b1;
            end

            // Fixed inspection references: cyan centerline, yellow count line,
            // and the strongest detected belt edge from the prior frame.
            if(I_mode == 3'd1) begin
                // Draw only validated rectangles; isolated color pixels do
                // not get a box and remain visible only in the raw mask.
                if(I_red_valid && (((I_x >= I_red_x_min && I_x <= I_red_x_max) &&
                   (I_y == I_red_y_min || I_y == I_red_y_max || I_y == I_red_y_min+1 || I_y == I_red_y_max-1)) ||
                   ((I_y >= I_red_y_min && I_y <= I_red_y_max) &&
                   (I_x == I_red_x_min || I_x == I_red_x_max || I_x == I_red_x_min+1 || I_x == I_red_x_max-1)))) O_rgb=24'hff3030;
                if(I_green_valid && (((I_x >= I_green_x_min && I_x <= I_green_x_max) &&
                   (I_y == I_green_y_min || I_y == I_green_y_max || I_y == I_green_y_min+1 || I_y == I_green_y_max-1)) ||
                   ((I_y >= I_green_y_min && I_y <= I_green_y_max) &&
                   (I_x == I_green_x_min || I_x == I_green_x_max || I_x == I_green_x_min+1 || I_x == I_green_x_max-1)))) O_rgb=24'h20e070;
                if(I_blue_valid && (((I_x >= I_blue_x_min && I_x <= I_blue_x_max) &&
                   (I_y == I_blue_y_min || I_y == I_blue_y_max || I_y == I_blue_y_min+1 || I_y == I_blue_y_max-1)) ||
                   ((I_y >= I_blue_y_min && I_y <= I_blue_y_max) &&
                   (I_x == I_blue_x_min || I_x == I_blue_x_max || I_x == I_blue_x_min+1 || I_x == I_blue_x_max-1)))) O_rgb=24'h4080ff;
                if(I_y == IMG_H/2 || I_y == (IMG_H/2)+1) O_rgb = 24'h00d8ff;
                if(I_x == (IMG_W*4)/5 || I_x == ((IMG_W*4)/5)+1) O_rgb = 24'hffe000;
                if(I_belt_valid && (I_y == I_belt_y || I_y == I_belt_y+1)) O_rgb = 24'hff8000;
            end

            // Color legend bars are useful when the camera scene has no target.
            if(I_mode == 3'd1 && I_y >= 12'd44 && I_y < 12'd52) begin
                if(I_x >= 12'd8 && I_x < 12'd32) O_rgb=24'hff3030;
                else if(I_x >= 12'd40 && I_x < 12'd64) O_rgb=24'h20e070;
                else if(I_x >= 12'd72 && I_x < 12'd96) O_rgb=24'h4080ff;
            end

            bits = glyph(ch);
            if(text_hit && xx < 5 && yy < 7 && bits[34-yy*5-xx]) O_rgb=24'hffffff;
            if(logo_hit) O_rgb = logo_red ? 24'he5232f : 24'h18264a;
        end
    end
endmodule
