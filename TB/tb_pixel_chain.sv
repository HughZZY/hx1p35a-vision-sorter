`timescale 1ns/1ps
module tb_pixel_chain;
    localparam int W=16, H=12, FRAMES=2;
    logic clk=0, rst=1, in_valid=0, in_sof=0, in_eol=0, in_eof=0;
    logic [23:0] in_rgb=0; logic out_valid,out_sof,out_eol,out_eof,out_pixel;
    integer errors=0, valid_in_count=0, valid_out_count=0;
    logic prev_valid,prev_sof,prev_eol,prev_eof,prev_expected;
    pixel_chain #(.THRESHOLD(8'd50)) dut (.*);
    always #5 clk=~clk;
    function automatic [7:0] model_gray(input [23:0] rgb);
        integer s; begin s=rgb[23:16]*77+rgb[15:8]*150+rgb[7:0]*29; model_gray=s>>8; end
    endfunction
    task automatic drive_pixel(input integer x,input integer y,input integer f);
        integer rv,gv,bv; begin
            if ((x==0&&y==0)||(x==W-1&&y==H-1)) begin rv=0;gv=0;bv=0;
            end else if (((x+y+f)%5)==0) begin rv=255;gv=255;bv=255;
            end else if (((x*17+y*11+f*23)%101)<50) begin rv=30;gv=40;bv=50;
            end else begin rv=200;gv=20;bv=10; end
            in_rgb={rv[7:0],gv[7:0],bv[7:0]}; in_valid=1; in_sof=(x==0&&y==0);
            in_eol=(x==W-1); in_eof=(x==W-1&&y==H-1);
        end
    endtask
    initial begin
        repeat(3) @(posedge clk); rst<=0; prev_valid=0; prev_sof=0; prev_eol=0; prev_eof=0; prev_expected=0;
        for(integer f=0;f<FRAMES;f=f+1) begin
            for(integer y=0;y<H;y=y+1) begin
                for(integer x=0;x<W;x=x+1) begin @(negedge clk); drive_pixel(x,y,f); valid_in_count=valid_in_count+1; end
                @(negedge clk); in_valid=0;in_sof=0;in_eol=0;in_eof=0;in_rgb=0;
            end
            repeat(2) @(negedge clk);
        end
        @(negedge clk); in_valid=0;in_sof=0;in_eol=0;in_eof=0;in_rgb=0;
        repeat(4) @(posedge clk);
        if(valid_out_count!=valid_in_count) begin $display("ERROR: valid count in=%0d out=%0d",valid_in_count,valid_out_count); errors=errors+1; end
        if(errors==0) $display("PASS: pixel chain checks=%0d frames=%0d pixels=%0d",valid_out_count,FRAMES,valid_in_count); else $display("FAIL: errors=%0d",errors);
        $finish;
    end
    always @(posedge clk) begin
        #1; if(!rst) begin
            if(out_valid) begin valid_out_count=valid_out_count+1;
                if(!prev_valid || out_pixel!==prev_expected || out_sof!==prev_sof || out_eol!==prev_eol || out_eof!==prev_eof) begin
                    $display("ERROR t=%0t mismatch out=%b/%b/%b/%b/%b expected=%b/%b/%b/%b/%b",$time,out_valid,out_sof,out_eol,out_eof,out_pixel,prev_valid,prev_sof,prev_eol,prev_eof,prev_expected); errors=errors+1;
                end
            end else if(prev_valid) begin $display("ERROR t=%0t output valid dropped",$time); errors=errors+1; end
            prev_valid=in_valid; prev_sof=in_sof&in_valid; prev_eol=in_eol&in_valid; prev_eof=in_eof&in_valid; prev_expected=(model_gray(in_rgb)>=8'd50);
        end
    end
endmodule
