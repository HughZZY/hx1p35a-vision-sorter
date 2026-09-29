derive_pll_clocks

# PLL
rename_clock -name usr_clk [get_clocks {ph1p_ddrmc_wrapper/u_ddr_phy/u_ddrphy_top/u_ddrphy_clk/u_pll/u_pll_inst.clkc[0]}]
rename_clock -name ctl_clk [get_clocks {ph1p_ddrmc_wrapper/u_ddr_phy/u_ddrphy_top/u_ddrphy_clk/u_pll/u_pll_inst.clkc[1]}]
rename_clock -name ddr_clk [get_clocks {ph1p_ddrmc_wrapper/u_ddr_phy/u_ddrphy_top/u_ddrphy_clk/u_pll/u_pll_inst.clkc[2]}]
rename_clock -name mcu_clk [get_clocks {ph1p_ddrmc_wrapper/u_ddr_phy/u_ddrphy_top/u_ddrphy_clk/u_pll/u_pll_inst.clkc[3]}]

set_clock_groups -asynchronous -group [get_clocks mcu_clk]
