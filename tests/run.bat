@echo off
rem Usage: set GODOT=C:\path\to\godot.exe  &  tests\run.bat
if "%GODOT%"=="" set GODOT=godot
"%GODOT%" --headless --path "%~dp0.." --import >nul 2>&1
"%GODOT%" --headless --path "%~dp0.." -s res://tests/run_tests.gd
