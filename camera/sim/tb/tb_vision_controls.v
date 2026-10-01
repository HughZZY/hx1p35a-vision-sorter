`timescale 1ns/1ps
module tb_vision_controls;
    reg clk=0;always #5 clk=~clk;
    reg rst=0,start=0;reg[79:0] num=0;reg[31:0] den=0;
    wire busy,done,zero;wire[79:0] quotient;
    reg[3:0] keys=15;wire[2:0] mode;wire[1:0] alg;wire invert,scharr,binary;
    reg alarm_in=0;wire buzzer;
    integer failures=0,n,wait_count,low_count,high_count;
    reg[79:0] expect_q;reg[2:0] mode_before;
    vision_unsigned_divider d(clk,rst,start,num,den,busy,done,zero,quotient);
    vision_mode_ctrl #(.CLK_HZ(20000),.DEBOUNCE_CYCLES(4)) m(clk,rst,keys,mode,alg,invert,scharr,binary);
    vision_buzzer #(.CLK_HZ(20000)) b(clk,rst,alarm_in,buzzer);
    task check;input ok;input[799:0] label_text;
        begin if(!ok)begin $display("FAIL controls %0s",label_text);failures=failures+1;end end
    endtask
    task divide;input[79:0] a;input[31:0] b;
        begin
            @(negedge clk);num=a;den=b;start=1;expect_q=b==0?0:a/b;
            @(negedge clk);start=0;wait_count=0;
            while(!done&&wait_count<82)begin @(negedge clk);wait_count=wait_count+1;end
            check(done&&quotient==expect_q&&zero==(b==0),"divider unsigned 80/32 exact quotient and divide-by-zero");
            check(!busy&&wait_count<=80,"divider bounded latency");
            @(negedge clk);check(!done,"divider completion is one cycle");
        end
    endtask
    task key_press;input integer key_index;
        begin
            @(negedge clk);keys[key_index]=0;repeat(12)@(negedge clk);
            keys[key_index]=1;repeat(12)@(negedge clk);
        end
    endtask
    initial begin
        repeat(5)@(negedge clk);rst=1;repeat(4)@(negedge clk);
        check(mode==0&&alg==0&&!invert&&scharr&&binary&&buzzer,"reset defaults and buzzer silent");
        divide(0,1);divide(80'hffffffffffffffffffff,32'hffffffff);divide(80'h80000000000000000000,32'd3);
        divide(80'hffffffffffffffffffff,1);divide(80'd99,0);divide(80'd7,8);
        for(n=0;n<40;n=n+1)divide({$random,$random,$random},$random|1);
        // A sub-debounce glitch produces no press.
        keys[1]=0;repeat(2)@(negedge clk);keys[1]=1;repeat(12)@(negedge clk);
        check(mode==0,"short contact bounce ignored");
        keys[1]=0;repeat(40)@(negedge clk);check(mode==1,"held key produces exactly one event");
        keys[1]=1;repeat(12)@(negedge clk);
        key_press(0);check(mode==0,"KEY1 previous");key_press(0);check(mode==4,"previous wraps Origin to Edge");
        key_press(1);check(mode==0,"next wraps Edge to Origin");
        key_press(2);key_press(3);check(!invert&&alg==0&&scharr&&binary,"context keys ignored in Origin");
        key_press(1);key_press(1);key_press(1);check(mode==3,"Thresholding mode");
        key_press(2);check(invert,"threshold KEY3 polarity");
        key_press(3);check(alg==1,"threshold KEY4 Otsu");key_press(3);check(alg==2,"threshold KEY4 iterative");key_press(3);check(alg==0,"algorithm wraps");
        key_press(1);key_press(2);key_press(3);check(mode==4&&!binary&&!scharr,"edge strength/binary and Scharr/Sobel choices");
        key_press(0);check(mode==3&&invert,"mode change preserves polarity choice");
        alarm_in=1;low_count=0;high_count=0;
        for(n=0;n<20000;n=n+1)begin
            @(negedge clk);
            if(n>=4000)check(buzzer,"buzzer silent for latter 800 ms");
            else if(buzzer)high_count=high_count+1;else low_count=low_count+1;
        end
        check(low_count>=1995&&low_count<=2005&&high_count>=1995&&high_count<=2005,"2kHz carrier 50 percent duty during 200 ms envelope");
        alarm_in=0;@(negedge clk);check(buzzer,"clearing alarm immediately silences buzzer");
        if(failures==0)$display("PASS vision_controls divider keys buzzer tests");
        else $display("FAIL vision_controls failures=%0d",failures);
        $finish;
    end
endmodule
