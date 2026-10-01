# FPGA Flash Baseline - 2026-09-26

This document is the recovery baseline for the HX1P35A camera project.

## Board and download facts

- Board: HX1P35A
- FPGA: PH1P35MDG324
- Download tool: TangDynasty 6.2.1 with Anlogic USB-JTAG Cable
- Current tested configuration: JTAG SRAM download
- JTAG SRAM contents are lost after power removal. Flash boot has not been verified.
- Camera: SC500 MIPI
- Display: HDMI, approximately 1024x600

The official HX1P35A HDL board manual states:

- Four push buttons are `KEY1` to `KEY4`; pressed is low, released is high.
- Button pins are `KEY1=D5`, `KEY2=A9`, `KEY3=B9`, and `KEY4=C7`.
- Four user switches are `SW1` to `SW4`; up is `1`, down is `0`.
- Switch pins are `SW1=A4`, `SW2=B4`, `SW3=E11`, and `SW4=D11`.
- `SW5` controls the buzzer connection and `SW6` selects the shared seven-segment/双色 LED resource; they are not free threshold controls.

The current top-level `I_button[1:0]` ports are constrained to `N2` and `J14`. The manual identifies these pins as GPIO expansion pins, not `KEY1` or `KEY2`. Do not use `I_button` as the board-key interface for threshold control without correcting the top-level ports and constraints.

## Authoritative current image

The board was restored to the RGB stable image after the 2026-09-24 tests:

| Role | File | SHA256 |
|---|---|---|
| Current board/default recovery image | `camera_color_logo_stable_20260924.bit` | `10987807E0EF29BA0439655B65A7A8928924FA1F7794771C31BA177686D24801` |

This image contains the live RGB camera display, color target detection, green target box, red center cross, yellow detection line, and ALOGIC logo. It is the preferred recovery image for field work until a newer image is explicitly tested and selected.

## Known recovery images

All files below are in `D:\FPGA\Project\camera\td_project` and have size 1,789,539 bytes.

| Role | File | SHA256 |
|---|---|---|
| RGB stable | `camera_color_logo_stable_20260924.bit` | `10987807E0EF29BA0439655B65A7A8928924FA1F7794771C31BA177686D24801` |
| Gray display | `camera_gray_display_20260924.bit` | `4A9F04FA8EC79D88356B81022567372766BFBAD2B4AFF6063BE5718C1972689F` |
| Gray threshold, RGB background | `camera_gray_threshold_20260924.bit` | `52756FCD52A14DF28EF780473070E0DDD6960585B4FFD8E557EB0DB5445F57D6` |
| Binary mask | `camera_binary_mask_20260924.bit` | `135DC05A1F522BB2CF5A2BDF95A4C9B0FE024785B473BF95ADC0F41D6447AC7D` |
| Binary mask aligned | `camera_binary_mask_aligned_20260924.bit` | `899552402A0D67AC52D385D9FA1C32D3D284F67CE54FFF23CD31664D6C082A31` |
| Binary inverted | `camera_binary_inverted_20260924.bit` | `B0765B0A6D3715090E7109BCD7BCE2C9EF2D5B7415E6D7FF63F3F0CADFC26E43` |
| TD final output at last build | `camera_final.bit` | `B0765B0A6D3715090E7109BCD7BCE2C9EF2D5B7415E6D7FF63F3F0CADFC26E43` |
| Mode-switch unified build (built 2026-10-01, not yet flashed) | `camera_modeswitch_20261001.bit` | `7E1C83680812D9896E6085D6BF45E4AEF0171D06F61A41E0B51649AC5FD0C08C` |

`camera_final.bit` is byte-identical to the inverted-binary image, so it is not the same as the currently selected RGB recovery image.

## Verification record

The following checks were completed on 2026-09-26:

- The TD project contains 13 bitstream files (`.bit`/`.bin`/`.fs` search).
- `vision_pipeline` is registered in `camera.al`.
- `vision_hdmi_adapter`/`vision_pipeline` is instantiated below `design_top_wrapper`.
- `pin.adc` and `camera.sdc` are present.
- The latest final timing report records `SWNS=2.061 ns`, `STNS=0`, `HWNS=0.020 ns`, and `HTNS=0`.
- The 2026-09-24 record reports successful JTAG chip validation (`PRG-2014`) for the tested images.

Before any new field test, verify the selected file hash against this table. After a new build, add its measured timing, hash, and actual board result before replacing the recovery image.

## 2026-10-01 mode-switch build

`camera_modeswitch_20261001.bit` merges the five display/detection modes into one image and adds
board-key switching, so it is the first build that supersedes the one-effect-per-bitstream layout.
It passed timing with `SWNS=1.625ns`, `STNS=0`, `HWNS=0.020ns`, and `HTNS=0`, and was built with
TD V6.2.168116 after the TD license was renewed on 2026-10-01.

It was flashed on 2026-10-01 and passed chip validation (`PRG-2014`). Board observation: mode
switching via KEY1/KEY2 works and the grayscale mode displays correctly, but the captured scene is
too dark for detection - the yellow (inverted binary) mode turns the whole screen white, i.e. nearly
all pixels fall below the fixed threshold of 96. Root cause is exposure/illumination, not the mode
logic; the `ae_set` manual exposure channel is disabled in this build (`I_btn` tied to `4'b1111`).
See `9.30修改记录.md` section 8.6 for the full result table and follow-ups.

The recovery baseline therefore stays `camera_color_logo_stable_20260924.bit` for now.

