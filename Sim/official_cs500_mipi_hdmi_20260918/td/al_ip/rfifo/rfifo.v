/************************************************************\
**	Copyright (c) 2012-2025 Anlogic Inc.
**	All Right Reserved.
\************************************************************/
/************************************************************\
**	Build time: Jun 16 2025 11:15:52
**	TD version	:	6.1.155545
************************************************************/
`timescale 1 ns / 1 ps
module rfifo
(
  input                         rst,
  input                         clkw,
  input                         clkr,
  input                         we,
  input   [255:0]               di,
  input                         re,
  output  [31:0]                dout,
  output                        valid,
  output                        full_flag,
  output                        empty_flag,
  output                        afull,
  output                        aempty,
  output  [7:0]                 wrusedw,
  output  [10:0]                rdusedw,
  output                        wr_rst_done
);

  soft_fifo_al_af251f0bad1d
  #(
      .DATA_WIDTH_W(256),
      .DATA_WIDTH_R(32),
      .ADDR_WIDTH_W(8),
      .ADDR_WIDTH_R(11),
      .AL_FULL_NUM(253),
      .AL_EMPTY_NUM(2),
      .SHOW_AHEAD_EN(1),
      .OUTREG_EN("NOREG")
  )soft_fifo_al_af251f0bad1d_Inst
  (
      .rst(rst),
      .clkw(clkw),
      .clkr(clkr),
      .we(we),
      .di(di),
      .re(re),
      .dout(dout),
      .valid(valid),
      .full_flag(full_flag),
      .empty_flag(empty_flag),
      .afull(afull),
      .aempty(aempty),
      .wrusedw(wrusedw),
      .rdusedw(rdusedw),
      .wr_rst_done(wr_rst_done)
  );
endmodule
