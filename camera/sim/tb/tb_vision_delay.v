`timescale 1ns/1ps
module tb_vision_delay;
    reg clk=0,rst_n=0;reg[15:0] data_in=0;
    wire[15:0] z0,z1,z2,z17;
    reg[15:0] samples[0:199];reg[15:0] expected;
    integer epoch,i,j,errors;
    always #5 clk=~clk;
    vision_delay #(.WIDTH(16),.CYCLES(0)) d0(clk,rst_n,data_in,z0);
    vision_delay #(.WIDTH(16),.CYCLES(1)) d1(clk,rst_n,data_in,z1);
    vision_delay #(.WIDTH(16),.CYCLES(2)) d2(clk,rst_n,data_in,z2);
    vision_delay #(.WIDTH(16),.CYCLES(17)) d17(clk,rst_n,data_in,z17);
    initial begin
        errors=0;
        for(epoch=0;epoch<2;epoch=epoch+1)begin
            @(negedge clk);rst_n=0;data_in=0;repeat(3)@(negedge clk);
            for(i=0;i<200;i=i+1)begin
                @(negedge clk);rst_n=1;samples[i]=(i*37)^(epoch*16'hf3a1);data_in=samples[i];
                @(posedge clk);
                if(z0!==samples[i])errors=errors+1;
                expected=(i>=1)?samples[i-1]:16'd0;if(z1!==expected)errors=errors+1;
                expected=(i>=2)?samples[i-2]:16'd0;if(z2!==expected)errors=errors+1;
                expected=(i>=17)?samples[i-17]:16'd0;if(z17!==expected)errors=errors+1;
            end
        end
        if(errors)$fatal(1,"delay FAIL errors=%0d",errors);
        $display("VISION_DELAY PASS CYCLES=0,1,2,17 and mid-run reset");$finish;
    end
endmodule
