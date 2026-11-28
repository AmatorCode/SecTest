@echo off
rem ============================================================
rem   Uruchom-Audytor-Bezpieczenstwa.bat
rem   Starter dla "Audytor Bezpieczenstwa Windows 11"
rem   - kliknij dwukrotnie, zeby uruchomic (bez otwierania PowerShell)
rem   - sam prosi o uprawnienia administratora (UAC)
rem   - sam znajduje najnowszy plik Audytor-...-v*.ps1 w tym folderze
rem   Umiesc ten plik w TYM SAMYM folderze co skrypt .ps1
rem ============================================================
setlocal enableextensions
title Audytor Bezpieczenstwa Windows 11
cd /d "%~dp0"

rem ---- Sprawdzenie uprawnien administratora ----
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo.
    echo  Prosze o zgode administratora - potwierdz w oknie UAC...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -WorkingDirectory '%~dp0' -Verb RunAs"
    exit /b
)

rem ---- Znajdz najnowszy skrypt audytora w tym folderze ----
set "SCRIPT="
for /f "delims=" %%F in ('dir /b /a-d /o-n "Audytor-Bezpieczenstwa-Win11-v*.ps1" 2^>nul') do (
    if not defined SCRIPT set "SCRIPT=%%F"
)

if not defined SCRIPT (
    echo.
    echo  BLAD: nie znaleziono pliku "Audytor-Bezpieczenstwa-Win11-v*.ps1"
    echo  Umiesc ten plik .bat w tym samym folderze co skrypt audytora.
    echo.
    pause
    exit /b 1
)

cls
echo  ====================================================
echo    AUDYTOR BEZPIECZENSTWA WINDOWS 11
echo    Plik: %SCRIPT%
echo  ====================================================
echo.
echo  Wybierz tryb skanowania:
echo     [1] Szybki        (najszybszy, podstawowe testy)
echo     [2] Standardowy   (domyslny)
echo     [3] Pelny         (najdokladniejszy, analiza forensic i dziennikow)
echo.
set "TRYB=Standard"
set /p "WYB=Numer trybu (Enter = 2): "
if "%WYB%"=="1" set "TRYB=Szybki"
if "%WYB%"=="3" set "TRYB=Pelny"

echo.
echo  Uruchamiam tryb: %TRYB%
echo  (raport HTML otworzy sie automatycznie po zakonczeniu)
echo.

powershell -NoProfile -ExecutionPolicy Bypass -File "%SCRIPT%" -Tryb %TRYB%

echo.
echo  ====================================================
echo    Gotowe. Raporty (HTML / JSON / CSV) sa w tym folderze.
echo    Mozesz zamknac to okno.
echo  ====================================================
pause >nul
endlocal
