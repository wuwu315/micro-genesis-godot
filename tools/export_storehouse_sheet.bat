@echo off
setlocal
rem Re-export assets\storehouse\storehouse.aseprite to a horizontal sheet (6 frames x 32x32) + JSON metadata.
rem Requires Aseprite at the path below.
set "ASEPRITE=C:\Program Files\Aseprite\Aseprite.exe"
for %%I in ("%~dp0..") do set "PROJECT=%%~fI"
if not exist "%ASEPRITE%" goto :no_aseprite
"%ASEPRITE%" -b "%PROJECT%\assets\storehouse\storehouse.aseprite" --sheet "%PROJECT%\assets\storehouse\storehouse_sheet.png" --data "%PROJECT%\assets\storehouse\storehouse_sheet.json" --format json-array --sheet-type horizontal
if errorlevel 1 goto :failed
echo Exported: assets\storehouse\storehouse_sheet.png and storehouse_sheet.json
exit /b 0

:no_aseprite
echo Aseprite not found at "%ASEPRITE%".
echo Edit ASEPRITE in this script, or export storehouse_sheet.png manually from storehouse.aseprite.
exit /b 1

:failed
echo Export failed.
exit /b 1
