# Buzzer Debounce Verification - 2026-10-09

## Current behavior

- Each tracked object and each alarm reason uses its own consecutive-frame count.
- The buzzer qualifies on the fifth consecutive anomalous analyzed frame. Near,
  Tilt, and the production Reverse reason all qualify through this path.
- A normal frame, missing target, invalid analysis, missed analysis deadline,
  or reset breaks audible confirmation. A fresh five-frame sequence is required.
- The existing three-frame visual alarm confirmation/clear behavior is retained.
- Reuse the existing `tr_on` counters, widened from two to three bits and saturated
  at five. No new frame buffer or RAM/DSP is required.
- Buzzer clock is 75 MHz, with approximately 4 kHz carrier and 200 ms on / 800 ms
  off. Counter widths are limited to the required ranges.

## Hardware observation

The official board manual identifies SW5 as the physical buzzer connection
switch: upper position disconnected, lower position connected. The user confirmed
the buzzer test passed after resolving this switch issue. That observation
predates this debounce image. After the new image was downloaded, the user
reported that the current parameters work successfully and requested GitHub
publication. This is general on-board acceptance, not a recorded frame-by-frame
measurement of the debounce boundary. Keep SW5 connected.

## Qualified build

- Directory: `build/integrated_20261009_125827_952_9f7a43`
- Bitstream SHA256:
  `82B9F2EB391A2B385B6DB89A83400D2BECDFD23E948327FAC6D6043307A66F29`
- Routed setup WNS: +0.104 ns; hold WNS: +0.020 ns; both TNS: 0.
- Timing coverage: 94.90% under supplied constraints.
- Routed resources: 18,157 slices (85.58%), 80 RAM, 35 DSP.
- Relative to the restored baseline, synthesis registers decreased by 13 and
  LUTs by 35. Routed slices increased by 83 (0.39 percentage points); no routed
  slice reduction is claimed. RAM/DSP counts are unchanged.
- Current RTL/constraint hashes matched the build source manifest before download.

## Verification and SRAM download

All 23 full regression tests passed, including buzzer carrier/envelope,
Near/Tilt/Reverse five-frame confirmation, interrupted and missing-target
sequences, full-frame video, and AE recovery.

- Regression log: `sim/color_regression/buzzer_debounce_full_20261009.log`
- Timing record: `build/integrated_20261009_125827_952_9f7a43/timing_qualification.json`
- SRAM log: `build/integrated_20261009_125827_952_9f7a43/board/sram.log`
- Download record: `build/integrated_20261009_125827_952_9f7a43/board/sram_result.json`

SRAM download started at 13:10:48 Asia/Shanghai. JTAG download completed in
9.413713 seconds. Masked `x_rdbk` completed in 72.204347 seconds using the matching
`.bmk`; both command completion records were reviewed, with no error or mismatch.
Only volatile SRAM was programmed. Configuration readback does not establish
on-board video or audible behavior.
