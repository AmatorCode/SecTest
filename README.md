# Audytor Bezpieczeństwa Windows 11

Skrypt **PowerShell** do audytu bezpieczeństwa systemu **Windows 11** — działa **tylko do odczytu** (nie zmienia ustawień systemu), a wszystkie proponowane naprawy zapisuje do osobnego pliku, który uruchamiasz ręcznie po przejrzeniu.

Autor: **Amator Code** · © 2026

> ⚠️ Narzędzie diagnostyczne do audytu **własnego** komputera. Wykrywanie zagrożeń opiera się na heurystyce — te same ustawienia i programy bywają używane legalnie. **Zweryfikuj każde zgłoszenie przed zmianą czegokolwiek.**

---

## Co robi

Wykonuje ponad **210 testów** konfiguracji bezpieczeństwa i wypisuje wynik w czytelnym raporcie **HTML** (plus **JSON** i **CSV**). Każde zgłoszenie ma status **OK / OSTRZEŻENIE / KRYTYCZNE / INFO**, opis i zalecenie, a raport kończy się oceną punktową i wskaźnikiem zagrożenia.

Zakres m.in.:

- **Microsoft Defender** – ochrona w czasie rzeczywistym, Tamper Protection, reguły ASR, Controlled Folder Access, ochrona sieci, poziom chmury, wiek definicji, czas skanu
- **Ochrona sprzętowa** – Secure Boot, TPM, VBS / HVCI / Credential Guard
- **Sterowniki** – blokada podatnych sterowników (MS blocklist), znane nadużywane sterowniki (BYOVD), podpisy sterowników jądra
- **Zapora, BitLocker, UAC, SMB** (serwer i klient), **RDP**, **WinRM**
- **Konta i hasła** – konta bez hasła, wbudowany administrator, polityka haseł, NTLM/LM, dostęp anonimowy, buforowane poświadczenia, autologowanie
- **Otwarte porty** (TCP/UDP) z oceną ryzyka — porty najczęściej wykorzystywane do włamań przez internet (RDP, SMB, Telnet, FTP, SSH, VNC, WinRM, RPC, bazy danych) traktowane są najsurowiej
- **Procesy, zadania i usługi** – heurystyka LOLBin, podejrzane procesy i zadania
- **Persystencja** – klucze Run, WMI, Winlogon, IFEO, AppInit, COM hijacking, BITS, foldery autostartu, ukryte zadania
- **Eskalacja uprawnień** – AlwaysInstallElevated, zapisywalne binaria/katalogi usług, PATH, backdoory narzędzi dostępu
- **Kontrola aplikacji** – SmartScreen, AppLocker/WDAC, Smart App Control, Exploit Protection, makra Office
- **Drukarki** – Print Spooler / PrintNightmare (Point and Print)
- **Prywatność** – użycie kamery/mikrofonu, telemetria, Windows Recall
- **Certyfikaty Root CA** spoza znanych wystawców, **narzędzia zdalnego dostępu (RMM)**
- **Sieć LAN** – plik hosts, DNS, proxy, ARP, routing, podrobiony serwer aktualizacji (WSUS), NetBIOS
- **Forensic** – BAM, Prefetch, historia USB/RDP, historia PowerShell, nowe niepodpisane pliki
- **Hardening** – LLMNR, WDigest, LSA PPL, autorun, przestarzałe TLS/SSL, blokada ekranu
- **Aktualność systemu** – wersja/build, status wsparcia (EOL), porównanie UBR
- **Porównanie w czasie** – przy kolejnym audycie automatyczne porównanie z poprzednim raportem; nowe konto, administrator, port wysokiego ryzyka czy certyfikat Root CA podnoszą poziom zagrożenia

---

## Wymagania

- Windows 11 (częściowo działa też na Windows 10)
- Windows PowerShell 5.1+ (wbudowany w system)
- Zalecane: uruchomienie **jako administrator** (bez tego część testów zostaje pominięta)

## Jak uruchomić

### Sposób najprostszy (bez PowerShell i terminala)

1. Pobierz **`Audytor-Bezpieczenstwa-Win11.bat`** (wersja „wszystko w jednym pliku" — zawiera w środku cały skrypt).
2. Kliknij go **dwukrotnie**.
3. Potwierdź okno **UAC** (uprawnienia administratora).
4. Wybierz tryb klawiszem **1 / 2 / 3** (albo Enter = standardowy).

Raport HTML otworzy się automatycznie, a pliki **HTML / JSON / CSV** zapiszą się w tym samym folderze.

> Przy pierwszym uruchomieniu Windows SmartScreen może ostrzec („Windows chronił Twój komputer") — to normalne dla pobranego pliku `.bat`. Wybierz *Więcej informacji → Uruchom mimo to*.

### Sposób klasyczny (z pliku .ps1)

```powershell
powershell -ExecutionPolicy Bypass -File .\Audytor-Bezpieczenstwa-Win11-v3.3.ps1
powershell -ExecutionPolicy Bypass -File .\Audytor-Bezpieczenstwa-Win11-v3.3.ps1 -Tryb Szybki
powershell -ExecutionPolicy Bypass -File .\Audytor-Bezpieczenstwa-Win11-v3.3.ps1 -Tryb Pelny -OutputPath C:\Audyty -SprawdzOnline
```

### Parametry

| Parametr | Opis |
|---|---|
| `-Tryb Szybki\|Standard\|Pelny` | zakres testów (domyślnie `Standard`) |
| `-OutputPath <folder>` | gdzie zapisać raporty |
| `-NoHtml` | pomiń raport HTML |
| `-NoCsv` | pomiń raport CSV |
| `-SprawdzOnline` | opcjonalne sprawdzenie najnowszego buildu online |
| `-Porownaj <plik.json>` | porównaj z konkretnym raportem JSON (bez tego parametru skrypt sam znajdzie najnowszy poprzedni raport w folderze) |

## Pliki w repozytorium

| Plik | Opis |
|---|---|
| `Audytor-Bezpieczenstwa-Win11.bat` | **Zalecany** — wszystko w jednym pliku do podwójnego kliknięcia |
| `Audytor-Bezpieczenstwa-Win11-v3.3.ps1` | sam skrypt PowerShell (źródło) |
| `Uruchom-Audytor-Bezpieczenstwa.bat` | starter dla wersji z osobnym plikiem `.ps1` |

## Wynik audytu

- **Raport HTML** – interaktywny (filtrowanie po statusie), otwiera się automatycznie
- **Raport JSON** – dane do porównań między audytami
- **Raport CSV** – do arkusza kalkulacyjnego
- **`Naprawa_*.ps1`** – proponowane polecenia naprawcze do **ręcznego** przejrzenia i uruchomienia (z punktem przywracania i kopią kluczy rejestru przed zmianą)

Pliki raportów są wykluczone z repozytorium przez `.gitignore`.

## Bezpieczeństwo i zastrzeżenia

- Audytor **niczego nie zmienia** w systemie — tylko czyta i raportuje.
- Wykrywanie procesów i luk to **heurystyka**; możliwe są fałszywe trafienia.
- Uruchamiasz na **własną odpowiedzialność**; przed jakąkolwiek naprawą zrób kopię/punkt przywracania.
- Odwołania w raporcie (np. `T1059`, `CIS`) wskazują na MITRE ATT&CK / CIS.

## Licencja

© 2026 Amator Code. Wszelkie prawa zastrzeżone.

Repozytorium bez osobnego pliku licencji oznacza, że wszystkie prawa są zastrzeżone. Jeśli chcesz udostępnić kod na licencji otwartej (np. MIT, GPL-3.0), dodaj odpowiedni plik `LICENSE`.
