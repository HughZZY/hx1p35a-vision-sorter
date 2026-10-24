`timescale 1ns/1ps
// Runs the actual video_out.v 128->24-bit unpacker. Only the vendor FIFO
// is replaced, with synchronous read data and a deterministic byte stream.
// The valid/SOF/EOL token is delayed TWO clocks; the read request is not.
module tb_video_out_alignment;
    localparam W=64,H=3,HT=80,N=HT*H;
    reg clk=0,rst_n=0,vs=0,request=0,sof=0,eol=0;
    wire [23:0] rgb;wire [2:0] token;
    wire busy,rd;wire [24:0] addr;wire [31:0] frame_stamp;
    reg [23:0] expected[0:N-1];reg [2:0] markers[0:N-1];
    reg [23:0] reference;reg [2:0] markref;
    integer i,j,pix,epoch,errors,active,tail_seen,raw_mismatch;
    always #5 clk=~clk;
    video_out dut(.I_rst_n(rst_n),.I_ddr_clk(clk),.O_video_out_rd_busy(busy),
        .I_video_in_wr_busy(1'b0),.I_video_out_rp(2'd0),.I_frame_stamps({96'd0,32'h12345678}),.O_frame_stamp(frame_stamp),.O_ddr_user_rd_en(rd),
        .O_ddr_user_addr(addr),.I_ddr_user_ready(1'b0),.I_ddr_user_rd_valid(1'b0),
        .I_ddr_user_rd_data(128'd0),.I_dsi_clk(clk),.I_video_vsync(vs),
        .I_video_rd_en(request),.O_vdieo_data(rgb));
    vision_delay #(.WIDTH(3),.CYCLES(2)) align(clk,rst_n,{request,sof,eol},token);
    function [23:0] pixel;
        input integer index;
        begin pixel=24'h100001+index*24'h010103;end
    endfunction
    initial begin
        errors=0;active=0;tail_seen=0;raw_mismatch=0;
        repeat(8)@(negedge clk);rst_n=1;
        for(epoch=0;epoch<2;epoch=epoch+1)begin
            // Prime/reset the real frame FIFO through video_out's VS CDC.
            @(negedge clk);vs=1;request=0;sof=0;eol=0;
            repeat(24)@(negedge clk);vs=0;repeat(16)@(negedge clk);
            pix=0;
            for(i=0;i<N+4;i=i+1)begin
                @(negedge clk);
                request=(i<N)&&(i%HT<W);sof=request&&(i==0);eol=request&&(i%HT==W-1);
                if(i<N)begin
                    expected[i]=request?pixel(pix):24'd0;
                    markers[i]={request,sof,eol};
                    if(request)pix=pix+1;
                end
                @(posedge clk);j=i-2;
                reference=(j>=0&&j<N)?expected[j]:24'd0;
                markref=(j>=0&&j<N)?markers[j]:3'd0;
                if(rgb!==reference||token!==markref)begin
                    if(errors<10)$display("alignment FAIL epoch=%0d cycle=%0d source=%0d rgb=%h/%h token=%b/%b",
                        epoch,i,j,rgb,reference,token,markref);
                    errors=errors+1;
                end
                if(token[2])begin
                    active=active+1;
                    if(!request)tail_seen=tail_seen+1;
                end
                if(request && i<N && rgb!==expected[i])raw_mismatch=raw_mismatch+1;
            end
        end
        if(errors||active!=2*W*H||tail_seen!=4*H||raw_mismatch==0)
            $fatal(1,"video unpack alignment FAIL errors=%0d active=%0d tails=%0d raw_mismatch=%0d",
                errors,active,tail_seen,raw_mismatch);
        $display("VIDEO_OUT_ALIGNMENT PASS active=%0d tail_pixels_in_blanking=%0d raw_token_mismatches=%0d READ_LATENCY=2",
            active,tail_seen,raw_mismatch);$finish;
    end
endmodule

// This test intentionally compiles instead of the vendor FIFO model.
module w128_d512_fifo(
    input wire rst,clkw,we,input wire [127:0] di,
    output wire [8:0] wrusedw,output wire afull,full_flag,
    input wire clkr,re,output reg [127:0] dout,
    output wire [8:0] rdusedw,output wire valid,empty_flag,aempty
);
    integer pointer=0;
    function [23:0] pixel;
        input integer index;
        begin pixel=24'h100001+index*24'h010103;end
    endfunction
    function [127:0] word_value;
        input integer index;integer byte_index,address;
        reg [23:0] p;reg [7:0] value;
        begin
            word_value=0;
            for(byte_index=0;byte_index<16;byte_index=byte_index+1)begin
                address=index*16+byte_index;p=pixel(address/3);
                case(address%3)0:value=p[23:16];1:value=p[15:8];default:value=p[7:0];endcase
                word_value[127-byte_index*8-:8]=value;
            end
        end
    endfunction
    always @(posedge clkr or posedge rst)
        if(rst)begin pointer<=0;dout<=0;end
        else if(re)begin dout<=word_value(pointer);pointer<=pointer+1;end
    assign wrusedw=400;assign rdusedw=400;assign afull=0;assign full_flag=0;
    assign valid=re;assign empty_flag=0;assign aempty=0;
endmodule
