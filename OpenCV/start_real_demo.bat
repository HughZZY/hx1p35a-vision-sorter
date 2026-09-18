@echo off
setlocal
set "PYTHON_EXE=C:\Users\zzy\AppData\Local\Programs\Python\Python314\python.exe"
if not exist "%PYTHON_EXE%" set "PYTHON_EXE=python"
"%PYTHON_EXE%" "%~dp0run_demo.py" --select-source --color-space rgb --min-area 500 --max-single-width 190 --max-single-height 170 --loop
if errorlevel 1 pause
