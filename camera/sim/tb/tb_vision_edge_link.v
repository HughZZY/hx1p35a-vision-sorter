`timescale 1ns/1ps
module tb_vision_edge_link;
    localparam HT=80,VT=64,N=HT*VT,L=2*(HT+2);
    reg clk=0,rst_n=0;
    reg [1:0] sample=0;
    wire c1,e1,c2,e2;
    reg [1:0] stim[0:N-1];reg gold[0:N-1];
    reg expected;integer i,j,errors;
    always #5 clk=~clk;
    vision_edge_link3 #(.H_TOTAL(HT)) a(clk,rst_n,sample[1],sample[0],c1,e1);
    vision_edge_link3 #(.H_TOTAL(HT)) b(clk,rst_n,c1,e1,c2,e2);
    initial begin
        errors=0;$readmemh("link_stim.hex",stim);$readmemh("link_gold.hex",gold);
        repeat(4)@(negedge clk);
        for(i=0;i<N+L+2;i=i+1)begin
            @(negedge clk);rst_n=1;sample=(i<N)?stim[i]:2'b0;
            @(posedge clk);j=i-L;expected=(j>=0&&j<N)?gold[j]:1'b0;
            if(e2!==expected)begin
                if(errors<8)$display("link mismatch i=%0d src=%0d got=%b expected=%b",i,j,e2,expected);
                errors=errors+1;
            end
        end
        if(errors)$fatal(1,"link FAIL errors=%0d",errors);
        $display("EDGE_LINK PASS bounded 2-step propagation latency=%0d",L);$finish;
    end
endmodule
