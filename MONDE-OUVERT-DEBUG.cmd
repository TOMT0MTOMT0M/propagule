@echo off
rem Le monde ouvert avec le menu de debug (F1) : docs\systemes\debug-monde-ouvert.md.
rem Prend la version jouable figee (out\jouable) si elle porte deja le debug, sinon l'arbre de travail.
rem "MONDE-OUVERT-DEBUG.cmd travail" force l'arbre de travail. Console dans un fichier :
rem   out\console\debug-AAAAMMJJ-HHMMSS.log  (le dernier est aussi copie dans out\console\dernier.log)
rem La sauvegarde du debug est a part : la partie du monde ouvert n'est pas touchee.
setlocal
set "ROOT=%~dp0"
set "GODOT=T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe"
if defined PROPAGULE_GODOT set "GODOT=%PROPAGULE_GODOT%"
set "PROJECT=%ROOT%out\jouable\godot"
if /i "%~1"=="travail" set "PROJECT=%ROOT%godot"
if not exist "%PROJECT%\world\debug\debug_menu.gd" set "PROJECT=%ROOT%godot"
if not exist "%ROOT%out\console" mkdir "%ROOT%out\console"
for /f %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "STAMP=%%i"
set "LOG=%ROOT%out\console\debug-%STAMP%.log"
echo Jeu : %PROJECT%
echo Console : %LOG%
rem Calque de capture de Twitch Studio ecarte pour ce seul lancement (setlocal) ; rien ne change sur la machine.
set "DISABLE_TWITCH_VULKAN_OVERLAY=1"
"%GODOT%" --path "%PROJECT%" -- --world=open --debug "--captures=%ROOT%out\captures" > "%LOG%" 2>&1
copy /y "%LOG%" "%ROOT%out\console\dernier.log" > nul
powershell -NoProfile -Command "$e = (Select-String -Path '%LOG%' -Pattern '^(SCRIPT ERROR|SHADER ERROR|ERROR:)').Count; Write-Host \"Lignes d'erreur dans la console : $e\""
endlocal
