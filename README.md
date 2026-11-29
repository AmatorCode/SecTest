# Audytor Bezpieczeństwa

Zestaw narzędzi **tylko do odczytu** do audytu bezpieczeństwa systemu — **Windows 11**, **Linux** (Fedora/Kali) i **Android**. Żaden ze skryptów nie zmienia ustawień systemu; proponowane naprawy trafiają do osobnego pliku, który uruchamiasz ręcznie po przejrzeniu.

Autor: **Amator Code** · © 2026 · Licencja: **MIT**

> ⚠️ Narzędzia diagnostyczne do audytu **własnego** sprzętu. Wykrywanie zagrożeń opiera się na heurystyce — te same ustawienia i programy bywają używane legalnie. **Zweryfikuj każde zgłoszenie przed zmianą czegokolwiek.**

![Przykładowy raport HTML](docs/screenshot.png)

*Powyżej: przykładowy wygląd raportu HTML (dane poglądowe).*

---

## Zawartość repozytorium

| Folder / plik | Opis |
|---|---|
| `windows/Audytor-Bezpieczenstwa-Win11.bat` | **Windows — zalecany.** Wszystko w jednym pliku do podwójnego kliknięcia (zawiera w środku skrypt PowerShell) |
| `windows/Audytor-Bezpieczenstwa-Win11-v3.3.ps1` | Windows — sam skrypt PowerShell (źródło) |
| `windows/Uruchom-Audytor-Bezpieczenstwa.bat` | Windows — starter dla wersji z osobnym `.ps1` |
| `linux/Audytor-Bezpieczenstwa-Linux-v2.1.sh` | Linux — Fedora + Kali (i pochodne) |
| `android/Audytor-Bezpieczenstwa-Android-v2.0.sh` | Android — uruchamiany w Termux lub przez `adb shell` |
| `android/Audytor-Android-ADB-v2.0.sh` | Android — uruchamiany na komputerze, odczyt telefonu przez ADB |
| `docs/screenshot.png` | Przykładowy raport |

Każdy skrypt generuje raport **HTML** (z filtrowaniem po statusie), **JSON** (do porównań między audytami) i — w wersji Windows — dodatkowo **CSV**. Każde zgłoszenie ma status **OK / OSTRZEŻENIE / KRYTYCZNE / INFO**, opis, zalecenie oraz odwołanie do **MITRE ATT&CK / CIS**. Raport kończy się oceną punktową (0–100) i wskaźnikiem zagrożenia.

---

## Windows 11

Ponad **210 testów**: Defender (ASR, Tamper, ochrona sieci, chmura), ochrona sprzętowa (Secure Boot, TPM, VBS/HVCI), **sterowniki** (blocklist, BYOVD, podpisy jądra), zapora, BitLocker, UAC, SMB, RDP, konta i hasła, **otwarte porty** (porty najczęściej używane do włamań traktowane najsurowiej), procesy i zadania (heurystyka LOLBin), persystencja (Run, WMI, COM, BITS, ukryte zadania), eskalacja uprawnień, PrintNightmare, prywatność, certyfikaty Root CA, hardening, aktualność wersji (EOL) oraz **porównanie w czasie** — nowe konto, administrator czy port wysokiego ryzyka podnoszą poziom zagrożenia.

### Najprościej (bez PowerShell i terminala)

1. Pobierz **`windows/Audytor-Bezpieczenstwa-Win11.bat`**.
2. Kliknij go **dwukrotnie** → potwierdź **UAC** → wybierz tryb (**1/2/3**).
3. Raport HTML otworzy się sam; pliki zapiszą się obok.

> Przy pierwszym uruchomieniu Windows SmartScreen może ostrzec — wybierz *Więcej informacji → Uruchom mimo to*.

### Klasycznie (z pliku .ps1)

```powershell
powershell -ExecutionPolicy Bypass -File .\Audytor-Bezpieczenstwa-Win11-v3.3.ps1 -Tryb Pelny
```

Parametry: `-Tryb Szybki|Standard|Pelny`, `-OutputPath <folder>`, `-NoHtml`, `-NoCsv`, `-SprawdzOnline`, `-Porownaj <plik.json>`.

---

## Linux (Fedora / Kali)

Ponad **130 testów**, z automatycznym wykryciem dystrybucji: aktualizacje i repozytoria, firewall (firewalld/ufw/nftables), SELinux/AppArmor, konta i sudo, pełny hardening SSH, otwarte porty, podejrzane procesy (reverse shell), rootkity (heurystyka), moduły jądra, PAM, capabilities, persystencja (cron/systemd/LD_PRELOAD/udev), SUID/world-writable, hardening jądra (sysctl), opcje montowania, Secure Boot/TPM/GRUB, Docker/Podman, certyfikaty CA i artefakty forensic.

```bash
chmod +x Audytor-Bezpieczenstwa-Linux-v2.1.sh
sudo ./Audytor-Bezpieczenstwa-Linux-v2.1.sh --tryb pelny
```

Parametry: `--tryb szybki|standard|pelny`, `--out <katalog>`, `--no-html`, `--porownaj <plik.json>`.

---

## Android

Audyt m.in.: poziom poprawki bezpieczeństwa (i jej wiek), Verified Boot / bootloader / SELinux, oznaki roota, szyfrowanie, debugowanie USB/Wi-Fi, Play Protect, aplikacje spoza sklepu (sideload), usługi ułatwień dostępu i dostęp do powiadomień (wektory malware), administratorzy urządzenia, prywatny DNS / proxy / VPN, dodane certyfikaty CA.

**Wariant 1 — w telefonie (Termux):**
```bash
pkg install bash
bash Audytor-Bezpieczenstwa-Android-v2.0.sh --tryb pelny
```

**Wariant 2 — z komputera przez ADB** (pełniejszy odczyt; wymaga włączenia Debugowania USB na telefonie):
```bash
chmod +x Audytor-Android-ADB-v2.0.sh
./Audytor-Android-ADB-v2.0.sh --tryb pelny
```

> Android izoluje aplikacje — bez roota lub ADB część odczytów (`settings`, `pm`, `dumpsys`) bywa ograniczona; skrypt pokaże wtedy „niedostępne" zamiast błędu.

---

## Wynik audytu i bezpieczeństwo

- **Raporty** HTML / JSON (/ CSV na Windows) zapisują się obok skryptu i są wykluczone z repo przez `.gitignore`.
- Plik **`Naprawa_*.sh` / `Naprawa_*.ps1`** zawiera proponowane polecenia do **ręcznego** przejrzenia i uruchomienia (na Windows dodatkowo z punktem przywracania i kopią kluczy rejestru przed zmianą).
- Skrypty **niczego nie zmieniają** — tylko czytają i raportują.
- Wykrywanie to **heurystyka**; możliwe fałszywe trafienia. Uruchamiasz na **własną odpowiedzialność**; przed naprawą zrób kopię/punkt przywracania.

## Wsparcie projektu

Projekt jest i pozostaje **darmowy** (licencja MIT). Jeśli chcesz wesprzeć jego rozwój, jest kilka dróg — wszystkie **obok** licencji, nie zmieniają praw do kodu:

- **GitHub Sponsors / darowizny** — po skonfigurowaniu pliku [`.github/FUNDING.yml`](.github/FUNDING.yml) nad repozytorium pojawia się przycisk **„Sponsor"**. Obsługiwane m.in. GitHub Sponsors, Ko-fi, Buy Me a Coffee, Liberapay, PayPal. Wystarczy odkomentować odpowiednią linię i wpisać swój login/link.
- **Płatne wsparcie / konsultacje** — pomoc we wdrożeniu, dostosowanie audytu do konkretnej firmy, wyjaśnienie wyników.
- **Wersja „Pro"** — podstawowy audyt zostaje darmowy, a płatne są dodatki (np. raport zbiorczy dla wielu komputerów, integracje, automatyczne harmonogramy).

> MIT pozwala każdemu używać i sprzedawać kod bez opłat na Twoją rzecz, więc zarobek buduje się obok — na darowiznach, usługach i dodatkach, a nie na samej licencji.

## Licencja

Projekt objęty licencją **MIT** — zobacz plik [`LICENSE`](LICENSE). Możesz go swobodnie używać, modyfikować i rozpowszechniać (również komercyjnie), zachowując informację o autorstwie. © 2026 Amator Code.
