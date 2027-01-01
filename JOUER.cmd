@echo off
rem Lance la version jouable figee (out\jouable) et ecrit toute la console du jeu dans un fichier :
rem   out\console\jeu-AAAAMMJJ-HHMMSS.log  (le dernier est aussi copie dans out\console\dernier.log)
rem "JOUER.cmd travail" lance l'arbre de travail au lieu de la version figee.
setlocal
set "ROOT=%~dp0"
set "GODOT=T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe"
if defined PROPAGULE_GODOT set "GODOT=%PROPAGULE_GODOT%"
set "PROJECT=%ROOT%out\jouable\godot"
rem Pose coupee juste entre ses deux changements de nom : la version d'avant est entiere a cote.
if not exist "%PROJECT%\project.godot" if exist "%ROOT%out\jouable-avant\godot\project.godot" set "PROJECT=%ROOT%out\jouable-avant\godot"
if /i "%~1"=="travail" set "PROJECT=%ROOT%godot"
if not exist "%PROJECT%\project.godot" set "PROJECT=%ROOT%godot"
if not exist "%ROOT%out\console" mkdir "%ROOT%out\console"
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "STAMP=%%i"
set "LOG=%ROOT%out\console\jeu-%STAMP%.log"
echo Jeu : %PROJECT%
echo Console : %LOG%
rem Calque de capture de Twitch Studio ecarte pour ce seul lancement (setlocal) ; rien ne change sur la machine.
set "DISABLE_TWITCH_VULKAN_OVERLAY=1"
"%GODOT%" --path "%PROJECT%" > "%LOG%" 2>&1
copy /y "%LOG%" "%ROOT%out\console\dernier.log" > nul
powershell -NoProfile -Command "$e = (Select-String -Path '%LOG%' -Pattern '^(SCRIPT ERROR|SHADER ERROR|ERROR:)').Count; Write-Host \"Lignes d'erreur dans la console : $e\""
endlocal
