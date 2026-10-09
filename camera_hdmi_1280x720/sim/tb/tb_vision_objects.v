`timescale 1ns/1ps
module tb_vision_objects;
    localparam W=160,H=120,C=8;
    reg clk=0;always #5 clk=~clk;
    reg rst=0,de=0,fs=0,fe=0;
    reg [C-1:0] x=0,y=0;
    reg [23:0] rgb=0;
    wire [3:0] valid,clipped;
    wire [4*C-1:0] x0,y0,x1,y1,cx,cy;
    wire [7:0] colour,shape;
    wire [31:0] id,count,result_frame;
    wire [35:0] angle;
    wire [11:0] alarm;
    wire any_alarm,analysis,overflow,deadline,target_overflow;
    integer failures=0,mode=0,shift=0,seq=0,i,j,n,published,watchdog;
    integer test_colour=1,target_count=1,angle_cos=97030,angle_sin=24192,angle_test,shape_test=1;
    integer got_red,got_green,got_blue,red0,red1,cycles;
    reg [7:0] saved_id;
    reg [31:0] saved_count;
    vision_objects #(.IMG_W(W),.IMG_H(H),.COORD_W(C),.MIN_WIDTH(1),.MIN_HEIGHT(1),.MIN_RUN(1),.MIN_AREA(8),.LINE_X(80),.MATCH_DIST(100)) dut(
        .I_clk(clk),.I_rst_n(rst),.I_de(de),.I_frame_start(fs),.I_frame_end(fe),.I_x(x),.I_y(y),.I_rgb(rgb),
        .O_valid(valid),.O_x_min(x0),.O_y_min(y0),.O_x_max(x1),.O_y_max(y1),.O_cx(cx),.O_cy(cy),
        .O_color(colour),.O_shape(shape),.O_id(id),.O_angle(angle),.O_alarm(alarm),.O_alarm_any(any_alarm),
        .O_count(count),.O_analysis_valid(analysis),.O_overflow(overflow),.O_result_frame(result_frame),
        .O_clipped(clipped),.O_deadline_miss(deadline),.O_target_overflow(target_overflow));
    function [23:0] pixel;
        input integer px,py;
        integer dx,dy;
        begin
            pixel=0;
            case(mode)
                0:begin
                    if(px>=10&&px<=25&&py>=20&&py<=39) pixel=24'hff0000;
                    if(px>=80&&px<=99&&py>=25&&py<=44) pixel=24'hff0000;
                    if(px>=45&&px<=64&&py>=70&&py<=89) pixel=24'h00ff00;
                    dx=px-130;dy=py-30;
                    if(dx*dx+dy*dy<=144) pixel=24'h0000ff;
                end
                1:begin
                    if(py>=20&&py<=60&&abs_int(px-50)*40<=(py-20)*15) pixel=24'hff0000;
                end
                2:begin
                    if(px>=10&&px<=29&&py>=25&&py<=44) pixel=24'hff0000;
                    if(px>=30&&px<=49&&py>=25&&py<=44) pixel=24'h00ff00;
                end
                3:begin
                    if(px>=5&&px<=75&&py>=5&&py<=85&&(px<=7||px>=73||py<=7||py>=83)) pixel=24'hff0000;
                    if(px>=30&&px<=49&&py>=30&&py<=49) pixel=24'h00ff00;
                end
                4:begin
                    if(px>=shift&&px<shift+16&&py>=25&&py<45) pixel=24'hff0000;
                end
                5:begin
                    if((px>=20&&px<=21&&py>=20&&py<=21)||(px>=22&&px<=23&&py>=22&&py<=23)) pixel=24'hff0000;
                end
                6:begin
                    if(px<20&&py>=25&&py<45) pixel=24'hff0000;
                end
                7:begin
                    if(px>=10&&px<150&&py>=10&&py<110&&px%4==0) pixel=24'hff0000;
                end
                8:begin
                    // five independent qualifying components => explicit target overflow
                    if(py>=30&&py<40&&(px>=5&&px<15||px>=35&&px<45||px>=65&&px<75||px>=95&&px<105||px>=125&&px<135)) pixel=24'hff0000;
                end
                9:begin
                    // Rotated rectangle: integer halfplanes, approx +30 degrees.
                    dx=px-70;dy=py-60;
                    if(abs_int(866*dx+500*dy)<=20000 && abs_int(-500*dx+866*dy)<=10000) pixel=24'hff0000;
                end
                10:begin
                    // Separated at exactly 20 pixel-centre distance, not CLOSE.
                    if(px>=10&&px<=29&&py>=25&&py<=44) pixel=24'hff0000;
                    if(px>=49&&px<=68&&py>=25&&py<=44) pixel=24'h00ff00;
                end
                11:begin
                    // Connected at the bottom: late equivalence must merge labels.
                    if((px>=10&&px<=14||px>=30&&px<=34)&&py>=20&&py<=39) pixel=24'hff0000;
                    if(px>=10&&px<=34&&py==40) pixel=24'hff0000;
                end
                12:if(px%4==0) pixel=24'hff0000;
                13:if(px%4==0&&py%2==0) pixel=24'hff0000;
                14:if(py==30) pixel=px%2==0?24'hff0000:24'h00ff00;
                15:if(py==H-1&&px>=W-10) pixel=px==W-1?24'h0000ff:24'hff0000;
                16:if(py==0&&px<8) pixel=24'hff0000;
                17:begin
                    if(px>=10&&px<=29&&py>=25&&py<=44) pixel=24'hff0000;
                    if(px>=48&&px<=67&&py>=25&&py<=44) pixel=24'h00ff00;
                end
                18:if(py>=20&&py<=60&&abs_int(px-50)*40<=(60-py)*15) pixel=24'hff0000;
                19:begin
                    dx=940*(px-80)+342*(py-60);dy=-342*(px-80)+940*(py-60);
                    if(dy>=-20000&&dy<=20000&&abs_int(dx)*40<=(dy+20000)*15) pixel=24'hff0000;
                end
                20:if(py>=70&&py<90&&(px>=10&&px<26||px>=40&&px<56||px>=70&&px<86||px>=100&&px<116)) pixel=24'h00ff00;
                21:begin
                    dx=px-65;dy=py-30;
                    if(px>=5&&px<30&&py>=20&&py<40 || dx*dx+dy*dy<=144 ||
                        py>=65&&py<=105&&abs_int(px-110)*40<=(py-65)*15)
                        pixel=test_colour==1?24'hff0000:test_colour==2?24'h00ff00:24'h0000ff;
                end
                22:if(py>=30&&py<46&&px/35<target_count&&px%35>=5&&px%35<20) pixel=24'hff0000;
                23:begin
                    if(px>=10&&px<=29&&py>=25&&py<=44) pixel=24'hff0000;
                    if(px>=50&&px<=69&&py>=25&&py<=44) pixel=24'h00ff00;
                end
                24:begin
                    dx=angle_cos*(px-80)+angle_sin*(py-60);dy=-angle_sin*(px-80)+angle_cos*(py-60);
                    if(abs_int(dx)<=5000000&&abs_int(dy)<=2000000)pixel=24'hff0000;
                end
                25:begin
                    dx=angle_cos*(px-80)+angle_sin*(py-60);dy=-angle_sin*(px-80)+angle_cos*(py-60);
                    if(dy>=-4500000&&dy<=4500000&&abs_int(dx)*90<=(dy+4500000)*50)pixel=24'hff0000;
                end
                26:begin dx=px-80;dy=py-60;if(dx*dx*4+dy*dy*25<=22500)pixel=24'hff0000;end
                32:begin dx=px-(50+shift);dy=py-60;if(dx*dx+dy*dy*9<=900)pixel=24'hff0000;end
                27:if(py>=20&&py<=80&&abs_int(px-80)*60<=300+25*(py-20))pixel=24'hff0000;
                28:begin
                    dx=px-80;dy=py-60;
                    if(shape_test==1&&px>=60&&px<100&&py>=50&&py<70)pixel=24'hff0000;
                    if(shape_test==2&&dx*dx+dy*dy<=225)pixel=24'hff0000;
                    if(shape_test==0&&px>=60&&px<100&&py>=40&&py<80&&(px<68||px>=92||py>=72))pixel=24'hff0000;
                end
                29:begin
                    if(px>=10&&px<=29&&py>=10&&py<=29)pixel=24'hff0000;
                    if(px>=48&&px<=67&&py>=48&&py<=67)pixel=24'h00ff00;
                end
                30:begin
                    if(px>=10&&px<=29&&py>=10&&py<=29)pixel=24'hff0000;
                    if(px>=41&&px<=60&&py>=45&&py<=64)pixel=24'h00ff00;
                end
                31:begin
                    if(px>=10&&px<=29&&py>=10&&py<=29)pixel=24'hff0000;
                    if(px>=41&&px<=60&&py>=44&&py<=63)pixel=24'h00ff00;
                end
                default:pixel=0;
            endcase
        end
    endfunction
    function integer abs_int;
        input integer a;begin abs_int=a<0?-a:a;end
    endfunction
    function integer pop;
        input [3:0] v;begin pop=v[0]+v[1]+v[2]+v[3];end
    endfunction
    task check;
        input condition;
        input [8*100-1:0] name;
        begin if(!condition) begin $display("FAIL %0s frame=%0d valid=%b shape=%h alarm=%h",name,result_frame,valid,shape,alarm);failures=failures+1;end end
    endtask
    task reset;
        begin
            @(negedge clk);rst=0;de=0;fs=0;fe=0;repeat(5) @(negedge clk);
            rst=1;seq=0;repeat(3) @(negedge clk);
        end
    endtask
    task send_frame;
        input wait_analysis;
        begin
            seq=seq+1;
            for(j=0;j<H;j=j+1) begin
                for(i=0;i<W;i=i+1) begin
                    @(negedge clk);de=1;fs=(i==0&&j==0);fe=(i==W-1&&j==H-1);x=i;y=j;rgb=pixel(i,j);
                end
                @(negedge clk);de=0;fs=0;fe=0;rgb=0;
                repeat(32) @(negedge clk);
            end
            if(wait_analysis) begin
                watchdog=0;
                while(result_frame!=seq && watchdog<850000) begin @(negedge clk);watchdog=watchdog+1;end
                check(watchdog<850000,"analysis bounded by one full 1024x600 frame budget");
                $display("RESULT mode=%0d frame=%0d cycles=%0d valid=%b colour=%h shape=%h clipped=%b alarm=%h overflow=%b",mode,result_frame,watchdog,valid,colour,shape,clipped,alarm,overflow);
                repeat(3) @(negedge clk);
            end
        end
    endtask
    task settle;
        begin send_frame(1);send_frame(1);send_frame(1);end
    endtask
    initial begin
        reset;mode=0;settle;
        check(analysis&&!overflow&&pop(valid)==4,"four components including two of the same colour");
        got_red=0;got_green=0;got_blue=0;
        for(n=0;n<4;n=n+1) if(valid[n]) begin
            case(colour[n*2+:2])
                1:begin
                    got_red=got_red+1;check(shape[n*2+:2]==1,"red rectangle classified from rotated box");
                    if(x0[n*C+:C]==10) check(cx[n*C+:C]==17&&cy[n*C+:C]==29&&x1[n*C+:C]==25,"first red true centroid and bounds");
                    else check(x0[n*C+:C]==80&&cx[n*C+:C]==89&&cy[n*C+:C]==34,"second red remains separate");
                end
                2:begin got_green=got_green+1;check(shape[n*2+:2]==1,"green rectangle classification");end
                3:begin got_blue=got_blue+1;check(shape[n*2+:2]==2&&cx[n*C+:C]==130&&cy[n*C+:C]==30,"circle classification and centroid");end
            endcase
        end
        check(got_red==2&&got_green==1&&got_blue==1,"preserved colour and component identity");
        mode=20;repeat(7)send_frame(1);
        check(analysis&&!overflow&&valid==15&&colour==8'haa,"full track replacement recovers without permanent slot overflow");
        reset;mode=1;settle;
        check(pop(valid)==1&&shape[1:0]==3&&alarm[1]==0,"upright triangle vertices and shape");
        reset;mode=2;settle;
        check(pop(valid)==2,"touching different colours are separate objects");
        check(alarm[2:0]==3'b101&&alarm[5:3]==3'b101&&any_alarm,"true contour contact and close confirmed on third frame");
        mode=10;send_frame(1);check(alarm[0]&&alarm[2],"alarm holds after first clear frame");
        send_frame(1);check(alarm[0]&&alarm[2],"alarm holds after second clear frame");
        send_frame(1);check(alarm==0&&!any_alarm,"exact 20 gap clears after third frame");
        reset;mode=3;settle;
        check(pop(valid)==2&&alarm==0&&!any_alarm,"overlapping AABBs with separate contours never mean contact/close");
        reset;mode=4;shift=20;settle;saved_id=id[7:0];
        shift=45;send_frame(1);shift=75;send_frame(1);
        check(id[7:0]==saved_id&&count==1,"position area colour association keeps ID and counts crossing once");
        shift=95;send_frame(1);check(count==1,"single crossing is not counted repeatedly");
        reset;mode=5;settle;check(pop(valid)==1&&cx[7:0]==21&&cy[7:0]==21,"diagonal same-colour pixels use 8-connectivity");
        reset;mode=11;settle;check(pop(valid)==1&&x0[7:0]==10&&x1[7:0]==34&&shape[1:0]==0,"late union merges labels; concave U stays unknown");
        reset;mode=6;settle;check(pop(valid)==1&&clipped[0]&&shape[1:0]==0,"border clipped component explicitly unknown");
        reset;mode=9;settle;check(pop(valid)==1&&shape[1:0]==1&&alarm[1],"rotated rectangle contour edge exceeds 15 degrees");
        mode=99;send_frame(1);check(valid[0]&&alarm[1]&&any_alarm,"track and alarm retained on first missing frame");
        send_frame(1);check(valid[0]&&alarm[1]&&any_alarm,"track and alarm retained on second missing frame");
        send_frame(1);check(valid==0&&alarm==0&&!any_alarm,"track and alarm cleared on third missing frame");
        reset;mode=8;settle;check(analysis&&!overflow&&target_overflow&&pop(valid)==4&&count==0,"fifth target retains four complete tracks with count frozen");
        saved_count=count;mode=13;send_frame(1);check(!analysis&&overflow&&pop(valid)==4&&count==saved_count,"first label overflow holds prior complete snapshot");
        send_frame(1);check(pop(valid)==4,"second invalid frame holds snapshot");
        send_frame(1);check(valid==0&&count==saved_count,"third invalid frame hides stale snapshot without count");
        reset;mode=12;send_frame(1);check(!analysis&&overflow&&valid==0,"4096 run capacity overflow invalidates result");
        reset;mode=13;send_frame(1);check(!analysis&&overflow&&valid==0,"255-label capacity overflow invalidates result");
        reset;mode=14;send_frame(1);check(!analysis&&overflow&&valid==0,"128 runs-per-line overflow invalidates result");
        reset;mode=15;settle;check(analysis&&pop(valid)==1&&cx[7:0]==154&&cy[7:0]==119&&dut.ready_count==2,"final-pixel colour transition drains both runs");
        reset;mode=16;settle;check(analysis&&pop(valid)==1&&cx[7:0]==3&&cy[7:0]==0&&clipped[0],"first pixel with coincident frame start is captured");
        reset;mode=17;settle;check(alarm[2:0]==1&&alarm[5:3]==1,"19 pixel contour distance means close but not touching");
        reset;mode=18;settle;check(shape[1:0]==3&&alarm[1],"upside-down triangle is tilted");
        reset;mode=19;settle;check(shape[1:0]==3&&alarm[1],"twenty-degree triangle is tilted");
        for(test_colour=1;test_colour<=3;test_colour=test_colour+1)begin
            reset;mode=21;settle;
            got_red=0;got_green=0;got_blue=0;
            for(n=0;n<4;n=n+1)if(valid[n])begin
                check(colour[n*2+:2]==test_colour,"all three shapes preserve their common RGB colour");
                if(shape[n*2+:2]==1)got_red=got_red+1;
                if(shape[n*2+:2]==2)got_green=got_green+1;
                if(shape[n*2+:2]==3)got_blue=got_blue+1;
            end
            check(pop(valid)==3&&got_red==1&&got_green==1&&got_blue==1,"nine RGB colour x shape combinations");
        end
        for(target_count=1;target_count<=4;target_count=target_count+1)begin
            reset;mode=22;settle;check(pop(valid)==target_count,"one through four same-colour targets");
        end
        reset;mode=22;target_count=3;
        @(negedge clk);dut.next_id=8'd254;
        settle;
        check(id[23:0]==24'h01fffe,"ID allocation wraps from 255 to 1 and never emits zero");
        @(negedge clk);dut.next_id=8'd254;target_count=4;
        settle;
        check(valid==15&&id==32'h0201fffe,"serial ID scan skips all live collisions across wrap");
        for(n=0;n<4;n=n+1)begin
            check(id[n*8+:8]!=0,"every active track has a nonzero ID");
            for(published=n+1;published<4;published=published+1)
                check(id[n*8+:8]!=id[published*8+:8],"active IDs remain pairwise distinct");
        end
        reset;mode=23;settle;check(alarm==0,"21 pixel contour distance is not close");
        for(angle_test=14;angle_test<=16;angle_test=angle_test+1)begin
            case(angle_test)
                14:begin angle_cos=97030;angle_sin=24192;end
                15:begin angle_cos=96593;angle_sin=25882;end
                16:begin angle_cos=96126;angle_sin=27564;end
            endcase
            reset;mode=24;settle;
            $display("ANGLE rect nominal=%0d displayed=%0d edge=(%0d,%0d) tilt=%b",angle_test,$signed(angle[8:0]),dut.edge_dx,dut.edge_dy,alarm[1]);
            check(shape[1:0]==1&&alarm[1]==(angle_test>15),"rectangle 14/15/16 degree threshold");
            reset;mode=25;settle;
            $display("ANGLE triangle nominal=%0d displayed=%0d edge=(%0d,%0d) tilt=%b",angle_test,$signed(angle[8:0]),dut.edge_dx,dut.edge_dy,alarm[1]);
            check(shape[1:0]==3&&alarm[1]==(angle_test>15),"triangle 14/15/16 degree threshold");
        end
        reset;mode=26;settle;check(valid[0]&&shape[1:0]==0,"elongated ellipse is UNKNOWN rather than circle");
        reset;mode=27;settle;check(valid[0]&&shape[1:0]==0,"trapezoid without three-vertex coverage is UNKNOWN");
        reset;mode=28;shape_test=1;send_frame(1);check(shape[1:0]==0,"one confident shape result is not a three-result decision");
        shape_test=2;send_frame(1);check(shape[1:0]==0,"two confident shape results wait for third");
        send_frame(1);check(valid[0]&&shape[1:0]==2,"last three valid shapes use majority rect-circle-circle");
        shape_test=0;send_frame(1);check(shape[1:0]==0,"serious current concavity immediately displays UNKNOWN");
        shape_test=1;send_frame(1);check(shape[1:0]==2,"UNKNOWN frame does not fabricate a majority vote");
        send_frame(1);check(shape[1:0]==1,"valid shape majority changes after two new rectangle votes");
        reset;mode=29;settle;check(alarm==0,"19x19 diagonal axis candidate is not Euclidean close");
        reset;mode=30;settle;check(alarm==0,"12x16 diagonal exactly 20 pixels is not close");
        reset;mode=31;settle;check(alarm[2:0]==1&&alarm[5:3]==1,"12x15 diagonal Euclidean distance below 20 is close");
        reset;mode=7;send_frame(0);send_frame(0);
        check(deadline&&!analysis&&valid==0,"analysis deadline publishes no partial frame");
        reset;mode=32;shift=0;settle;check(valid[0]&&shape[1:0]==0,"unknown ellipse track established");
        shift=40;settle;check(valid[0]&&shape[1:0]==0&&count==0,"unknown shape crossing does not count");
        reset;shift=0;mode=99;send_frame(1);check(analysis&&valid==0&&!overflow,"empty frame is valid, with no detections");
        if(failures==0) $display("PASS vision_objects all tests");
        else $display("FAIL vision_objects failures=%0d",failures);
        $finish;
    end
endmodule
