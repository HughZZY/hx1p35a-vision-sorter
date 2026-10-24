create_clock -name {sys_clk_50m} -period 20.000 -waveform {0.000 10.000} [get_ports {I_sys_clk}]
create_clock -name {mipi_rx_ck_pad} -period 2.222 -waveform {0.000 1.111} [get_nets {IO_rx_clk_pad_p}]

derive_clocks

# PROC Gray counter crossing: bound source-register to first synchronizer
# stage propagation below the 20 ns source period (2 ns margin). This replaces
# the unrelated phase-based setup requirement only on this CDC bus. Both Gray
# synchronizer stages and all downstream paths retain their normal checks.
set_max_delay -datapath_only 18.000 \
    -from [get_regs {S_proc_ticks_gray[0] S_proc_ticks_gray[1] S_proc_ticks_gray[2] S_proc_ticks_gray[3] S_proc_ticks_gray[4] S_proc_ticks_gray[5] S_proc_ticks_gray[6] S_proc_ticks_gray[7] S_proc_ticks_gray[8] S_proc_ticks_gray[9] S_proc_ticks_gray[10] S_proc_ticks_gray[11] S_proc_ticks_gray[12] S_proc_ticks_gray[13] S_proc_ticks_gray[14] S_proc_ticks_gray[15] S_proc_ticks_gray[16] S_proc_ticks_gray[17] S_proc_ticks_gray[18] S_proc_ticks_gray[19] S_proc_ticks_gray[20] S_proc_ticks_gray[21] S_proc_ticks_gray[22] S_proc_ticks_gray[23] S_proc_ticks_gray[24] S_proc_ticks_gray[25] S_proc_ticks_gray[26] S_proc_ticks_gray[27] S_proc_ticks_gray[28] S_proc_ticks_gray[29] S_proc_ticks_gray[30] S_proc_ticks_gray[31]}] \
    -to [get_regs {S_proc_ticks_gray_meta[0] S_proc_ticks_gray_meta[1] S_proc_ticks_gray_meta[2] S_proc_ticks_gray_meta[3] S_proc_ticks_gray_meta[4] S_proc_ticks_gray_meta[5] S_proc_ticks_gray_meta[6] S_proc_ticks_gray_meta[7] S_proc_ticks_gray_meta[8] S_proc_ticks_gray_meta[9] S_proc_ticks_gray_meta[10] S_proc_ticks_gray_meta[11] S_proc_ticks_gray_meta[12] S_proc_ticks_gray_meta[13] S_proc_ticks_gray_meta[14] S_proc_ticks_gray_meta[15] S_proc_ticks_gray_meta[16] S_proc_ticks_gray_meta[17] S_proc_ticks_gray_meta[18] S_proc_ticks_gray_meta[19] S_proc_ticks_gray_meta[20] S_proc_ticks_gray_meta[21] S_proc_ticks_gray_meta[22] S_proc_ticks_gray_meta[23] S_proc_ticks_gray_meta[24] S_proc_ticks_gray_meta[25] S_proc_ticks_gray_meta[26] S_proc_ticks_gray_meta[27] S_proc_ticks_gray_meta[28] S_proc_ticks_gray_meta[29] S_proc_ticks_gray_meta[30] S_proc_ticks_gray_meta[31]}]

rename_clock -name {pll_clk_100m} [get_clocks {u_PLL/ph1p_phy_pll_wrapper_25a56e5ce2f9_Inst/u_PH1P_PHY_PLL.clkc[0]}]
rename_clock -name {pll_clk_24m} [get_clocks {u_PLL/ph1p_phy_pll_wrapper_25a56e5ce2f9_Inst/u_PH1P_PHY_PLL.clkc[1]}]
rename_clock -name {HDMI_PIXEL_CLK} [get_clocks {u_PLL/ph1p_phy_pll_wrapper_25a56e5ce2f9_Inst/u_PH1P_PHY_PLL.clkc[4]}]
rename_clock -name {HDMI_SERIAL_CLK} [get_clocks {u_PLL/ph1p_phy_pll_wrapper_25a56e5ce2f9_Inst/u_PH1P_PHY_PLL.clkc[5]}]

rename_clock -name {MIPI_RX_BYTE_CLK} [get_clocks {u_mipi_dphy_rx_ph1p_mipiio_wrapper/u_ph1p_mipiio_rx_wrapper/u_PH1P_LOGIC_DPHY_MIPI_RX.o_fabric_div4_8_clk}]


set_clock_groups -asynchronous \
    -group [get_clocks {mipi_rx_ck_pad MIPI_RX_BYTE_CLK}] \
    -group [get_clocks {sys_clk_50m pll_clk_100m pll_clk_24m HDMI_PIXEL_CLK HDMI_SERIAL_CLK}]

# The DDR user clock is a generated clock with a hierarchical name. Keep its
# asynchronous relationship explicit for the two video-facing clock domains.
set_clock_groups -asynchronous \
    -group [get_clocks {HDMI_PIXEL_CLK}] \
    -group [get_clocks {u_ph1p35_324_ddr_wrapper/u_ddr2/ph1p_ddrmc_wrapper/ph1p_ddrmc_top/u_ddr_phy/u_ddrphy_top/u_ddrphy_clk/u_pll1/u_pll_inst.clkc[0]}]
set_clock_groups -asynchronous \
    -group [get_clocks {MIPI_RX_BYTE_CLK}] \
    -group [get_clocks {u_ph1p35_324_ddr_wrapper/u_ddr2/ph1p_ddrmc_wrapper/ph1p_ddrmc_top/u_ddr_phy/u_ddrphy_top/u_ddrphy_clk/u_pll1/u_pll_inst.clkc[0]}]
set_clock_groups -asynchronous \
    -group [get_clocks {u_ph1p35_324_ddr_wrapper/u_ddr2/ph1p_ddrmc_wrapper/ph1p_ddrmc_top/u_ddr_phy/u_ddrphy_top/u_ddrphy_clk/u_pll0/u_pll_inst.clkc[3]}] \
    -group [get_clocks {u_ph1p35_324_ddr_wrapper/u_ddr2/ph1p_ddrmc_wrapper/ph1p_ddrmc_top/u_ddr_phy/u_ddrphy_top/u_ddrphy_clk/u_pll1/u_pll_inst.clkc[0]}]

# Only asynchronous synchronizer FIRST stages are exempt. Stage-to-stage
# timing and the held multi-bit snapshot buses remain timed.
set_false_path -to [get_regs {u_mode_ctrl/sync1[0] u_mode_ctrl/sync1[1] u_mode_ctrl/sync1[2] u_mode_ctrl/sync1[3] u_auto_exposure/stats_sync[0] u_auto_exposure/ack_sync[0] u_ae_status/req_sync[0] u_ae_status/ack_sync[0] capture_sync[0]}]
set_false_path -to [get_regs {u_wb_status/req_sync[0] u_wb_status/ack_sync[0]}]

# Bundled-data handshakes: the source holds each payload while its toggle
# crosses two synchronizer flops. The destination consumes it on the next
# edge, so data has at least two destination periods to settle (38.46 ns
# for status and 83.08 ns for AE statistics). Bound only these data paths
# to 18 ns, less than ONE shortest destination period, instead of timing
# unrelated PLL edges separated by 0.76/0.79 ns. No other paths are exempt.
set_max_delay -datapath_only 18.000 \
    -from [get_regs {u_ae_status/held[0] u_ae_status/held[1] u_ae_status/held[2] u_ae_status/held[3] u_ae_status/held[4] u_ae_status/held[5] u_ae_status/held[6] u_ae_status/held[7] u_ae_status/held[8] u_ae_status/held[9] u_ae_status/held[10] u_ae_status/held[11] u_ae_status/held[12] u_ae_status/held[13] u_ae_status/held[14] u_ae_status/held[15] u_ae_status/held[16] u_ae_status/held[17] u_ae_status/held[18] u_ae_status/held[19] u_ae_status/held[20] u_ae_status/held[21] u_ae_status/held[22] u_ae_status/held[23] u_ae_status/held[24] u_ae_status/held[25] u_ae_status/held[26] u_ae_status/held[27] u_ae_status/held[28] u_ae_status/held[29] u_ae_status/held[30] u_ae_status/held[31] u_ae_status/held[32] u_ae_status/held[33] u_ae_status/held[34] u_ae_status/held[35]}] \
    -to [get_regs {u_ae_status/O_data[0] u_ae_status/O_data[1] u_ae_status/O_data[2] u_ae_status/O_data[3] u_ae_status/O_data[4] u_ae_status/O_data[5] u_ae_status/O_data[6] u_ae_status/O_data[7] u_ae_status/O_data[8] u_ae_status/O_data[9] u_ae_status/O_data[10] u_ae_status/O_data[11] u_ae_status/O_data[12] u_ae_status/O_data[13] u_ae_status/O_data[14] u_ae_status/O_data[15] u_ae_status/O_data[16] u_ae_status/O_data[17] u_ae_status/O_data[18] u_ae_status/O_data[19] u_ae_status/O_data[20] u_ae_status/O_data[21] u_ae_status/O_data[22] u_ae_status/O_data[23] u_ae_status/O_data[24] u_ae_status/O_data[25] u_ae_status/O_data[26] u_ae_status/O_data[27] u_ae_status/O_data[28] u_ae_status/O_data[29] u_ae_status/O_data[30] u_ae_status/O_data[31] u_ae_status/O_data[32] u_ae_status/O_data[33] u_ae_status/O_data[34] u_ae_status/O_data[35]}]
set_max_delay -datapath_only 18.000 \
    -from [get_regs {u_auto_exposure/stats_payload[0] u_auto_exposure/stats_payload[1] u_auto_exposure/stats_payload[2] u_auto_exposure/stats_payload[3] u_auto_exposure/stats_payload[4]}] \
    -to [get_regs {u_auto_exposure/previous_direction[0] u_auto_exposure/previous_direction[1] u_auto_exposure/previous_saturation u_auto_exposure/pending u_auto_exposure/pending_direction[0] u_auto_exposure/pending_direction[1] u_auto_exposure/pending_saturation u_auto_exposure/O_ae_state[0] u_auto_exposure/O_ae_state[1] u_auto_exposure/O_ae_state[2]}]
