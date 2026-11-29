@echo off
rem ============================================================
rem   Audytor Bezpieczenstwa Windows 11 - WSZYSTKO W JEDNYM PLIKU
rem   Kliknij dwukrotnie, zeby uruchomic (bez otwierania PowerShell).
rem   Ten jeden plik laczy starter (.bat) i pelny skrypt audytu.
rem ============================================================
setlocal enableextensions
title Audytor Bezpieczenstwa Windows 11
cd /d "%~dp0"

rem ---- Uprawnienia administratora (UAC) ----
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo.
    echo  Prosze o zgode administratora - potwierdz w oknie UAC...
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -WorkingDirectory '%~dp0' -Verb RunAs"
    exit /b
)

rem ---- Wybor trybu skanowania ----
cls
echo  ====================================================
echo    AUDYTOR BEZPIECZENSTWA WINDOWS 11  (plik all-in-one)
echo  ====================================================
echo.
echo     [1] Szybki        (podstawowe testy)
echo     [2] Standardowy   (domyslny)
echo     [3] Pelny         (najdokladniejszy)
echo.
set "TRYB=Standard"
set /p "WYB=Numer trybu (Enter = 2): "
if "%WYB%"=="1" set "TRYB=Szybki"
if "%WYB%"=="3" set "TRYB=Pelny"

rem ---- Rozpakowanie czesci PowerShell do pliku tymczasowego ----
set "PS1=%TEMP%\Audytor_%RANDOM%%RANDOM%.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "$t=Get-Content -LiteralPath '%~f0' -Raw; $n='#===PS'+'CODE===#'; $i=$t.IndexOf($n); if($i -lt 0){exit 2}; $i+=$n.Length; [System.IO.File]::WriteAllText($env:PS1, $t.Substring($i), [System.Text.Encoding]::UTF8)"
if not exist "%PS1%" (
    echo.
    echo  BLAD: nie udalo sie przygotowac skryptu audytu.
    pause
    exit /b 1
)

echo.
echo  Uruchamiam tryb: %TRYB%
echo  (raport HTML otworzy sie po zakonczeniu; pliki zapisza sie obok tego pliku)
echo.

powershell -NoProfile -ExecutionPolicy Bypass -File "%PS1%" -Tryb %TRYB% -OutputPath "%~dp0."

del "%PS1%" >nul 2>&1

echo.
echo  ====================================================
echo    Gotowe. Raporty (HTML / JSON / CSV) sa w tym folderze.
echo    Mozesz zamknac to okno.
echo  ====================================================
pause >nul
exit /b

#===PSCODE===#
<#
=====================================================================
  Audytor Bezpieczenstwa Windows 11  (wersja 3.3)
  Amator Code (c) 2026. Darmowe do uzytku prywatnego i firmowego, bez prawa sprzedazy - patrz plik LICENSE.
---------------------------------------------------------------------
  Narzedzie TYLKO DO ODCZYTU. Audytuje wlasny komputer i NIE zmienia
  zadnych ustawien. Naprawy sa zapisywane do osobnego pliku Naprawa.ps1,
  ktory uruchamiasz RECZNIE po przejrzeniu (v3.0: z punktem przywracania
  i kopia kluczy rejestru przed zmiana).

  NOWOSCI v3.0 (wzgledem v2.0):
   - STEROWNIKI: blokada podatnych sterownikow (MS blocklist), lista
     znanych naduzywanych sterownikow (BYOVD), podpisy dzialajacych
     sterownikow jadra
   - DRUKARKI: Print Spooler / PrintNightmare (Point and Print)
   - ESKALACJA: zapisywalne binaria i katalogi uslug (podmiana/DLL hijack)
   - PERSYSTENCJA: przejecia COM (HKCU), zadania BITS, foldery autostartu,
     ukryte zadania harmonogramu (brak deskryptora SD)
   - SIEC: podrobiony serwer aktualizacji (WSUS), null-session / zdalny SAM,
     NetBIOS over TCP, podpisywanie SMB po stronie klienta, wzmocnienie RDP
   - KONTA: buforowane poswiadczenia domenowe, AutoAdminLogon
   - DEFENDER: ochrona sieci, poziom chmury, czas ostatniego skanu
   - SYSTEM: automatyczna blokada ekranu / wygaszacz z haslem
   - EKSPORT: dodatkowy raport CSV

  NOWOSCI v3.1 (wzgledem v3.0):
   - POROWNANIE W CZASIE: inwentaryzacja (porty, konta, zadania, uslugi,
     administratorzy, autostart, Root CA) zapisywana w raporcie JSON;
     przy kolejnym audycie AUTOMATYCZNE porownanie z poprzednim raportem
     i ALERTY o nowych elementach (nowy port, nowe konto, nowy admin itd.)
   - AKTUALNOSC: modul wersji/buildu z data konca wsparcia (EOL) i
     porownaniem UBR; opcjonalne sprawdzenie online (-SprawdzOnline)

  NOWOSCI v3.2 (wzgledem v3.1):
   - ALERTY o zmianach licza sie teraz do WYNIKU i POZIOMU ZAGROZENIA:
     porownanie z poprzednim audytem wykonuje sie PRZED punktacja, wiec
     nowe konto, nowy administrator czy nowy Root CA (krytyczne) realnie
     obnizaja wynik i podnosza poziom zagrozenia, a nie sa tylko notatka.

  NOWOSCI v3.3 (wzgledem v3.2):
   - PORTY WYSOKIEGO RYZYKA traktowane NAJSUROWIEJ: porty najczesciej
     uzywane do wlaman przez internet (RDP 3389, SMB 445/139/137, Telnet 23,
     FTP 21, SSH 22, VNC 5900, WinRM 5985/6, RPC 135, bazy danych) sa
     oznaczane jako KRYTYCZNE, gdy nasluchuja na wszystkich interfejsach -
     zarowno w skanie na zywo, jak i w alercie o nowym porcie.

  Pokrycie (ok. 210+ testow):
   - System, Defender (ASR, Tamper, CFA, PUA, wykluczenia, zagrozenia,
     ochrona sieci, poziom chmury, czas skanu)
   - Ochrona sprzetowa: Secure Boot, TPM, VBS/HVCI/Credential Guard
   - Sterowniki: blocklist, BYOVD, podpisy jadra
   - Zapora, BitLocker, UAC, SMBv1/podpisywanie (serwer i klient), RDP, WinRM
   - Konta, polityka hasel, NTLM/LM, anonimowy dostep, null-session,
     buforowane poswiadczenia, autologowanie
   - Otwarte porty TCP/UDP z opisem i ocena ryzyka
   - Aktywne polaczenia i procesy je tworzace
   - Podejrzane procesy / zadania / uslugi (heurystyka LOLBin)
   - Persystencja: Run keys, WMI, Winlogon, IFEO, unquoted paths,
     AppInit, profil PS, COM hijack, BITS, foldery autostartu, ukryte zadania
   - Eskalacja: AlwaysInstallElevated, PATH ACL, sticky keys,
     zapisywalne binaria uslug, autologon
   - Kontrola aplikacji: SmartScreen, AppLocker/WDAC/SAC, Exploit Protection
   - Drukarki: Spooler, Point and Print
   - Prywatnosc: kamera/mikrofon, telemetria, Recall
   - Certyfikaty Root CA spoza Microsoftu
   - Narzedzia zdalnego dostepu (RMM), VPN/TAP
   - Siec LAN: hosts, DNS, proxy, ARP, routing, WSUS
   - Forensic: BAM, Prefetch, USB, RDP, PSReadLine, nowe .exe
   - Hardening: LLMNR, WDigest, LSA PPL, autorun, legacy TLS, PS v2, NetBIOS
   - Integralnosc: VSS, punkty przywracania, NTP
   - Logowanie: Script Block Logging, auditpol, rozmiar dziennika
   - Aktualizacje, autostart, udzialy, przegladarki, blokada ekranu

  Uruchamianie (najlepiej jako Administrator):
     powershell -ExecutionPolicy Bypass -File .\Audytor-Bezpieczenstwa-Win11-v3.3.ps1
     ...-File .\Audytor-...-v3.3.ps1 -Tryb Szybki
     ...-File .\Audytor-...-v3.3.ps1 -Tryb Pelny -OutputPath C:\Audyty -SprawdzOnline

  Parametry:
     -Tryb Szybki|Standard|Pelny   (domyslnie Standard)
     -OutputPath <folder>          (gdzie zapisac raporty)
     -NoHtml                       (pomin raport HTML)
     -NoCsv                        (pomin raport CSV)
     -Porownaj <plik.json>         (porownaj z konkretnym raportem JSON;
                                    bez tego parametru skrypt sam znajdzie
                                    najnowszy poprzedni raport w folderze)
     -SprawdzOnline                (opcjonalne sprawdzenie najnowszego buildu
                                    online - wymaga internetu)

  UWAGA: wykrywanie procesow/luk to HEURYSTYKA. Te same narzedzia i
  ustawienia bywaja uzywane legalnie. Zweryfikuj przed zmiana czegokolwiek.
=====================================================================
#>

[CmdletBinding()]
param(
    [ValidateSet('Szybki','Standard','Pelny')]
    [string]$Tryb = 'Standard',
    [string]$OutputPath,
    [switch]$NoHtml,
    [switch]$NoCsv,
    [switch]$SprawdzOnline,
    [string]$Porownaj
)

$ErrorActionPreference = 'Continue'
$ProgressPreference    = 'SilentlyContinue'

# --- Lokalizacje wyjsciowe ---
$reportDir = if ($OutputPath) { $OutputPath }
             elseif ($PSScriptRoot) { $PSScriptRoot }
             else { (Get-Location).Path }
if (-not (Test-Path -LiteralPath $reportDir)) {
    try { New-Item -ItemType Directory -Path $reportDir -Force | Out-Null } catch { $reportDir = (Get-Location).Path }
}
$stamp     = Get-Date -Format 'yyyyMMdd_HHmmss'
$htmlPath  = Join-Path $reportDir "Raport_Bezpieczenstwa_$stamp.html"
$jsonPath  = Join-Path $reportDir "Raport_Bezpieczenstwa_$stamp.json"
$csvPath   = Join-Path $reportDir "Raport_Bezpieczenstwa_$stamp.csv"
$fixPath   = Join-Path $reportDir "Naprawa_$stamp.ps1"

# Czy dany tryb obejmuje dana warstwe testow
$doStandard = $Tryb -in 'Standard','Pelny'
$doFull     = $Tryb -eq 'Pelny'

# =====================================================================
#  INFRASTRUKTURA
# =====================================================================
$script:findings = [System.Collections.Generic.List[object]]::new()
$script:fixes    = [System.Collections.Generic.List[string]]::new()

function Add-Finding {
    param(
        [string]$Category,[string]$Check,
        [ValidateSet('OK','WARN','CRIT','INFO')][string]$Status,
        [string]$Detail = '',[string]$Recommendation = '',
        [string]$Fix = '',          # polecenie naprawcze do Naprawa.ps1
        [string]$Ref = ''           # odwolanie CIS / MITRE
    )
    $script:findings.Add([PSCustomObject]@{
        Category=$Category; Check=$Check; Status=$Status
        Detail=$Detail; Recommendation=$Recommendation; Ref=$Ref
    })
    if ($Fix -and $Status -in 'WARN','CRIT') {
        $script:fixes.Add("# [$Status] $Category / $Check`n$Fix`n")
    }
}

function Write-Head($t) { Write-Host ''; Write-Host ("=== $t ===") -ForegroundColor Cyan }

function Reg($path,$name) {
    try { (Get-ItemProperty -Path $path -Name $name -ErrorAction Stop).$name } catch { $null }
}

function Test-PrivateIP($ip) {
    if (-not $ip) { return $true }
    $ip = [string]$ip
    # zdejmij IPv4-mapped IPv6 (::ffff:10.0.0.1)
    if ($ip -match '^::ffff:(\d+\.\d+\.\d+\.\d+)$') { $ip = $Matches[1] }
    if ($ip -in '127.0.0.1','::1','0.0.0.0','::') { return $true }
    if ($ip -match '^10\.') { return $true }
    if ($ip -match '^192\.168\.') { return $true }
    if ($ip -match '^172\.(1[6-9]|2[0-9]|3[0-1])\.') { return $true }
    if ($ip -match '^169\.254\.') { return $true }         # APIPA
    if ($ip -match '^100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.') { return $true } # CGNAT 100.64/10
    if ($ip -match '^(22[4-9]|23[0-9])\.') { return $true } # multicast IPv4
    if ($ip -match '^(fe80|fc|fd|ff)') { return $true }     # link-local/ULA/multicast IPv6
    return $false
}

# v3.0: czy plik/katalog jest zapisywalny przez zwyklego uzytkownika (eskalacja)
function Test-PathWritable($path) {
    try {
        $acl = Get-Acl -LiteralPath $path -ErrorAction Stop
        foreach ($ace in $acl.Access) {
            if ($ace.AccessControlType -eq 'Allow' -and
                ($ace.FileSystemRights.ToString() -match 'Write|Modify|FullControl|CreateFiles|AppendData') -and
                ($ace.IdentityReference.Value -match '(?i)Everyone|\\Users$|Authenticated Users|INTERACTIVE|BUILTIN\\Users|Wszyscy')) {
                return $true
            }
        }
    } catch {}
    return $false
}

function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    (New-Object Security.Principal.WindowsPrincipal($id)).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
$isAdmin = Test-Admin

# Porty najczesciej wykorzystywane do wlaman przez internet - traktowane NAJSUROWIEJ (v3.3)
# RDP, SMB/NetBIOS, Telnet, FTP, SSH, VNC, WinRM, RPC oraz wystawione bazy danych.
$highRiskPorts = @(21,22,23,135,137,139,445,1433,1521,3306,3389,5432,5900,5985,5986,6379,9200,11211,27017,5984)

Clear-Host
Write-Host "  AUDYTOR BEZPIECZENSTWA WINDOWS 11 v3.3 (tylko odczyt)" -ForegroundColor White
Write-Host ("  Amator Code " + [char]0x00A9 + " 2026") -ForegroundColor Cyan
Write-Host "  Tryb: $Tryb" -ForegroundColor DarkGray
Write-Host "  ----------------------------------------------------" -ForegroundColor DarkGray
if ($PSVersionTable.PSVersion.Major -lt 5) {
    Write-Host "  UWAGA: wykryto PowerShell $($PSVersionTable.PSVersion) - zalecany 5.1+. Czesc testow moze nie zadzialac." -ForegroundColor Yellow
}
if (-not $isAdmin) {
    Write-Host "  UWAGA: brak uprawnien administratora - czesc testow bedzie pominieta." -ForegroundColor Yellow
    Add-Finding 'System' 'Uprawnienia' 'WARN' 'Skrypt uruchomiony bez uprawnien administratora.' 'Uruchom ponownie jako Administrator, aby uzyskac pelny raport.'
}

# =====================================================================
# 1. SYSTEM
# =====================================================================
Write-Head 'System'
try {
    $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
    $cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
    $uptime = (Get-Date) - $os.LastBootUpTime
    Add-Finding 'System' 'Wersja systemu' 'INFO' "$($os.Caption)`nWersja: $($os.Version) (build $($os.BuildNumber))`nProducent: $($cs.Manufacturer) $($cs.Model)`nOstatni rozruch: $($os.LastBootUpTime)`nDziala od: $([int]$uptime.TotalHours) h"
    Write-Host "  $($os.Caption)  build $($os.BuildNumber)"
    if ($os.Caption -match 'Windows 10') {
        Add-Finding 'System' 'Wsparcie systemu' 'CRIT' 'Windows 10 - zakonczone wsparcie (14.10.2025). Brak dalszych poprawek bezpieczenstwa.' 'Zaktualizuj do Windows 11 lub wykup ESU.' '' 'CIS'
    }
} catch { Add-Finding 'System' 'Wersja systemu' 'INFO' 'Nie udalo sie odczytac danych systemu.' }

if ($doStandard) {
    try {
        $dsr = (dsregcmd /status) 2>$null
        if ($dsr) {
            $azureAd = ($dsr | Select-String 'AzureAdJoined\s*:\s*(\w+)').Matches.Groups[1].Value
            $domain  = ($dsr | Select-String 'DomainJoined\s*:\s*(\w+)').Matches.Groups[1].Value
            Add-Finding 'System' 'Dolaczenie konta/urzadzenia' 'INFO' "Entra ID (AzureAD): $azureAd`nDomena AD: $domain"
        }
    } catch {}
}

# Oczekujacy restart (pending reboot)
if ($doStandard) {
    $pend = $false
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') { $pend = $true }
    if (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') { $pend = $true }
    if (Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' 'PendingFileRenameOperations') { $pend = $true }
    if ($pend) { Add-Finding 'System' 'Oczekujacy restart' 'WARN' 'System czeka na ponowne uruchomienie - poprawki moga nie byc w pelni aktywne.' 'Uruchom komputer ponownie.' }
}

# =====================================================================
# 1b. AKTUALNOSC SYSTEMU (wersja / build / wsparcie) - NOWE w v3.1
# =====================================================================
Write-Head 'Aktualnosc systemu (wersja / poprawki)'
if ($os) {
    $ubr = Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'UBR'
    $dispVer = Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' 'DisplayVersion'
    $curBuild = [int]$os.BuildNumber
    $fullBuild = if ($ubr) { "$($os.BuildNumber).$ubr" } else { "$($os.BuildNumber)" }
    # Tabela wersji Windows 11 (stan: 2026-11; ZWERYFIKUJ aktualne daty: learn.microsoft.com/windows/release-health)
    # build = @(wersja, koniec wsparcia Home/Pro, koniec wsparcia Enterprise/Edu)
    $winTable = @{
        22000 = @('21H2','2023-10-10','2023-10-10')
        22621 = @('22H2','2024-10-08','2025-10-14')
        22631 = @('23H2','2025-11-11','2026-11-10')
        26100 = @('24H2','2026-10-13','2027-10-12')
        26200 = @('25H2','2027-10-12','2028-10-12')
    }
    $info = $winTable[$curBuild]
    if ($info) {
        $ver=$info[0]
        try { $eolHome=[datetime]$info[1] } catch { $eolHome=$null }
        try { $eolEnt=[datetime]$info[2] } catch { $eolEnt=$null }
        $now=Get-Date
        if ($eolEnt -and $now -gt $eolEnt) { Add-Finding 'Aktualizacje' "Wersja Windows 11 $ver" 'CRIT' "Build $fullBuild. Koniec wsparcia wszystkich edycji: $($info[2])." 'Wersja po zakonczeniu wsparcia - brak poprawek bezpieczenstwa. Zaktualizuj funkcje systemu do nowszej wersji.' '' 'CIS' }
        elseif ($eolHome -and $now -gt $eolHome) { Add-Finding 'Aktualizacje' "Wersja Windows 11 $ver" 'WARN' "Build $fullBuild. Wsparcie Home/Pro skonczylo sie $($info[1]); Enterprise/Edu do $($info[2])." 'Na edycji Home/Pro zaktualizuj do nowszej wersji funkcji.' '' 'CIS' }
        else { Add-Finding 'Aktualizacje' "Wersja Windows 11 $ver" 'OK' "Build $fullBuild - wersja w okresie wsparcia (Home/Pro do $($info[1]))." }
    } else {
        Add-Finding 'Aktualizacje' 'Wersja Windows 11' 'INFO' "Build $fullBuild (DisplayVersion: $dispVer) - brak w lokalnej tabeli wersji." 'Zweryfikuj status wsparcia: learn.microsoft.com/windows/release-health.'
    }
    Add-Finding 'Aktualizacje' 'Numer kompilacji (UBR)' 'INFO' "Pelny build: $fullBuild, wersja: $dispVer" 'Porownaj UBR z najnowszym dla swojej wersji (Windows Release Health). Nizszy UBR = brak najnowszych poprawek miesiecznych.'
    # Opcjonalne sprawdzenie online (best-effort, tylko z -SprawdzOnline)
    if ($SprawdzOnline) {
        try {
            $rel = Invoke-RestMethod -Uri 'https://endoflife.date/api/windows-11.json' -TimeoutSec 15 -ErrorAction Stop
            $match = $rel | Where-Object { $_.latest -and (([string]$_.latest) -split '\.')[-1] -and ([string]$_.latest) -match ([string]$curBuild) } | Select-Object -First 1
            if ($match) {
                if (([string]$match.latest) -notmatch ([string]$ubr) -and $ubr) { Add-Finding 'Aktualizacje' 'Najnowszy build (online)' 'WARN' "Twoj: $fullBuild, najnowszy znany dla tej wersji: $($match.latest)." 'Uruchom Windows Update - prawdopodobnie brakuje najnowszych poprawek.' }
                else { Add-Finding 'Aktualizacje' 'Najnowszy build (online)' 'OK' "Build $fullBuild wyglada na aktualny dla tej wersji (online: $($match.latest))." }
            }
        } catch { Add-Finding 'Aktualizacje' 'Sprawdzenie online' 'INFO' 'Nie udalo sie pobrac danych o najnowszym buildzie (brak sieci lub blokada).' }
    }
}

# =====================================================================
# 2. ANTYWIRUS / DEFENDER
# =====================================================================
Write-Head 'Antywirus / Microsoft Defender'
try {
    $mp = Get-MpComputerStatus -ErrorAction Stop
    if ($mp.RealTimeProtectionEnabled) { Add-Finding 'Antywirus' 'Ochrona w czasie rzeczywistym' 'OK' 'Wlaczona.' }
    else { Add-Finding 'Antywirus' 'Ochrona w czasie rzeczywistym' 'CRIT' 'WYLACZONA.' 'Wlacz ochrone w czasie rzeczywistym w Zabezpieczeniach Windows.' }

    if ($mp.IsTamperProtected) { Add-Finding 'Antywirus' 'Tamper Protection' 'OK' 'Wlaczona - ustawien AV nie da sie wylaczyc skryptem.' }
    else { Add-Finding 'Antywirus' 'Tamper Protection' 'WARN' 'WYLACZONA.' 'Wlacz ochrone przed manipulacja w Zabezpieczeniach Windows > Ochrona przed wirusami.' '' 'T1562.001' }

    foreach ($pair in @(@('BehaviorMonitorEnabled','Monitorowanie zachowania'),
                        @('IoavProtectionEnabled','Skan pobranych plikow'),
                        @('OnAccessProtectionEnabled','Ochrona przy dostepie'),
                        @('AntispywareEnabled','Ochrona antyspyware'))) {
        $v = $mp.($pair[0])
        if ($null -ne $v) { if ($v) { Add-Finding 'Antywirus' $pair[1] 'OK' 'Wlaczone.' } else { Add-Finding 'Antywirus' $pair[1] 'WARN' 'Wylaczone.' 'Wlacz w ustawieniach Defendera.' } }
    }

    $age = [int]$mp.AntivirusSignatureAge
    if ($age -le 3) { Add-Finding 'Antywirus' 'Wiek definicji' 'OK' "Definicje sprzed $age dni." }
    elseif ($age -le 7) { Add-Finding 'Antywirus' 'Wiek definicji' 'WARN' "Definicje sprzed $age dni." 'Zaktualizuj sygnatury.' 'Update-MpSignature' }
    else { Add-Finding 'Antywirus' 'Wiek definicji' 'CRIT' "Definicje sprzed $age dni." 'Pilnie zaktualizuj sygnatury.' 'Update-MpSignature' }
} catch { Add-Finding 'Antywirus' 'Microsoft Defender' 'INFO' 'Nie odczytano stanu Defendera (brak admina lub inny AV).' }

try {
    $avs = Get-CimInstance -Namespace 'root/SecurityCenter2' -ClassName AntiVirusProduct -ErrorAction Stop
    if ($avs) { Add-Finding 'Antywirus' 'Zarejestrowane produkty AV' 'INFO' (($avs.displayName) -join ', ') }
} catch {}

try {
    $pref = Get-MpPreference -ErrorAction Stop
    foreach ($ex in @(@('ExclusionPath','sciezki'),@('ExclusionProcess','procesy'),@('ExclusionExtension','rozszerzenia'))) {
        $vals = $pref.($ex[0])
        if ($vals) { Add-Finding 'Antywirus' "Wykluczenia Defendera ($($ex[1]))" 'WARN' (($vals) -join "`n") 'Sprawdz, czy kazde wykluczenie jest zamierzone - czesty cel atakow.' '' 'T1562.001' }
    }
    if (-not $pref.ExclusionPath -and -not $pref.ExclusionProcess -and -not $pref.ExclusionExtension) {
        Add-Finding 'Antywirus' 'Wykluczenia Defendera' 'OK' 'Brak wykluczen.'
    }
    if ($pref.PUAProtection -ge 1) { Add-Finding 'Antywirus' 'Ochrona PUA (potencjalnie niechciane)' 'OK' 'Wlaczona.' }
    else { Add-Finding 'Antywirus' 'Ochrona PUA' 'WARN' 'Wylaczona.' 'Set-MpPreference -PUAProtection Enabled' 'Set-MpPreference -PUAProtection Enabled' }
    if ($pref.MAPSReporting -ne 0) { Add-Finding 'Antywirus' 'Ochrona w chmurze (MAPS)' 'OK' 'Wlaczona.' }
    else { Add-Finding 'Antywirus' 'Ochrona w chmurze (MAPS)' 'WARN' 'Wylaczona.' 'Set-MpPreference -MAPSReporting Advanced' 'Set-MpPreference -MAPSReporting Advanced' }
    if ($pref.EnableControlledFolderAccess -eq 1) { Add-Finding 'Antywirus' 'Controlled Folder Access (anty-ransomware)' 'OK' 'Wlaczony.' }
    else { Add-Finding 'Antywirus' 'Controlled Folder Access' 'INFO' 'Wylaczony.' 'Rozwaz wlaczenie ochrony folderow przed ransomware (moze blokowac legalne aplikacje).' }

    $asrNames = @{
        '56a863a9-875e-4185-98a7-b882c64b5ce5'='Naduzycie podatnych sterownikow'
        '7674ba52-37eb-4a4f-a9a1-f0f9a1619a2c'='Adobe Reader tworzy procesy potomne'
        'd4f940ab-401b-4efc-aadc-ad5f3c50688a'='Office tworzy procesy potomne'
        '9e6c4e1f-7d60-472f-ba1a-a39ef669e4b2'='Kradziez poswiadczen z LSASS'
        'be9ba2d9-53ea-4cdc-84e5-9b1eeee46550'='Blokada niezaufanych plikow (wiek/reputacja)'
        'd3e037e1-3eb8-44c8-a917-57927947596d'='JS/VBS pobierajace pliki'
        '3b576869-a4ec-4529-8536-b80a7769e899'='Office tworzy wykonywalna zawartosc'
        '75668c1f-73b5-4cf0-bb93-3ecf5cb7cc84'='Office wstrzykuje kod'
        '26190899-1602-49e8-8b27-eb1d0a1ce869'='Office komunikacyjny tworzy procesy'
        'e6db77e5-3df2-4cf1-b95a-636979351e5b'='Persystencja przez WMI'
        'd1e49aac-8f56-4280-b9ba-993a6d77406c'='Procesy z PSExec/WMI'
        'b2b3f03d-6a65-4f7b-a9c7-1c7ef74a9ba4'='Niezaufane procesy z USB'
        'c1db55ab-c21a-4637-bb3f-a12568109d35'='Zaawansowana ochrona ransomware'
    }
    if ($pref.AttackSurfaceReductionRules_Ids) {
        $ids = @($pref.AttackSurfaceReductionRules_Ids)
        $acts = @($pref.AttackSurfaceReductionRules_Actions)
        $block=0; $audit=0; $off=0; $detail=@()
        for ($i=0; $i -lt $ids.Count; $i++) {
            $a = $acts[$i]; $nm = $asrNames[$ids[$i].ToLower()]; if (-not $nm){$nm=$ids[$i]}
            switch ($a) { 1{$block++;$st='Block'} 2{$audit++;$st='Audit'} 6{$block++;$st='Warn'} default{$off++;$st='Off'} }
            $detail += "[$st] $nm"
        }
        $sev = if ($block -ge 8) {'OK'} else {'WARN'}
        Add-Finding 'Antywirus' "Reguly ASR ($block Block / $audit Audit / $off wyl.)" $sev ($detail -join "`n") $(if($block -lt 8){'Wlacz wiecej regul ASR w trybie Block (makra Office, LOLBiny, kradziez LSASS).'}else{''}) '' 'T1562'
    } else {
        Add-Finding 'Antywirus' 'Reguly ASR (Attack Surface Reduction)' 'WARN' 'Brak skonfigurowanych regul ASR.' 'Wlacz reguly ASR - blokuja typowe techniki malware.' '' 'T1562'
    }
} catch {}

if ($doStandard) {
    try {
        $det = Get-MpThreatDetection -ErrorAction Stop | Sort-Object InitialDetectionTime -Descending | Select-Object -First 10
        if ($det) {
            $dl = $det | ForEach-Object { "$($_.InitialDetectionTime): $($_.ThreatName)" }
            Add-Finding 'Antywirus' 'Ostatnie wykrycia zagrozen' 'WARN' ($dl -join "`n") 'Sprawdz historie ochrony w Zabezpieczeniach Windows - czy zagrozenia usunieto.'
        } else { Add-Finding 'Antywirus' 'Historia wykryc' 'OK' 'Brak zarejestrowanych wykryc.' }
    } catch {}
}

# v3.0: Defender - ustawienia zaawansowane
Write-Head 'Defender - ustawienia zaawansowane'
try {
    $pref2 = Get-MpPreference -ErrorAction Stop
    if ($pref2.EnableNetworkProtection -ge 1) { Add-Finding 'Antywirus' 'Ochrona sieci (Network Protection)' 'OK' 'Wlaczona.' }
    else { Add-Finding 'Antywirus' 'Ochrona sieci (Network Protection)' 'WARN' 'Wylaczona.' 'Blokuje polaczenia do zlosliwych domen/IP.' 'Set-MpPreference -EnableNetworkProtection Enabled' 'T1071' }
    $cbl = $pref2.CloudBlockLevel
    if ($null -ne $cbl) {
        $lbl = switch ($cbl) {0{'Domyslny'}2{'Wysoki'}4{'Wysoki+'}6{'Zero tolerancji'}default{$cbl}}
        $stc = if ($cbl -ge 2){'OK'}else{'INFO'}
        Add-Finding 'Antywirus' 'Poziom blokowania w chmurze' $stc "CloudBlockLevel=$cbl ($lbl)" $(if($cbl -lt 2){'Rozwaz podniesienie (High).'}else{''})
    }
    if ($pref2.DisableRealtimeMonitoring) { Add-Finding 'Antywirus' 'Monitorowanie w czasie rzeczywistym (preferencja)' 'CRIT' 'Wylaczone przez preferencje/polityke.' 'Wlacz.' 'Set-MpPreference -DisableRealtimeMonitoring $false' 'T1562.001' }
} catch {}
try {
    $st2 = Get-MpComputerStatus -ErrorAction Stop
    $qs = $st2.QuickScanEndTime
    if ($qs) { $qd=[int]((Get-Date)-$qs).TotalDays; $sv=if($qd -le 7){'OK'}else{'WARN'}; Add-Finding 'Antywirus' 'Ostatni szybki skan' $sv "$qd dni temu ($qs)." $(if($qd -gt 7){'Uruchom skanowanie Defendera.'}else{''}) }
    else { Add-Finding 'Antywirus' 'Ostatni szybki skan' 'INFO' 'Brak danych o skanie.' 'Uruchom skanowanie Defendera.' }
} catch {}

# =====================================================================
# 3. OCHRONA SPRZETOWA (Secure Boot, TPM, VBS/HVCI/Credential Guard)
# =====================================================================
Write-Head 'Ochrona sprzetowa i rozruch'
try {
    $sb = Confirm-SecureBootUEFI -ErrorAction Stop
    if ($sb) { Add-Finding 'Sprzet' 'Secure Boot' 'OK' 'Wlaczony.' }
    else { Add-Finding 'Sprzet' 'Secure Boot' 'WARN' 'Wylaczony.' 'Wlacz Secure Boot w UEFI/BIOS - blokuje rozruch niepodpisanego kodu (bootkity).' }
} catch { Add-Finding 'Sprzet' 'Secure Boot' 'INFO' 'Nie odczytano (starszy BIOS/Legacy lub brak uprawnien).' }

try {
    $tpm = Get-Tpm -ErrorAction Stop
    if ($tpm.TpmPresent -and $tpm.TpmReady) { Add-Finding 'Sprzet' 'Modul TPM' 'OK' "Obecny i gotowy (wlaczony: $($tpm.TpmEnabled))." }
    elseif ($tpm.TpmPresent) { Add-Finding 'Sprzet' 'Modul TPM' 'WARN' 'Obecny, ale nie gotowy.' 'Wlacz/zainicjuj TPM w UEFI - wymagany dla BitLocker i Windows Hello.' }
    else { Add-Finding 'Sprzet' 'Modul TPM' 'WARN' 'Brak/niewykryty.' 'Bez TPM slabsza ochrona kluczy szyfrowania.' }
} catch { Add-Finding 'Sprzet' 'Modul TPM' 'INFO' 'Nie odczytano stanu TPM.' }

try {
    $dg = Get-CimInstance -ClassName Win32_DeviceGuard -Namespace 'root\Microsoft\Windows\DeviceGuard' -ErrorAction Stop
    $running = @($dg.SecurityServicesRunning)
    if ($dg.VirtualizationBasedSecurityStatus -eq 2) { Add-Finding 'Sprzet' 'VBS (bezpieczenstwo oparte na wirtualizacji)' 'OK' 'Dziala.' }
    else { Add-Finding 'Sprzet' 'VBS' 'WARN' 'Nie dziala.' 'Wlacz VBS / Integralnosc pamieci w Zabezpieczeniach Windows > Zabezpieczenia urzadzenia.' }
    if ($running -contains 2) { Add-Finding 'Sprzet' 'HVCI / Integralnosc pamieci' 'OK' 'Dziala.' }
    else { Add-Finding 'Sprzet' 'HVCI / Integralnosc pamieci' 'WARN' 'Nie dziala.' 'Wlacz Integralnosc pamieci (blokuje zlosliwe sterowniki w jadrze).' '' 'T1068' }
    if ($running -contains 1) { Add-Finding 'Sprzet' 'Credential Guard' 'OK' 'Dziala - chroni poswiadczenia w pamieci.' }
    else { Add-Finding 'Sprzet' 'Credential Guard' 'INFO' 'Nie dziala.' 'Rozwaz wlaczenie (chroni hashe przed kradzieza z LSASS).' '' 'T1003' }
} catch { Add-Finding 'Sprzet' 'Device Guard / VBS' 'INFO' 'Nie odczytano stanu.' }

# =====================================================================
# 3b. STEROWNIKI (BYOVD, blocklist, podpisy) - NOWE w v3.0
# =====================================================================
Write-Head 'Sterowniki (podpisy, BYOVD)'
$vdbl = Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Config' 'VulnerableDriverBlocklistEnable'
if ($vdbl -eq 1) { Add-Finding 'Sterowniki' 'Blokada podatnych sterownikow (MS blocklist)' 'OK' 'Wlaczona.' }
elseif ($vdbl -eq 0) { Add-Finding 'Sterowniki' 'Blokada podatnych sterownikow (MS blocklist)' 'WARN' 'Wylaczona jawnie.' 'Wlacz blokade podatnych sterownikow (chroni przed BYOVD).' 'Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\CI\Config" VulnerableDriverBlocklistEnable 1' 'T1068' }
else { Add-Finding 'Sterowniki' 'Blokada podatnych sterownikow (MS blocklist)' 'INFO' 'Brak jawnego ustawienia (domyslnie wl. przy HVCI/Win11).' 'Potwierdz w Zabezpieczenia Windows > Izolacja rdzenia.' }

# Smart App Control (Win11)
$sacState = Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\CI\Policy' 'VerifiedAndReputablePolicyState'
if ($null -ne $sacState) {
    $sacLbl = switch ($sacState) {0{'Wylaczony'}1{'Wymuszany'}2{'Tryb oceny'}default{$sacState}}
    $sacSev = if ($sacState -eq 1){'OK'}else{'INFO'}
    Add-Finding 'Aplikacje' 'Smart App Control' $sacSev "Stan: $sacLbl (VerifiedAndReputablePolicyState=$sacState)." $(if($sacState -ne 1){'Jesli to swieza instalacja Win11, rozwaz wlaczenie Smart App Control.'}else{''})
}

# Heurystyka znanych naduzywanych sterownikow (BYOVD)
$badDrivers = 'rtcore64','rtcore32','gdrv','dbutil_2_3','dbutildrv2','winio','winring0','iqvw64e','iqvw64','asrdrv','asrdrv101','asrdrv102','asrdrv103','msio64','msio32','speedfan','procexp152','atillk64','gmer','phymemx64','directio64','cpuz141','enetechio64','nvoclock','segwindrvx64','mhyprot2','viragt64','truesight','echo_driver','kprocesshacker','hw64','pcdsrvc','ucorew64'
try {
    $drv = Get-CimInstance Win32_SystemDriver -ErrorAction Stop
    $hits=@()
    foreach ($d in $drv) {
        $pn=[string]$d.PathName; if (-not $pn) { continue }
        $base = ([IO.Path]::GetFileNameWithoutExtension($pn)).ToLower()
        if ($badDrivers -contains $base) { $hits += "$($d.Name) [$($d.State)] -> $pn" }
    }
    if ($hits) { Add-Finding 'Sterowniki' 'Znane naduzywane sterowniki (BYOVD)' 'CRIT' ($hits -join "`n") 'Te sterowniki bywaja uzywane przez atakujacych do wylaczania ochron w jadrze. Jesli nie wiesz po co sa - usun.' '' 'T1068' }
    else { Add-Finding 'Sterowniki' 'Znane naduzywane sterowniki (BYOVD)' 'OK' 'Nie wykryto znanych podatnych sterownikow.' }
} catch { Add-Finding 'Sterowniki' 'Sterowniki BYOVD' 'INFO' 'Nie udalo sie odczytac listy sterownikow.' }

# Podpisy dzialajacych sterownikow jadra (Pelny - moze byc wolne)
if ($doFull) {
    try {
        $bad=@()
        foreach ($d in (Get-CimInstance Win32_SystemDriver -ErrorAction Stop | Where-Object { $_.State -eq 'Running' })) {
            $pn=[string]$d.PathName; if (-not $pn) { continue }
            $pn = $pn -replace '^\\\?\?\\',''
            if ($pn -notmatch '^[A-Za-z]:') { $pn = Join-Path $env:WINDIR $pn }
            if (-not (Test-Path -LiteralPath $pn -ErrorAction SilentlyContinue)) { continue }
            try { $sg = Get-AuthenticodeSignature -LiteralPath $pn -ErrorAction Stop } catch { continue }
            if ($sg.Status -ne 'Valid') { $bad += "$($d.Name): [$($sg.Status)] $pn" }
        }
        $bad = $bad | Select-Object -First 25
        if ($bad) { Add-Finding 'Sterowniki' 'Dzialajace sterowniki bez waznego podpisu' 'WARN' ($bad -join "`n") 'Sterownik jadra bez waznego podpisu jest bardzo podejrzany. Zweryfikuj.' '' 'T1014' }
        else { Add-Finding 'Sterowniki' 'Podpisy dzialajacych sterownikow' 'OK' 'Wszystkie dzialajace sterowniki maja wazny podpis.' }
    } catch {}
}

# =====================================================================
# 4. ZAPORA
# =====================================================================
Write-Head 'Zapora'
try {
    foreach ($p in Get-NetFirewallProfile -ErrorAction Stop) {
        if ($p.Enabled) { Add-Finding 'Zapora' "Profil $($p.Name)" 'OK' 'Wlaczony.' }
        else { Add-Finding 'Zapora' "Profil $($p.Name)" 'CRIT' 'WYLACZONY.' "Wlacz zapore dla profilu $($p.Name)." "Set-NetFirewallProfile -Name $($p.Name) -Enabled True" }
        if ($p.DefaultInboundAction -eq 'Allow') {
            Add-Finding 'Zapora' "Profil $($p.Name) - domyslny ruch przychodzacy" 'CRIT' 'Domyslna akcja = Zezwalaj (wszystkie porty otwarte).' "Ustaw blokowanie." "Set-NetFirewallProfile -Name $($p.Name) -DefaultInboundAction Block" 'CIS'
        }
    }
} catch { Add-Finding 'Zapora' 'Firewall' 'INFO' 'Nie udalo sie odczytac stanu zapory.' }
# Reguly Allow dla przychodzacego z Any
if ($doStandard) {
    try {
        $risky = Get-NetFirewallRule -Direction Inbound -Action Allow -Enabled True -ErrorAction Stop |
                 Where-Object { $_.Profile -match 'Public|Any' } | Select-Object -First 200
        $anyAny = foreach ($r in $risky) {
            $pf = $r | Get-NetFirewallPortFilter -ErrorAction SilentlyContinue
            $af = $r | Get-NetFirewallAddressFilter -ErrorAction SilentlyContinue
            if ($af.RemoteAddress -eq 'Any' -and ($pf.RemotePort -eq 'Any' -or -not $pf.RemotePort)) {
                "$($r.DisplayName) [$($r.Profile)]"
            }
        }
        $anyAny = $anyAny | Select-Object -First 25
        if ($anyAny) { Add-Finding 'Zapora' 'Reguly przychodzace Allow Any/Any (profil publiczny)' 'WARN' (($anyAny) -join "`n") 'Przejrzyj - reguly dopuszczajace dowolny adres i port w sieci publicznej sa ryzykowne.' }
    } catch {}
}

# =====================================================================
# 5. BITLOCKER
# =====================================================================
Write-Head 'BitLocker'
try {
    foreach ($v in Get-BitLockerVolume -ErrorAction Stop) {
        if ($v.ProtectionStatus -eq 'On') {
            $method = $v.EncryptionMethod
            Add-Finding 'Szyfrowanie' "Dysk $($v.MountPoint)" 'OK' "Zaszyfrowany ($($v.EncryptionPercentage)%), metoda: $method."
            if ($method -match 'Aes128') { Add-Finding 'Szyfrowanie' "Dysk $($v.MountPoint) - sila szyfrowania" 'INFO' "Uzywa $method." 'Rozwaz XTS-AES-256 dla danych wrazliwych.' }
            if ($v.VolumeType -eq 'OperatingSystem') {
                $prot = ($v.KeyProtector | ForEach-Object { $_.KeyProtectorType }) -join ', '
                if ($prot -notmatch 'Tpm') { Add-Finding 'Szyfrowanie' "Dysk $($v.MountPoint) - ochrona rozruchu" 'INFO' "Zabezpieczenia: $prot" 'Rozwaz TPM+PIN zamiast samego TPM (ochrona przed atakiem na zimny rozruch).' }
            }
        }
        else { $sev = if ($v.VolumeType -eq 'OperatingSystem') {'WARN'} else {'INFO'}; Add-Finding 'Szyfrowanie' "Dysk $($v.MountPoint)" $sev 'Brak ochrony BitLocker.' 'Rozwaz wlaczenie BitLocker (szczegolnie na laptopach).' }
    }
} catch { Add-Finding 'Szyfrowanie' 'BitLocker' 'INFO' 'Nie odczytano stanu (wymaga admina/Pro).' }

# =====================================================================
# 6. UAC
# =====================================================================
Write-Head 'UAC'
$uac = Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' 'EnableLUA'
if ($uac -eq 1) { Add-Finding 'System' 'UAC' 'OK' 'Wlaczone.' }
elseif ($uac -eq 0) { Add-Finding 'System' 'UAC' 'CRIT' 'WYLACZONE.' 'Wlacz UAC - podstawowa bariera przed podniesieniem uprawnien.' 'Set-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" EnableLUA 1' }
$cp = Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' 'ConsentPromptBehaviorAdmin'
if ($cp -eq 0) { Add-Finding 'System' 'Poziom monitu UAC (admin)' 'WARN' 'UAC podnosi uprawnienia bez pytania (poziom 0).' 'Ustaw ConsentPromptBehaviorAdmin=5 (domyslny).' 'Set-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" ConsentPromptBehaviorAdmin 5' }

# =====================================================================
# 7. SMB (v1, podpisywanie, gosc) - serwer i klient
# =====================================================================
Write-Head 'SMB'
try {
    $smb = Get-SmbServerConfiguration -ErrorAction Stop
    if ($smb.EnableSMB1Protocol) { Add-Finding 'Siec' 'SMBv1 (serwer)' 'CRIT' 'WLACZONY.' 'Wylacz SMBv1 - podatny (np. EternalBlue).' 'Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force' 'T1210' }
    else { Add-Finding 'Siec' 'SMBv1 (serwer)' 'OK' 'Wylaczony.' }
    if ($smb.RequireSecuritySignature) { Add-Finding 'Siec' 'Podpisywanie SMB (serwer)' 'OK' 'Wymagane.' }
    else { Add-Finding 'Siec' 'Podpisywanie SMB (serwer)' 'WARN' 'Niewymagane.' 'Wymusic podpisywanie SMB - ochrona przed przekazywaniem (relay).' 'Set-SmbServerConfiguration -RequireSecuritySignature $true -Force' 'T1557' }
} catch { Add-Finding 'Siec' 'SMB' 'INFO' 'Nie odczytano konfiguracji SMB.' }
# v3.0: klient SMB
try {
    $smbc = Get-SmbClientConfiguration -ErrorAction Stop
    if ($smbc.RequireSecuritySignature) { Add-Finding 'Siec' 'Podpisywanie SMB (klient)' 'OK' 'Wymagane.' }
    else { Add-Finding 'Siec' 'Podpisywanie SMB (klient)' 'WARN' 'Niewymagane.' 'Wymusic podpisywanie po stronie klienta.' 'Set-SmbClientConfiguration -RequireSecuritySignature $true -Force' 'T1557' }
    if ($smbc.EnableInsecureGuestLogons) { Add-Finding 'Siec' 'Logowanie gosc SMB (klient)' 'WARN' 'Dozwolone niezabezpieczone logowanie jako gosc.' 'Wylacz.' 'Set-SmbClientConfiguration -EnableInsecureGuestLogons $false -Force' }
} catch {}
$ig = Reg 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters' 'AllowInsecureGuestAuth'
if ($ig -eq 1) { Add-Finding 'Siec' 'Niezabezpieczone logowanie gosc (SMB)' 'WARN' 'AllowInsecureGuestAuth=1 - klient SMB laczy sie jako gosc bez podpisywania.' 'Ustaw AllowInsecureGuestAuth=0.' 'Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Services\LanmanWorkstation\Parameters" AllowInsecureGuestAuth 0' }
else { Add-Finding 'Siec' 'Logowanie gosc SMB' 'OK' 'Niezabezpieczony gosc niedozwolony.' }

# =====================================================================
# 8. RDP / WinRM / Zdalny dostep
# =====================================================================
Write-Head 'Zdalny dostep (RDP/WinRM)'
$deny = Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' 'fDenyTSConnections'
if ($deny -eq 0) {
    Add-Finding 'Siec' 'Pulpit zdalny (RDP)' 'WARN' 'WLACZONY.' 'Jesli nie uzywasz - wylacz. Jesli tak - VPN + NLA + silne haslo.'
    $nla = Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' 'UserAuthentication'
    if ($nla -eq 1) { Add-Finding 'Siec' 'RDP - uwierzytelnianie na poziomie sieci (NLA)' 'OK' 'Wlaczone.' }
    else { Add-Finding 'Siec' 'RDP - NLA' 'WARN' 'Wylaczone.' 'Wlacz NLA - wymaga uwierzytelnienia przed sesja.' '' 'T1021.001' }
    # v3.0: warstwa zabezpieczen i szyfrowanie
    $rdpReg='HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp'
    $sl = Reg $rdpReg 'SecurityLayer'
    $minEnc = Reg $rdpReg 'MinEncryptionLevel'
    if ($null -ne $sl -and [int]$sl -lt 2) { Add-Finding 'Siec' 'RDP - warstwa zabezpieczen' 'WARN' "SecurityLayer=$sl (zalecane 2 = SSL/TLS)." 'Ustaw SecurityLayer=2.' 'Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" SecurityLayer 2' }
    if ($minEnc -and [int]$minEnc -lt 3) { Add-Finding 'Siec' 'RDP - poziom szyfrowania' 'WARN' "MinEncryptionLevel=$minEnc (zalecane 3 = High)." 'Ustaw MinEncryptionLevel=3.' 'Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" MinEncryptionLevel 3' }
}
elseif ($deny -eq 1) { Add-Finding 'Siec' 'Pulpit zdalny (RDP)' 'OK' 'Wylaczony.' }
try {
    $winrm = Get-Service WinRM -ErrorAction Stop
    if ($winrm.Status -eq 'Running') { Add-Finding 'Siec' 'WinRM (zdalne zarzadzanie)' 'WARN' 'Usluga uruchomiona.' 'Jesli nieuzywane - wylacz. Jesli tak - tylko HTTPS i zaufane hosty.' '' 'T1021.006' }
    else { Add-Finding 'Siec' 'WinRM' 'OK' "Nieuruchomione (stan: $($winrm.Status))." }
} catch {}

# =====================================================================
# 9. KONTA + POLITYKA HASEL + NTLM/LM
# =====================================================================
Write-Head 'Konta i hasla'
try {
    $users = Get-LocalUser -ErrorAction Stop
    $guest = $users | Where-Object { $_.SID.Value -like '*-501' }
    if ($guest -and $guest.Enabled) { Add-Finding 'Konta' 'Konto Gosc' 'WARN' 'WLACZONE.' 'Wylacz konto Gosc.' } else { Add-Finding 'Konta' 'Konto Gosc' 'OK' 'Wylaczone lub brak.' }
    $ba = $users | Where-Object { $_.SID.Value -like '*-500' }
    if ($ba -and $ba.Enabled) { Add-Finding 'Konta' 'Wbudowany Administrator' 'WARN' "Konto '$($ba.Name)' wlaczone." 'Wylacz wbudowanego Administratora, uzywaj konta imiennego.' } else { Add-Finding 'Konta' 'Wbudowany Administrator' 'OK' 'Wylaczone.' }
    $noPass = $users | Where-Object { $_.Enabled -and -not $_.PasswordRequired }
    if ($noPass) { Add-Finding 'Konta' 'Konta bez wymaganego hasla' 'CRIT' (($noPass.Name) -join ', ') 'Ustaw haslo lub wylacz te konta.' } else { Add-Finding 'Konta' 'Konta bez wymaganego hasla' 'OK' 'Brak.' }
    $neverExp = $users | Where-Object { $_.Enabled -and $_.PasswordNeverExpires }
    if ($neverExp) { Add-Finding 'Konta' 'Hasla bez wygasania' 'INFO' (($neverExp.Name) -join ', ') 'Rozwaz polityke wygasania dla kont administracyjnych.' }
    try { $admins = Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop; Add-Finding 'Konta' 'Grupa Administratorzy' 'INFO' (($admins.Name) -join "`n") 'Sprawdz, czy kazde konto admina jest uzasadnione.' } catch {}
} catch { Add-Finding 'Konta' 'Konta lokalne' 'INFO' 'Nie udalo sie odczytac kont.' }

# Polityka hasel / blokady (net accounts)
try {
    $na = net accounts 2>$null
    if ($na) {
        $minLen = ($na | Select-String 'Minimum password length|Minimalna dlugosc hasla').ToString() -replace '\D',''
        $lockout = ($na | Select-String 'Lockout threshold|Prog blokady').ToString()
        if ($minLen -and [int]$minLen -lt 12) { Add-Finding 'Konta' 'Minimalna dlugosc hasla' 'WARN' "Ustawiono: $minLen znakow." 'Zalecane min. 12-14 znakow.' 'net accounts /minpwlen:14' 'CIS' }
        elseif ($minLen) { Add-Finding 'Konta' 'Minimalna dlugosc hasla' 'OK' "$minLen znakow." }
        if ($lockout -match 'Never|Nigdy') { Add-Finding 'Konta' 'Prog blokady konta' 'WARN' 'Brak blokady po nieudanych logowaniach.' 'Ustaw prog blokady (ochrona przed brute force).' 'net accounts /lockoutthreshold:10' 'CIS' }
    }
} catch {}

# NTLM / LM
$lm = Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' 'LmCompatibilityLevel'
if ($null -ne $lm -and $lm -lt 5) { Add-Finding 'Konta' 'Poziom zgodnosci LM/NTLM' 'WARN' "LmCompatibilityLevel=$lm - dopuszcza slabe NTLMv1/LM." 'Ustaw 5 (tylko NTLMv2).' 'Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" LmCompatibilityLevel 5' 'T1557.001' }
elseif ($lm -eq 5) { Add-Finding 'Konta' 'Poziom zgodnosci LM/NTLM' 'OK' 'Tylko NTLMv2.' }
$noLM = Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' 'NoLMHash'
if ($noLM -eq 0) { Add-Finding 'Konta' 'Przechowywanie hashy LM' 'WARN' 'NoLMHash=0 - system moze przechowywac slabe hashe LM.' 'Ustaw NoLMHash=1.' 'Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" NoLMHash 1' }
# Anonimowy dostep
$rasam = Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' 'RestrictAnonymousSAM'
if ($rasam -ne 1) { Add-Finding 'Konta' 'Anonimowe wyliczanie kont (SAM)' 'WARN' 'RestrictAnonymousSAM != 1.' 'Ustaw RestrictAnonymousSAM=1.' 'Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" RestrictAnonymousSAM 1' }
# Autologon z haslem jawnym
$adp = Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' 'DefaultPassword'
if ($adp) { Add-Finding 'Konta' 'Autologowanie - haslo jawnym tekstem' 'CRIT' 'W rejestrze Winlogon znajduje sie DefaultPassword.' 'Usun autologowanie / haslo z rejestru.' '' 'T1552.002' }
# v3.0: AutoAdminLogon
$aal = Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' 'AutoAdminLogon'
if ($aal -eq 1) { Add-Finding 'Konta' 'Automatyczne logowanie (AutoAdminLogon)' 'CRIT' 'AutoAdminLogon=1 - system loguje sie automatycznie (czesto z haslem w rejestrze).' 'Wylacz autologowanie.' 'Set-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" AutoAdminLogon 0' 'T1552.002' }
# v3.0: buforowane poswiadczenia
$clc = Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' 'CachedLogonsCount'
if ($null -ne $clc) {
    $cn=[int]$clc
    if ($cn -gt 10) { Add-Finding 'Konta' 'Liczba buforowanych logowan' 'WARN' "CachedLogonsCount=$cn" 'Duzo buforowanych poswiadczen = wiekszy lup przy kradziezy. Zalecane 0-4.' 'Set-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" CachedLogonsCount 4' 'T1003.005' }
    else { Add-Finding 'Konta' 'Liczba buforowanych logowan' 'OK' "CachedLogonsCount=$cn." }
}
# cmdkey - zapisane poswiadczenia
try {
    $ck = (cmdkey /list 2>$null | Select-String 'Target:').Count
    if ($ck -gt 0) { Add-Finding 'Konta' 'Zapisane poswiadczenia (Menedzer)' 'INFO' "Liczba wpisow: $ck" 'Przejrzyj zapisane poswiadczenia - moga byc wykorzystane przy przejeciu konta.' }
} catch {}

# v3.0: null-session / zdalny SAM
Write-Head 'Dostep anonimowy / null session'
$lsaKey='HKLM:\SYSTEM\CurrentControlSet\Control\Lsa'
$srvParams='HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters'
$eia = Reg $lsaKey 'EveryoneIncludesAnonymous'
if ($eia -eq 1) { Add-Finding 'Konta' 'Everyone obejmuje anonimowych' 'WARN' 'EveryoneIncludesAnonymous=1.' 'Ustaw 0.' 'Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" EveryoneIncludesAnonymous 0' }
$nss = Reg $srvParams 'NullSessionShares'
if ($nss) { Add-Finding 'Siec' 'Udzialy null-session' 'WARN' "NullSessionShares: $(( $nss ) -join ', ')" 'Usun udzialy dostepne anonimowo.' }
$rsam = Reg $lsaKey 'RestrictRemoteSAM'
if (-not $rsam) { Add-Finding 'Konta' 'Zdalne wyliczanie SAM (RestrictRemoteSAM)' 'WARN' 'Brak ograniczenia zdalnego odpytywania SAM.' 'Ustaw SDDL ograniczajacy do administratorow.' 'Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" RestrictRemoteSAM "O:BAG:BAD:(A;;RC;;;BA)"' 'T1087' }
else { Add-Finding 'Konta' 'Zdalne wyliczanie SAM' 'OK' 'Ograniczone.' }

# =====================================================================
# 10. POWERSHELL EXECUTION POLICY + v2
# =====================================================================
Write-Head 'PowerShell'
try { $lmp = Get-ExecutionPolicy -Scope LocalMachine; $st = if ($lmp -in 'Unrestricted','Bypass') {'WARN'} else {'OK'}; Add-Finding 'System' 'Zasady wykonywania (LocalMachine)' $st "Ustawienie: $lmp" $(if($st -eq 'WARN'){'Rozwaz RemoteSigned.'}else{''}) } catch {}
try {
    $psv2 = Get-WindowsOptionalFeature -Online -FeatureName MicrosoftWindowsPowerShellV2 -ErrorAction Stop
    if ($psv2.State -eq 'Enabled') { Add-Finding 'Luki' 'Silnik PowerShell v2' 'WARN' 'Przestarzaly silnik PS v2 wlaczony - atak downgrade omija logowanie i AMSI.' 'Wylacz funkcje PS v2.' 'Disable-WindowsOptionalFeature -Online -FeatureName MicrosoftWindowsPowerShellV2 -NoRestart' 'T1059.001' }
    else { Add-Finding 'Luki' 'Silnik PowerShell v2' 'OK' 'Wylaczony.' }
} catch { Add-Finding 'Luki' 'Silnik PowerShell v2' 'INFO' 'Nie sprawdzono (wymaga admina).' }

# =====================================================================
# 11. OTWARTE PORTY (TCP + UDP) z opisem i ocena ryzyka
# =====================================================================
Write-Head 'Otwarte porty (nasluch)'
$portInfo = @{
 21=@('FTP','Serwer plikow FTP - czesto bez szyfrowania','danger'); 22=@('SSH','Zdalny terminal SSH','watch')
 23=@('TELNET','Zdalny terminal BEZ szyfrowania','danger'); 25=@('SMTP','Poczta wychodzaca','watch')
 53=@('DNS','Serwer nazw DNS','watch'); 80=@('HTTP','Serwer WWW bez szyfrowania','watch')
 110=@('POP3','Odbior poczty (bez TLS)','watch'); 135=@('MSRPC','Mapowanie RPC/DCOM Windows','sensitive')
 137=@('NetBIOS-NS','Nazwy NetBIOS','sensitive'); 139=@('NetBIOS-SSN','Sesje NetBIOS/SMB','sensitive')
 143=@('IMAP','Odbior poczty (bez TLS)','watch'); 389=@('LDAP','Uslugi katalogowe','watch')
 443=@('HTTPS','Serwer WWW szyfrowany','ok'); 445=@('SMB','Udostepnianie plikow Windows','danger')
 465=@('SMTPS','Poczta (TLS)','ok'); 587=@('SMTP','Poczta (submission)','ok'); 636=@('LDAPS','LDAP szyfrowany','ok')
 993=@('IMAPS','IMAP szyfrowany','ok'); 995=@('POP3S','POP3 szyfrowany','ok')
 1433=@('MSSQL','Baza Microsoft SQL','sensitive'); 1521=@('Oracle','Baza Oracle','sensitive')
 2049=@('NFS','Sieciowy system plikow','sensitive'); 3306=@('MySQL','Baza MySQL/MariaDB','sensitive')
 3389=@('RDP','Pulpit zdalny Windows','danger'); 5432=@('PostgreSQL','Baza PostgreSQL','sensitive')
 5900=@('VNC','Zdalny pulpit VNC','danger'); 5985=@('WinRM-HTTP','Zdalne zarzadzanie (bez TLS)','sensitive')
 5986=@('WinRM-HTTPS','Zdalne zarzadzanie (TLS)','watch'); 6379=@('Redis','Baza Redis - domyslnie bez hasla','danger')
 8080=@('HTTP-ALT','Alternatywny WWW / proxy','watch'); 9200=@('Elasticsearch','Czesto bez uwierzytelniania','danger')
 27017=@('MongoDB','Baza MongoDB','danger'); 3000=@('DEV','Serwer deweloperski','watch')
 5000=@('DEV','Serwer deweloperski (Flask)','watch'); 8000=@('DEV','Serwer deweloperski','watch')
}
$udpInfo = @{
 53=@('DNS','Serwer DNS'); 67=@('DHCP','Serwer DHCP'); 123=@('NTP','Czas sieciowy')
 137=@('NetBIOS-NS','Nazwy NetBIOS'); 138=@('NetBIOS-DGM','Datagramy NetBIOS'); 161=@('SNMP','Zarzadzanie - domyslne community public')
 500=@('IKE','VPN IPsec'); 1900=@('SSDP','UPnP - wykrywanie urzadzen'); 5353=@('mDNS','Bonjour/wykrywanie')
 3702=@('WS-Discovery','Wykrywanie uslug'); 4500=@('IPsec-NAT','VPN IPsec NAT-T')
}
$procNames = @{}
Get-Process -ErrorAction SilentlyContinue | ForEach-Object { $procNames[$_.Id] = $_.ProcessName }
try {
    $listen = Get-NetTCPConnection -State Listen -ErrorAction Stop | Sort-Object LocalPort,LocalAddress -Unique
    $lines = @()
    foreach ($c in $listen) {
        $port=[int]$c.LocalPort; $info=$portInfo[$port]
        $svc = if ($info) { "[$($info[0])] $($info[1])" } else { '[?] usluga nierozpoznana' }
        $pn = $procNames[[int]$c.OwningProcess]
        $loopback = $c.LocalAddress -in '127.0.0.1','::1'; $anyAddr = $c.LocalAddress -in '0.0.0.0','::'
        $scope = if ($loopback) {'tylko lokalnie'} elseif ($anyAddr) {'wszystkie interfejsy'} else {$c.LocalAddress}
        $lines += ("TCP {0,-6} {1,-18} proces: {2,-14} dostep: {3}" -f $port,$svc,$pn,$scope)
        if (-not $loopback) {
            $cat = if ($info) { $info[2] } else { '' }
            $label = if ($info) { $info[1] } else { 'usluga nierozpoznana' }
            $pLbl  = if ($info) { "$port/$($info[0])" } else { "$port" }
            if ($highRiskPorts -contains $port) {
                # Najwyzszy priorytet: port czesto uzywany do wlaman przez internet
                $sev = if ($anyAddr) {'CRIT'} else {'WARN'}
                $pre = if ($anyAddr) { 'WYSOKIE RYZYKO: port czesto wykorzystywany do wlaman przez internet, wystawiony na WSZYSTKIE interfejsy. ' }
                       else { 'Port czesto wykorzystywany do wlaman - dostepny w sieci. ' }
                Add-Finding 'Porty' "Port TCP $pLbl wystawiony (czesty wektor wlaman)" $sev "$label`nProces: $pn`nDostep: $scope" ($pre + 'Ogranicz zapora/VPN do zaufanych adresow, wlacz silne uwierzytelnianie/TLS lub wylacz usluge.') '' 'T1190' }
            elseif ($info -and $cat -eq 'danger') { $sev = if ($anyAddr){'CRIT'}else{'WARN'}; Add-Finding 'Porty' "Port TCP $port/$($info[0]) wystawiony" $sev "$($info[1])`nProces: $pn`nDostep: $scope" 'Ogranicz do localhost/LAN (zapora), wlacz uwierzytelnianie/TLS lub wylacz usluge.' }
            elseif ($info -and $cat -eq 'sensitive' -and $anyAddr) { Add-Finding 'Porty' "Port TCP $port/$($info[0]) wystawiony" 'WARN' "$($info[1])`nProces: $pn`nDostep: $scope" 'Ogranicz dostep przez zapore lub VPN.' }
        }
    }
    Add-Finding 'Porty' 'Lista portow TCP (nasluch)' 'INFO' ($lines -join "`n") 'Kazdy port powinien odpowiadac znanej usludze. Porty "tylko lokalnie" nie sa dostepne z sieci.'
} catch { Add-Finding 'Porty' 'Porty TCP' 'INFO' 'Nie udalo sie odczytac listy portow.' }

if ($doStandard) {
    try {
        $udp = Get-NetUDPEndpoint -ErrorAction Stop | Sort-Object LocalPort,LocalAddress -Unique
        $ul = @()
        foreach ($u in $udp) {
            $port=[int]$u.LocalPort; $info=$udpInfo[$port]
            $svc = if ($info) {"[$($info[0])] $($info[1])"} else {'[?]'}
            $pn = $procNames[[int]$u.OwningProcess]
            $loop = $u.LocalAddress -in '127.0.0.1','::1'
            if (-not $loop) { $ul += ("UDP {0,-6} {1,-30} proces: {2}" -f $port,$svc,$pn) }
        }
        $ul = $ul | Select-Object -First 40
        if ($ul) { Add-Finding 'Porty' 'Nasluch UDP' 'INFO' ($ul -join "`n") 'UDP jest bezpolaczeniowy - sprawdz zwlaszcza SNMP (161), SSDP (1900), nieznane uslugi.' }
    } catch {}
}

# =====================================================================
# 12. AKTYWNE POLACZENIA I PROCESY
# =====================================================================
Write-Head 'Uzycie sieci (aktywne polaczenia)'
$scriptProcNames = 'powershell','pwsh','cmd','wscript','cscript','mshta','rundll32','regsvr32','certutil','bitsadmin'
try {
    $est = Get-NetTCPConnection -State Established -ErrorAction Stop
    $connLines=@(); $byProc=@{}
    foreach ($c in $est) {
        if ($c.RemoteAddress -in '127.0.0.1','::1') { continue }
        $op=[int]$c.OwningProcess
        if ($op -eq $PID) { continue }   # pomin wlasny proces audytu
        $pn=$procNames[$op]
        $connLines += ("{0,-16} -> {1}:{2,-6} proces: {3} (PID {4})" -f $c.LocalAddress,$c.RemoteAddress,$c.RemotePort,$pn,$op)
        if ($pn) { $byProc[$pn] = ([int]$byProc[$pn]) + 1 }
        if ($pn -and ($scriptProcNames -contains $pn.ToLower()) -and -not (Test-PrivateIP $c.RemoteAddress)) {
            Add-Finding 'Siec' "Interpreter skryptow laczy sie z internetem: $pn" 'CRIT' "Proces $pn (PID $op) ma polaczenie do $($c.RemoteAddress):$($c.RemotePort).`nInterpretery rzadko lacza sie samodzielnie - typowy objaw C2 lub pobierania kodu." "Sprawdz proces. Zatrzymaj: Stop-Process -Id $op -Force. Znajdz zrodlo (Harmonogram/Autostart/Uslugi)." '' 'T1071'
        }
    }
    if ($connLines.Count) {
        $show=$connLines | Select-Object -First 40
        $extra = if ($connLines.Count -gt 40) { "`n... i $($connLines.Count-40) wiecej" } else { '' }
        Add-Finding 'Siec' 'Aktywne polaczenia TCP' 'INFO' (($show -join "`n")+$extra) 'Sprawdz, czy zdalne adresy sa oczekiwane.'
        $procSummary = ($byProc.GetEnumerator() | Sort-Object Value -Descending | ForEach-Object { "{0}: {1} pol." -f $_.Key,$_.Value }) -join "`n"
        Add-Finding 'Siec' 'Procesy uzywajace sieci' 'INFO' $procSummary 'Nietypowo duza liczba polaczen moze wskazywac na skanowanie lub eksfiltracje.'
    } else { Add-Finding 'Siec' 'Aktywne polaczenia TCP' 'INFO' 'Brak aktywnych polaczen zewnetrznych.' }
} catch { Add-Finding 'Siec' 'Aktywne polaczenia' 'INFO' 'Nie udalo sie odczytac polaczen.' }

# =====================================================================
# 13. PODEJRZANE PROCESY (heurystyka LOLBin)
# =====================================================================
Write-Head 'Podejrzane procesy / skrypty'
Add-Finding 'Procesy' 'Jak reagowac (instrukcja)' 'INFO' @"
Gdzie sprawdzic i wylaczyc:
 - Menedzer zadan (Ctrl+Shift+Esc) > Szczegoly: dodaj kolumne 'Wiersz polecenia'. PPM > Zakoncz zadanie.
 - Harmonogram zadan: taskschd.msc   - Uslugi: services.msc   - Autostart: shell:startup
 - Historia infekcji: Zabezpieczenia Windows > Historia ochrony
 - Pelny autostart: Sysinternals Autoruns
HEURYSTYKA - legalne programy tez uzywaja tych narzedzi. Zweryfikuj przed zamknieciem.
"@
function Test-SuspiciousProcess {
    param($p)
    $reasons=@(); $sev='WARN'; $name=([string]$p.Name); $lc=([string]$p.CommandLine).ToLower()
    if ($name -in 'powershell.exe','pwsh.exe') {
        if ($lc -match '-enc\b|-encodedcommand') { $reasons+='Zakodowane polecenie (-EncodedCommand/base64)'; $sev='CRIT' }
        if ($lc -match '-w\s+hidden|-windowstyle\s+hidden') { $reasons+='Ukryte okno - dziala w tle'; $sev='CRIT' }
        if ($lc -match 'downloadstring|downloadfile|net\.webclient|start-bitstransfer|invoke-webrequest|iwr\b|curl\b|wget\b') { $reasons+='Pobieranie z internetu (download cradle)'; $sev='CRIT' }
        if ($lc -match '\biex\b|invoke-expression|frombase64string') { $reasons+='Wykonywanie kodu z tekstu/base64'; $sev='CRIT' }
        if ($lc -match '-nop\b|-noprofile') { $reasons+='Pomijanie profilu (-NoProfile)' }
        if ($lc -match 'executionpolicy\s+bypass|-ep\s+bypass|-exec\s+bypass') { $reasons+='ExecutionPolicy Bypass' }
    }
    if ($name -in 'wscript.exe','cscript.exe' -and $lc -match '\.vbs|\.js|\.wsf') { $reasons+='Uruchamia skrypt VBS/JS - klasyczny wektor infekcji' }
    if ($name -eq 'mshta.exe') { $reasons+='mshta.exe - naduzywany do uruchamiania kodu'; if ($lc -match 'http|javascript:|vbscript:') { $sev='CRIT' } }
    if ($name -eq 'regsvr32.exe' -and $lc -match 'scrobj|/i:http') { $reasons+='regsvr32+scrobj/URL (Squiblydoo)'; $sev='CRIT' }
    if ($name -eq 'certutil.exe' -and $lc -match '-urlcache|-decode|-encode|-verifyctl') { $reasons+='certutil do pobierania/dekodowania'; $sev='CRIT' }
    if ($name -eq 'bitsadmin.exe' -and $lc -match '/transfer') { $reasons+='bitsadmin /transfer - pobieranie w tle'; $sev='CRIT' }
    if ($name -eq 'rundll32.exe' -and $lc -match 'javascript:|http') { $reasons+='rundll32 z javascript:/URL'; $sev='CRIT' }
    if ($name -eq 'wmic.exe' -and $lc -match 'process\s+call\s+create') { $reasons+='wmic process call create'; $sev='CRIT' }
    if ($name -eq 'msbuild.exe' -and $lc -match '\.xml|\.csproj|http') { $reasons+='MSBuild uruchamia zewnetrzny projekt (inline tasks)'; $sev='CRIT' }
    if ($name -eq 'installutil.exe' -or $name -eq 'regasm.exe' -or $name -eq 'regsvcs.exe') { $reasons+='LOLBin .NET do omijania kontroli uruchamiania' }
    $path=[string]$p.ExecutablePath
    if ($path) { foreach ($r in @($env:TEMP,$env:APPDATA,"$env:USERPROFILE\Downloads",$env:PUBLIC,$env:ProgramData) | Where-Object {$_}) { if ($path.ToLower().StartsWith($r.ToLower())) { $reasons+="Uruchomiony z lokalizacji zapisywalnej ($r)"; break } } }
    [PSCustomObject]@{ Reasons=$reasons; Severity=$sev }
}
try {
    $allProc = Get-CimInstance Win32_Process -ErrorAction Stop
    $pidName=@{}; $allProc | ForEach-Object { $pidName[[int]$_.ProcessId]=$_.Name }
    $flagged=0
    foreach ($p in $allProc) {
        if ([int]$p.ProcessId -eq $PID) { continue }
        $r = Test-SuspiciousProcess $p
        if ($r.Reasons.Count -eq 0) { continue }
        $flagged++
        $sig='nieznany'
        if ($p.ExecutablePath -and (Test-Path -LiteralPath $p.ExecutablePath -ErrorAction SilentlyContinue)) { try { $sig=(Get-AuthenticodeSignature -LiteralPath $p.ExecutablePath -ErrorAction Stop).Status } catch {}; if ($sig -eq 'NotSigned') { $r.Reasons+='Plik nie jest podpisany cyfrowo' } }
        $cmd = if ($p.CommandLine) { $p.CommandLine.Substring(0,[Math]::Min(400,$p.CommandLine.Length)) } else { '(brak - moze wymagac admina)' }
        $detail = "PID $($p.ProcessId) | $($p.Name)`nProces nadrzedny: $($pidName[[int]$p.ParentProcessId]) (PID $($p.ParentProcessId))`nSciezka: $($p.ExecutablePath)`nPodpis: $sig`nLinia polecen: $cmd`n`nZagrozenie:`n - " + ($r.Reasons -join "`n - ")
        Add-Finding 'Procesy' "$($p.Name) (PID $($p.ProcessId))" $r.Severity $detail "Zweryfikuj. Zatrzymaj: Stop-Process -Id $($p.ProcessId) -Force. Znajdz persystencje (Harmonogram/Autostart/Uslugi)." '' 'T1059'
    }
    if ($flagged -eq 0) { Add-Finding 'Procesy' 'Skanowanie procesow' 'OK' 'Brak procesow pasujacych do podejrzanych wzorcow.' }
} catch { Add-Finding 'Procesy' 'Skanowanie procesow' 'INFO' 'Nie udalo sie odczytac procesow.' }

# =====================================================================
# 14. PODEJRZANE ZAPLANOWANE ZADANIA
# =====================================================================
Write-Head 'Podejrzane zaplanowane zadania'
try {
    $flaggedT=0
    foreach ($t in (Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.State -ne 'Disabled' })) {
        foreach ($a in $t.Actions) {
            $ex=[string]$a.Execute; $ar=[string]$a.Arguments; if (-not $ex) { continue }
            $line="$ex $ar".ToLower(); $reasons=@()
            if ($ex -match 'powershell|pwsh|cmd\.exe|wscript|cscript|mshta|rundll32|regsvr32|certutil|bitsadmin') { $reasons+='Uruchamia interpreter/LOLBin' }
            if ($line -match '-enc\b|encodedcommand|hidden|downloadstring|\biex\b|frombase64|executionpolicy\s+bypass|scrobj|-urlcache') { $reasons+='Podejrzane argumenty (ukrywanie/pobieranie/kodowanie)' }
            if ($line -match 'appdata|\\temp\\|\\users\\public|programdata|\\downloads\\') { $reasons+='Plik w lokalizacji zapisywalnej' }
            if ($reasons.Count -eq 0) { continue }
            $flaggedT++
            $sev = if ($line -match '-enc\b|hidden|downloadstring|\biex\b|scrobj|-urlcache') {'CRIT'} else {'WARN'}
            Add-Finding 'Zadania' "$($t.TaskName)" $sev "Zadanie: $($t.TaskPath)$($t.TaskName)`nUruchamia: $ex $ar`n`nZagrozenie:`n - $($reasons -join "`n - ")" "Sprawdz w taskschd.msc." "Disable-ScheduledTask -TaskName '$($t.TaskName)' -TaskPath '$($t.TaskPath)'" 'T1053.005'
        }
    }
    if ($flaggedT -eq 0) { Add-Finding 'Zadania' 'Skanowanie zadan' 'OK' 'Brak aktywnych zadan pasujacych do podejrzanych wzorcow.' }
} catch { Add-Finding 'Zadania' 'Harmonogram zadan' 'INFO' 'Nie udalo sie odczytac zadan (wymaga admina).' }

# v3.0: ukryte zadania (brak deskryptora SD)
if ($doFull -and $isAdmin) {
    Write-Head 'Ukryte zadania harmonogramu'
    try {
        $treeBase='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Schedule\TaskCache\Tree'
        $hidden=@()
        Get-ChildItem -Path $treeBase -Recurse -ErrorAction SilentlyContinue | ForEach-Object {
            $props = Get-ItemProperty -LiteralPath $_.PSPath -ErrorAction SilentlyContinue
            if ($props -and $props.Id -and -not ($props.PSObject.Properties.Name -contains 'SD')) {
                $hidden += ($_.PSPath -replace '.*TaskCache\\Tree','')
            }
        }
        if ($hidden) { Add-Finding 'Zadania' 'Zadania ukryte przed harmonogramem (brak SD)' 'CRIT' (($hidden | Select-Object -First 20) -join "`n") 'Zadanie bez deskryptora zabezpieczen jest niewidoczne w taskschd.msc - technika ukrywania persystencji.' '' 'T1053.005' }
        else { Add-Finding 'Zadania' 'Ukryte zadania harmonogramu' 'OK' 'Nie wykryto zadan bez deskryptora SD.' }
    } catch {}
}

# =====================================================================
# 15. PERSYSTENCJA (Run keys, WMI, Winlogon, IFEO, unquoted, AppInit, profile)
# =====================================================================
Write-Head 'Persystencja'
# Run / RunOnce (HKLM + HKCU, 32/64)
$runKeys = @(
 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce'
 'HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Run'
 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run'
 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce'
)
$runItems=@()
foreach ($rk in $runKeys) {
    try {
        $it = Get-ItemProperty -Path $rk -ErrorAction Stop
        $it.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' } | ForEach-Object {
            $val=[string]$_.Value; $runItems += "[$rk] $($_.Name) = $val"
            if ($val.ToLower() -match 'appdata|\\temp\\|programdata|\\public|-enc|downloadstring|mshta|powershell.*hidden|rundll32.*http') {
                Add-Finding 'Persystencja' "Podejrzany wpis autostartu: $($_.Name)" 'CRIT' "$rk`n$($_.Name) = $val" 'Zweryfikuj - typowa lokalizacja/komenda malware.' '' 'T1547.001'
            }
        }
    } catch {}
}
if ($runItems) { Add-Finding 'Persystencja' 'Wpisy Run/RunOnce' 'INFO' (($runItems | Select-Object -First 40) -join "`n") 'Sprawdz, czy wszystkie pozycje sa znane.' }

# Winlogon Shell / Userinit
$shell = Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' 'Shell'
if ($shell -and $shell -notmatch '^explorer\.exe\s*$') { Add-Finding 'Persystencja' 'Winlogon Shell zmieniony' 'CRIT' "Shell = $shell" 'Domyslnie powinno byc "explorer.exe". Inna wartosc to czesta persystencja.' '' 'T1547.004' }
$userinit = Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon' 'Userinit'
if ($userinit -and $userinit -notmatch 'userinit\.exe,?\s*$') { Add-Finding 'Persystencja' 'Winlogon Userinit zmieniony' 'CRIT' "Userinit = $userinit" 'Domyslnie "C:\Windows\system32\userinit.exe,". Dodatkowe wpisy = persystencja.' '' 'T1547.004' }

# AppInit_DLLs
$appinit = Reg 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Windows' 'AppInit_DLLs'
if ($appinit) { Add-Finding 'Persystencja' 'AppInit_DLLs ustawione' 'WARN' "AppInit_DLLs = $appinit" 'Wstrzykiwanie DLL do procesow. Zweryfikuj biblioteke.' '' 'T1546.010' }

# IFEO Debugger
try {
    $ifeoBase='HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options'
    Get-ChildItem $ifeoBase -ErrorAction Stop | ForEach-Object {
        $dbg = (Get-ItemProperty $_.PSPath -Name Debugger -ErrorAction SilentlyContinue).Debugger
        if ($dbg) { Add-Finding 'Persystencja' "IFEO Debugger na $($_.PSChildName)" 'CRIT' "Debugger = $dbg" 'Technika uruchamiania kodu przy starcie programu (tez backdoor sticky keys). Zweryfikuj.' '' 'T1546.008' }
    }
} catch {}

# WMI persistence (event subscriptions)
if ($doStandard) {
    try {
        $consumers = Get-CimInstance -Namespace root\subscription -ClassName __EventConsumer -ErrorAction Stop | Where-Object { $_.Name -notmatch 'SCM Event|BVTConsumer|NTEventLogConsumer' }
        foreach ($c in $consumers) {
            $cmd = "$($c.CommandLineTemplate)$($c.ScriptText)"
            Add-Finding 'Persystencja' "Subskrypcja WMI: $($c.Name)" 'CRIT' "Typ: $($c.CimClass.CimClassName)`nAkcja: $cmd" 'Persystencja przez WMI (ukryta). Zweryfikuj i usun jesli zlosliwa.' '' 'T1546.003'
        }
        if (-not $consumers) { Add-Finding 'Persystencja' 'Subskrypcje zdarzen WMI' 'OK' 'Brak niestandardowych konsumentow zdarzen.' }
    } catch { Add-Finding 'Persystencja' 'Subskrypcje WMI' 'INFO' 'Nie sprawdzono (wymaga admina).' }
}

# v3.0: COM hijacking (HKCU)
if ($doFull) {
    try {
        $hits=@()
        $comBase='HKCU:\SOFTWARE\Classes\CLSID'
        if (Test-Path $comBase) {
            Get-ChildItem $comBase -ErrorAction SilentlyContinue | Select-Object -First 400 | ForEach-Object {
                foreach ($sub in 'InprocServer32','LocalServer32') {
                    $p = Join-Path $_.PSPath $sub
                    $v = (Get-ItemProperty -LiteralPath $p -Name '(default)' -ErrorAction SilentlyContinue).'(default)'
                    if ($v -and $v -match '(?i)appdata|\\temp\\|programdata|\\public|\\downloads') {
                        $hits += "$($_.PSChildName)\$sub = $v"
                    }
                }
            }
        }
        if ($hits) { Add-Finding 'Persystencja' 'Mozliwe przejecie COM (HKCU CLSID)' 'WARN' (($hits | Select-Object -First 20) -join "`n") 'Wpis COM uzytkownika wskazujacy na plik w lokalizacji zapisywalnej - typowa persystencja/hijack. Zweryfikuj.' '' 'T1546.015' }
        else { Add-Finding 'Persystencja' 'Przejecia COM (HKCU)' 'OK' 'Brak podejrzanych nadpisan COM w profilu uzytkownika.' }
    } catch {}
}

# v3.0: zadania BITS
if ($doStandard) {
    try {
        $jobs = Get-BitsTransfer -AllUsers -ErrorAction Stop
        if ($jobs) {
            $susp=@()
            foreach ($j in $jobs) {
                $urls = ($j.FileList | ForEach-Object { $_.RemoteName }) -join ' '
                if ($urls -match '(?i)^https?://' -and $urls -notmatch '(?i)microsoft|windowsupdate|msftconnecttest') { $susp += "$($j.DisplayName) [$($j.JobState)] $urls" }
            }
            if ($susp) { Add-Finding 'Persystencja' 'Zadania BITS pobierajace z internetu' 'WARN' (($susp | Select-Object -First 15) -join "`n") 'BITS bywa naduzywany do cichego pobierania i persystencji. Zweryfikuj zrodla.' '' 'T1197' }
            else { Add-Finding 'Persystencja' 'Zadania BITS' 'OK' "Aktywne zadania: $($jobs.Count), brak podejrzanych zrodel." }
        } else { Add-Finding 'Persystencja' 'Zadania BITS' 'OK' 'Brak aktywnych zadan BITS.' }
    } catch {}
}

# v3.0: foldery autostartu (pliki)
$startDirs = @("$env:APPDATA\Microsoft\Windows\Start Menu\Programs\Startup","$env:ProgramData\Microsoft\Windows\Start Menu\Programs\Startup")
$startItems=@()
foreach ($sd in $startDirs) {
    if (Test-Path $sd) {
        Get-ChildItem -LiteralPath $sd -File -ErrorAction SilentlyContinue | ForEach-Object {
            $startItems += "$($_.Name)  ($sd)"
            if ($_.Extension -match '(?i)\.(vbs|js|bat|cmd|scr|hta|ps1)$') {
                Add-Finding 'Persystencja' "Skrypt w folderze autostartu: $($_.Name)" 'WARN' "$($_.FullName)" 'Skrypt uruchamiany przy logowaniu. Zweryfikuj zawartosc.' '' 'T1547.001'
            }
        }
    }
}
if ($startItems) { Add-Finding 'Persystencja' 'Zawartosc folderow autostartu' 'INFO' (($startItems | Select-Object -First 30) -join "`n") 'Sprawdz, czy wszystkie pozycje sa znane.' }

# Unquoted service paths + uslugi z zapisywalnych lokalizacji
Write-Head 'Uslugi - sciezki'
try {
    $svcs = Get-CimInstance Win32_Service -ErrorAction Stop | Where-Object { $_.PathName }
    $unq=0; $wr=0
    foreach ($s in $svcs) {
        $pathName = $s.PathName
        $bin = $pathName
        if ($pathName -match '^"') { $bin = ($pathName -replace '^"([^"]+)".*','$1') }
        else { $bin = ($pathName -split '\s+\-|\s+/')[0].Trim() }
        # unquoted ze spacja
        if ($pathName -notmatch '^"' -and $pathName -match '\s' -and $bin -match '\s' -and $bin -match '\.exe') {
            $unq++
            Add-Finding 'Persystencja' "Usluga ze sciezka bez cudzyslowow: $($s.Name)" 'WARN' "Sciezka: $pathName" 'Unquoted service path - mozliwa eskalacja. Dodaj cudzyslowy do ImagePath.' '' 'T1574.009'
        }
        # plik w zapisywalnej lokalizacji
        if ($bin -match '(?i)\\users\\|\\temp\\|\\appdata\\|\\programdata\\|\\public\\') {
            $wr++
            Add-Finding 'Persystencja' "Usluga z pliku w zapisywalnej lokalizacji: $($s.Name)" 'WARN' "Sciezka: $pathName`nStan: $($s.State), start: $($s.StartMode)" 'Nietypowe dla uslugi. Zweryfikuj wydawce i podpis pliku.' '' 'T1543.003'
        }
    }
    if ($unq -eq 0 -and $wr -eq 0) { Add-Finding 'Persystencja' 'Sciezki uslug' 'OK' 'Brak uslug z niebezpiecznymi sciezkami.' }
} catch {}

# v3.0: zapisywalne binaria/katalogi uslug (eskalacja)
if ($doStandard) {
    try {
        $checked=0; $vuln=0
        foreach ($s in (Get-CimInstance Win32_Service -ErrorAction Stop | Where-Object { $_.PathName -and $_.StartMode -in 'Auto','Manual' })) {
            $pathName=[string]$s.PathName
            $bin = if ($pathName -match '^"') { ($pathName -replace '^"([^"]+)".*','$1') } else { ($pathName -split '\s+\-|\s+/')[0].Trim() }
            if ($bin -notmatch '\.exe$') { continue }
            if ($bin -match '(?i)^[A-Za-z]:\\Windows\\') { continue }
            if (-not (Test-Path -LiteralPath $bin -ErrorAction SilentlyContinue)) { continue }
            $checked++
            if (Test-PathWritable $bin) { $vuln++; Add-Finding 'Eskalacja' "Zapisywalny plik uslugi: $($s.Name)" 'CRIT' "Binarium: $bin`nStart: $($s.StartMode)" 'Uzytkownik moze podmienic plik uslugi (czesto uruchamianej jako SYSTEM). Popraw uprawnienia NTFS.' '' 'T1574.010' }
            else { $dir = Split-Path $bin -Parent; if ($dir -and (Test-PathWritable $dir)) { $vuln++; Add-Finding 'Eskalacja' "Zapisywalny katalog uslugi: $($s.Name)" 'WARN' "Katalog: $dir`nBinarium: $bin" 'Mozliwy DLL hijacking (podmiana biblioteki obok pliku uslugi).' '' 'T1574.001' } }
        }
        if ($vuln -eq 0) { Add-Finding 'Eskalacja' 'Uprawnienia binariow uslug' 'OK' "Sprawdzono $checked uslug firm trzecich - brak zapisywalnych." }
    } catch {}
}

# Profile PowerShell
foreach ($pf in @($PROFILE.AllUsersAllHosts,$PROFILE.CurrentUserAllHosts,$PROFILE.CurrentUserCurrentHost) | Where-Object {$_} | Select-Object -Unique) {
    if (Test-Path -LiteralPath $pf -ErrorAction SilentlyContinue) {
        $sz = (Get-Item -LiteralPath $pf).Length
        Add-Finding 'Persystencja' 'Profil PowerShell istnieje' 'INFO' "$pf ($sz B)" 'Kod w profilu PS uruchamia sie przy kazdym starcie PowerShell - sprawdz zawartosc.'
    }
}

# =====================================================================
# 16. ESKALACJA UPRAWNIEN
# =====================================================================
Write-Head 'Eskalacja uprawnien'
# AlwaysInstallElevated (oba klucze)
$aieHKLM = Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Installer' 'AlwaysInstallElevated'
$aieHKCU = Reg 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\Installer' 'AlwaysInstallElevated'
if ($aieHKLM -eq 1 -and $aieHKCU -eq 1) { Add-Finding 'Eskalacja' 'AlwaysInstallElevated' 'CRIT' 'Oba klucze = 1 - dowolny plik MSI instaluje sie jako SYSTEM.' 'Ustaw oba na 0.' 'Set-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows\Installer" AlwaysInstallElevated 0; Set-ItemProperty "HKCU:\SOFTWARE\Policies\Microsoft\Windows\Installer" AlwaysInstallElevated 0' 'T1548.002' }
elseif ($aieHKLM -eq 1 -or $aieHKCU -eq 1) { Add-Finding 'Eskalacja' 'AlwaysInstallElevated' 'WARN' 'Jeden z kluczy = 1.' 'Ustaw oba na 0 lub usun.' }
else { Add-Finding 'Eskalacja' 'AlwaysInstallElevated' 'OK' 'Wylaczone.' }

# Katalogi w PATH zapisywalne przez uzytkownika
if ($doStandard) {
    try {
        $writable=@()
        foreach ($dir in ($env:PATH -split ';' | Where-Object { $_ -and (Test-Path -LiteralPath $_ -ErrorAction SilentlyContinue) })) {
            if (Test-PathWritable $dir) { $writable += $dir }
        }
        if ($writable) { Add-Finding 'Eskalacja' 'Zapisywalne katalogi w PATH' 'WARN' (($writable | Select-Object -Unique) -join "`n") 'Podatnosc na DLL/EXE hijacking - popraw uprawnienia NTFS katalogow.' '' 'T1574' }
        else { Add-Finding 'Eskalacja' 'Katalogi w PATH' 'OK' 'Brak katalogow zapisywalnych przez uzytkownika.' }
    } catch {}
}

# Sticky keys / accessibility backdoor
$accBins = 'sethc.exe','utilman.exe','osk.exe','narrator.exe','magnify.exe','displayswitch.exe','atbroker.exe'
$accBad=@()
foreach ($b in $accBins) {
    $f = "$env:WINDIR\System32\$b"
    if (Test-Path -LiteralPath $f) {
        try { $s=(Get-AuthenticodeSignature -LiteralPath $f -ErrorAction Stop); if ($s.Status -ne 'Valid') { $accBad += "$b (podpis: $($s.Status))" } } catch {}
    }
    $ifeo = Reg "HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\$b" 'Debugger'
    if ($ifeo) { $accBad += "$b (IFEO Debugger = $ifeo)" }
}
if ($accBad) { Add-Finding 'Eskalacja' 'Backdoor narzedzi ulatwien dostepu' 'CRIT' ($accBad -join "`n") 'Klasyczny backdoor (np. sethc.exe=cmd na ekranie logowania). Przywroc oryginalne pliki.' '' 'T1546.008' }
else { Add-Finding 'Eskalacja' 'Narzedzia ulatwien dostepu' 'OK' 'Oryginalne, bez IFEO Debugger.' }

# User Rights (secedit) - tylko Pelny
if ($doFull -and $isAdmin) {
    try {
        $tmp = Join-Path $env:TEMP "secpol_$stamp.inf"
        secedit /export /cfg $tmp /quiet 2>$null | Out-Null
        if (Test-Path $tmp) {
            $sec = Get-Content $tmp
            foreach ($priv in 'SeDebugPrivilege','SeImpersonatePrivilege','SeLoadDriverPrivilege','SeBackupPrivilege','SeTakeOwnershipPrivilege') {
                $ln = ($sec | Select-String "^$priv").ToString()
                if ($ln) { Add-Finding 'Eskalacja' "Przywilej $priv" 'INFO' $ln 'Sprawdz, czy tylko administratorzy maja ten przywilej (potezny przy eskalacji).' }
            }
            # v3.0: odwracalne szyfrowanie hasel
            $ctpLine = $sec | Select-String '^ClearTextPassword'
            if ($ctpLine -and $ctpLine.ToString() -match '=\s*1') { Add-Finding 'Konta' 'Odwracalne szyfrowanie hasel' 'CRIT' 'ClearTextPassword=1 - hasla przechowywane w sposob odwracalny.' 'Wylacz odwracalne szyfrowanie hasel.' }
            Remove-Item $tmp -Force -ErrorAction SilentlyContinue
        }
    } catch {}
}

# =====================================================================
# 17. KONTROLA APLIKACJI I MITYGACJE
# =====================================================================
Write-Head 'Kontrola aplikacji i mitygacje'
# SmartScreen
$ss = Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer' 'SmartScreenEnabled'
if ($ss -in 'RequireAdmin','Warn') { Add-Finding 'Aplikacje' 'SmartScreen (Eksplorator)' 'OK' "Ustawienie: $ss" }
elseif ($ss -eq 'Off') { Add-Finding 'Aplikacje' 'SmartScreen (Eksplorator)' 'WARN' 'Wylaczony.' 'Wlacz SmartScreen - blokuje znane zlosliwe pliki/strony.' }
# SmartScreen dla Edge/Store apps
$ssStore = Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' 'EnableSmartScreen'
if ($ssStore -eq 0) { Add-Finding 'Aplikacje' 'SmartScreen (polityka)' 'WARN' 'Wylaczony przez polityke.' 'Wlacz EnableSmartScreen.' }

# AppLocker
try {
    $al = Get-AppLockerPolicy -Effective -ErrorAction Stop
    $rc = @($al.RuleCollections | ForEach-Object { $_.Count } | Measure-Object -Sum).Sum
    if ($rc -gt 0) { Add-Finding 'Aplikacje' 'AppLocker' 'OK' "Aktywne reguly: $rc" }
    else { Add-Finding 'Aplikacje' 'AppLocker' 'INFO' 'Brak regul.' 'Rozwaz kontrole uruchamiania aplikacji (AppLocker/WDAC).' }
} catch { Add-Finding 'Aplikacje' 'AppLocker' 'INFO' 'Niedostepne (Win Home) lub brak polityki.' }

# WDAC / CI policy
try {
    $ciStatus = (Get-CimInstance -ClassName Win32_DeviceGuard -Namespace 'root\Microsoft\Windows\DeviceGuard' -ErrorAction SilentlyContinue).CodeIntegrityPolicyEnforcementStatus
    if ($ciStatus -ge 2) { Add-Finding 'Aplikacje' 'WDAC (Code Integrity)' 'OK' 'Polityka wymuszana.' }
    else { Add-Finding 'Aplikacje' 'WDAC (Code Integrity)' 'INFO' 'Brak wymuszanej polityki WDAC.' }
} catch {}

# Exploit Protection (systemowe)
if ($doStandard) {
    try {
        $ep = Get-ProcessMitigation -System -ErrorAction Stop
        $det = "DEP: $($ep.DEP.Enable)`nASLR BottomUp: $($ep.ASLR.BottomUp)`nASLR ForceRelocate: $($ep.ASLR.ForceRelocateImages)`nCFG: $($ep.CFG.Enable)`nSEHOP: $($ep.SEHOP.Enable)"
        Add-Finding 'Aplikacje' 'Exploit Protection (systemowy)' 'INFO' $det 'Zalecane wlaczenie DEP, ASLR (BottomUp+ForceRelocate), CFG, SEHOP.'
    } catch {}
}

# Windows Script Host
$wshEnabled = Reg 'HKLM:\SOFTWARE\Microsoft\Windows Script Host\Settings' 'Enabled'
if ($wshEnabled -eq 0) { Add-Finding 'Aplikacje' 'Windows Script Host' 'OK' 'Wylaczony (blokuje .vbs/.js).' }
else { Add-Finding 'Aplikacje' 'Windows Script Host' 'INFO' 'Wlaczony (domyslnie).' 'Jesli nie uzywasz skryptow VBS/JS, mozesz wylaczyc WSH.' }

# Ukryte rozszerzenia plikow
$hideExt = Reg 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced' 'HideFileExt'
if ($hideExt -eq 1) { Add-Finding 'Aplikacje' 'Ukrywanie rozszerzen plikow' 'WARN' 'Rozszerzenia sa ukryte - "faktura.pdf.exe" wyglada jak PDF.' 'Pokaz rozszerzenia: HideFileExt=0.' 'Set-ItemProperty "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" HideFileExt 0' }
else { Add-Finding 'Aplikacje' 'Rozszerzenia plikow' 'OK' 'Widoczne.' }

# Office - makra
if ($doStandard) {
    $offBad=@()
    foreach ($app in 'Word','Excel','PowerPoint','Outlook') {
        foreach ($ver in '16.0','15.0') {
            $block = Reg "HKCU:\SOFTWARE\Microsoft\Office\$ver\$app\Security" 'BlockContentExecutionFromInternet'
            $vba = Reg "HKCU:\SOFTWARE\Microsoft\Office\$ver\$app\Security" 'VBAWarnings'
            if ($null -ne $vba) {
                if ($block -ne 1) { $offBad += "$app ${ver}: makra z internetu nieblokowane" }
                if ($vba -le 1) { $offBad += "$app ${ver}: VBAWarnings=$vba (makra bez ostrzezenia)" }
            }
        }
    }
    if ($offBad) { Add-Finding 'Aplikacje' 'Office - zabezpieczenia makr' 'WARN' ($offBad -join "`n") 'Wlacz blokade makr z internetu i ostrzezenia VBA.' '' 'T1137' }
    elseif ((Get-ItemProperty 'HKCU:\SOFTWARE\Microsoft\Office' -ErrorAction SilentlyContinue)) { Add-Finding 'Aplikacje' 'Office - makra' 'OK' 'Makra z internetu blokowane / brak ryzykownych ustawien.' }
}

# =====================================================================
# 17b. DRUKARKI (Print Spooler / PrintNightmare) - NOWE w v3.0
# =====================================================================
Write-Head 'Drukarki (Print Spooler / PrintNightmare)'
try {
    $spool = Get-Service Spooler -ErrorAction Stop
    if ($spool.Status -eq 'Running') {
        Add-Finding 'Luki' 'Usluga Bufor wydruku (Spooler)' 'INFO' 'Uruchomiona.' 'Jesli nie drukujesz, rozwaz wylaczenie (zmniejsza powierzchnie ataku PrintNightmare).'
        $pp='HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\PointAndPrint'
        $noWarn = Reg $pp 'NoWarningNoElevationOnInstall'
        $restrict = Reg $pp 'RestrictDriverInstallationToAdministrators'
        if ($noWarn -eq 1) { Add-Finding 'Luki' 'Point and Print - instalacja bez ostrzezenia' 'CRIT' 'NoWarningNoElevationOnInstall=1 - sterowniki drukarek instaluja sie bez UAC (PrintNightmare).' 'Ustaw 0.' 'Set-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\PointAndPrint" NoWarningNoElevationOnInstall 0' 'T1068' }
        if ($restrict -eq 0) { Add-Finding 'Luki' 'Point and Print - instalacja sterownikow' 'WARN' 'RestrictDriverInstallationToAdministrators=0 - uzytkownik moze instalowac sterowniki drukarek.' 'Ustaw 1 (tylko admin).' 'Set-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\Printers\PointAndPrint" RestrictDriverInstallationToAdministrators 1' 'T1068' }
        elseif ($null -eq $restrict) { Add-Finding 'Luki' 'Point and Print' 'INFO' 'Brak jawnej polityki ograniczenia instalacji sterownikow do administratorow.' 'Rozwaz RestrictDriverInstallationToAdministrators=1.' }
    } else { Add-Finding 'Luki' 'Usluga Bufor wydruku (Spooler)' 'OK' "Nieuruchomiona (stan: $($spool.Status))." }
} catch {}

# =====================================================================
# 18. PRYWATNOSC (kamera/mikrofon, telemetria, Recall)
# =====================================================================
Write-Head 'Prywatnosc'
function Get-SensorUsers($sensor) {
    $result=@()
    foreach ($hive in 'HKCU:','HKLM:') {
        $base = "$hive\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\$sensor"
        try {
            Get-ChildItem $base -ErrorAction Stop | ForEach-Object {
                $app = Split-Path $_.PSChildName -Leaf
                $stop = (Get-ItemProperty $_.PSPath -Name LastUsedTimeStop -ErrorAction SilentlyContinue).LastUsedTimeStop
                $start = (Get-ItemProperty $_.PSPath -Name LastUsedTimeStart -ErrorAction SilentlyContinue).LastUsedTimeStart
                if ($start -and $stop -eq 0) { $result += "$app - UZYWA TERAZ (nie zwolniono)" }
                elseif ($stop) { try { $result += ("$app - ostatnio: " + ([DateTime]::FromFileTime($stop).ToString('yyyy-MM-dd HH:mm'))) } catch {} }
                Get-ChildItem $_.PSPath -ErrorAction SilentlyContinue | ForEach-Object {
                    $st2 = (Get-ItemProperty $_.PSPath -Name LastUsedTimeStop -ErrorAction SilentlyContinue).LastUsedTimeStop
                    if ($st2) { try { $result += ((Split-Path $_.PSChildName -Leaf) + ' - ' + ([DateTime]::FromFileTime($st2).ToString('yyyy-MM-dd HH:mm'))) } catch {} }
                }
            }
        } catch {}
    }
    $result | Select-Object -Unique
}
foreach ($sensor in @(@('webcam','Kamera'),@('microphone','Mikrofon'),@('location','Lokalizacja'))) {
    $u = Get-SensorUsers $sensor[0]
    if ($u) { Add-Finding 'Prywatnosc' "Dostep do: $($sensor[1])" 'INFO' (($u | Select-Object -First 20) -join "`n") 'Sprawdz, czy wszystkie aplikacje maja prawo uzywac tego czujnika. "UZYWA TERAZ" dla nieznanej aplikacji jest podejrzane.' }
}
# Telemetria
$tel = Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\DataCollection' 'AllowTelemetry'
if ($null -ne $tel) { $lbl = switch ($tel) {0{'Security (min)'}1{'Basic'}2{'Enhanced'}3{'Full'}default{$tel}}; Add-Finding 'Prywatnosc' 'Poziom telemetrii' 'INFO' "AllowTelemetry=$tel ($lbl)" $(if($tel -ge 2){'Rozwaz obnizenie do Basic/Security.'}else{''}) }
# Recall
$recall = Reg 'HKCU:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis'
$recallHKLM = Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' 'DisableAIDataAnalysis'
if ($recall -eq 1 -or $recallHKLM -eq 1) { Add-Finding 'Prywatnosc' 'Windows Recall' 'OK' 'Wylaczony przez polityke.' }
else { Add-Finding 'Prywatnosc' 'Windows Recall' 'INFO' 'Nie wylaczony jawnie (dotyczy tylko Copilot+ PC).' 'Jesli to Copilot+ PC, rozwaz wylaczenie Recall - zapisuje zrzuty ekranu.' }

# =====================================================================
# 19. CERTYFIKATY ROOT CA spoza Microsoftu
# =====================================================================
Write-Head 'Certyfikaty zaufania'
try {
    $knownIssuers = 'Microsoft','DigiCert','Sectigo','GlobalSign','Entrust','VeriSign','Thawte','GeoTrust','Comodo','Go Daddy','Baltimore','USERTrust','Certum','Amazon','Google Trust','ISRG','Starfield','AffirmTrust','QuoVadis','T-TeleSec','SwissSign','Actalis','Buypass','IdenTrust','Symantec','RSA Security','SSL.com','HARICA','Microsec'
    $pattern = ($knownIssuers | ForEach-Object { [regex]::Escape($_) }) -join '|'
    foreach ($store in 'Cert:\LocalMachine\Root','Cert:\CurrentUser\Root') {
        $foreign = Get-ChildItem $store -ErrorAction SilentlyContinue | Where-Object { $_.Issuer -notmatch $pattern }
        foreach ($c in ($foreign | Select-Object -First 30)) {
            $recent = $c.NotBefore -gt (Get-Date).AddDays(-90)
            $sev = if ($recent) {'WARN'} else {'INFO'}
            Add-Finding 'Certyfikaty' "Root CA spoza znanej listy ($(Split-Path $store -Leaf))" $sev "Podmiot: $($c.Subject)`nWystawca: $($c.Issuer)`nWazny od: $($c.NotBefore)`nOdcisk: $($c.Thumbprint)" 'Obcy root CA pozwala przechwytywac HTTPS (MitM). Jesli nie rozpoznajesz - usun z magazynu Zaufane glowne.' '' 'T1553.004'
        }
    }
} catch {}

# =====================================================================
# 20. NARZEDZIA ZDALNEGO DOSTEPU (RMM) + VPN/TAP
# =====================================================================
Write-Head 'Narzedzia zdalnego dostepu'
$rmmPatterns = 'anydesk','teamviewer','rustdesk','screenconnect','connectwise','atera','splashtop','ngrok','logmein','gotomypc','dwservice','remoteutilities','ultraviewer','aeroadmin','supremo','radmin','vnc','quickassist','dwagent'
try {
    $rmmFound=@()
    $procs = Get-Process -ErrorAction SilentlyContinue
    foreach ($pat in $rmmPatterns) {
        $m = $procs | Where-Object { $_.ProcessName -match $pat } | Select-Object -First 1
        if ($m) { $rmmFound += "proces: $($m.ProcessName)" }
    }
    $svcAll = Get-CimInstance Win32_Service -ErrorAction SilentlyContinue
    foreach ($pat in $rmmPatterns) {
        $m = $svcAll | Where-Object { $_.Name -match $pat -or $_.DisplayName -match $pat } | Select-Object -First 1
        if ($m) { $rmmFound += "usluga: $($m.DisplayName) [$($m.State)]" }
    }
    $rmmFound = $rmmFound | Select-Object -Unique
    if ($rmmFound) { Add-Finding 'Siec' 'Narzedzia zdalnego dostepu (RMM)' 'WARN' ($rmmFound -join "`n") 'Jesli NIE instalowales tego sam - to czesty element oszustw "na konsultanta" i atakow. Zweryfikuj i odinstaluj nieznane.' '' 'T1219' }
    else { Add-Finding 'Siec' 'Narzedzia zdalnego dostepu' 'OK' 'Nie wykryto popularnych narzedzi RMM.' }
} catch {}
# Adaptery VPN/TAP
try {
    $vpn = Get-NetAdapter -ErrorAction Stop | Where-Object { $_.InterfaceDescription -match 'TAP|TUN|VPN|WireGuard|OpenVPN|WAN Miniport.*(IKEv2|SSTP|L2TP)' -and $_.Status -ne 'Disabled' }
    if ($vpn) { Add-Finding 'Siec' 'Adaptery VPN/TAP' 'INFO' (($vpn | ForEach-Object { "$($_.Name) - $($_.InterfaceDescription) [$($_.Status)]" }) -join "`n") 'Sprawdz, czy kazdy adapter VPN/TAP pochodzi od znanego Ci oprogramowania.' }
} catch {}

# =====================================================================
# 21. SIEC LAN (hosts, DNS, proxy, ARP, routing, WSUS, NetBIOS)
# =====================================================================
Write-Head 'Siec LAN'
# Plik hosts
try {
    $hp = "$env:WINDIR\System32\drivers\etc\hosts"
    $hl = Get-Content -LiteralPath $hp -ErrorAction Stop | Where-Object { $_ -match '^\s*[^#\s]' -and $_ -notmatch '^\s*(127\.0\.0\.1|::1)\s+localhost' }
    if ($hl) {
        Add-Finding 'Siec' 'Niestandardowe wpisy w pliku hosts' 'WARN' (($hl | Select-Object -First 30) -join "`n") 'Zweryfikuj - malware przekierowuje tu strony bankow lub blokuje aktualizacje AV.' '' 'T1565.001'
        $blocked = $hl | Where-Object { $_ -match '(?i)(microsoft|windowsupdate|defender|sophos|mcafee|norton|kaspersky|avast|avg|bitdefender|eset|malwarebytes|virustotal)' }
        if ($blocked) { Add-Finding 'Siec' 'Hosts: blokada domen bezpieczenstwa' 'CRIT' (($blocked | Select-Object -First 15) -join "`n") 'Wpisy kieruja domeny AV/aktualizacji w pustke - typowe dla malware blokujacego ochrone.' '' 'T1562.006' }
    }
    else { Add-Finding 'Siec' 'Plik hosts' 'OK' 'Brak niestandardowych wpisow.' }
} catch {}
# DNS
try {
    $dns = Get-DnsClientServerAddress -AddressFamily IPv4 -ErrorAction Stop | Where-Object { $_.ServerAddresses } | Select-Object -ExpandProperty ServerAddresses -Unique
    if ($dns) {
        $trusted = '1.1.1.1','1.0.0.1','8.8.8.8','8.8.4.4','9.9.9.9','149.112.112.112','208.67.222.222','208.67.220.220'
        $public = $dns | Where-Object { -not (Test-PrivateIP $_) -and $_ -notin $trusted }
        Add-Finding 'Siec' 'Serwery DNS' 'INFO' ($dns -join ', ') $(if($public){'Nieznany publiczny DNS - podmiana DNS to typowy MitM. Zweryfikuj.'}else{''})
    }
} catch {}
# Proxy (WinHTTP + user)
$proxyUser = Reg 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Internet Settings' 'ProxyServer'
$proxyEn = Reg 'HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Internet Settings' 'ProxyEnable'
if ($proxyEn -eq 1 -and $proxyUser) { Add-Finding 'Siec' 'Proxy uzytkownika' 'WARN' "ProxyServer = $proxyUser" 'Nieoczekiwane proxy moze przechwytywac ruch. Zweryfikuj.' '' 'T1557' }
try { $wh = netsh winhttp show proxy 2>$null; if ($wh -match 'Proxy Server|Serwer proxy') { $l=($wh | Select-String 'Proxy Server|Serwer proxy').ToString().Trim(); if ($l -notmatch 'Direct|bezposredni|none') { Add-Finding 'Siec' 'Proxy WinHTTP (systemowe)' 'INFO' $l 'Zweryfikuj systemowe proxy.' } } } catch {}
# v3.0: WSUS
$wu='HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$wuServer = Reg $wu 'WUServer'
$useWU = Reg "$wu\AU" 'UseWUServer'
if ($wuServer) {
    $sev = if ($wuServer -match '^http://') {'WARN'} else {'INFO'}
    Add-Finding 'Aktualizacje' 'Wlasny serwer aktualizacji (WSUS)' $sev "WUServer = $wuServer`nUseWUServer = $useWU" $(if($wuServer -match '^http://'){'WSUS po HTTP jest podatny na podmiane aktualizacji (MitM). Uzywaj HTTPS lub usun, jesli nieoczekiwane.'}else{'Potwierdz, ze ten serwer WSUS nalezy do Twojej organizacji.'}) '' 'T1195'
} else { Add-Finding 'Aktualizacje' 'Zrodlo aktualizacji' 'OK' 'Brak wlasnego serwera WSUS (aktualizacje z Microsoft).' }
# ARP (potencjalny spoofing - ten sam MAC dla wielu IP)
if ($doStandard) {
    try {
        $arp = Get-NetNeighbor -AddressFamily IPv4 -ErrorAction Stop | Where-Object { $_.State -in 'Reachable','Stale','Permanent' -and $_.LinkLayerAddress -match '^[0-9A-Fa-f-]{17}$' }
        $dup = $arp | Group-Object LinkLayerAddress | Where-Object { $_.Count -gt 1 }
        if ($dup) {
            $dl = foreach ($g in $dup) { "MAC $($g.Name) -> " + (($g.Group.IPAddress) -join ', ') }
            Add-Finding 'Siec' 'Mozliwy ARP spoofing' 'WARN' ($dl -join "`n") 'Jeden MAC przypisany do wielu IP moze oznaczac atak ARP (MitM w LAN). Zweryfikuj zwlaszcza adres bramy.' '' 'T1557.002'
        } else { Add-Finding 'Siec' 'Tablica ARP' 'OK' 'Brak zduplikowanych MAC.' }
    } catch {}
}
# Routing - podwojne bramy
try {
    $gw = Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop | Select-Object -ExpandProperty NextHop -Unique | Where-Object { $_ -ne '0.0.0.0' }
    if ($gw.Count -gt 1) { Add-Finding 'Siec' 'Wiele bram domyslnych' 'WARN' ($gw -join ', ') 'Kilka bram domyslnych moze oznaczac nieoczekiwana trase (np. przez VPN atakujacego).' }
} catch {}
# v3.0: NetBIOS over TCP
try {
    $nb = Get-CimInstance Win32_NetworkAdapterConfiguration -ErrorAction Stop | Where-Object { $_.IPEnabled }
    $enabledOn=@()
    foreach ($a in $nb) { if ($a.TcpipNetbiosOptions -ne 2) { $enabledOn += ($a.Description) } }
    if ($enabledOn) { Add-Finding 'Luki' 'NetBIOS over TCP/IP wlaczony' 'WARN' (($enabledOn | Select-Object -First 10) -join "`n") 'NetBIOS umozliwia zatruwanie nazw (kradziez hashy). Wylacz na kartach, gdzie niepotrzebny.' '' 'T1557.001' }
    else { Add-Finding 'Luki' 'NetBIOS over TCP/IP' 'OK' 'Wylaczony na aktywnych kartach.' }
} catch {}

# =====================================================================
# 22. FORENSIC (BAM, Prefetch, USB, RDP history, PSReadLine, nowe .exe)
# =====================================================================
if ($doFull) {
Write-Head 'Artefakty forensic'
# BAM - ostatnio uruchamiane programy
try {
    $bamBase = 'HKLM:\SYSTEM\CurrentControlSet\Services\bam\State\UserSettings'
    if (-not (Test-Path $bamBase)) { $bamBase = 'HKLM:\SYSTEM\CurrentControlSet\Services\bam\UserSettings' }
    $bam=@()
    Get-ChildItem $bamBase -ErrorAction Stop | ForEach-Object {
        $k = $_
        (Get-Item $k.PSPath).Property | Where-Object { $_ -match '\.exe' } | ForEach-Object {
            if ($_ -match 'temp|appdata|public|programdata|downloads') { $bam += $_ }
        }
    }
    $bam = $bam | Select-Object -Unique -First 30
    if ($bam) { Add-Finding 'Forensic' 'BAM - programy z zapisywalnych lokalizacji' 'WARN' ($bam -join "`n") 'Programy uruchamiane z nietypowych folderow. Zweryfikuj.' '' 'T1204' }
    else { Add-Finding 'Forensic' 'BAM (ostatnio uruchamiane)' 'OK' 'Brak programow z podejrzanych lokalizacji.' }
} catch { Add-Finding 'Forensic' 'BAM' 'INFO' 'Nie odczytano (wymaga admina).' }
# Prefetch - liczba
try {
    $pf = Get-ChildItem "$env:WINDIR\Prefetch\*.pf" -ErrorAction Stop | Sort-Object LastWriteTime -Descending | Select-Object -First 15
    if ($pf) { Add-Finding 'Forensic' 'Prefetch (ostatnio uruchamiane .exe)' 'INFO' (($pf | ForEach-Object { "$($_.LastWriteTime.ToString('MM-dd HH:mm'))  $($_.BaseName -replace '-[A-F0-9]+$','')" }) -join "`n") 'Slad uruchomien programow.' }
} catch {}
# Historia USB
try {
    $usb = Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\USBSTOR' -ErrorAction Stop
    $usbNames = $usb | ForEach-Object { ($_.PSChildName -replace 'Disk&Ven_','' -replace '&Prod_',' ' -replace '&Rev.*','') }
    if ($usbNames) { Add-Finding 'Forensic' 'Historia urzadzen USB pamieci masowej' 'INFO' (($usbNames | Select-Object -Unique -First 20) -join "`n") 'Lista pendrivow/dyskow podlaczanych do komputera.' }
} catch {}
# Historia RDP (dokad laczono sie z tego komputera)
try {
    $rdpHist = Get-ChildItem 'HKCU:\SOFTWARE\Microsoft\Terminal Server Client\Servers' -ErrorAction Stop | ForEach-Object { $_.PSChildName }
    if ($rdpHist) { Add-Finding 'Forensic' 'Historia polaczen RDP (wychodzacych)' 'INFO' (($rdpHist | Select-Object -First 20) -join "`n") 'Serwery, do ktorych laczono sie przez RDP.' }
} catch {}
# PSReadLine history
try {
    $hist = (Get-PSReadLineOption -ErrorAction Stop).HistorySavePath
    if ($hist -and (Test-Path $hist)) {
        $sus = Get-Content $hist -ErrorAction Stop | Select-String -Pattern '-enc |iex |invoke-expression|downloadstring|frombase64|invoke-webrequest.*http|bitsadmin|certutil.*-urlcache' | Select-Object -First 15
        if ($sus) { Add-Finding 'Forensic' 'Podejrzane polecenia w historii PowerShell' 'WARN' (($sus | ForEach-Object { $_.ToString().Trim() }) -join "`n") 'Historia zawiera wzorce typowe dla malware. Sprawdz, kto je wpisal.' '' 'T1059.001' }
    }
} catch {}
# Nowe niepodpisane .exe w Downloads/Temp/AppData
try {
    $cut = (Get-Date).AddDays(-14)
    $dirs = @("$env:USERPROFILE\Downloads",$env:TEMP,"$env:APPDATA","$env:LOCALAPPDATA") | Where-Object { $_ -and (Test-Path $_) } | Select-Object -Unique
    $newExe=@()
    foreach ($d in $dirs) {
        Get-ChildItem -LiteralPath $d -Include *.exe,*.dll,*.scr,*.ps1 -Recurse -ErrorAction SilentlyContinue -Depth 2 |
            Where-Object { $_.LastWriteTime -gt $cut } | Select-Object -First 30 | ForEach-Object {
                $sig='?'; try { $sig=(Get-AuthenticodeSignature -LiteralPath $_.FullName -ErrorAction Stop).Status } catch {}
                if ($sig -ne 'Valid') { $newExe += "$($_.LastWriteTime.ToString('MM-dd')) [$sig] $($_.FullName)" }
            }
    }
    $newExe = $newExe | Select-Object -First 25
    if ($newExe) { Add-Finding 'Forensic' 'Nowe niepodpisane pliki wykonywalne (14 dni)' 'WARN' ($newExe -join "`n") 'Nowe, niepodpisane pliki w folderach uzytkownika - zweryfikuj (hash w VirusTotal).' }
    else { Add-Finding 'Forensic' 'Nowe pliki wykonywalne' 'OK' 'Brak nowych niepodpisanych plikow.' }
} catch {}
}

# =====================================================================
# 23. HARDENING (LLMNR, WDigest, LSA PPL, autorun, legacy TLS, RemoteRegistry)
# =====================================================================
Write-Head 'Hardening'
$llmnr = Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient' 'EnableMulticast'
if ($llmnr -eq 0) { Add-Finding 'Luki' 'LLMNR' 'OK' 'Wylaczony.' }
else { Add-Finding 'Luki' 'LLMNR wlaczony' 'WARN' 'LLMNR wlaczony (domyslnie) - podatnosc na zatruwanie nazw (przechwycenie hashy, Responder).' 'Wylacz LLMNR.' 'New-Item "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" -Force; Set-ItemProperty "HKLM:\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" EnableMulticast 0' 'T1557.001' }

$wd = Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest' 'UseLogonCredential'
if ($wd -eq 1) { Add-Finding 'Luki' 'WDigest - hasla jawnym tekstem' 'CRIT' 'UseLogonCredential=1 - hasla w pamieci jawnym tekstem (mimikatz).' 'Ustaw 0.' 'Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\WDigest" UseLogonCredential 0' 'T1003.001' }
else { Add-Finding 'Luki' 'WDigest' 'OK' 'Nie przechowuje hasel jawnym tekstem.' }

$ppl = Reg 'HKLM:\SYSTEM\CurrentControlSet\Control\Lsa' 'RunAsPPL'
if ($ppl -ge 1) { Add-Finding 'Luki' 'Ochrona LSASS (RunAsPPL)' 'OK' 'Wlaczona.' }
else { Add-Finding 'Luki' 'Ochrona LSASS wylaczona' 'WARN' 'LSASS nie dziala jako proces chroniony (PPL) - latwiejsze zrzucenie poswiadczen.' 'Ustaw RunAsPPL=1 (sprawdz zgodnosc sterownikow).' 'Set-ItemProperty "HKLM:\SYSTEM\CurrentControlSet\Control\Lsa" RunAsPPL 1' 'T1003.001' }

$arun = Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' 'NoDriveTypeAutoRun'
if ($arun -eq 255) { Add-Finding 'Luki' 'Autorun/Autoplay' 'OK' 'Wylaczony dla wszystkich napedow.' }
else { Add-Finding 'Luki' 'Autorun/Autoplay' 'WARN' 'Autorun aktywny - ryzyko automatycznego uruchomienia z USB.' 'Ustaw NoDriveTypeAutoRun=255.' 'Set-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" NoDriveTypeAutoRun 255' 'T1091' }

$legacy=@()
foreach ($proto in 'SSL 2.0','SSL 3.0','TLS 1.0','TLS 1.1') { foreach ($role in 'Client','Server') { $en = Reg "HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Protocols\$proto\$role" 'Enabled'; if ($null -ne $en -and $en -ne 0) { $legacy += "$proto/$role" } } }
if ($legacy.Count) { Add-Finding 'Luki' 'Przestarzale protokoly SSL/TLS' 'WARN' "Wlaczone: $($legacy -join ', ') - podatne (POODLE, BEAST)." 'Wylacz stare protokoly (Enabled=0, DisabledByDefault=1).' }
else { Add-Finding 'Luki' 'Protokoly SSL/TLS' 'OK' 'Brak jawnie wlaczonych przestarzalych protokolow.' }

try { $rr = Get-Service RemoteRegistry -ErrorAction Stop; if ($rr.Status -eq 'Running' -or $rr.StartType -ne 'Disabled') { Add-Finding 'Luki' 'Usluga Zdalny rejestr' 'WARN' "Stan: $($rr.Status), start: $($rr.StartType) - ryzyko zdalnego odczytu/modyfikacji rejestru." 'Wylacz usluge.' 'Set-Service RemoteRegistry -StartupType Disabled; Stop-Service RemoteRegistry -Force' } else { Add-Finding 'Luki' 'Usluga Zdalny rejestr' 'OK' 'Wylaczona.' } } catch {}

# v3.0: blokada ekranu / wygaszacz
Write-Head 'Blokada ekranu'
$ito = Reg 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' 'InactivityTimeoutSecs'
if ($null -ne $ito -and [int]$ito -gt 0 -and [int]$ito -le 900) { Add-Finding 'System' 'Automatyczna blokada (bezczynnosc)' 'OK' "Po $ito s." }
elseif ($null -eq $ito -or [int]$ito -eq 0) { Add-Finding 'System' 'Automatyczna blokada ekranu' 'WARN' 'Brak limitu bezczynnosci (ekran sie nie blokuje automatycznie).' 'Ustaw blokade po maks. 15 min.' 'Set-ItemProperty "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" InactivityTimeoutSecs 900' }
$scrSec = Reg 'HKCU:\Control Panel\Desktop' 'ScreenSaverIsSecure'
$scrTo = Reg 'HKCU:\Control Panel\Desktop' 'ScreenSaveTimeOut'
if ($scrSec -eq '1' -and $scrTo) { Add-Finding 'System' 'Wygaszacz z haslem' 'OK' "Wymaga logowania po $scrTo s." }

# =====================================================================
# 24. INTEGRALNOSC (VSS, przywracanie, NTP)
# =====================================================================
Write-Head 'Integralnosc i odpornosc'
try {
    $shadow = Get-CimInstance Win32_ShadowCopy -ErrorAction Stop
    if ($shadow) { Add-Finding 'Integralnosc' 'Kopie w tle (VSS)' 'OK' "Liczba kopii: $($shadow.Count). Najnowsza: $(($shadow | Sort-Object InstallDate -Descending | Select-Object -First 1).InstallDate)" 'Kopie VSS pomagaja po ataku ransomware.' }
    else { Add-Finding 'Integralnosc' 'Kopie w tle (VSS)' 'INFO' 'Brak kopii w tle.' 'Rozwaz wlaczenie ochrony systemu/punktow przywracania.' }
} catch {}
try {
    $w32 = Get-Service W32Time -ErrorAction Stop
    $src = (w32tm /query /source 2>$null)
    Add-Finding 'Integralnosc' 'Synchronizacja czasu (NTP)' 'INFO' "Usluga: $($w32.Status), zrodlo: $src" 'Zly czas psuje walidacje certyfikatow i korelacje logow.'
} catch {}

# =====================================================================
# 25. LOGOWANIE / AUDYT
# =====================================================================
Write-Head 'Logowanie i audyt'
$sbl = Reg 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging' 'EnableScriptBlockLogging'
if ($sbl -eq 1) { Add-Finding 'Logowanie' 'PowerShell Script Block Logging' 'OK' 'Wlaczone.' }
else { Add-Finding 'Logowanie' 'PowerShell Script Block Logging' 'WARN' 'Wylaczone - brak rejestracji wykonywanych skryptow.' 'Wlacz Script Block Logging (wykrywanie zlosliwych skryptow).' "New-Item 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging' -Force; Set-ItemProperty 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging' EnableScriptBlockLogging 1" 'T1562.002' }
# Rozmiar dziennika Security
try {
    $secLog = Get-WinEvent -ListLog Security -ErrorAction Stop
    $mb = [math]::Round($secLog.MaximumSizeInBytes/1MB)
    if ($mb -lt 128) { Add-Finding 'Logowanie' 'Rozmiar dziennika Security' 'WARN' "$mb MB - zbyt maly, logi szybko sie nadpisuja." 'Zwieksz do min. 128-256 MB.' "wevtutil sl Security /ms:268435456" }
    else { Add-Finding 'Logowanie' 'Rozmiar dziennika Security' 'OK' "$mb MB." }
} catch {}
# Audyt tworzenia procesow
if ($doFull -and $isAdmin) {
    try {
        $ap = auditpol /get /subcategory:"Process Creation" 2>$null
        if ($ap -match 'Success|Sukces') { Add-Finding 'Logowanie' 'Audyt tworzenia procesow' 'OK' 'Wlaczony.' }
        else { Add-Finding 'Logowanie' 'Audyt tworzenia procesow' 'WARN' 'Wylaczony.' 'Wlacz audyt (lepsza wykrywalnosc).' 'auditpol /set /subcategory:"Process Creation" /success:enable' }
    } catch {}
}

# =====================================================================
# 26. DZIENNIKI ZDARZEN (ostatnie 7 dni)
# =====================================================================
if ($doFull) {
Write-Head 'Analiza dziennikow zdarzen'
$since = (Get-Date).AddDays(-7)
# 4625 - nieudane logowania
try {
    $fails = Get-WinEvent -FilterHashtable @{LogName='Security';Id=4625;StartTime=$since} -ErrorAction Stop
    if ($fails.Count -ge 20) { Add-Finding 'Dzienniki' 'Nieudane logowania (7 dni)' 'WARN' "Liczba: $($fails.Count) - mozliwy brute force." 'Sprawdz zrodlo (Event Viewer > Security > 4625).' '' 'T1110' }
    elseif ($fails.Count -gt 0) { Add-Finding 'Dzienniki' 'Nieudane logowania (7 dni)' 'INFO' "Liczba: $($fails.Count)." }
    else { Add-Finding 'Dzienniki' 'Nieudane logowania (7 dni)' 'OK' 'Brak.' }
} catch { Add-Finding 'Dzienniki' 'Nieudane logowania' 'INFO' 'Nie odczytano (wymaga admina).' }
# 1102 - wyczyszczenie dziennika
try {
    $cleared = Get-WinEvent -FilterHashtable @{LogName='Security';Id=1102;StartTime=$since} -ErrorAction Stop
    if ($cleared) { Add-Finding 'Dzienniki' 'Wyczyszczenie dziennika Security' 'CRIT' "Zdarzen 1102: $($cleared.Count). Ostatnie: $($cleared[0].TimeCreated)" 'Czyszczenie logow to silny sygnal wlamania. Zbadaj.' '' 'T1070.001' }
} catch {}
# 7045 - nowa usluga
try {
    $newSvc = Get-WinEvent -FilterHashtable @{LogName='System';Id=7045;StartTime=$since} -ErrorAction Stop | Select-Object -First 15
    if ($newSvc) { Add-Finding 'Dzienniki' 'Nowo zainstalowane uslugi (7 dni)' 'INFO' (($newSvc | ForEach-Object { "$($_.TimeCreated.ToString('MM-dd HH:mm')): " + ($_.Message -split "`n")[0] }) -join "`n") 'Nowe uslugi - zweryfikuj, czy znane (czesta persystencja).' '' 'T1543.003' }
} catch {}
# 4720 - nowe konto
try {
    $newUser = Get-WinEvent -FilterHashtable @{LogName='Security';Id=4720;StartTime=$since} -ErrorAction Stop
    if ($newUser) { Add-Finding 'Dzienniki' 'Utworzone konta uzytkownikow (7 dni)' 'WARN' "Liczba: $($newUser.Count)." 'Zweryfikuj, czy kazde nowe konto jest zamierzone.' '' 'T1136.001' }
} catch {}
}

# =====================================================================
# 27. AKTUALIZACJE / AUTOSTART / UDZIALY / PRZEGLADARKI
# =====================================================================
Write-Head 'Aktualizacje i pozostale'
try {
    $last = Get-HotFix -ErrorAction Stop | Where-Object InstalledOn | Sort-Object InstalledOn -Descending | Select-Object -First 1
    if ($last) { $days=[int]((Get-Date)-$last.InstalledOn).TotalDays; $st=if($days -le 40){'OK'}elseif($days -le 90){'WARN'}else{'CRIT'}; Add-Finding 'Aktualizacje' 'Ostatnia poprawka' $st "$($last.HotFixID) z $($last.InstalledOn.ToShortDateString()) ($days dni temu)." $(if($st -ne 'OK'){'Uruchom Windows Update.'}else{''}) }
} catch {}
try {
    $wusvc = Get-Service wuauserv -ErrorAction Stop
    if ($wusvc.StartType -eq 'Disabled') { Add-Finding 'Aktualizacje' 'Usluga Windows Update' 'CRIT' 'Wylaczona - brak aktualizacji.' 'Wlacz usluge wuauserv.' 'Set-Service wuauserv -StartupType Manual' }
} catch {}
try {
    $su = Get-CimInstance Win32_StartupCommand -ErrorAction Stop
    if ($su) { Add-Finding 'System' 'Programy w autostarcie' 'INFO' (($su | ForEach-Object { "$($_.Name) [$($_.Location)] -> $($_.Command)" }) -join "`n") 'Sprawdz, czy nie ma nieznanych pozycji.' }
} catch {}
try {
    $custom = Get-SmbShare -ErrorAction Stop | Where-Object { $_.Name -notlike '*$' }
    if ($custom) { Add-Finding 'Siec' 'Wlasne udzialy sieciowe' 'WARN' (($custom | ForEach-Object { "$($_.Name) -> $($_.Path)" }) -join "`n") 'Sprawdz uprawnienia; usun niepotrzebne.' }
    else { Add-Finding 'Siec' 'Wlasne udzialy sieciowe' 'OK' 'Tylko udzialy administracyjne.' }
} catch {}
# Rozszerzenia przegladarek (Pelny)
if ($doFull) {
    try {
        $extRoots = @(
            @("$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Extensions",'Chrome'),
            @("$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Extensions",'Edge')
        )
        foreach ($er in $extRoots) {
            if (Test-Path $er[0]) {
                $cnt = (Get-ChildItem $er[0] -Directory -ErrorAction SilentlyContinue).Count
                if ($cnt -gt 0) { Add-Finding 'Aplikacje' "Rozszerzenia przegladarki $($er[1])" 'INFO' "Zainstalowanych: $cnt (folder: $($er[0]))" 'Przejrzyj rozszerzenia - usun nieznane, zwlaszcza z szerokimi uprawnieniami.' }
            }
        }
    } catch {}
}

# =====================================================================
# INWENTARYZACJA (migawka do porownania w czasie) - NOWE w v3.1
# =====================================================================
$inv = [ordered]@{}
try { $inv.ports = @(Get-NetTCPConnection -State Listen -ErrorAction Stop | ForEach-Object { "$($_.LocalAddress):$($_.LocalPort)" } | Sort-Object -Unique) } catch { $inv.ports=@() }
try { $inv.users = @(Get-LocalUser -ErrorAction Stop | Where-Object Enabled | ForEach-Object { $_.Name } | Sort-Object) } catch { $inv.users=@() }
try { $inv.tasks = @(Get-ScheduledTask -ErrorAction Stop | Where-Object { $_.State -ne 'Disabled' } | ForEach-Object { "$($_.TaskPath)$($_.TaskName)" } | Sort-Object -Unique) } catch { $inv.tasks=@() }
try { $inv.services = @(Get-CimInstance Win32_Service -ErrorAction Stop | ForEach-Object { $_.Name } | Sort-Object -Unique) } catch { $inv.services=@() }
try { $inv.admins = @(Get-LocalGroupMember -SID 'S-1-5-32-544' -ErrorAction Stop | ForEach-Object { $_.Name } | Sort-Object -Unique) } catch { $inv.admins=@() }
$inv.run = @()
foreach ($rk in $runKeys) { try { $it=Get-ItemProperty -Path $rk -ErrorAction Stop; $it.PSObject.Properties | Where-Object { $_.Name -notmatch '^PS' } | ForEach-Object { $inv.run += "$($_.Name)=$($_.Value)" } } catch {} }
$inv.run = @($inv.run | Sort-Object -Unique)
try { $inv.rootca = @(Get-ChildItem Cert:\LocalMachine\Root -ErrorAction Stop | ForEach-Object { $_.Thumbprint } | Sort-Object -Unique) } catch { $inv.rootca=@() }
$script:inventory = $inv

# Auto-wykrycie poprzedniego raportu JSON (jesli -Porownaj nie podano)
if (-not $Porownaj) {
    try {
        $prevFile = Get-ChildItem -LiteralPath $reportDir -Filter 'Raport_Bezpieczenstwa_*.json' -ErrorAction Stop |
                    Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($prevFile) { $Porownaj = $prevFile.FullName; Write-Host "  Auto-porownanie z: $($prevFile.Name)" -ForegroundColor DarkGray }
    } catch {}
}

# =====================================================================
# POROWNANIE Z POPRZEDNIM RAPORTEM (JSON)  -- liczone PRZED punktacja (v3.2)
# =====================================================================
$diffLines = @()
if ($Porownaj -and (Test-Path -LiteralPath $Porownaj)) {
    Write-Head 'Porownanie z poprzednim raportem'
    try {
        $prev = Get-Content -LiteralPath $Porownaj -Raw | ConvertFrom-Json
        # v3.2: alerty o nowych elementach licza sie do wyniku i poziomu zagrozenia
        if ($prev.inventory -and $script:inventory) {
            $pi = $prev.inventory
            function Diff-Inv($cur,$old,$label,$sev,$tech){
                $newItems = @($cur | Where-Object { $_ -and (@($old) -notcontains $_) })
                if ($newItems) { Add-Finding 'Porownanie' "ALERT: nowe od ostatniego audytu - $label" $sev (($newItems | Select-Object -First 25) -join "`n") 'Pojawilo sie po poprzednim audycie. Zweryfikuj, czy to Twoja swiadoma zmiana.' '' $tech }
            }
            # porty: NAJSUROWIEJ dla portow czesto uzywanych do wlaman przez internet (v3.3)
            $newPorts = @($script:inventory.ports | Where-Object { $_ -and (@($pi.ports) -notcontains $_) })
            if ($newPorts) {
                $critP=@(); $warnP=@()
                foreach ($np in $newPorts) {
                    $pnum = [int]($np -replace '.*:','')
                    $addr = $np -replace ':\d+$',''
                    $loop = $addr -in '127.0.0.1','::1'
                    $anyA = $addr -in '0.0.0.0','::'
                    if (-not $loop -and ($highRiskPorts -contains $pnum)) { if ($anyA) { $critP += $np } else { $warnP += $np } }
                    else { $warnP += $np }
                }
                if ($critP) { Add-Finding 'Porownanie' 'ALERT KRYTYCZNY: nowy port wysokiego ryzyka (czesty wektor wlaman)' 'CRIT' (($critP | Select-Object -First 25) -join "`n") 'Nowy port czesto wykorzystywany do wlaman jest wystawiony na wszystkie interfejsy. Natychmiast zweryfikuj i ogranicz zapora/VPN.' '' 'T1190' }
                if ($warnP) { Add-Finding 'Porownanie' 'ALERT: nowy port nasluchujacy' 'WARN' (($warnP | Select-Object -First 25) -join "`n") 'Pojawil sie po poprzednim audycie. Zweryfikuj, czy to Twoja swiadoma zmiana.' '' 'T1571' }
            }
            Diff-Inv $script:inventory.users    $pi.users    'konta lokalne'                    'CRIT' 'T1136.001'
            Diff-Inv $script:inventory.tasks    $pi.tasks    'zaplanowane zadania'              'WARN' 'T1053.005'
            Diff-Inv $script:inventory.services $pi.services 'uslugi'                           'WARN' 'T1543.003'
            Diff-Inv $script:inventory.admins   $pi.admins   'czlonkowie grupy Administratorzy' 'CRIT' 'T1078'
            Diff-Inv $script:inventory.run      $pi.run      'wpisy autostartu (Run)'           'WARN' 'T1547.001'
            Diff-Inv $script:inventory.rootca   $pi.rootca   'certyfikaty Root CA'              'CRIT' 'T1553.004'
        }
        $prevKeys = @{}; foreach ($p in $prev.findings) { $prevKeys["$($p.Category)|$($p.Check)"] = $p.Status }
        $curKeys  = @{}; foreach ($c in $script:findings) { $curKeys["$($c.Category)|$($c.Check)"] = $c.Status }
        foreach ($k in $curKeys.Keys) {
            if (-not $prevKeys.ContainsKey($k)) { $diffLines += "[NOWE] $k = $($curKeys[$k])" }
            elseif ($prevKeys[$k] -ne $curKeys[$k]) { $diffLines += "[ZMIANA] $k : $($prevKeys[$k]) -> $($curKeys[$k])" }
        }
        foreach ($k in $prevKeys.Keys) { if (-not $curKeys.ContainsKey($k)) { $diffLines += "[ZNIKNELO] $k (bylo: $($prevKeys[$k]))" } }
        if ($diffLines) {
            $diffLines | ForEach-Object { Write-Host "  $_" -ForegroundColor Cyan }
            Add-Finding 'Porownanie' 'Zmiany od poprzedniego audytu' 'INFO' ($diffLines -join "`n") 'Nowe porty/konta/zadania/procesy warto zbadac - moga wskazywac na zmiane lub infekcje.'
        } else { Write-Host '  Brak zmian w statusach.' -ForegroundColor Green }
    } catch { Write-Host "  Blad odczytu pliku porownania: $_" -ForegroundColor Red }
}

# =====================================================================
# PODSUMOWANIE + WSKAZNIK ZAGROZENIA (punktacja z limitem per kategoria)
#   UWAGA: liczone PO porownaniu, wiec ALERTY o zmianach wplywaja na wynik.
# =====================================================================
$colors = @{ OK='Green'; WARN='Yellow'; CRIT='Red'; INFO='Gray' }
Write-Head 'PODSUMOWANIE'
foreach ($f in $script:findings) {
    $mark = if ($f.Status -eq 'CRIT') { '>>' } else { '  ' }
    Write-Host ("  {0} [{1,-4}] {2} / {3}" -f $mark,$f.Status,$f.Category,$f.Check) -ForegroundColor $colors[$f.Status]
}

$crit = @($script:findings | Where-Object Status -eq 'CRIT').Count
$warn = @($script:findings | Where-Object Status -eq 'WARN').Count
$ok   = @($script:findings | Where-Object Status -eq 'OK').Count

# Punktacja: CRIT -15, WARN -5, ale wplyw WARN ograniczony do max 6 na kategorie.
$penalty = 0
foreach ($grp in ($script:findings | Group-Object Category)) {
    $c = @($grp.Group | Where-Object Status -eq 'CRIT').Count
    $w = @($grp.Group | Where-Object Status -eq 'WARN').Count
    $penalty += ($c * 15) + ([math]::Min($w,6) * 5)
}
$score = [math]::Max(0, 100 - $penalty)

# Alert krytyczny (nowe konto/admin/Root CA od ostatniego audytu) wymusza min. poziom WYSOKI
$alertCrit = @($script:findings | Where-Object { $_.Category -eq 'Porownanie' -and $_.Status -eq 'CRIT' }).Count

if     ($crit -ge 3) { $lvl='KRYTYCZNE'; $gcol='Red' }
elseif ($crit -ge 1) { $lvl='WYSOKIE';   $gcol='Red' }
elseif ($warn -ge 4) { $lvl='SREDNIE';   $gcol='Yellow' }
elseif ($warn -ge 1) { $lvl='NISKIE';    $gcol='DarkYellow' }
else                 { $lvl='MINIMALNE'; $gcol='Green' }
$pct = [math]::Min(100, $crit*22 + [math]::Min($warn,12)*4)
$filled = [int][math]::Round($pct/5)
$bar = ('#'*$filled) + ('-'*(20-$filled))

Write-Host ''
Write-Host ("  Krytyczne: {0}   Ostrzezenia: {1}   OK: {2}   Wynik: {3}/100" -f $crit,$warn,$ok,$score) -ForegroundColor White
if ($alertCrit -ge 1) { Write-Host ("  (w tym {0} krytycznych ALERTOW o zmianach od ostatniego audytu)" -f $alertCrit) -ForegroundColor Red }
Write-Host ''
Write-Host '  WSKAZNIK ZAGROZENIA' -ForegroundColor White
Write-Host ("  [{0}] {1}%  ->  POZIOM: {2}" -f $bar,$pct,$lvl) -ForegroundColor $gcol
if ($crit -ge 1) {
    $line = (' !! WYKRYTO KRYTYCZNE ZAGROZENIE - WYMAGANE DZIALANIE !! '.PadRight(56)).Substring(0,56)
    Write-Host ''
    Write-Host ('  +' + ('=' * 56) + '+') -ForegroundColor Red
    Write-Host ('  |' + $line + '|') -ForegroundColor Red
    Write-Host ('  +' + ('=' * 56) + '+') -ForegroundColor Red
}

# =====================================================================
# EKSPORT JSON
# =====================================================================
try {
    $meta = [PSCustomObject]@{
        generated = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
        computer  = $env:COMPUTERNAME
        admin     = $isAdmin
        mode      = $Tryb
        version   = '3.3'
        score     = $score
        level     = $lvl
        crit      = $crit; warn = $warn; ok = $ok
        inventory = $script:inventory
        findings  = $script:findings
    }
    $meta | ConvertTo-Json -Depth 5 | Out-File -FilePath $jsonPath -Encoding UTF8
    Write-Host ''
    Write-Host "  Raport JSON: $jsonPath" -ForegroundColor Cyan
} catch { Write-Host "  Blad zapisu JSON: $_" -ForegroundColor Red }

# =====================================================================
# EKSPORT CSV (v3.0)
# =====================================================================
if (-not $NoCsv) {
    try {
        $script:findings | Select-Object Category,Check,Status,Detail,Recommendation,Ref |
            Export-Csv -Path $csvPath -NoTypeInformation -Encoding UTF8
        Write-Host "  Raport CSV:  $csvPath" -ForegroundColor Cyan
    } catch { Write-Host "  Blad zapisu CSV: $_" -ForegroundColor Red }
}

# =====================================================================
# PLIK NAPRAWCZY (do recznego przejrzenia - NIE uruchamia sie sam)
# =====================================================================
if ($script:fixes.Count) {
    try {
        $fixHeader = @"
# ============================================================
#  Naprawa_$stamp.ps1  -  WYGENEROWANO AUTOMATYCZNIE (v3.0)
#  Komputer: $env:COMPUTERNAME    Data: $(Get-Date -Format 'yyyy-MM-dd HH:mm')
# ------------------------------------------------------------
#  UWAGA: to NIE jest skrypt do bezmyslnego uruchomienia.
#  Audytor tylko CZYTA. Ponizsze polecenia ZMIENIAJA system.
#  1. Przeczytaj kazda linie i zrozum, co robi.
#  2. Zrob punkt przywracania i kopie kluczy rejestru (ponizej).
#  3. Uruchom jako Administrator wybrane polecenia pojedynczo.
#  Liczba proponowanych napraw: $($script:fixes.Count)
# ============================================================

Write-Host 'Przejrzyj ten plik PRZED uruchomieniem. Uruchamiasz na wlasna odpowiedzialnosc.' -ForegroundColor Yellow
break  # <- USUN te linie dopiero, gdy swiadomie chcesz uruchamiac polecenia

# --- KROK 0: kopia bezpieczenstwa (odkomentuj i uruchom RECZNIE przed zmianami) ---
# Enable-ComputerRestore -Drive 'C:\'
# Checkpoint-Computer -Description 'Przed Naprawa Audytora' -RestorePointType MODIFY_SETTINGS
# `$kopia = "`$env:USERPROFILE\Desktop\Kopia_Rejestru_$stamp"
# New-Item -ItemType Directory -Path `$kopia -Force | Out-Null
# reg export HKLM\SYSTEM\CurrentControlSet\Control\Lsa "`$kopia\Lsa.reg" /y
# reg export "HKLM\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon" "`$kopia\Winlogon.reg" /y
# Write-Host "Kopie zapisane w: `$kopia"

"@
        ($fixHeader + ($script:fixes -join "`n")) | Out-File -FilePath $fixPath -Encoding UTF8
        Write-Host "  Plik napraw:  $fixPath  ($($script:fixes.Count) propozycji)" -ForegroundColor Cyan
    } catch { Write-Host "  Blad zapisu pliku napraw: $_" -ForegroundColor Red }
}

# =====================================================================
# RAPORT HTML (z filtrowaniem i zwijaniem)
# =====================================================================
if (-not $NoHtml) {
function Enc($s) {
    if ($null -eq $s) { return '' }
    $t=[string]$s
    $t=$t -replace '&','&amp;' -replace '<','&lt;' -replace '>','&gt;'
    $t=$t -replace "`r`n","<br>" -replace "`n","<br>" -replace "`r","<br>"
    return $t
}
$rows = foreach ($f in $script:findings) {
    $cls = switch ($f.Status) { 'OK'{'ok'} 'WARN'{'warn'} 'CRIT'{'crit'} default{'info'} }
    $refCell = if ($f.Ref) { "<span class='ref'>$(Enc $f.Ref)</span>" } else { '' }
    "<tr class='row $cls' data-status='$($f.Status)'><td>$(Enc $f.Category)</td><td>$(Enc $f.Check) $refCell</td><td class='st'>$($f.Status)</td><td>$(Enc $f.Detail)</td><td>$(Enc $f.Recommendation)</td></tr>"
}
$scoreClass = if($score -ge 80){'ok'}elseif($score -ge 60){'warn'}else{'crit'}
$gaugeColor = switch ($gcol) { 'Red'{'#f85149'} 'Yellow'{'#d29922'} 'DarkYellow'{'#d29922'} default{'#3fb950'} }
$diffHtml = if ($diffLines) { "<div class='gauge'><b>Zmiany od poprzedniego audytu</b><div style='margin-top:8px;font-size:13px;white-space:pre-wrap'>$(Enc ($diffLines -join "`n"))</div></div>" } else { '' }

$html = @"
<!DOCTYPE html><html lang='pl'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'>
<title>Raport bezpieczenstwa Windows 11 v3.3</title>
<style>
 body{font-family:Segoe UI,Arial,sans-serif;background:#0f1720;color:#e6edf3;margin:0;padding:24px}
 h1{font-size:20px;margin:0 0 4px}.sub{color:#8b98a5;font-size:13px;margin-bottom:16px}
 .cards{display:flex;gap:12px;flex-wrap:wrap;margin-bottom:14px}
 .card{background:#161f2b;border:1px solid #263140;border-radius:10px;padding:14px 18px;min-width:110px;cursor:pointer;user-select:none}
 .card:hover{border-color:#3a4a5c}.card.active{outline:2px solid #4a90d9}
 .card .n{font-size:26px;font-weight:700}.card .l{font-size:12px;color:#8b98a5}
 .score.ok{color:#3fb950}.score.warn{color:#d29922}.score.crit{color:#f85149}
 .gauge{background:#161f2b;border:1px solid #263140;border-radius:10px;padding:14px 18px;margin-bottom:20px}
 .gwrap{background:#0f1720;border-radius:6px;height:22px;overflow:hidden;margin-top:8px}
 .gbar{height:100%;width:$pct%;background:$gaugeColor}
 .filters{margin-bottom:10px;font-size:13px}.filters button{background:#1c2733;color:#adbac7;border:1px solid #263140;border-radius:6px;padding:6px 12px;margin-right:6px;cursor:pointer}
 .filters button.on{background:#2d3f52;color:#fff}
 table{width:100%;border-collapse:collapse;background:#161f2b;border-radius:10px;overflow:hidden}
 th,td{padding:9px 12px;text-align:left;font-size:13px;border-bottom:1px solid #263140;vertical-align:top}
 th{background:#1c2733;color:#adbac7}td.st{font-weight:700;white-space:nowrap}
 tr.ok td.st{color:#3fb950}tr.warn td.st{color:#d29922}tr.crit td.st{color:#f85149}tr.info td.st{color:#8b98a5}
 tr.crit{background:rgba(248,81,73,.06)}tr.warn{background:rgba(210,153,34,.05)}
 .ref{display:inline-block;font-size:10px;color:#8b98a5;border:1px solid #333e4d;border-radius:4px;padding:0 4px;margin-left:4px}
 .hidden{display:none}
</style></head><body>
<h1>Raport bezpieczenstwa Windows 11 (v3.3)</h1>
<div class='sub' style='color:#4a90d9;font-weight:600'>Amator Code &copy; 2026</div>
<div class='sub'>Wygenerowano: $(Get-Date -Format 'yyyy-MM-dd HH:mm') &middot; Komputer: $env:COMPUTERNAME &middot; Tryb: $Tryb &middot; Admin: $isAdmin &middot; Testow: $($script:findings.Count)</div>
<div class='cards'>
 <div class='card' data-filter='all'><div class='n score $scoreClass'>$score/100</div><div class='l'>Wynik (klik = wszystko)</div></div>
 <div class='card' data-filter='CRIT'><div class='n' style='color:#f85149'>$crit</div><div class='l'>Krytyczne</div></div>
 <div class='card' data-filter='WARN'><div class='n' style='color:#d29922'>$warn</div><div class='l'>Ostrzezenia</div></div>
 <div class='card' data-filter='OK'><div class='n' style='color:#3fb950'>$ok</div><div class='l'>OK</div></div>
</div>
<div class='gauge'><b>Wskaznik zagrozenia: $lvl ($pct%)</b><div class='gwrap'><div class='gbar'></div></div></div>
$diffHtml
<div class='filters'>Filtr:
 <button data-f='all' class='on'>Wszystko</button>
 <button data-f='CRIT'>Krytyczne</button>
 <button data-f='WARN'>Ostrzezenia</button>
 <button data-f='INFO'>Info</button>
 <button data-f='OK'>OK</button>
</div>
<table><thead><tr><th>Kategoria</th><th>Test</th><th>Status</th><th>Szczegoly</th><th>Zalecenie / jak naprawic</th></tr></thead>
<tbody>
$($rows -join "`n")
</tbody></table>
<p class='sub' style='margin-top:16px'>Narzedzie tylko do odczytu. Wykrywanie procesow i luk to heurystyka - zweryfikuj przed zmiana ustawien. Odwolania w nawiasach to CIS / MITRE ATT&amp;CK.</p>
<script>
 function applyFilter(f){
   document.querySelectorAll('tr.row').forEach(function(r){
     r.classList.toggle('hidden', !(f==='all' || r.dataset.status===f));
   });
   document.querySelectorAll('.filters button').forEach(function(b){ b.classList.toggle('on', b.dataset.f===f); });
 }
 document.querySelectorAll('.filters button').forEach(function(b){ b.onclick=function(){ applyFilter(b.dataset.f); }; });
 document.querySelectorAll('.card').forEach(function(c){ c.onclick=function(){ applyFilter(c.dataset.filter); }; });
</script>
</body></html>
"@
try { $html | Out-File -FilePath $htmlPath -Encoding UTF8; Write-Host "  Raport HTML:  $htmlPath" -ForegroundColor Cyan; try { Start-Process $htmlPath } catch {} }
catch { Write-Host "  Blad zapisu HTML: $_" -ForegroundColor Red }
}

Write-Host ''
Write-Host "  Gotowe. Liczba testow: $($script:findings.Count)  (Audytor v3.3)" -ForegroundColor Green
