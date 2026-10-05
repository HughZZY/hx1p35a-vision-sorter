// Compact 1-bit ALOGIC logo ROM for the HDMI OSD.
// The source artwork is reduced to a transparent 128x32 foreground mask.
module logo_osd #(
    parameter integer X0 = 16,
    parameter integer Y0 = 550
)(
    input  wire [10:0] I_x,
    input  wire [10:0] I_y,
    output wire        O_hit
);
    wire in_box = (I_x >= X0) && (I_x < X0 + 128) &&
                  (I_y >= Y0) && (I_y < Y0 + 32);
    wire [6:0] lx = I_x - X0;
    wire [5:0] ly = I_y - Y0;
    reg [127:0] row_bits;
    always @(*) begin
        case (ly)
            0: row_bits=128'h0017FFFFF1F80003F80000FF03F003FE;
            1: row_bits=128'h001FFFFFF1F8000FFE0007FFC7F00FFF;
            2: row_bits=128'h0038000001F8003FFF001FFFC7F03FFF;
            3: row_bits=128'h003BFFFFE1F8007FFF803FFFC7E07FFF;
            4: row_bits=128'h007FFFFFE1F800FFFF807FFF87E0FFFE;
            5: row_bits=128'h007DFFFFC3F801FFFFC0FFFF87E1FFFE;
            6: row_bits=128'h007E000003F003FE3FC1FFFF87E3FF0E;
            7: row_bits=128'h00FFFFFFC3F003F81FE3FE010FE3FC00;
            8: row_bits=128'h00FEFFFF83F007F00FE3F8000FE7F000;
            9: row_bits=128'h00FF000003F007F00FE7F0000FCFF000;
            10: row_bits=128'h01FF7FFF03F00FE00FE7F0000FCFE000;
            11: row_bits=128'h01FFFFFF07F00FE00FEFE0000FCFC000;
            12: row_bits=128'h03FFFFFF07F00FC00FEFE0000FDFC000;
            13: row_bits=128'h03FF800007E01FC00FEFC0009FDFC000;
            14: row_bits=128'h03FFFFFE07E01FC00FFFC0039FDF8000;
            15: row_bits=128'h07EFFFFE07E01F800FFFC00F9F9F8000;
            16: row_bits=128'h07EFD02807E01F800FDFC03F9FBF8000;
            17: row_bits=128'h0FE7E0000FE01F800FDF81FF9FBF8000;
            18: row_bits=128'h0FC7FFF80FE01F801FDF81FF1FBF8000;
            19: row_bits=128'h0FC7FFF80FC03F801FDF803F3FBF8000;
            20: row_bits=128'h1F83F0000FC03F801F9FC03F3FBF8000;
            21: row_bits=128'h1F83F7F00FC01F803F9FC03F3F3F8000;
            22: row_bits=128'h1F81FFF00FC01FC03F9FC03F3F3F8000;
            23: row_bits=128'h3F01FBE01FC01FC07F1FE07F3F3FC000;
            24: row_bits=128'h3FF9FC001F801FE0FF1FF07E3F1FE000;
            25: row_bits=128'h7FFCFFE01FFFFFF3FE0FFFFE7F1FFFF0;
            26: row_bits=128'h7FFCFFC01FFFEFFFFC0FFFFE7F1FFFF0;
            27: row_bits=128'h7FFC7E001FFFCFFFFC07FFFE7E0FFFF0;
            28: row_bits=128'hFFFE7F801FFFC7FFF807FFFE7E07FFF0;
            29: row_bits=128'hFFFE7F803FFFC3FFE003FFFE7E03FFF0;
            30: row_bits=128'hFFFE3F003FFFC1FFC000FFF87E01FFE0;
            31: row_bits=128'h000000000000007E00001F8000007F80;
            default: row_bits=128'd0;
        endcase
    end
    assign O_hit = in_box && row_bits[127-lx];
endmodule
