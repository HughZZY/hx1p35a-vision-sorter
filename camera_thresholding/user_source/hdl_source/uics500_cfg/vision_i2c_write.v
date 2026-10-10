// Single-clock, open-drain SDA I2C register writer. One transfer = address + 16-bit register + data.
module vision_i2c_write #(
    parameter integer CLK_DIV = 239
)(
    input wire I_clk, input wire I_rst_n,
    input wire I_start, input wire [23:0] I_reg_data,
    output reg O_busy, output reg O_done, output reg O_error,
    output reg O_scl, inout wire IO_sda
);
    // Round UP so a requested period not divisible by four cannot overspeed
    // SCL. Top CLK_DIV=241 gives 244 cycles (~98.66 kHz at PLL 24.074 MHz).
    localparam integer QUARTER = ((CLK_DIV+4)/4 < 1) ? 1 : (CLK_DIV+4)/4;
    localparam IDLE=0, START=1, BIT=2, ACK=3, STOP=4, BUS_FREE=5;
    reg [2:0] state;
    reg [1:0] phase;
    reg [15:0] tick;
    reg [31:0] shift;
    reg [5:0] bit_count;
    reg sda_low;
    assign IO_sda = sda_low ? 1'b0 : 1'bz;
    always @(posedge I_clk or negedge I_rst_n) begin
        if(!I_rst_n) begin
            state<=IDLE; phase<=0; tick<=0; shift<=0; bit_count<=0;
            sda_low<=0; O_scl<=1; O_busy<=0; O_done<=0; O_error<=0;
        end else begin
            O_done<=0;
            if(state==IDLE) begin
                O_scl<=1; sda_low<=0; tick<=0; phase<=0;
                if(I_start) begin
                    if(IO_sda!=1'b1) begin
                        O_busy<=0; O_error<=1; O_done<=1;
                    end else begin
                        shift<={8'h6c,I_reg_data}; bit_count<=0;
                        O_busy<=1; O_error<=0; state<=START;
                    end
                end
            end else if(tick==QUARTER-1) begin
                tick<=0;
                case(state)
                    START: begin
                        if(phase==0) begin sda_low<=1; phase<=1; end
                        else if(phase==1) phase<=2;
                        else begin O_scl<=0; phase<=0; state<=BIT; end
                    end
                    BIT: begin
                        case(phase)
                            0: begin O_scl<=0; sda_low<=~shift[31]; phase<=1; end
                            1: begin O_scl<=1; phase<=2; end
                            2: phase<=3;
                            3: begin
                                O_scl<=0; shift<={shift[30:0],1'b0};
                                bit_count<=bit_count+1'b1; phase<=0;
                                if(bit_count[2:0]==7) state<=ACK;
                            end
                        endcase
                    end
                    ACK: begin
                        case(phase)
                            0: begin sda_low<=0; O_scl<=0; phase<=1; end
                            1: begin O_scl<=1; phase<=2; end
                            2: begin if(IO_sda!=1'b0) O_error<=1; phase<=3; end
                            3: begin
                                O_scl<=0; phase<=0;
                                if(O_error || bit_count==32) state<=STOP;
                                else state<=BIT;
                            end
                        endcase
                    end
                    STOP: begin
                        case(phase)
                            0: begin O_scl<=0; sda_low<=1; phase<=1; end
                            1: begin O_scl<=1; phase<=2; end
                            2: phase<=3;
                            3: begin sda_low<=0; phase<=0; state<=BUS_FREE; end
                        endcase
                    end
                    // Keep tBUF >= one half SCL period before acknowledging completion.
                    BUS_FREE: if(phase==1) begin state<=IDLE; O_busy<=0; O_done<=1; end
                              else phase<=phase+1'b1;
                    default: state<=IDLE;
                endcase
            end else tick<=tick+1'b1;
        end
    end
endmodule
