`timescale 1ns/1ns
module uart_top #(parameter integer SYSCLKHZ = 25_000_000) (
    input  I_sysclk_p,
    input  I_uart_rx,
    output O_uart_tx
);
    UART_Example_Top #(.SYSCLKHZ(SYSCLKHZ)) impl (
        .I_sysclk_p(I_sysclk_p),
        .I_uart_rx(I_uart_rx),
        .O_uart_tx(O_uart_tx)
    );
endmodule
