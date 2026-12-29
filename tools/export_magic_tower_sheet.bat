@echo off
setlocal
rem Re-export assets\tower\magic_tower.aseprite to a horizontal sheet (7 frames x 32x32) + JSON metadata.
rem Requires Aseprite at the path below.
set "ASEPRITE=C:\Program Files\Aseprite\Aseprite.exe"
for %%I in ("%~dp0..") do set "PROJECT=%%~fI"
if not exist "%ASEPRITE%" goto :no_aseprite
"%ASEPRITE%" -b "%PROJECT%\assets\tower\magic_tower.aseprite" --sheet "%PROJECT%\assets\tower\magic_tower_sheet.png" --data "%PROJECT%\assets\tower\magic_tower_sheet.json" --format json-array --sheet-type horizontal
if errorlevel 1 goto :failed
echo Exported: assets\tower\magic_tower_sheet.png and magic_tower_sheet.json
exit /b 0

:no_aseprite
echo Aseprite not found at "%ASEPRITE%".
echo Edit ASEPRITE in this script, or export magic_tower_sheet.png manually from magic_tower.aseprite.
exit /b 1

:failed
echo Export failed.
exit /b 1
