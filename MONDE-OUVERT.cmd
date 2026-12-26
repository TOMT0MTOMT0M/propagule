@echo off
rem Ouvre la version jouable figee droit dans le monde ouvert, sans menu. Console dans un fichier :
rem   out\console\monde-AAAAMMJJ-HHMMSS.log  (le dernier est aussi copie dans out\console\dernier.log)
rem "MONDE-OUVERT.cmd travail" lance l'arbre de travail au lieu de la version figee.
setlocal
set "ROOT=%~dp0"
set "GODOT=T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe"
if defined PROPAGULE_GODOT set "GODOT=%PROPAGULE_GODOT%"
set "PROJECT=%ROOT%out\jouable\godot"
if /i "%~1"=="travail" set "PROJECT=%ROOT%godot"
if not exist "%PROJECT%\project.godot" set "PROJECT=%ROOT%godot"
if not exist "%ROOT%out\console" mkdir "%ROOT%out\console"
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "STAMP=%%i"
set "LOG=%ROOT%out\console\monde-%STAMP%.log"
echo Jeu : %PROJECT%
echo Console : %LOG%
rem Calque de capture de Twitch Studio ecarte pour ce seul lancement (setlocal) ; rien ne change sur la machine.
set "DISABLE_TWITCH_VULKAN_OVERLAY=1"
"%GODOT%" --path "%PROJECT%" -- --world=open > "%LOG%" 2>&1
copy /y "%LOG%" "%ROOT%out\console\dernier.log" > nul
powershell -NoProfile -Command "$e = (Select-String -Path '%LOG%' -Pattern '^(SCRIPT ERROR|SHADER ERROR|ERROR:)').Count; Write-Host \"Lignes d'erreur dans la console : $e\""
endlocal
