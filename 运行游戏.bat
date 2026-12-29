@echo off
chcp 65001 >nul
rem Launch Micro Genesis (Godot 4.7.2 reimplementation) using the local engine in D:\liu\godot.
"D:\liu\godot\Godot_v4.7.2-stable_win64.exe" --path "%~dp0." %*
