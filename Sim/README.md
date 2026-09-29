# RTL 仿真入口

当前最小回归覆盖：

```text
RGB888 -> (77R + 150G + 29B) >> 8 -> 固定阈值 50
```

testbench 使用 16×12、连续两帧的确定性像素流，检查：

- 像素输出和阈值边界；
- `valid` 在流水线中的连续性；
- `sof/eol/eof` 与对应像素保持对齐；
- 输入输出有效像素总数一致。

在 `D:\FPGA\Project\Sim` 中执行：

```powershell
& 'C:\altera\14.1\modelsim_ase\win32aloem\vsim.exe' -c -do run_pixel_chain.do
```

当前链路是无背压、固定一拍级联延迟模型；Sobel/行缓存和统计模块加入后，需要扩展接口协议和 scoreboard。
