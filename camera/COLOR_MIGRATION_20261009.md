# Color Migration To The Final 1024x600 Project

Date: 2026-10-09, Asia/Shanghai.

Source: `../camera_hdmi_1280x720`, Git commit
`73a9e4ea584644bc3ed3bf2c97bc9c1f2aab9c97`.
Target: `camera`, with five runtime-selectable modes retained.

## Preserved Algorithms And Parameters

- HDMI stays 1024x600, full raster 1344x635. Existing PLL and HDMI IP remain
  unchanged; the routed clock is approximately 52.002 MHz, serial 260.010 MHz.
- Origin, Color, Grey, Thresholding, and Edge remain selectable by the original
  four-key controls. Thresholding retains Otsu, iterative intermeans, fixed 96,
  and polarity. Edge retains Sobel, Gaussian/Scharr, strength/contour, low/high
  thresholds 8/16, and two-step weak-edge linking.
- ISP adopts the qualified Color source's black-level subtraction of 16 on R/G/B,
  one edge-preserving smoothing pass, compact frame white balance, 128 startup
  camera frames of white-paper reference at x672..771/y160..249, then held gains.
  The 32-clock payload guard and original FIFO/DDR read timing are retained.
- Color classifier thresholds and shape/tracking logic are imported unchanged.
  Four targets, production area 256, width/height 20, minimum run 8, ROI belt
  margin 16, category IDs 001..009, and Unknown suppression are retained.
- Counting direction remains left to right across camera x819. The fixed
  horizontal center line is y300. The full camera image now fills the output;
  no 128/60 screen offset is applied.
- Near threshold 20 pixels and Tilt threshold 15 degrees are retained, as is
  the separate Reverse reason. Visual confirmation/clear is three frames.
  Audible confirmation requires five consecutive frames for one tracked object
  and one reason; normal, missing, invalid, or deadline frames break it.
- Color preserves full frame/total decimal displays, per-color counts, measured
  analysis PROC, exposure/gain, belt/light status, WB/RAW/LIFT, shape labels,
  magenta alarm frames, and the updated 168x32 red/blue Logo with light backing.
  The shared Logo also appears in the other modes. Their Reverse status text
  is corrected from the old `TOUCHING` label to `REVERSE`.
- Sensor VTS, exposure/gain limits, I2C clock/timeouts, and AE recovery settings
  match the qualified Color source. No extra image smoothing pass is added.

## Timing And Resource Adaptation

`HDMI_PIXEL_CLK_HZ=52002000` is explicitly passed to mode debounce, buzzer,
and the display pipeline. Buzzer carrier remains approximately 4 kHz, with
200 ms sound / 800 ms silence. PROC divides measured analysis cycles by 52
for whole microseconds; quantization and the 0.004% clock rounding are retained
as display precision, not a claim of exact wall-clock measurement.

The common vision latency is `6*1344+17 = 8081` clocks. DDR read-token alignment
adds two clocks, and the existing HDMI mixer adds three: total 8086 clocks from
the original read request to mixer output. All modes share this latency.
The 47,040-clock vertical blanking exceeds the pipeline delay.

The first synthesis required 42 DSPs, exceeding the device's 40. Display lift's
8x7-bit multiplication was changed to an exact balanced shift/add expression;
all 32,768 input pairs passed an independent multiply/round/saturate reference.
No classifier, detection, edge, or threshold algorithm was removed.

The final source-matched routed build is
`build/integrated_20261009_140826_934_b99b09`. It uses 19,962 slices
(94.09%), 91 RAM, and 39 DSP. Setup WNS is +0.108 ns, hold WNS is
+0.020 ns, and setup/hold TNS are both zero under the slow/fast max/min
checks. The generated bitstream SHA256 is
`4869291ACBEE711B90E50FB94BCDA5353F20B40EC181B695574F26ED82EF0984`.

## Verification

- Controls, divider, Otsu/intermeans golden and 38,400-sample tests passed:
  `sim/color_migration_controls_20261009.log`.
- Full 1024x600 edge golden comparison passed, including 1,228,800 active pixels:
  `sim/color_migration_edge_20261009.log`.
- Initial five-mode switching, visual timing, buzzer, Near/Tilt/Reverse tests passed:
  `sim/color_migration_unit_20261009.log`.
- Five-mode static OSD renders were checked for layout and Logo:
  `sim/color_migration_render/osd_mode*.png`. These are synthetic RTL images.
- Full Color/mixer and five-mode regressions passed. The new warning-free
  rerun is in `sim/color_migration_final_verify_20261009/`:
  `tb_color_fullframe` reports 5,529,600 pixels and latency 8086;
  `tb_camera_modes_fullframe`, `tb_wb_snapshot_cdc`, and
  `tb_vision_osd_render` also pass.
- The four testbenches explicitly connect all newly added outputs, including
  Color counts, AE ROI validity, and HDMI mixer read-enable; the rerun reports
  zero simulator warnings.

No board download or Flash operation has been performed for this migration.
On-board acceptance of the source image does not establish acceptance of the
1024x600 migrated image. Startup calibration still requires the white-paper
reference in the same camera coordinates; SW5 must stay connected for sound.
