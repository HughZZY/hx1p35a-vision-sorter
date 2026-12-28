// Fully streaming edge chain; no frame-sized image storage or global Canny.
// Raw Sobel / Gaussian5+Scharr -> full-precision NMS -> thresholds -> TWO
// candidate-constrained 8-neighbor expansions. Weak paths >2 steps from
// every strong seed are intentionally rejected (bounded local linking).
//
// EXACT LATENCY = 6*H_TOTAL+13 sample clocks, for every port and algorithm.
// Gaussian:2H+4, gradient:H+3, NMS:H+2, linking:2*(H+2).
// Inputs must describe a raster with H_TOTAL clocks per line, including
// blanking. Every clock advances. At least six blank rows per frame and
// six horizontal blank clocks permit border flushing. No valid pixels
// are removed: final outer six pixels are output as black with O_de=1.
// I_scharr follows the center pixel through every processing stage.
// Coordinates describe complete, ordered rasters starting at (0,0).
// Delay only de/sof/eol/profile, then reconstruct coordinates at the output;
// do not spend frame-line RAM on repetitive x/y counters.
module vision_edge_stream #(
    parameter integer IMG_W = 1024,
    parameter integer IMG_H = 600,
    parameter integer H_TOTAL = 1344,
    parameter integer COORD_W = 11,
    parameter integer LOW_THRESHOLD = 8,
    parameter integer HIGH_THRESHOLD = 16
)(
    input wire I_clk,
    input wire I_rst_n,
    input wire I_de,
    input wire [COORD_W-1:0] I_x,I_y,
    input wire [7:0] I_gray,
    input wire I_scharr,
    output wire O_de,
    output wire [COORD_W-1:0] O_x,O_y,
    output wire [7:0] O_magnitude,
    output wire O_edge
);
    localparam integer LATENCY = 6*H_TOTAL + 13;
    localparam integer MW = 4;
    localparam integer LG = 2*H_TOTAL+4;
    localparam integer LW = H_TOTAL+1;
    localparam integer LS = H_TOTAL+2;
    wire [MW-1:0] meta_in={I_de,I_scharr,
        I_de&&(I_x==0)&&(I_y==0),I_de&&(I_x==IMG_W-1)};
    wire [MW-1:0] meta_gauss,meta_window,meta_gradient,meta_nms,meta_out;
    wire [7:0] gaussian;
    vision_gaussian5 #(.H_TOTAL(H_TOTAL)) u_gauss
        (I_clk,I_rst_n,I_de ? I_gray : 8'd0,gaussian);
    vision_delay #(.WIDTH(MW),.CYCLES(LG)) dg(I_clk,I_rst_n,meta_in,meta_gauss);
    wire [7:0] raw_aligned;
    vision_delay #(.WIDTH(8),.CYCLES(LG)) dr(I_clk,I_rst_n,I_de ? I_gray : 8'd0,raw_aligned);
    wire [7:0] gradient_input=meta_gauss[2] ? gaussian : raw_aligned;

    wire [7:0] p00,p01,p02,p10,p11,p12,p20,p21,p22;
    vision_window3 #(.WIDTH(8),.H_TOTAL(H_TOTAL)) u_gradient_window
        (I_clk,I_rst_n,gradient_input,p00,p01,p02,p10,p11,p12,p20,p21,p22);
    vision_delay #(.WIDTH(MW),.CYCLES(LW)) dw(I_clk,I_rst_n,meta_gauss,meta_window);
    wire scharr_center=meta_window[2];
    wire signed [12:0] dx_top=$signed({5'b0,p02})-$signed({5'b0,p00});
    wire signed [12:0] dx_mid=$signed({5'b0,p12})-$signed({5'b0,p10});
    wire signed [12:0] dx_bot=$signed({5'b0,p22})-$signed({5'b0,p20});
    wire signed [12:0] dy_left=$signed({5'b0,p20})-$signed({5'b0,p00});
    wire signed [12:0] dy_mid=$signed({5'b0,p21})-$signed({5'b0,p01});
    wire signed [12:0] dy_right=$signed({5'b0,p22})-$signed({5'b0,p02});
    reg signed [12:0] gx,gy;
    reg [12:0] magnitude;
    reg [1:0] direction;
    wire [12:0] ax=gx[12] ? -gx : gx;
    wire [12:0] ay=gy[12] ? -gy : gy;
    // Q8 tan(22.5 degrees), tan(67.5 degrees), rounded to integers.
    wire [22:0] y256={2'b0,ay,8'b0};
    wire [22:0] wide_ax={10'b0,ax};
    wire [22:0] x106=(wide_ax<<6)+(wide_ax<<5)+(wide_ax<<3)+(wide_ax<<1);
    wire [22:0] x618=(wide_ax<<9)+x106;
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin gx<=0;gy<=0;magnitude<=0;direction<=0; end
        else begin
            if (scharr_center) begin
                gx <= (dx_top<<<1)+dx_top+(dx_mid<<<3)+(dx_mid<<<1)+(dx_bot<<<1)+dx_bot;
                gy <= (dy_left<<<1)+dy_left+(dy_mid<<<3)+(dy_mid<<<1)+(dy_right<<<1)+dy_right;
            end else begin
                gx <= dx_top+(dx_mid<<<1)+dx_bot;
                gy <= dy_left+(dy_mid<<<1)+dy_right;
            end
            magnitude <= ax+ay;
            if (y256 <= x106) direction<=0;
            else if (y256 >= x618) direction<=2;
            else direction <= (gx[12] == gy[12]) ? 1 : 3;
        end
    end
    vision_delay #(.WIDTH(MW),.CYCLES(2)) dm(I_clk,I_rst_n,meta_window,meta_gradient);

    wire [15:0] g00,g01,g02,g10,g11,g12,g20,g21,g22;
    wire [15:0] gradient_token={meta_gradient[2],direction,magnitude};
    vision_window3 #(.WIDTH(16),.H_TOTAL(H_TOTAL)) u_nms_window
        (I_clk,I_rst_n,gradient_token,g00,g01,g02,g10,g11,g12,g20,g21,g22);
    wire [MW-1:0] meta_nms_center;
    vision_delay #(.WIDTH(MW),.CYCLES(LW)) dnc(I_clk,I_rst_n,meta_gradient,meta_nms_center);
    reg [12:0] before_mag,after_mag;
    always @(*) begin
        case (g11[14:13])
            0: begin before_mag=g10[12:0]; after_mag=g12[12:0]; end
            1: begin before_mag=g00[12:0]; after_mag=g22[12:0]; end
            2: begin before_mag=g01[12:0]; after_mag=g21[12:0]; end
            default: begin before_mag=g02[12:0]; after_mag=g20[12:0]; end
        endcase
    end
    // Asymmetric equality rule gives one deterministic side of plateaus.
    wire nms_keep=(g11[12:0]>before_mag)&&(g11[12:0]>=after_mag);
    wire [12:0] normalized=g11[15] ? (g11[12:0]>>4) : (g11[12:0]>>2);
    reg candidate,strong;
    reg [7:0] strength;
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin candidate<=0;strong<=0;strength<=0; end
        else begin
            candidate <= meta_nms_center[MW-1] && nms_keep && (normalized>=LOW_THRESHOLD);
            strong <= meta_nms_center[MW-1] && nms_keep && (normalized>=HIGH_THRESHOLD);
            strength <= (normalized>255) ? 8'd255 : normalized[7:0];
        end
    end
    vision_delay #(.WIDTH(MW),.CYCLES(1)) dn(I_clk,I_rst_n,meta_nms_center,meta_nms);

    wire cand1,edge1,cand2,edge2;
    vision_edge_link3 #(.H_TOTAL(H_TOTAL)) u_link1
        (I_clk,I_rst_n,candidate,strong,cand1,edge1);
    vision_edge_link3 #(.H_TOTAL(H_TOTAL)) u_link2
        (I_clk,I_rst_n,cand1,edge1,cand2,edge2);
    wire [MW+7:0] final_token;
    vision_delay #(.WIDTH(MW+8),.CYCLES(2*LS)) dout
        (I_clk,I_rst_n,{meta_nms,strength},final_token);
    assign meta_out=final_token[MW+7:8];
    assign O_de=meta_out[MW-1];
    reg [COORD_W-1:0] out_x,out_y;
    assign O_x=O_de ? (meta_out[1] ? 0 : out_x) : 0;
    assign O_y=O_de ? (meta_out[1] ? 0 : out_y) : 0;
    always @(posedge I_clk or negedge I_rst_n) begin
        if (!I_rst_n) begin out_x<=0;out_y<=0; end
        else if (O_de) begin
            if (meta_out[1]) begin
                out_x <= (IMG_W>1) ? 1 : 0;
                out_y <= (IMG_W>1) ? 0 : 1;
            end else if (meta_out[0]) begin
                out_x<=0;
                out_y <= (out_y==IMG_H-1) ? 0 : out_y+1'b1;
            end else out_x<=out_x+1'b1;
        end
    end
    wire interior=(O_x>=6)&&(O_x<IMG_W-6)&&(O_y>=6)&&(O_y<IMG_H-6);
    assign O_magnitude=(O_de && interior) ? final_token[7:0] : 8'd0;
    assign O_edge=O_de && interior && edge2;
endmodule

// One bounded geodesic expansion: E'=E | (candidate & dilate3(E)).
// Both outputs describe the same center, delayed H_TOTAL+2 clocks.
module vision_edge_link3 #(
    parameter integer H_TOTAL=1344
)(
    input wire I_clk,I_rst_n,I_candidate,I_edge,
    output reg O_candidate,O_edge
);
    localparam integer LATENCY=H_TOTAL+2;
    wire [1:0] p00,p01,p02,p10,p11,p12,p20,p21,p22;
    vision_window3 #(.WIDTH(2),.H_TOTAL(H_TOTAL)) w
        (I_clk,I_rst_n,{I_candidate,I_edge},p00,p01,p02,p10,p11,p12,p20,p21,p22);
    wire near_edge=p00[0]|p01[0]|p02[0]|p10[0]|p11[0]|p12[0]|p20[0]|p21[0]|p22[0];
    always @(posedge I_clk or negedge I_rst_n)
        if (!I_rst_n) begin O_candidate<=0;O_edge<=0; end
        else begin O_candidate<=p11[1];O_edge<=p11[0]|(p11[1]&&near_edge); end
endmodule
