@echo off
title Mods du groupe - RimWorld multijoueur
rem Installe les mods du groupe, puis aligne liste, reglages et versions sur la session de Raysor. RimWorld ferme.
rem SOURCE : vide = les fichiers a cote de celui-ci ; sinon une adresse https (publier.ps1 la remplit).
set "SOURCE=https://github.com/MrRaysor/RimWorld-Modpack-Multijoueur/releases/latest/download"
if not "%SOURCE%"=="" goto enligne
if not exist "%~dp0installer.ps1" goto incomplet
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer.ps1" %*
goto fin
:enligne
set "TEMPO=%TEMP%\mods-du-groupe-installer.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$ErrorActionPreference = 'Stop'; [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072; (New-Object Net.WebClient).DownloadFile($env:SOURCE + '/installer.ps1', $env:TEMPO)"
if errorlevel 1 goto reseau
powershell -NoProfile -ExecutionPolicy Bypass -File "%TEMPO%" -Source "%SOURCE%" %*
goto fin
:reseau
echo Telechargement impossible : pas d'internet, ou Raysor n'a pas encore publie de session.
echo Relance ce fichier dans quelques minutes. Rien n'a ete modifie.
cmd /c exit 2
goto fin
:incomplet
echo Des fichiers manquent a cote d'Installer.bat : extrais tout le dossier du .zip, puis relance. Rien n'a ete modifie.
cmd /c exit 2
:fin
set "CODE=%ERRORLEVEL%"
echo.
pause
exit /b %CODE%
