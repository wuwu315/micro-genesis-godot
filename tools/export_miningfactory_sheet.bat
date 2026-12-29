@echo off
setlocal
rem Re-export assets\mine\miningfactory.aseprite to a 1-frame sheet (32x32) + JSON metadata.
rem Requires Aseprite at the path below.
set "ASEPRITE=C:\Program Files\Aseprite\Aseprite.exe"
for %%I in ("%~dp0..") do set "PROJECT=%%~fI"
if not exist "%ASEPRITE%" goto :no_aseprite
"%ASEPRITE%" -b "%PROJECT%\assets\mine\miningfactory.aseprite" --sheet "%PROJECT%\assets\mine\miningfactory_sheet.png" --data "%PROJECT%\assets\mine\miningfactory_sheet.json" --format json-array --sheet-type horizontal
if errorlevel 1 goto :failed
echo Exported: assets\mine\miningfactory_sheet.png and miningfactory_sheet.json
exit /b 0

:no_aseprite
echo Aseprite not found at "%ASEPRITE%".
echo Edit ASEPRITE in this script, or export miningfactory_sheet.png manually from miningfactory.aseprite.
exit /b 1

:failed
echo Export failed.
exit /b 1
