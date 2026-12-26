@echo off
rem Le satellite (docs\technique\satellite.md) : regarder le monde d'en haut, a la main, de la planete au sol.
rem Lance l'arbre de travail (godot\), jamais la version jouable : l'outil n'y est pas fige.
rem "SATELLITE.cmd --seed=2 --lat=12 --lon=20 --alt=5000" : graine et depart, tous facultatifs.
rem Console : out\console\satellite.log. Reglages et cache a part (out\studio\satellite-appdata).
setlocal
set "ROOT=%~dp0"
set "GODOT=T:\tools\godot\4.8\Godot_v4.8-stable_win64_console.exe"
if defined PROPAGULE_GODOT set "GODOT=%PROPAGULE_GODOT%"
if not exist "%ROOT%out\console" mkdir "%ROOT%out\console"
if not exist "%ROOT%out\studio\satellite-appdata" mkdir "%ROOT%out\studio\satellite-appdata"
set "APPDATA=%ROOT%out\studio\satellite-appdata"
set "LOG=%ROOT%out\console\satellite.log"
echo Satellite : %ROOT%godot
echo Console : %LOG%
rem Calque de capture de Twitch Studio ecarte pour ce seul lancement (setlocal) ; rien ne change sur la machine.
set "DISABLE_TWITCH_VULKAN_OVERLAY=1"
"%GODOT%" --path "%ROOT%godot" --windowed --resolution 1600x900 res://satellite/satellite.tscn -- %* > "%LOG%" 2>&1
findstr /b /c:"SCRIPT ERROR" /c:"SHADER ERROR" /c:"ERROR:" "%LOG%" | findstr /v /c:"at exit"
endlocal
