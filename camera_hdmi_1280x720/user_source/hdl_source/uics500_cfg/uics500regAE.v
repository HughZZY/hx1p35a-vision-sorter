// SC500CS V1.8 section 2.3: group 0 holds exposure and analog gain together.
module uics500regAE(
    input wire [8:0] REG_INDEX, output reg [31:0] REG_DATA,
    output wire [8:0] REG_SIZE, input wire [15:0] I_AE, input wire [15:0] I_AG
);
    assign REG_SIZE=9'd8;
    always @* begin
        case(REG_INDEX)
            0: REG_DATA={8'd0,16'h3800,8'h00};
            1: REG_DATA={8'd0,16'h3e00,4'h0,I_AE[15:12]};
            2: REG_DATA={8'd0,16'h3e01,I_AE[11:4]};
            3: REG_DATA={8'd0,16'h3e02,I_AE[3:0],4'h0};
            4: REG_DATA={8'd0,16'h3e08,I_AG[15:8]};
            5: REG_DATA={8'd0,16'h3e09,I_AG[7:0]};
            6: REG_DATA={8'd0,16'h3800,8'h10};
            7: REG_DATA={8'd0,16'h3800,8'h60};
            default: REG_DATA=32'd0;
        endcase
    end
endmodule
