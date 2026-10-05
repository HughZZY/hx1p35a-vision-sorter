# JTAG precheck — 2026-10-01

Read-only verification succeeded at 19:43:43 (Asia/Shanghai). No bitstream was downloaded; no Flash operation or FPGA refresh was issued.

## Verified hardware

- TD version: 6.2.168116, executable `D:\FPGA\Anlogic\TD6.2.1\bin\td_commands_prompt.exe`.
- `hwserver.exe -L` returned `0,123456789,Anlogic,USB-JTAG Cable`.
- USB VID/PID: `0403:6042`; interface A / MI_00 is JTAG, interface B / MI_01 supplies COM7.
- TD `read_device_id -host_name 127.0.0.1:15555` returned `PH1P35MDG324`, matching the configured target.
- A numeric hexadecimal IDCODE was not printed by this command; only the verified device model is available.
- No video-capture device was identified. This scan provides no evidence of displayed image quality.

## Working connection

The FTDI adapter requires AL-LINK-FT / RBB mode. The old `allink` cable mode failed to open cable 0 and 1; those failures did not indicate an absent FPGA.

A hidden hardware server was started only after checking that TCP port 15555 was free:

```powershell
Start-Process -FilePath 'D:\FPGA\Anlogic\TD6.2.1\bin\hwserver.exe' `
  -ArgumentList @('-r','-s','15555','-f','1','-V','0x0403','-p','0x6042','-I','123456789','-c','A') `
  -WindowStyle Hidden
```

At creation, its PID was 46600. Check the process identity and port before reuse; PIDs may be recycled. The server remains available for the ongoing board-validation task. No other service was stopped.

The successful read-only TD script was:

```tcl
connect_cable -host_name 127.0.0.1:15555
read_device_id -host_name 127.0.0.1:15555
exit
```

Invoke a TD script by passing its absolute path, using `/` separators:

```powershell
& 'D:\FPGA\Anlogic\TD6.2.1\bin\td_commands_prompt.exe' 'C:/absolute/path/script.cmds'
```

## Prepared SRAM operation — not executed

After the **new** build's final setup and hold TNS are both zero and the bitstream matches that build, its volatile configuration can use:

```tcl
connect_cable -host_name 127.0.0.1:15555
download -mode jtag -bit {ABSOLUTE_PATH_TO_VERIFIED_NEW_BIT} -host_name 127.0.0.1:15555
exit
```

The installed `D:\FPGA\Anlogic\TD6.2.1\doc\config\config.json` explicitly maps `PROGRAM_SRAM` to `jtag`, and `PROGRAM_FLASH` to `program_spi -v`. The prepared command uses the former. The exact download success message and subsequent live-board behavior remain unverified until that future operation.

The installed OneCable manual documents AL-LINK-FT local/remote RBB service in `D:\FPGA\Anlogic\TD6.2.1\doc\Tools_UG\UG009_OneCable_User_Guide.pdf`, PDF pages 10–11. `alps.exe` is unrelated to this download path; `hwserver.exe` plus the TD command interpreter is the working route.

## Evidence locations

- Workspace copy: `jtag_read_device_id.log` next to this note.
- Original successful TD log: `C:\Users\zzy\AppData\Local\Temp\codex_edge_stream_20261001\td_20261001_194343.log`.
- Server stdout/stderr: `jtag_hwserver.log` and `jtag_hwserver.err` in that same temporary directory.
- Server PID record: `jtag_hwserver.pid` in that same temporary directory.
