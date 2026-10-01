`timescale 1ns/1ps
module tb_vision_edge_stream;
    parameter W=64,H=48,HT=80,VT=64,NF=6;
    localparam N=HT*VT*NF,L=6*HT+13;
    reg clk=0,rst_n=0;
    reg [31:0] sample=0;
    wire de,edge_bit;
    wire [10:0] x,y;
    wire [7:0] mag;
    reg [31:0] stim[0:N-1];
    reg [8:0] gold[0:N-1];
    integer i,j,errors,valid_count;
    reg [31:0] reference;
    reg [8:0] pixref;
    always #5 clk=~clk;
    vision_edge_stream #(.IMG_W(W),.IMG_H(H),.H_TOTAL(HT)) dut(
        .I_clk(clk),.I_rst_n(rst_n),.I_de(sample[31]),
        .I_scharr(sample[30]),.I_x(sample[29:19]),.I_y(sample[18:8]),.I_gray(sample[7:0]),
        .O_de(de),.O_x(x),.O_y(y),.O_magnitude(mag),.O_edge(edge_bit));
    initial begin
        errors=0; valid_count=0;
        $readmemh("edge_stim.hex",stim);$readmemh("edge_gold.hex",gold);
        repeat(4) @(negedge clk);
        for(i=0;i<N+L+2;i=i+1) begin
            @(negedge clk);rst_n=1;sample=(i<N)?stim[i]:32'd0;
            @(posedge clk);
            j=i-L;
            reference=(j>=0&&j<N)?stim[j]:32'd0;
            pixref=(j>=0&&j<N)?gold[j]:9'd0;
            if(de!==reference[31] || x!==reference[29:19] || y!==reference[18:8] ||
               mag!==pixref[8:1] || edge_bit!==pixref[0]) begin
                if(errors<12)$display("FAIL i=%0d src=%0d xy=%0d,%0d expected=%0d,%0d de=%b/%b mag=%0d/%0d edge=%b/%b",
                    i,j,x,y,reference[29:19],reference[18:8],de,reference[31],mag,pixref[8:1],edge_bit,pixref[0]);
                errors=errors+1;
            end
            if(de)valid_count=valid_count+1;
        end
        if(errors || valid_count!=NF*W*H)$fatal(1,"edge stream FAIL errors=%0d active=%0d",errors,valid_count);
        $display("EDGE_STREAM PASS cycles=%0d active=%0d latency=%0d",N,valid_count,L);
        $finish;
    end
endmodule
