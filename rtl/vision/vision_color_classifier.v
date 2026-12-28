// Shared RGB classifier. Subtracting the common RGB pedestal rejects additive
// illumination/white reflection; delta/chroma is hue-like and scale invariant.
// A small brightness-dependent noise floor prevents near-gray colour chatter.
module vision_color_classifier #(
 parameter integer MIN_VALUE=12, MIN_CHROMA=8,
 parameter integer DOMINANCE_Q8=112
)(input wire [23:0] I_rgb, output wire [1:0] O_color);
 wire [7:0] r=I_rgb[23:16],g=I_rgb[15:8],b=I_rgb[7:0];
 wire [7:0] hi=r>g ? (r>b?r:b) : (g>b?g:b);
 wire [7:0] lo=r<g ? (r<b?r:b) : (g<b?g:b);
 wire [7:0] second=r==hi ? (g>b?g:b) : (g==hi ? (r>b?r:b) : (r>g?r:g));
 wire [7:0] delta=hi-second;
 wire [7:0] chroma=hi-lo;
 // Captured blue material has a cyan cast: B-G is only 3..9 codes in shadow.
 // Preserve its connected surface instead of turning it into many holes.
 // Relax only toward cyan (G >= R). A purple-gray belt with R > G must
 // satisfy the normal dominance test, otherwise blue noise forms ribbons.
 wire [15:0] relative_limit=chroma*((b==hi && g>=r) ? 32:DOMINANCE_Q8);
 wire [7:0] noise_floor=(b==hi ? 3:4)+(hi>>6);
 // Dark neutral belt has a weak blue bias. Require either 12 codes of
 // chroma or 50% saturation; genuinely coloured shadows may stay below 12.
 // Bright desaturated objects still pass on absolute chroma (white light).
 // Pale green must not be punched into short, disconnected runs. Its hue
 // dominance and noise-floor tests still apply; keep the stricter blue floor.
 wire chroma_visible=(g==hi && chroma>=8) || (chroma>=12) || ({chroma,1'b0}>={1'b0,hi});
 // Reject weak purple/blue fringes in shadows. Above mid-gray, retain the
 // absolute-chroma path so added white light does not erase pale blue cards.
 wire blue_shadow_ok=b!=hi || hi>=128 || ({chroma,3'b0}>=hi*11'd3);
 wire valid=(hi>=MIN_VALUE) && (chroma>=MIN_CHROMA) && chroma_visible && blue_shadow_ok && (delta>=noise_floor) && ({delta,8'b0}>relative_limit);
 assign O_color=!valid ? 2'd0 : r==hi ? 2'd1 : g==hi ? 2'd2 : 2'd3;
endmodule
