@echo off
setlocal
set "mode="
if /i "%~1"=="demo" set "mode=--demo"
if /i "%~1"=="history" set "mode=--history-demo"
if /i "%~1"=="supply" set "mode=--supply-trial"
"%~dp0tools\launch.cmd" game %mode%
