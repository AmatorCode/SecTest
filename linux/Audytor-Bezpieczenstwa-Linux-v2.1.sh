#!/usr/bin/env bash
# =====================================================================
#  Audytor Bezpieczenstwa Linux  (wersja 2.1)  -  Fedora + Kali
#  Amator Code (c) 2026. Darmowe do uzytku prywatnego i firmowego, bez prawa sprzedazy - patrz plik LICENSE.
# ---------------------------------------------------------------------
#  Narzedzie TYLKO DO ODCZYTU. Audytuje wlasny komputer i NIE zmienia
#  zadnych ustawien. Proponowane naprawy zapisuje do osobnego pliku
#  Naprawa_<data>.sh, ktory uruchamiasz RECZNIE po przejrzeniu.
#
#  Wykrywa dystrybucje i dostosowuje testy:
#    - Fedora  : dnf, firewalld, SELinux, rpm -Va, podman
#    - Kali    : apt,  ufw/nftables, AppArmor, debsums
#    (dziala tez na innych pochodnych Debiana/RHEL - best effort)
#
#  Pokrycie (ok. 130+ testow):
#    - System, jadro, aktualizacje, repozytoria (gpgcheck/trusted)
#    - Firewall (firewalld/ufw/nftables/iptables) + wystawione uslugi
#    - MAC: SELinux / AppArmor
#    - Rozruch: Secure Boot (mokutil), TPM, GRUB, lockdown jadra
#    - Konta: puste hasla, UID 0, duplikaty UID, sudoers (+include),
#      polityka hasel, umask, su/securetty, uspione konta
#    - SSH: pelny hardening demona + uprawnienia kluczy, authorized_keys
#    - Porty nasluchujace TCP/UDP, aktywne polaczenia, procesy
#    - Podejrzane procesy (reverse shell, interpretery w sieci)
#    - Rootkity (heurystyka): ukryte procesy, ukryte porty, rkhunter
#    - Moduly jadra: lsmod, modprobe install/blacklist, modules_disabled
#    - PAM: podejrzane moduly, nullok
#    - Capabilities plikow (getcap)
#    - Persystencja: cron (+at), systemd (uslugi/timery/gniazda, user),
#      rc.local, profile.d, bashrc, autostart, LD_PRELOAD, udev
#    - SUID/SGID, world-writable, pliki nouser/nogroup, immutable, PATH
#    - Hardening jadra (sysctl): ASLR, kptr, bpf, ptrace, coredump...
#    - Opcje montowania (noexec/nosuid/nodev), hidepid, /tmp
#    - Czas (chrony/ntp/timesyncd), auditd/rsyslog, AIDE
#    - Forensic: logowania, nieudane logowania, logi (journalctl/ausearch),
#      nowe pliki, historia powloki, zmienione pakiety (rpm -Va/debsums)
#    - DNS/hosts/resolv.conf, interfejsy promiscuous, Docker/Podman
#    - Magazyn zaufania (CA), core dumps, odwolania CIS/MITRE
#
#  Uruchamianie (najlepiej jako root):
#     chmod +x Audytor-Bezpieczenstwa-Linux-v2.1.sh
#     sudo ./Audytor-Bezpieczenstwa-Linux-v2.1.sh
#     sudo ./Audytor-Bezpieczenstwa-Linux-v2.1.sh --tryb pelny
#     sudo ./Audytor-Bezpieczenstwa-Linux-v2.1.sh --out /var/log/audyt
#
#  Parametry:
#     --tryb szybki|standard|pelny   (domyslnie standard)
#     --out <katalog>                (gdzie zapisac raporty)
#     --no-html                      (pomin raport HTML)
#     --porownaj <plik.json>         (porownaj z poprzednim raportem)
#
#  UWAGA: wykrywanie procesow/luk to HEURYSTYKA. Te same narzedzia
#  bywaja uzywane legalnie. Zweryfikuj przed zmiana czegokolwiek.
# =====================================================================

# Bez 'set -e' celowo: pojedynczy blad testu nie moze przerwac audytu.
export LC_ALL=C

# --------------------------- Parametry -------------------------------
TRYB="standard"
OUTDIR=""
NO_HTML=0
POROWNAJ=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tryb)      TRYB="$(printf '%s' "$2" | tr 'A-Z' 'a-z')"; shift 2 ;;
    --out)       OUTDIR="$2"; shift 2 ;;
    --no-html)   NO_HTML=1; shift ;;
    --porownaj)  POROWNAJ="$2"; shift 2 ;;
    -h|--help)   grep -E '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Nieznany parametr: $1"; exit 1 ;;
  esac
done
case "$TRYB" in szybki|standard|pelny) ;; *) TRYB="standard" ;; esac
DO_STANDARD=0; DO_FULL=0
[ "$TRYB" = "standard" ] && DO_STANDARD=1
[ "$TRYB" = "pelny" ] && { DO_STANDARD=1; DO_FULL=1; }

# --------------------------- Lokalizacje -----------------------------
SCRIPT_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd || echo "$PWD")"
[ -z "$OUTDIR" ] && OUTDIR="$SCRIPT_DIR"
mkdir -p "$OUTDIR" 2>/dev/null || OUTDIR="$PWD"
STAMP="$(date +%Y%m%d_%H%M%S)"
HTML="$OUTDIR/Raport_Bezpieczenstwa_$STAMP.html"
JSON="$OUTDIR/Raport_Bezpieczenstwa_$STAMP.json"
FIXSH="$OUTDIR/Naprawa_$STAMP.sh"

# --------------------------- Kolory ----------------------------------
if [ -t 1 ]; then
  C_RST='\033[0m'; C_CYAN='\033[36m'; C_GRN='\033[32m'; C_YEL='\033[33m'; C_RED='\033[31m'; C_GRY='\033[90m'; C_WHT='\033[97m'
else
  C_RST=''; C_CYAN=''; C_GRN=''; C_YEL=''; C_RED=''; C_GRY=''; C_WHT=''
fi

# --------------------------- Uprawnienia -----------------------------
IS_ROOT=0; [ "$(id -u)" = "0" ] && IS_ROOT=1

# --------------------------- Przechowywanie wynikow ------------------
# Kazdy wynik: jedna linia w pliku tymczasowym, pola rozdzielone znakiem US (0x1f).
TMPF="$(mktemp 2>/dev/null || echo /tmp/audit_findings_$$)"
TMPFIX="$(mktemp 2>/dev/null || echo /tmp/audit_fixes_$$)"
: > "$TMPF"; : > "$TMPFIX"
US=$'\037'
CNT_OK=0; CNT_WARN=0; CNT_CRIT=0; CNT_INFO=0

# add_finding KATEGORIA  TEST  STATUS(OK|WARN|CRIT|INFO)  SZCZEGOLY  ZALECENIE  [FIX]  [REF]
add_finding() {
  local cat="$1" check="$2" status="$3" detail="$4" rec="$5" fix="${6:-}" ref="${7:-}"
  # Normalizuj znaki nowej linii do dwuznaku \n, aby kazdy wynik byl jedna
  # fizyczna linia w pliku (inaczej rekord z wieloliniowymi szczegolami
  # rozbilby czytanie pliku). Dekodowane przy generowaniu HTML.
  detail="${detail//$'\n'/\\n}"; rec="${rec//$'\n'/\\n}"
  printf '%s%s%s%s%s%s%s%s%s%s%s%s%s\n' \
    "$cat" "$US" "$check" "$US" "$status" "$US" "$detail" "$US" "$rec" "$US" "$ref" "$US" "" >> "$TMPF"
  case "$status" in
    OK) CNT_OK=$((CNT_OK+1)) ;;
    WARN) CNT_WARN=$((CNT_WARN+1)) ;;
    CRIT) CNT_CRIT=$((CNT_CRIT+1)) ;;
    *) CNT_INFO=$((CNT_INFO+1)) ;;
  esac
  if [ -n "$fix" ] && { [ "$status" = "WARN" ] || [ "$status" = "CRIT" ]; }; then
    printf '# [%s] %s / %s\n%s\n\n' "$status" "$cat" "$check" "$fix" >> "$TMPFIX"
  fi
}

head_sec() { printf "\n${C_CYAN}=== %s ===${C_RST}\n" "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }

# Czy adres IP jest prywatny/lokalny (do wykrywania polaczen wychodzacych w internet)
is_private_ip() {
  local ip="$1"
  [ -z "$ip" ] && return 0
  case "$ip" in
    127.*|::1|0.0.0.0|::|10.*|192.168.*|169.254.*|fe80:*|fc*|fd*|ff*) return 0 ;;
    172.1[6-9].*|172.2[0-9].*|172.3[0-1].*) return 0 ;;
    100.6[4-9].*|100.[7-9][0-9].*|100.1[0-1][0-9].*|100.12[0-7].*) return 0 ;;
    ::ffff:127.*|::ffff:10.*|::ffff:192.168.*) return 0 ;;
  esac
  return 1
}

# --------------------------- Wykrycie dystrybucji --------------------
DISTRO_ID=""; DISTRO_NAME=""; PKG=""; FW=""; MAC=""
if [ -r /etc/os-release ]; then
  . /etc/os-release 2>/dev/null
  DISTRO_ID="$ID"; DISTRO_NAME="$PRETTY_NAME"
fi
# ID_LIKE pomaga rozpoznac pochodne (np. ID=nobara, ID_LIKE=fedora)
DISTRO_LIKE="${ID_LIKE:-}"
case "$DISTRO_ID" in
  fedora|rhel|centos|rocky|almalinux|ol|oracle|amzn) PKG="dnf"; FW="firewalld"; MAC="selinux" ;;
  kali|debian|ubuntu|parrot|linuxmint|pop|raspbian|devuan) PKG="apt"; FW="ufw"; MAC="apparmor" ;;
  opensuse*|sles|suse|sled) PKG="zypper"; FW="firewalld"; MAC="apparmor" ;;
  arch|manjaro|endeavouros|garuda|artix) PKG="pacman"; FW="nft"; MAC="apparmor" ;;
  alpine) PKG="apk"; FW="nft"; MAC="" ;;
  void) PKG="xbps"; FW="nft"; MAC="" ;;
  gentoo) PKG="emerge"; FW="nft"; MAC="selinux" ;;
  *) PKG="" ;;
esac
# Jesli nie rozpoznano wprost, sprobuj po ID_LIKE
if [ -z "$PKG" ] && [ -n "$DISTRO_LIKE" ]; then
  case "$DISTRO_LIKE" in
    *fedora*|*rhel*|*centos*) PKG="dnf"; FW="firewalld"; MAC="selinux" ;;
    *debian*|*ubuntu*) PKG="apt"; FW="ufw"; MAC="apparmor" ;;
    *suse*) PKG="zypper"; FW="firewalld"; MAC="apparmor" ;;
    *arch*) PKG="pacman"; FW="nft"; MAC="apparmor" ;;
  esac
fi
# Ostateczna heurystyka: po dostepnych narzedziach
[ -z "$PKG" ] && { if have dnf; then PKG="dnf"; elif have apt-get; then PKG="apt"; elif have zypper; then PKG="zypper"; elif have pacman; then PKG="pacman"; elif have apk; then PKG="apk"; elif have rpm; then PKG="dnf"; else PKG="?"; fi; }
[ -z "$FW" ] && { if have firewall-cmd; then FW="firewalld"; elif have ufw; then FW="ufw"; elif have nft; then FW="nft"; else FW="iptables"; fi; }
[ -z "$MAC" ] && { if have getenforce; then MAC="selinux"; elif have aa-status || have apparmor_status; then MAC="apparmor"; fi; }

clear 2>/dev/null
printf "${C_WHT}  AUDYTOR BEZPIECZENSTWA LINUX v2.1 (tylko odczyt)${C_RST}\n"
printf "${C_CYAN}  Amator Code \xc2\xa9 2026${C_RST}\n"
printf "${C_GRY}  Dystrybucja: %s  |  Tryb: %s  |  root: %s${C_RST}\n" "${DISTRO_NAME:-nieznana}" "$TRYB" "$IS_ROOT"
printf "${C_GRY}  ----------------------------------------------------${C_RST}\n"
if [ "$IS_ROOT" = "0" ]; then
  printf "${C_YEL}  UWAGA: uruchomiono bez root - czesc testow bedzie pominieta.${C_RST}\n"
  add_finding "System" "Uprawnienia" "WARN" "Skrypt uruchomiony bez uprawnien root." "Uruchom ponownie przez: sudo $0"
fi
add_finding "System" "Dystrybucja" "INFO" "${DISTRO_NAME:-nieznana} (ID=$DISTRO_ID)\nMenedzer pakietow: $PKG | Firewall: $FW | MAC: $MAC" ""

# =====================================================================
# 1. SYSTEM / JADRO / AKTUALIZACJE
# =====================================================================
head_sec "System i aktualizacje"
KERNEL="$(uname -r 2>/dev/null)"
UPTIME="$(uptime -p 2>/dev/null || true)"
add_finding "System" "Jadro i czas pracy" "INFO" "Jadro: $KERNEL\n$UPTIME\nHost: $(hostname 2>/dev/null)" ""

# Dostepne aktualizacje
if [ "$DO_STANDARD" = "1" ]; then
  if [ "$PKG" = "dnf" ] && have dnf; then
    UPD="$(dnf -q check-update 2>/dev/null | grep -Ec '^[a-zA-Z0-9]' || true)"
    SEC="$(dnf -q updateinfo list security 2>/dev/null | grep -Ec '/Sec|Security' || true)"
    if [ "${UPD:-0}" -gt 0 ] 2>/dev/null; then
      st="WARN"; [ "${SEC:-0}" -gt 0 ] 2>/dev/null && st="CRIT"
      add_finding "Aktualizacje" "Dostepne aktualizacje" "$st" "Pakietow do aktualizacji: $UPD (w tym bezpieczenstwa: ${SEC:-0})." "Zaktualizuj system." "dnf upgrade --refresh" "CIS"
    else
      add_finding "Aktualizacje" "Aktualizacje" "OK" "Brak oczekujacych aktualizacji (lub brak dostepu do repo)." ""
    fi
  elif [ "$PKG" = "apt" ] && have apt-get; then
    UPD="$(apt-get -s upgrade 2>/dev/null | grep -Ec '^Inst' || true)"
    SEC="$(apt-get -s upgrade 2>/dev/null | grep -Eic 'security' || true)"
    if [ "${UPD:-0}" -gt 0 ] 2>/dev/null; then
      st="WARN"; [ "${SEC:-0}" -gt 0 ] 2>/dev/null && st="CRIT"
      add_finding "Aktualizacje" "Dostepne aktualizacje" "$st" "Pakietow do aktualizacji: $UPD (zrodla security: ${SEC:-0})." "Zaktualizuj system." "apt update && apt full-upgrade" "CIS"
    else
      add_finding "Aktualizacje" "Aktualizacje" "OK" "Brak oczekujacych aktualizacji (lub brak dostepu do repo)." ""
    fi
  elif [ "$PKG" = "zypper" ] && have zypper; then
    UPD="$(zypper -q -n list-updates 2>/dev/null | grep -Ec '^v ' || true)"
    SEC="$(zypper -q -n list-patches --category security 2>/dev/null | grep -Eic 'security' || true)"
    if [ "${UPD:-0}" -gt 0 ] 2>/dev/null; then
      st="WARN"; [ "${SEC:-0}" -gt 0 ] 2>/dev/null && st="CRIT"
      add_finding "Aktualizacje" "Dostepne aktualizacje" "$st" "Pakietow do aktualizacji: $UPD (lat bezpieczenstwa: ${SEC:-0})." "Zaktualizuj system." "zypper patch" "CIS"
    else add_finding "Aktualizacje" "Aktualizacje" "OK" "Brak oczekujacych aktualizacji." ; fi
  elif [ "$PKG" = "pacman" ] && have pacman; then
    UPD="$(pacman -Qu 2>/dev/null | grep -Ec '.' || true)"
    if [ "${UPD:-0}" -gt 0 ] 2>/dev/null; then
      add_finding "Aktualizacje" "Dostepne aktualizacje" "WARN" "Pakietow do aktualizacji: $UPD." "Zaktualizuj system (Arch nie rozdziela lat bezpieczenstwa)." "pacman -Syu" "CIS"
    else add_finding "Aktualizacje" "Aktualizacje" "OK" "Brak oczekujacych aktualizacji." ; fi
  elif [ "$PKG" = "apk" ] && have apk; then
    UPD="$(apk version -l '<' 2>/dev/null | grep -Ec '<' || true)"
    if [ "${UPD:-0}" -gt 0 ] 2>/dev/null; then
      add_finding "Aktualizacje" "Dostepne aktualizacje" "WARN" "Pakietow do aktualizacji: $UPD." "Zaktualizuj: apk upgrade." "apk upgrade" "CIS"
    else add_finding "Aktualizacje" "Aktualizacje" "OK" "Brak oczekujacych aktualizacji." ; fi
  else
    add_finding "Aktualizacje" "Aktualizacje" "INFO" "Menedzer pakietow '$PKG' - automatyczne sprawdzanie niezaimplementowane." "Sprawdz aktualizacje recznie."
  fi

  # Repozytoria bez weryfikacji podpisow (dnf/yum gpgcheck=0, apt trusted=yes)
  if [ "$PKG" = "dnf" ]; then
    insec="$(grep -rEl '^\s*gpgcheck\s*=\s*0' /etc/yum.repos.d/ 2>/dev/null | head -10)"
    [ -n "$insec" ] && add_finding "Aktualizacje" "Repozytoria bez weryfikacji podpisu (gpgcheck=0)" "WARN" "$insec" "Repozytorium bez gpgcheck pozwala na podmiane pakietow. Wlacz gpgcheck=1." "" "T1195"
  elif [ "$PKG" = "apt" ]; then
    insec="$(grep -rEl 'trusted=yes|\[trusted' /etc/apt/sources.list /etc/apt/sources.list.d/ 2>/dev/null | head -10)"
    [ -n "$insec" ] && add_finding "Aktualizacje" "Repozytoria APT oznaczone trusted=yes" "WARN" "$insec" "Omija weryfikacje podpisow pakietow. Usun 'trusted=yes'." "" "T1195"
  fi

  # Automatyczne aktualizacje
  if [ "$PKG" = "apt" ]; then
    if [ -f /etc/apt/apt.conf.d/20auto-upgrades ] && grep -q '"1"' /etc/apt/apt.conf.d/20auto-upgrades 2>/dev/null; then
      add_finding "Aktualizacje" "Automatyczne aktualizacje (unattended-upgrades)" "OK" "Wlaczone." ""
    else
      add_finding "Aktualizacje" "Automatyczne aktualizacje" "INFO" "Nieaktywne." "Rozwaz unattended-upgrades (Debian/Kali) dla poprawek bezpieczenstwa."
    fi
  fi
fi

# =====================================================================
# 2. FIREWALL
# =====================================================================
head_sec "Zapora sieciowa"
FW_ACTIVE=0
if have firewall-cmd && systemctl is-active firewalld >/dev/null 2>&1; then
  FW_ACTIVE=1
  zone="$(firewall-cmd --get-default-zone 2>/dev/null)"
  add_finding "Zapora" "firewalld" "OK" "Aktywny. Strefa domyslna: $zone." ""
elif have ufw && ufw status 2>/dev/null | grep -qi 'Status: active'; then
  FW_ACTIVE=1
  add_finding "Zapora" "ufw" "OK" "Aktywny." ""
elif have nft && [ -n "$(nft list ruleset 2>/dev/null)" ]; then
  FW_ACTIVE=1
  add_finding "Zapora" "nftables" "INFO" "Istnieja reguly nftables." "Zweryfikuj polityke domyslna (drop dla wejscia)."
elif have iptables && iptables -L -n 2>/dev/null | grep -Eq 'Chain INPUT \(policy (DROP|ACCEPT)'; then
  pol="$(iptables -L INPUT -n 2>/dev/null | grep -oE 'policy (DROP|ACCEPT)' | head -1 | awk '{print $2}')"
  if [ "$pol" = "DROP" ]; then add_finding "Zapora" "iptables" "OK" "Polityka INPUT = DROP, sa reguly." ""
  else add_finding "Zapora" "iptables" "WARN" "Polityka INPUT = ACCEPT." "Ustaw domyslne odrzucanie wejscia i jawne reguly."; FW_ACTIVE=1; fi
fi
if [ "$FW_ACTIVE" = "0" ]; then
  fix_fw="systemctl enable --now firewalld   # Fedora\nufw enable                               # Kali/Debian"
  add_finding "Zapora" "Zapora sieciowa" "CRIT" "Brak aktywnej zapory (firewalld/ufw/nftables/iptables)." "Wlacz zapore i ustaw domyslne blokowanie ruchu przychodzacego." "$fix_fw" "CIS"
fi

# =====================================================================
# 3. MAC: SELinux / AppArmor
# =====================================================================
head_sec "Kontrola dostepu (SELinux / AppArmor)"
if have getenforce; then
  mode="$(getenforce 2>/dev/null)"
  case "$mode" in
    Enforcing) add_finding "MAC" "SELinux" "OK" "Tryb: Enforcing." "" ;;
    Permissive) add_finding "MAC" "SELinux" "WARN" "Tryb: Permissive (tylko loguje, nie blokuje)." "Ustaw Enforcing: setenforce 1 oraz SELINUX=enforcing w /etc/selinux/config." "setenforce 1" "CIS" ;;
    Disabled) add_finding "MAC" "SELinux" "CRIT" "SELinux wylaczony." "Wlacz SELinux w /etc/selinux/config (SELINUX=enforcing) i zrestartuj." "" "CIS" ;;
  esac
elif have aa-status || have apparmor_status; then
  if (aa-status 2>/dev/null || apparmor_status 2>/dev/null) | grep -qi 'profiles are in enforce mode'; then
    ne="$( (aa-status 2>/dev/null||apparmor_status 2>/dev/null) | grep -i 'enforce mode' | head -1)"
    add_finding "MAC" "AppArmor" "OK" "Aktywny. $ne" ""
  else
    add_finding "MAC" "AppArmor" "WARN" "AppArmor niezaladowany lub brak profili w trybie enforce." "Wlacz: systemctl enable --now apparmor." "systemctl enable --now apparmor" "CIS"
  fi
else
  add_finding "MAC" "SELinux/AppArmor" "WARN" "Nie wykryto aktywnego systemu MAC." "Wlacz SELinux (Fedora) lub AppArmor (Kali/Debian)."
fi

# =====================================================================
# 4. KONTA / SUDO / HASLA
# =====================================================================
head_sec "Konta i hasla"
# Konta z UID 0 (poza root)
uid0="$(awk -F: '($3==0){print $1}' /etc/passwd 2>/dev/null | grep -v '^root$' | tr '\n' ' ')"
if [ -n "$uid0" ]; then add_finding "Konta" "Dodatkowe konta z UID 0" "CRIT" "Konta z uprawnieniami roota: $uid0" "Tylko 'root' powinien miec UID 0. Zweryfikuj i usun/zmien." "" "T1136"
else add_finding "Konta" "Konta z UID 0" "OK" "Tylko root." ; fi
# Puste hasla (wymaga dostepu do /etc/shadow)
if [ "$IS_ROOT" = "1" ] && [ -r /etc/shadow ]; then
  empty="$(awk -F: '($2==""){print $1}' /etc/shadow 2>/dev/null | tr '\n' ' ')"
  if [ -n "$empty" ]; then add_finding "Konta" "Konta z pustym haslem" "CRIT" "Konta: $empty" "Ustaw haslo lub zablokuj te konta (passwd -l)." "" "T1078"
  else add_finding "Konta" "Puste hasla" "OK" "Brak kont z pustym haslem." ; fi
  # Konta z ustawionym haslem i powloka logowania
  locked="$(awk -F: '($2 ~ /^[!*]/){c++} END{print c+0}' /etc/shadow 2>/dev/null)"
  add_finding "Konta" "Konta zablokowane (bez logowania haslem)" "INFO" "Liczba: ${locked:-0}" ""
fi
# Konta z powloka logowania
loginable="$(awk -F: '($7 ~ /(bash|sh|zsh|fish)$/)&&($3>=1000||$3==0){print $1"("$3")"}' /etc/passwd 2>/dev/null | tr '\n' ' ')"
add_finding "Konta" "Konta z powloka logowania" "INFO" "$loginable" "Sprawdz, czy wszystkie sa potrzebne."
# Czlonkowie grup sudo/wheel
for g in sudo wheel; do
  members="$(getent group "$g" 2>/dev/null | awk -F: '{print $4}')"
  [ -n "$members" ] && add_finding "Konta" "Grupa '$g' (administratorzy)" "INFO" "$members" "Sprawdz, czy kazdy czlonek jest uzasadniony."
done
# NOPASSWD w sudoers
if [ "$IS_ROOT" = "1" ]; then
  nopass="$(grep -rEh 'NOPASSWD' /etc/sudoers /etc/sudoers.d/ 2>/dev/null | grep -v '^#' | sed 's/^/  /')"
  if [ -n "$nopass" ]; then add_finding "Konta" "Sudo bez hasla (NOPASSWD)" "WARN" "$nopass" "Wpisy NOPASSWD pozwalaja wykonac polecenia roota bez hasla. Zweryfikuj." "" "T1548.003"
  else add_finding "Konta" "Sudo NOPASSWD" "OK" "Brak regul NOPASSWD." ; fi
fi
# Polityka hasel
if [ -r /etc/login.defs ]; then
  maxdays="$(grep -E '^PASS_MAX_DAYS' /etc/login.defs 2>/dev/null | awk '{print $2}')"
  minlen="$(grep -E '^PASS_MIN_LEN' /etc/login.defs 2>/dev/null | awk '{print $2}')"
  [ -n "$maxdays" ] && { [ "$maxdays" -gt 365 ] 2>/dev/null && add_finding "Konta" "Maksymalny wiek hasla" "INFO" "PASS_MAX_DAYS=$maxdays" "Rozwaz rotacje hasel (np. 90-365 dni) dla kont uprzywilejowanych." ; }
fi

# =====================================================================
# 5. SSH
# =====================================================================
head_sec "SSH (demon sshd)"
SSHD=/etc/ssh/sshd_config
ssh_running=0
systemctl is-active ssh >/dev/null 2>&1 && ssh_running=1
systemctl is-active sshd >/dev/null 2>&1 && ssh_running=1
if [ -r "$SSHD" ]; then
  get_ssh() { grep -iE "^\s*$1\b" "$SSHD" 2>/dev/null | tail -1 | awk '{print $2}'; }
  prl="$(get_ssh PermitRootLogin)"; pa="$(get_ssh PasswordAuthentication)"; port="$(get_ssh Port)"; pe="$(get_ssh PermitEmptyPasswords)"; x11="$(get_ssh X11Forwarding)"
  case "$(printf '%s' "$prl" | tr 'A-Z' 'a-z')" in
    yes) add_finding "SSH" "Logowanie roota przez SSH" "WARN" "PermitRootLogin yes." "Ustaw 'prohibit-password' lub 'no'." "sed -i 's/^#\\?PermitRootLogin.*/PermitRootLogin prohibit-password/' $SSHD; systemctl restart sshd" "T1021.004" ;;
    ""|prohibit-password|no|without-password) add_finding "SSH" "Logowanie roota przez SSH" "OK" "PermitRootLogin=${prl:-domyslne}." ;;
  esac
  if [ "$(printf '%s' "$pa" | tr 'A-Z' 'a-z')" = "yes" ]; then add_finding "SSH" "Uwierzytelnianie haslem" "WARN" "PasswordAuthentication yes - podatnosc na brute force." "Rozwaz klucze SSH i ustaw PasswordAuthentication no." "" "T1110"
  elif [ "$(printf '%s' "$pa" | tr 'A-Z' 'a-z')" = "no" ]; then add_finding "SSH" "Uwierzytelnianie haslem" "OK" "Wylaczone (tylko klucze)." ; fi
  [ "$(printf '%s' "$pe" | tr 'A-Z' 'a-z')" = "yes" ] && add_finding "SSH" "Puste hasla w SSH" "CRIT" "PermitEmptyPasswords yes." "Ustaw PermitEmptyPasswords no." "sed -i 's/^#\\?PermitEmptyPasswords.*/PermitEmptyPasswords no/' $SSHD; systemctl restart sshd"
  [ -n "$port" ] && [ "$port" != "22" ] && add_finding "SSH" "Port SSH" "INFO" "Nasluch na porcie $port (nie 22)." ""
  [ "$(printf '%s' "$x11" | tr 'A-Z' 'a-z')" = "yes" ] && add_finding "SSH" "Przekazywanie X11" "INFO" "X11Forwarding yes." "Jesli niepotrzebne, wylacz (zmniejsza powierzchnie ataku)."
else
  [ "$ssh_running" = "1" ] && add_finding "SSH" "Konfiguracja sshd" "INFO" "Demon dziala, ale nie odczytano $SSHD (brak root?)." ""
fi

# =====================================================================
# 6. OTWARTE PORTY (nasluch) TCP/UDP
# =====================================================================
head_sec "Otwarte porty (nasluch)"
port_desc() {
  case "$1" in
    21) echo "FTP|danger";; 22) echo "SSH|watch";; 23) echo "TELNET bez szyfrowania|danger";;
    25) echo "SMTP|watch";; 53) echo "DNS|watch";; 80) echo "HTTP|watch";; 110) echo "POP3|watch";;
    139|445) echo "SMB/Samba|danger";; 143) echo "IMAP|watch";; 389) echo "LDAP|watch";;
    443) echo "HTTPS|ok";; 465|587) echo "SMTP (TLS)|ok";; 631) echo "CUPS (druk)|watch";;
    993|995) echo "IMAPS/POP3S|ok";; 1433) echo "MSSQL|sensitive";; 2049) echo "NFS|sensitive";;
    3000) echo "Serwer dev|watch";; 3306) echo "MySQL/MariaDB|sensitive";; 3389) echo "RDP/xrdp|danger";;
    5000) echo "Serwer dev|watch";; 5432) echo "PostgreSQL|sensitive";; 5900) echo "VNC|danger";;
    6379) echo "Redis (domyslnie bez hasla)|danger";; 8080) echo "HTTP-alt/proxy|watch";;
    8000) echo "Serwer dev|watch";; 9200) echo "Elasticsearch|danger";; 27017) echo "MongoDB|danger";;
    *) echo "usluga nierozpoznana|unknown";;
  esac
}
if have ss; then
  LISTEN="$(ss -tulnpH 2>/dev/null || ss -tulnp 2>/dev/null)"
  plines=""
  while IFS= read -r ln; do
    [ -z "$ln" ] && continue
    proto="$(echo "$ln" | awk '{print $1}')"
    local_addr="$(echo "$ln" | awk '{print $5}')"
    case "$local_addr" in
      *:*) port="${local_addr##*:}"; addr="${local_addr%:*}" ;;
      *) continue ;;
    esac
    [ -z "$port" ] && continue
    pname="$(echo "$ln" | grep -oE 'users:\(\("[^"]+' | sed 's/.*"//' | head -1)"
    di="$(port_desc "$port")"; svc="${di%%|}"; svcname="${di%|*}"; cat="${di##*|}"
    exposed=0
    case "$addr" in 127.0.0.1|::1|\[::1\]) scope="tylko lokalnie";; 0.0.0.0|*|::|\[::\]|\*) scope="wszystkie interfejsy"; exposed=1 ;; esac
    case "$addr" in 127.*|::1) scope="tylko lokalnie"; exposed=0 ;; esac
    plines="$plines$proto $port  [$svcname]  proces: ${pname:-?}  dostep: $scope"$'\n'
    if [ "$exposed" = "1" ]; then
      case "$cat" in
        danger) add_finding "Porty" "Port $port/$proto wystawiony ($svcname)" "CRIT" "$svcname\nProces: ${pname:-?}\nDostep: $scope" "Ogranicz do localhost/LAN (zapora), wlacz uwierzytelnianie/TLS lub wylacz usluge." ;;
        sensitive) add_finding "Porty" "Port $port/$proto wystawiony ($svcname)" "WARN" "$svcname\nProces: ${pname:-?}\nDostep: $scope" "Ogranicz dostep przez zapore lub nasluch tylko na 127.0.0.1." ;;
      esac
    fi
  done <<< "$LISTEN"
  [ -n "$plines" ] && add_finding "Porty" "Lista portow nasluchujacych" "INFO" "$plines" "Kazdy port powinien odpowiadac potrzebnej usludze. 'tylko lokalnie' nie jest dostepny z sieci."
else
  add_finding "Porty" "Porty" "INFO" "Brak narzedzia 'ss'." "Zainstaluj iproute2."
fi

# =====================================================================
# 7. AKTYWNE POLACZENIA + PROCESY
# =====================================================================
head_sec "Aktywne polaczenia sieciowe"
SCRIPT_INTERP="bash sh dash zsh python python3 perl ruby php nc ncat socat"
if have ss; then
  EST="$(ss -tnpH state established 2>/dev/null)"
  clines=""; susp=0
  while IFS= read -r ln; do
    [ -z "$ln" ] && continue
    peer="$(echo "$ln" | awk '{print $4}')"
    raddr="${peer%:*}"; rport="${peer##*:}"
    case "$raddr" in 127.*|::1) continue ;; esac
    pname="$(echo "$ln" | grep -oE 'users:\(\("[^"]+' | sed 's/.*"//' | head -1)"
    clines="$clines-> $raddr:$rport  proces: ${pname:-?}"$'\n'
    if [ -n "$pname" ] && ! is_private_ip "$raddr"; then
      for ip in $SCRIPT_INTERP; do
        if [ "$pname" = "$ip" ]; then
          ppid="$(echo "$ln" | grep -oE 'pid=[0-9]+' | head -1 | cut -d= -f2)"
          add_finding "Siec" "Interpreter laczy sie z internetem: $pname" "CRIT" "Proces $pname (PID ${ppid:-?}) ma polaczenie do $raddr:$rport.\nInterpretery/narzedzia sieciowe rzadko lacza sie samodzielnie - typowy objaw reverse shell / C2." "Zweryfikuj proces: ls -l /proc/${ppid:-PID}/exe ; cat /proc/${ppid:-PID}/cmdline. Zabij: kill -9 ${ppid:-PID}. Znajdz zrodlo w cron/systemd/profilu." "" "T1059"
          susp=$((susp+1)); break
        fi
      done
    fi
  done <<< "$EST"
  if [ -n "$clines" ]; then
    show="$(printf '%s' "$clines" | head -40)"
    add_finding "Siec" "Aktywne polaczenia TCP" "INFO" "$show" "Sprawdz, czy zdalne adresy sa oczekiwane."
  else
    add_finding "Siec" "Aktywne polaczenia TCP" "INFO" "Brak aktywnych polaczen zewnetrznych." ""
  fi
fi

# =====================================================================
# 8. PODEJRZANE PROCESY (reverse shell / anomalie)
# =====================================================================
head_sec "Podejrzane procesy"
add_finding "Procesy" "Jak reagowac (instrukcja)" "INFO" "Gdzie sprawdzic:\n - ps aux, top/htop\n - Pelna linia polecen: cat /proc/<PID>/cmdline | tr '\\\\0' ' '\n - Sciezka binarki: ls -l /proc/<PID>/exe\n - Rodzic: ps -o ppid= -p <PID>\n - Otwarte pliki/sockety: ls -l /proc/<PID>/fd\nHEURYSTYKA - legalne programy tez to robia. Zweryfikuj przed zabiciem." ""
flagged=0
# Przegladaj cmdline z /proc
for pdir in /proc/[0-9]*; do
  pid="${pdir#/proc/}"
  [ "$pid" = "$$" ] && continue
  [ -r "$pdir/cmdline" ] || continue
  # Grupa { } z 2>/dev/null wycisza takze blad przekierowania, gdy proces
  # zniknie miedzy wylistowaniem /proc a odczytem (wyscig - normalne).
  cmd="$( { tr '\0' ' ' < "$pdir/cmdline"; } 2>/dev/null )"
  [ -z "$cmd" ] && continue
  reason=""; sev="WARN"
  case "$cmd" in
    *"bash -i"*|*"sh -i"*) reason="Interaktywna powloka przekierowana (typowy reverse shell)"; sev="CRIT" ;;
  esac
  case "$cmd" in
    *"/dev/tcp/"*|*"/dev/udp/"*) reason="Uzycie /dev/tcp (reverse shell bez narzedzi)"; sev="CRIT" ;;
  esac
  case "$cmd" in
    *"nc "*-e*|*"ncat "*-e*|*"socat "*"EXEC"*|*"socat "*"exec"*) reason="nc/socat z wykonaniem powloki"; sev="CRIT" ;;
  esac
  case "$cmd" in
    *"python"*"socket"*"subprocess"*|*"python"*"pty.spawn"*) reason="Python z socket+subprocess/pty (reverse shell)"; sev="CRIT" ;;
  esac
  case "$cmd" in
    *base64\ -d*|*"base64 --decode"*) [ -z "$reason" ] && reason="Dekodowanie base64 w linii polecen" ;;
  esac
  case "$cmd" in
    *curl*\|*sh*|*wget*\|*sh*|*curl*\|*bash*|*wget*\|*bash*) reason="Pobieranie i uruchamianie z internetu (curl|sh)"; sev="CRIT" ;;
  esac
  # Binarka uruchomiona z lokalizacji zapisywalnej
  exe="$(readlink -f "$pdir/exe" 2>/dev/null)"
  case "$exe" in
    /tmp/*|/dev/shm/*|/var/tmp/*|/run/shm/*) [ -z "$reason" ] && reason="Binarka uruchomiona z lokalizacji zapisywalnej ($exe)"; sev="CRIT" ;;
  esac
  # Usunieta binarka (deleted) - czesty objaw malware
  if ls -l "$pdir/exe" 2>/dev/null | grep -q '(deleted)'; then
    reason="${reason:+$reason; }Binarka procesu zostala usunieta z dysku (deleted)"; sev="CRIT"
  fi
  if [ -n "$reason" ]; then
    flagged=$((flagged+1))
    owner="$(stat -c '%U' "$pdir" 2>/dev/null)"
    sc="$(printf '%s' "$cmd" | cut -c1-300)"
    add_finding "Procesy" "PID $pid ($(basename "${exe:-?}"))" "$sev" "Uzytkownik: ${owner:-?}\nSciezka: ${exe:-?}\nPolecenie: $sc\n\nZagrozenie:\n - $reason" "Zweryfikuj. Zabij: kill -9 $pid. Znajdz persystencje (cron/systemd/profile)." "" "T1059"
  fi
done
[ "$flagged" = "0" ] && add_finding "Procesy" "Skanowanie procesow" "OK" "Brak procesow pasujacych do podejrzanych wzorcow." ""

# =====================================================================
# 9. PERSYSTENCJA (cron, systemd, profile, LD_PRELOAD, autostart)
# =====================================================================
head_sec "Persystencja"
# Cron - systemowy i uzytkownikow
cron_sus=""
for f in /etc/crontab /etc/cron.d/* /etc/cron.hourly/* /etc/cron.daily/* /etc/cron.weekly/* /etc/cron.monthly/*; do
  [ -f "$f" ] || continue
  if grep -Eq 'curl|wget|/dev/tcp|base64 -d|nc |ncat |python.*socket|/tmp/|/dev/shm' "$f" 2>/dev/null; then
    cron_sus="$cron_sus$f:"$'\n'"$(grep -En 'curl|wget|/dev/tcp|base64 -d|nc |ncat |python.*socket|/tmp/|/dev/shm' "$f" 2>/dev/null | head -3)"$'\n'
  fi
done
# Crontaby uzytkownikow
if [ "$IS_ROOT" = "1" ] && [ -d /var/spool/cron ]; then
  for cf in /var/spool/cron/crontabs/* /var/spool/cron/*; do
    [ -f "$cf" ] || continue
    if grep -Eq 'curl|wget|/dev/tcp|base64 -d|/tmp/|/dev/shm' "$cf" 2>/dev/null; then
      cron_sus="$cron_sus[user:$(basename "$cf")] $(grep -Ev '^#' "$cf" 2>/dev/null | grep -E 'curl|wget|/dev/tcp|base64|/tmp/' | head -2)"$'\n'
    fi
  done
fi
if [ -n "$cron_sus" ]; then add_finding "Persystencja" "Podejrzane wpisy cron" "CRIT" "$cron_sus" "Zweryfikuj - typowe polecenia pobierania/reverse shell w cronie." "" "T1053.003"
else add_finding "Persystencja" "Cron" "OK" "Brak podejrzanych wpisow cron." ; fi

# systemd - uslugi i timery z podejrzanym ExecStart lub z lokalizacji zapisywalnej
if have systemctl; then
  sysd_sus=""
  while IFS= read -r unit; do
    [ -z "$unit" ] && continue
    frag="$(systemctl show -p FragmentPath --value "$unit" 2>/dev/null)"
    [ -f "$frag" ] || continue
    exec_line="$(grep -E '^ExecStart' "$frag" 2>/dev/null | head -1)"
    case "$exec_line" in
      *"/tmp/"*|*"/dev/shm/"*|*"/var/tmp/"*|*curl*|*wget*|*"/dev/tcp"*|*base64*|*"nc -"*)
        sysd_sus="$sysd_sus$unit -> $exec_line"$'\n' ;;
    esac
  done <<< "$(systemctl list-units --type=service --state=running --no-legend --no-pager 2>/dev/null | awk '{print $1}')"
  # timery
  tim="$(systemctl list-timers --no-legend --no-pager 2>/dev/null | awk '{print $NF}' | grep -v '^$' | head -20)"
  if [ -n "$sysd_sus" ]; then add_finding "Persystencja" "Podejrzane uslugi systemd" "CRIT" "$sysd_sus" "Zweryfikuj. Wylacz: systemctl disable --now <usluga>." "" "T1543.002"
  else add_finding "Persystencja" "Uslugi systemd" "OK" "Brak uslug z podejrzanym ExecStart." ; fi
fi

# ~/.bashrc, profile.d, LD_PRELOAD
prof_sus=""
for f in /etc/profile /etc/bash.bashrc /etc/profile.d/*.sh "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.profile" "$HOME/.zshrc"; do
  [ -f "$f" ] || continue
  if grep -Eq 'curl|wget|/dev/tcp|base64 -d|nc -e|python.*socket' "$f" 2>/dev/null; then
    prof_sus="$prof_sus$f: $(grep -En 'curl|wget|/dev/tcp|base64 -d|nc -e' "$f" 2>/dev/null | head -2)"$'\n'
  fi
done
[ -n "$prof_sus" ] && add_finding "Persystencja" "Podejrzane wpisy w profilach powloki" "CRIT" "$prof_sus" "Kod w .bashrc/profile uruchamia sie przy kazdym logowaniu. Zweryfikuj." "" "T1546.004"
# LD_PRELOAD (globalny)
if [ -f /etc/ld.so.preload ] && [ -s /etc/ld.so.preload ]; then
  add_finding "Persystencja" "/etc/ld.so.preload ustawione" "CRIT" "Zawartosc: $(cat /etc/ld.so.preload 2>/dev/null)" "Globalny LD_PRELOAD to czesta technika rootkitow. Zweryfikuj biblioteke." "" "T1574.006"
else
  add_finding "Persystencja" "/etc/ld.so.preload" "OK" "Puste lub brak." ""
fi
grep -rIl 'LD_PRELOAD' /etc/environment /etc/profile.d/ 2>/dev/null | while read -r lf; do
  add_finding "Persystencja" "LD_PRELOAD w $lf" "WARN" "$(grep LD_PRELOAD "$lf" 2>/dev/null | head -1)" "Zweryfikuj wstrzykiwana biblioteke." "" "T1574.006"
done
# Autostart (desktop)
for ad in /etc/xdg/autostart "$HOME/.config/autostart"; do
  [ -d "$ad" ] || continue
  bad="$(grep -rEl 'Exec=.*(curl|wget|/tmp/|/dev/shm|base64)' "$ad" 2>/dev/null)"
  [ -n "$bad" ] && add_finding "Persystencja" "Podejrzany autostart (desktop)" "WARN" "$bad" "Zweryfikuj pliki .desktop w autostarcie."
done

# =====================================================================
# 10. SUID/SGID, WORLD-WRITABLE, PATH
# =====================================================================
head_sec "Uprawnienia plikow"
if [ "$DO_STANDARD" = "1" ]; then
  # Znane "legalne" SUID - reszta warta przejrzenia.
  # Pomijamy tez sciezki wewnatrz obrazow kontenerow (nie binarki hosta).
  KNOWN_SUID='/usr/bin/sudo|/usr/bin/su|/usr/bin/passwd|/usr/bin/chsh|/usr/bin/chfn|/usr/bin/newgrp|/usr/bin/gpasswd|/usr/bin/mount|/usr/bin/umount|/usr/bin/pkexec|/usr/bin/fusermount|/usr/bin/fusermount3|/usr/lib|/usr/libexec|/usr/bin/crontab|/usr/bin/ksu|/usr/bin/at|/usr/bin/chage|/usr/bin/expiry|/usr/bin/write|/usr/bin/wall|/usr/bin/userhelper|/usr/bin/grub2-set-bootflag|/usr/bin/pam_timestamp_check|/usr/bin/unix_chkpwd|/usr/bin/vmware-user-suid-wrapper|/usr/sbin/unix_chkpwd|/usr/sbin/pam_timestamp_check|/usr/sbin/mount.nfs|/usr/sbin/mount.cifs|/usr/sbin/grub2-set-bootflag|/bin/su|/bin/mount|/bin/umount|/bin/ping'
  suid_other="$(find / -xdev -perm -4000 -type f 2>/dev/null | grep -Ev "$KNOWN_SUID" | grep -vE '/var/lib/(containers|docker)/|/\.local/share/containers/' | head -40)"
  if [ -n "$suid_other" ]; then add_finding "Uprawnienia" "Nietypowe binarki SUID" "WARN" "$suid_other" "Przejrzyj - nietypowe SUID moga sluzyc eskalacji. Porownaj z GTFOBins." "" "T1548.001"
  else add_finding "Uprawnienia" "Binarki SUID" "OK" "Tylko znane, standardowe." ; fi
  # SUID w lokalizacjach uzytkownika - zawsze podejrzane
  suid_bad="$(find /home /tmp /var/tmp /dev/shm -xdev -perm -4000 -type f 2>/dev/null | head -20)"
  [ -n "$suid_bad" ] && add_finding "Uprawnienia" "SUID w lokalizacji zapisywalnej/domowej" "CRIT" "$suid_bad" "SUID w /home,/tmp itp. to silny sygnal eskalacji/backdoora. Zweryfikuj natychmiast." "" "T1548.001"
fi
# World-writable katalogi bez sticky bit
if [ "$DO_FULL" = "1" ]; then
  ww="$(find / -xdev -type d -perm -0002 ! -perm -1000 2>/dev/null | head -20)"
  [ -n "$ww" ] && add_finding "Uprawnienia" "Katalogi world-writable bez sticky bit" "WARN" "$ww" "Ustaw sticky bit (chmod +t) lub ogranicz zapis - ryzyko podmiany plikow."
  wwf="$(find / -xdev -type f -perm -0002 ! -path '/proc/*' ! -path '/sys/*' 2>/dev/null | head -20)"
  [ -n "$wwf" ] && add_finding "Uprawnienia" "Pliki world-writable" "WARN" "$wwf" "Zweryfikuj - kazdy moze je modyfikowac."
fi
# Zapisywalne katalogi w PATH (dla WSZYSTKICH - bit zapisu 'inni')
# Uwaga: rozwiazujemy dowiazania (np. /bin -> /usr/bin na Fedorze), bo symlink
# zawsze pokazuje lrwxrwxrwx i dawal falszywe alarmy. Sprawdzamy realna cyfre
# oktalna praw 'inni' (bit 2 = zapis), nie poleganie na -w (root ma -w wszedzie).
pw=""
IFS=':' read -ra PATHS <<< "$PATH"
for d in "${PATHS[@]}"; do
  [ -d "$d" ] || continue
  real="$(readlink -f "$d" 2>/dev/null)"; [ -z "$real" ] && real="$d"
  mode="$(stat -c '%a' "$real" 2>/dev/null)"
  [ -z "$mode" ] && continue
  other="${mode: -1}"   # ostatnia cyfra oktalna = prawa dla 'inni'
  case "$other" in 2|3|6|7) pw="$pw$real"$'\n' ;; esac
done
pw="$(printf '%s' "$pw" | grep -v '^$' | sort -u)"
[ -n "$pw" ] && add_finding "Uprawnienia" "Zapisywalne katalogi w PATH" "WARN" "$pw" "Katalog z PATH zapisywalny przez wszystkich - ryzyko podmiany binarek. Popraw: chmod o-w <katalog>." "" "T1574.007"

# =====================================================================
# 11. HARDENING JADRA (sysctl)
# =====================================================================
head_sec "Hardening jadra (sysctl)"
chk_sysctl() { # nazwa  oczekiwana  etykieta  zalecenie
  local key="$1" want="$2" label="$3" rec="$4" cur
  cur="$(sysctl -n "$key" 2>/dev/null)"
  [ -z "$cur" ] && return
  if [ "$cur" = "$want" ]; then add_finding "Jadro" "$label" "OK" "$key = $cur"
  else add_finding "Jadro" "$label" "WARN" "$key = $cur (zalecane: $want)" "$rec" "sysctl -w $key=$want  # trwale: /etc/sysctl.d/" ; fi
}
# Wariant dla parametrow monotonicznych: wartosc >= minimum jest OK
# (np. kptr_restrict czy unprivileged_bpf_disabled, gdzie 2 jest mocniejsze niz 1).
chk_sysctl_ge() { # nazwa  minimum  etykieta  zalecenie
  local key="$1" min="$2" label="$3" rec="$4" cur
  cur="$(sysctl -n "$key" 2>/dev/null)"
  [ -z "$cur" ] && return
  if [ "$cur" -ge "$min" ] 2>/dev/null; then add_finding "Jadro" "$label" "OK" "$key = $cur"
  else add_finding "Jadro" "$label" "WARN" "$key = $cur (zalecane >= $min)" "$rec" "sysctl -w $key=$min  # trwale: /etc/sysctl.d/" ; fi
}
chk_sysctl kernel.randomize_va_space 2 "ASLR (losowanie pamieci)" "Ustaw 2 (pelny ASLR)."
chk_sysctl_ge kernel.kptr_restrict 1 "Ukrywanie adresow jadra (kptr_restrict)" "Ustaw 1 lub 2."
chk_sysctl kernel.dmesg_restrict 1 "Ograniczenie dmesg" "Ustaw 1 (ukryj logi jadra przed uzytkownikami)."
chk_sysctl_ge kernel.yama.ptrace_scope 1 "Ograniczenie ptrace (Yama)" "Ustaw 1 - utrudnia wstrzykiwanie do procesow."
chk_sysctl net.ipv4.conf.all.rp_filter 1 "Filtr sciezki zwrotnej (anti-spoof)" "Ustaw 1."
chk_sysctl net.ipv4.conf.all.accept_redirects 0 "Ignorowanie ICMP redirect" "Ustaw 0."
chk_sysctl net.ipv4.conf.all.send_redirects 0 "Nie wysylaj ICMP redirect" "Ustaw 0."
chk_sysctl net.ipv4.tcp_syncookies 1 "Ochrona SYN flood (syncookies)" "Ustaw 1."
chk_sysctl net.ipv4.conf.all.accept_source_route 0 "Odrzucanie source routing" "Ustaw 0."
chk_sysctl net.ipv4.icmp_echo_ignore_broadcasts 1 "Ignorowanie ping broadcast" "Ustaw 1."
chk_sysctl net.ipv4.conf.all.log_martians 1 "Logowanie pakietow martian" "Ustaw 1."
chk_sysctl fs.protected_hardlinks 1 "Ochrona twardych dowiazan" "Ustaw 1."
chk_sysctl fs.protected_symlinks 1 "Ochrona dowiazan symbolicznych" "Ustaw 1."
chk_sysctl fs.suid_dumpable 0 "Zrzuty pamieci programow SUID" "Ustaw 0 - inaczej wyciek danych z pamieci."
chk_sysctl kernel.sysrq 0 "Klawisz magic SysRq" "Ustaw 0 (lub 4) - ogranicza niebezpieczne skroty jadra."
chk_sysctl_ge kernel.unprivileged_bpf_disabled 1 "Nieuprzywilejowany BPF" "Ustaw 1 lub 2 (2 = mocniejsze) - ogranicza wektor eskalacji w jadrze." "T1068"
chk_sysctl net.core.bpf_jit_harden 2 "Hartowanie BPF JIT" "Ustaw 2."
chk_sysctl kernel.kexec_load_disabled 1 "Blokada kexec" "Ustaw 1 - utrudnia podmiane jadra w locie."
chk_sysctl_ge kernel.perf_event_paranoid 2 "Ograniczenie perf_event" "Ustaw 2 lub wiecej."
chk_sysctl kernel.unprivileged_userns_clone 0 "Nieuprzywilejowane przestrzenie nazw uzytkownika" "Rozwaz 0 na serwerze (czesty wektor eskalacji); na desktopie moze byc potrzebne."

# Kernel lockdown
if [ -r /sys/kernel/security/lockdown ]; then
  lck="$(cat /sys/kernel/security/lockdown 2>/dev/null)"
  case "$lck" in
    *'[none]'*) add_finding "Jadro" "Kernel lockdown" "INFO" "Tryb: none (wylaczony)." "Lockdown (integrity/confidentiality) ogranicza modyfikacje jadra - wymaga zwykle Secure Boot." ;;
    *'[integrity]'*|*'[confidentiality]'*) add_finding "Jadro" "Kernel lockdown" "OK" "Aktywny: $lck" ;;
  esac
fi
# modules_disabled - czy mozna jeszcze ladowac moduly
md="$(sysctl -n kernel.modules_disabled 2>/dev/null)"
[ "$md" = "1" ] && add_finding "Jadro" "Ladowanie modulow jadra" "OK" "kernel.modules_disabled=1 (zablokowane po starcie)." ""

# =====================================================================
# 12. MONTOWANIA / PLIKI TYMCZASOWE
# =====================================================================
head_sec "Montowania i /tmp"
for mp in /tmp /var/tmp /dev/shm /home; do
  opts="$(findmnt -n -o OPTIONS "$mp" 2>/dev/null | head -1)"
  [ -z "$opts" ] && continue
  miss=""
  case "$opts" in *noexec*) ;; *) miss="$miss noexec" ;; esac
  case "$opts" in *nosuid*) ;; *) miss="$miss nosuid" ;; esac
  case "$opts" in *nodev*) ;; *) miss="$miss nodev" ;; esac
  if [ -n "$miss" ]; then add_finding "Montowanie" "Opcje montowania $mp" "WARN" "Brak opcji:$miss (aktualne: $opts)" "Dodaj$miss w /etc/fstab dla $mp - utrudnia uruchamianie malware z tych lokalizacji." "" "CIS"
  else add_finding "Montowanie" "Opcje montowania $mp" "OK" "noexec,nosuid,nodev obecne." ; fi
done
# Pliki wykonywalne w /tmp i /dev/shm
if [ "$DO_STANDARD" = "1" ]; then
  texe="$(find /tmp /var/tmp /dev/shm -xdev -type f -perm -u+x 2>/dev/null | head -20)"
  [ -n "$texe" ] && add_finding "Montowanie" "Pliki wykonywalne w /tmp /dev/shm" "WARN" "$texe" "Nietypowe - malware czesto dziala z tych katalogow. Zweryfikuj."
fi

# =====================================================================
# 13. FORENSIC (logowania, nieudane, nowe pliki)
# =====================================================================
if [ "$DO_FULL" = "1" ]; then
head_sec "Artefakty forensic"
# Ostatnie logowania
if have last; then
  ll="$(last -n 10 -a 2>/dev/null | head -10)"
  [ -n "$ll" ] && add_finding "Forensic" "Ostatnie logowania" "INFO" "$ll" "Sprawdz, czy wszystkie logowania (zwl. z nietypowych adresow) sa Twoje."
fi
# Nieudane logowania
if [ "$IS_ROOT" = "1" ]; then
  fails=""
  if have lastb; then fails="$(lastb -n 20 2>/dev/null | grep -v '^$' | head -20)"; fi
  if [ -z "$fails" ] && have journalctl; then fails="$(journalctl _SYSTEMD_UNIT=sshd.service --since '-7 days' 2>/dev/null | grep -ci 'Failed password' )"; [ -n "$fails" ] && fails="Nieudanych logowan SSH (7 dni): $fails"; fi
  if [ -n "$fails" ]; then
    cnt="$(printf '%s' "$fails" | wc -l)"
    st="INFO"; [ "$cnt" -ge 20 ] 2>/dev/null && st="WARN"
    add_finding "Forensic" "Nieudane logowania" "$st" "$fails" "Duza liczba nieudanych logowan moze wskazywac brute force." "" "T1110"
  fi
fi
# Nowe pliki wykonywalne (14 dni) w lokalizacjach uzytkownika
newexe="$(find /home /tmp /var/tmp /dev/shm /opt -xdev -type f -perm -u+x -mtime -14 2>/dev/null | head -25)"
[ -n "$newexe" ] && add_finding "Forensic" "Nowe pliki wykonywalne (14 dni)" "WARN" "$newexe" "Zweryfikuj nowe binarki/skrypty. Sprawdz hash: sha256sum <plik> i w VirusTotal."
# Ostatnio modyfikowane binarki systemowe
sysmod="$(find /usr/bin /usr/sbin /bin /sbin -xdev -type f -mtime -7 2>/dev/null | head -15)"
[ -n "$sysmod" ] && add_finding "Forensic" "Ostatnio zmienione binarki systemowe (7 dni)" "WARN" "$sysmod" "Zmiana plikow systemowych poza aktualizacja jest podejrzana. Zweryfikuj (rpm -Va / debsums)."
# Weryfikacja integralnosci pakietow
if have rpm; then
  rv="$(rpm -Va 2>/dev/null | grep -E '^..5' | grep -vE '/etc/|\.conf|c /' | head -15)"
  [ -n "$rv" ] && add_finding "Forensic" "Pliki pakietow ze zmieniona suma (rpm -Va)" "WARN" "$rv" "Zmienione pliki binarne pakietow moga oznaczac modyfikacje. Zweryfikuj."
elif have debsums; then
  dv="$(debsums -c 2>/dev/null | head -15)"
  [ -n "$dv" ] && add_finding "Forensic" "Pliki pakietow ze zmieniona suma (debsums)" "WARN" "$dv" "Zweryfikuj zmienione pliki pakietow."
fi
fi

# =====================================================================
# 14. SIEC: DNS / hosts / resolv.conf
# =====================================================================
head_sec "Siec: DNS i hosts"
if [ -r /etc/hosts ]; then
  hl="$(grep -vE '^\s*#|^\s*$' /etc/hosts 2>/dev/null | grep -vE '^\s*(127\.0\.0\.1|::1|127\.0\.1\.1)\s' | head -20)"
  if [ -n "$hl" ]; then add_finding "Siec" "Niestandardowe wpisy /etc/hosts" "WARN" "$hl" "Zweryfikuj - malware przekierowuje tu domeny (banki) lub blokuje serwery aktualizacji." "" "T1565.001"
  else add_finding "Siec" "Plik /etc/hosts" "OK" "Brak niestandardowych wpisow." ; fi
fi
if [ -r /etc/resolv.conf ]; then
  dns="$(grep -E '^nameserver' /etc/resolv.conf 2>/dev/null | awk '{print $2}' | tr '\n' ' ')"
  add_finding "Siec" "Serwery DNS" "INFO" "$dns" "Sprawdz, czy to oczekiwane serwery (podmiana DNS to typowy MitM)."
fi

# =====================================================================
# 15. AUDITD / LOGOWANIE
# =====================================================================
head_sec "Audyt systemu"
if have systemctl && systemctl is-active auditd >/dev/null 2>&1; then
  add_finding "Logowanie" "auditd" "OK" "Aktywny." ""
elif have auditctl; then
  add_finding "Logowanie" "auditd" "WARN" "Zainstalowany, ale nieaktywny." "Wlacz: systemctl enable --now auditd." "systemctl enable --now auditd"
else
  add_finding "Logowanie" "auditd" "INFO" "Nie zainstalowany." "Rozwaz auditd dla rejestrowania zdarzen bezpieczenstwa (Fedora: audit, Kali: auditd)."
fi

# =====================================================================
# 16. DOCKER / KONTENERY
# =====================================================================
if have docker; then
  head_sec "Docker"
  # Gniazdo dockera dostepne dla nie-roota = eskalacja do roota
  if [ -S /var/run/docker.sock ]; then
    perm="$(stat -c '%A %G' /var/run/docker.sock 2>/dev/null)"
    add_finding "Kontenery" "Gniazdo Docker (docker.sock)" "WARN" "Uprawnienia: $perm" "Czlonkostwo w grupie 'docker' = faktyczny root. Ogranicz, kto do niej nalezy." "" "T1611"
  fi
  # Kontenery uprzywilejowane
  if [ "$IS_ROOT" = "1" ]; then
    priv="$(docker ps --quiet 2>/dev/null | while read -r id; do docker inspect --format '{{.Name}} privileged={{.HostConfig.Privileged}}' "$id" 2>/dev/null; done | grep 'privileged=true')"
    [ -n "$priv" ] && add_finding "Kontenery" "Kontenery uprzywilejowane" "WARN" "$priv" "Kontenery --privileged maja niemal pelny dostep do hosta. Zweryfikuj."
  fi
fi

# =====================================================================
# 17. MAGAZYN ZAUFANIA (CA)
# =====================================================================
if [ "$DO_FULL" = "1" ]; then
head_sec "Certyfikaty CA"
castore=""
[ -d /etc/pki/ca-trust/source/anchors ] && castore="/etc/pki/ca-trust/source/anchors"       # Fedora
[ -d /usr/local/share/ca-certificates ] && castore="$castore /usr/local/share/ca-certificates" # Debian/Kali
cafound=""
for cs in $castore; do
  [ -d "$cs" ] || continue
  f="$(find "$cs" -type f \( -name '*.crt' -o -name '*.pem' \) 2>/dev/null)"
  [ -n "$f" ] && cafound="$cafound$f"$'\n'
done
if [ -n "$cafound" ]; then add_finding "Certyfikaty" "Lokalnie dodane certyfikaty CA" "WARN" "$cafound" "Dodany root CA pozwala przechwytywac HTTPS. Jesli nie dodawales ich sam - zbadaj i usun." "" "T1553.004"
else add_finding "Certyfikaty" "Lokalne CA" "OK" "Brak recznie dodanych certyfikatow CA." ; fi
fi

# =====================================================================

# =====================================================================
# 18. ROZRUCH: Secure Boot / TPM / GRUB / /boot
# =====================================================================
head_sec "Rozruch (Secure Boot / TPM / GRUB)"
# Secure Boot
if have mokutil; then
  if mokutil --sb-state 2>/dev/null | grep -qi 'enabled'; then add_finding "Rozruch" "Secure Boot" "OK" "Wlaczony."
  else add_finding "Rozruch" "Secure Boot" "WARN" "Wylaczony." "Wlacz Secure Boot w UEFI - blokuje niepodpisany kod rozruchowy." ; fi
elif [ -d /sys/firmware/efi ]; then
  sbvar="$(od -An -t u1 /sys/firmware/efi/efivars/SecureBoot-* 2>/dev/null | awk '{print $NF}')"
  [ "$sbvar" = "1" ] && add_finding "Rozruch" "Secure Boot" "OK" "Wlaczony (wg efivars)." || add_finding "Rozruch" "Secure Boot" "INFO" "Nie potwierdzono (brak mokutil)." "Zainstaluj mokutil, aby sprawdzic Secure Boot."
else
  add_finding "Rozruch" "Secure Boot" "INFO" "System nie uruchomiony w trybie UEFI (BIOS/Legacy)." ""
fi
# TPM
if [ -e /dev/tpm0 ] || [ -d /sys/class/tpm/tpm0 ]; then
  ver="$(cat /sys/class/tpm/tpm0/tpm_version_major 2>/dev/null)"
  add_finding "Rozruch" "Modul TPM" "OK" "Wykryty (/dev/tpm0${ver:+, wersja $ver})." ""
else
  add_finding "Rozruch" "Modul TPM" "INFO" "Nie wykryto TPM." "Bez TPM slabsza ochrona kluczy (LUKS/measured boot)."
fi
# GRUB - haslo i uprawnienia
if [ "$IS_ROOT" = "1" ]; then
  for gc in /boot/grub2/grub.cfg /boot/grub/grub.cfg; do
    [ -f "$gc" ] || continue
    if grep -q 'password_pbkdf2\|password ' "$gc" 2>/dev/null; then add_finding "Rozruch" "Haslo GRUB" "OK" "Ustawione (ochrona edycji wpisow rozruchowych)."
    else add_finding "Rozruch" "Haslo GRUB" "INFO" "Brak hasla GRUB." "Rozwaz haslo GRUB - blokuje edycje parametrow jadra (np. init=/bin/bash) przy fizycznym dostepie."; fi
    break
  done
fi
# Uprawnienia /boot
bootperm="$(stat -c '%a' /boot 2>/dev/null)"
[ -n "$bootperm" ] && case "$bootperm" in 700|750|755|555) : ;; *) add_finding "Rozruch" "Uprawnienia /boot" "INFO" "/boot ma prawa $bootperm" "Rozwaz ograniczenie dostepu do /boot." ;; esac

# =====================================================================
# 19. MODULY JADRA
# =====================================================================
head_sec "Moduly jadra"
if have lsmod; then
  modcount="$(lsmod 2>/dev/null | tail -n +2 | wc -l)"
  add_finding "Jadro" "Zaladowane moduly" "INFO" "Liczba zaladowanych modulow: $modcount" "Przejrzyj nietypowe moduly: lsmod."
fi
# modprobe install= (moze uruchamiac polecenia zamiast ladowac modul)
modtrick="$(grep -rEh '^\s*install\s+\S+\s+(/bin/|/usr/bin/|curl|wget|sh\b|bash\b)' /etc/modprobe.d/ /lib/modprobe.d/ /usr/lib/modprobe.d/ 2>/dev/null | grep -v '/bin/true\|/bin/false' | head -10)"
[ -n "$modtrick" ] && add_finding "Jadro" "Podejrzane 'install' w modprobe.d" "CRIT" "$modtrick" "Dyrektywa install moze uruchamiac polecenia przy ladowaniu modulu - technika persystencji." "" "T1547.006"
# modules-load.d - co jest ladowane na starcie
mll="$(grep -rhvE '^\s*#|^\s*$' /etc/modules-load.d/ /usr/lib/modules-load.d/ 2>/dev/null | sort -u | tr '\n' ' ')"
[ -n "$mll" ] && add_finding "Jadro" "Moduly ladowane przy starcie (modules-load.d)" "INFO" "$mll" "Sprawdz, czy wszystkie sa potrzebne."
# Rzadkie/niebezpieczne moduly obecne
for m in usb_storage firewire_core cramfs freevxfs jffs2 hfs hfsplus udf dccp sctp rds tipc; do
  lsmod 2>/dev/null | grep -qw "$m" && add_finding "Jadro" "Zaladowany modul: $m" "INFO" "Modul $m jest zaladowany." "Jesli nieuzywany, rozwaz zablokowanie (blacklist) - zmniejsza powierzchnie ataku."
done

# =====================================================================
# 20. PAM
# =====================================================================
head_sec "PAM (uwierzytelnianie)"
if [ -d /etc/pam.d ]; then
  # nullok = dopuszczenie pustych hasel
  nullok="$(grep -rEl 'nullok' /etc/pam.d/ 2>/dev/null | head -10)"
  [ -n "$nullok" ] && add_finding "PAM" "Dozwolone puste hasla (nullok)" "WARN" "$nullok" "Usun 'nullok' - dopuszcza logowanie bez hasla." "" "T1078"
  # pam_exec - uruchamianie zewnetrznych skryptow przy logowaniu
  pamexec="$(grep -rEl 'pam_exec' /etc/pam.d/ 2>/dev/null | head -10)"
  [ -n "$pamexec" ] && add_finding "PAM" "pam_exec w konfiguracji" "WARN" "$pamexec" "pam_exec uruchamia zewnetrzne polecenia przy logowaniu - zweryfikuj skrypt (mozliwa persystencja)." "" "T1556.003"
  # Moduly .so spoza standardowych lokalizacji
  pamso="$(grep -rhoE '/[^ ]+\.so' /etc/pam.d/ 2>/dev/null | sort -u | grep -vE '^/(lib|lib64|usr/lib|usr/lib64)/' | head -10)"
  [ -n "$pamso" ] && add_finding "PAM" "Moduly PAM spoza standardowych sciezek" "CRIT" "$pamso" "Modul PAM z nietypowej lokalizacji moze byc backdoorem kradnacym hasla. Zweryfikuj." "" "T1556.003"
  [ -z "$nullok$pamexec$pamso" ] && add_finding "PAM" "Konfiguracja PAM" "OK" "Brak typowych sygnalow ryzyka (nullok/pam_exec/obce moduly)."
fi

# =====================================================================
# 21. CAPABILITIES PLIKOW
# =====================================================================
if [ "$DO_STANDARD" = "1" ] && have getcap; then
  head_sec "Capabilities plikow"
  # Przeszukaj typowe katalogi (pelny skan dysku tylko w trybie pelnym)
  if [ "$DO_FULL" = "1" ]; then capscan="$(getcap -r / 2>/dev/null | head -60)"
  else capscan="$(getcap -r /usr /bin /sbin /opt 2>/dev/null | head -60)"; fi
  capbad="$(printf '%s\n' "$capscan" | grep -Ei 'cap_setuid|cap_setgid|cap_dac_override|cap_dac_read_search|cap_sys_admin|cap_sys_ptrace|cap_sys_module|cap_net_admin|cap_sys_rawio|cap_fowner|cap_chown' )"
  if [ -n "$capbad" ]; then add_finding "Uprawnienia" "Pliki z niebezpiecznymi capabilities" "WARN" "$capbad" "Capabilities jak cap_setuid/cap_sys_admin moga sluzyc eskalacji. Zweryfikuj (porownaj z GTFOBins)." "" "T1548"
  else add_finding "Uprawnienia" "Capabilities plikow" "OK" "Brak plikow z niebezpiecznymi capabilities." ; fi
fi

# =====================================================================
# 22. ROOTKITY (heurystyka)
# =====================================================================
if [ "$DO_STANDARD" = "1" ]; then
head_sec "Wykrywanie rootkitow (heurystyka)"
# Ukryte procesy: PID w /proc, ktorego nie widzi ps
if have ps; then
  ps_pids="$(ps -eo pid= 2>/dev/null | tr -d ' ' | sort -n)"
  proc_pids="$(ls -d /proc/[0-9]* 2>/dev/null | sed 's#/proc/##' | sort -n)"
  hidden="$(comm -13 <(printf '%s\n' "$ps_pids") <(printf '%s\n' "$proc_pids") 2>/dev/null)"
  # odfiltruj PID-y, ktore powstaly/zniknely w trakcie (kernel threads itp.) - pokaz tylko z czytelnym exe
  realhidden=""
  for hp in $hidden; do
    [ "$hp" = "$$" ] && continue
    if [ -r "/proc/$hp/cmdline" ] && [ -e "/proc/$hp/exe" ]; then
      ex="$(readlink -f /proc/$hp/exe 2>/dev/null)"
      [ -n "$ex" ] && realhidden="$realhidden$hp -> $ex"$'\n'
    fi
  done
  if [ -n "$realhidden" ]; then add_finding "Rootkity" "Mozliwe ukryte procesy (widoczne w /proc, nie w ps)" "CRIT" "$realhidden" "Proces widoczny w /proc, ale ukryty przed ps, to klasyczny objaw rootkita. Zbadaj natychmiast." "" "T1014"
  else add_finding "Rootkity" "Ukryte procesy" "OK" "ps zgodne z /proc." ; fi
fi
# Znane sciezki/pliki rootkitow
rkpaths=""
for p in /dev/.lib /dev/.hiddenlib /usr/lib/.fx /etc/rc.d/init.d/rc.modules /tmp/.ICE-unix/.X11 /usr/bin/..2 /lib/libc.so.bak /etc/ld.so.preload.bak; do
  [ -e "$p" ] && rkpaths="$rkpaths$p"$'\n'
done
[ -n "$rkpaths" ] && add_finding "Rootkity" "Znane sciezki powiazane z rootkitami" "CRIT" "$rkpaths" "Zweryfikuj te pliki - pasuja do znanych rootkitow." "" "T1014"
# Narzedzia skanujace
if have rkhunter; then add_finding "Rootkity" "rkhunter" "INFO" "Zainstalowany." "Uruchom pelny skan: rkhunter --check (poza tym audytem)."
elif have chkrootkit; then add_finding "Rootkity" "chkrootkit" "INFO" "Zainstalowany." "Uruchom: chkrootkit."
else add_finding "Rootkity" "Skanery rootkitow" "INFO" "Brak rkhunter/chkrootkit." "Rozwaz instalacje do glebszej weryfikacji."; fi
fi

# =====================================================================
# 23. ROZSZERZONE KONTA (duplikaty UID, umask, su, securetty)
# =====================================================================
head_sec "Konta - dodatkowe testy"
# Duplikaty UID
dupuid="$(awk -F: '{print $3}' /etc/passwd 2>/dev/null | sort | uniq -d | tr '\n' ' ')"
[ -n "$dupuid" ] && add_finding "Konta" "Zduplikowane UID" "WARN" "UID wspoldzielone przez wiele kont: $dupuid" "Kazde konto powinno miec unikalny UID."
# Ograniczenie su do grupy wheel
if [ -f /etc/pam.d/su ]; then
  if grep -qE '^\s*auth\s+required\s+pam_wheel\.so' /etc/pam.d/su 2>/dev/null; then add_finding "Konta" "Ograniczenie su (pam_wheel)" "OK" "su ograniczone do grupy wheel."
  else add_finding "Konta" "Ograniczenie su" "INFO" "su nie jest ograniczone do grupy wheel." "Rozwaz pam_wheel.so, aby tylko wybrani uzytkownicy mogli uzywac su."; fi
fi
# umask w profilach
umaskdef="$(grep -rhE '^\s*umask' /etc/profile /etc/bashrc /etc/login.defs 2>/dev/null | grep -oE '0?[0-7]{3}' | head -1)"
[ -n "$umaskdef" ] && case "$umaskdef" in 022|027|077|0022|0027|0077) add_finding "Konta" "Domyslny umask" "OK" "umask=$umaskdef" ;; *) add_finding "Konta" "Domyslny umask" "INFO" "umask=$umaskdef" "Zalecany 027 lub 077 dla nowych plikow." ;; esac
# Uspione/nieuzywane konta (lastlog)
if have lastlog && [ "$IS_ROOT" = "1" ]; then
  never="$(lastlog 2>/dev/null | grep -i 'Never logged in' | awk '{print $1}' | grep -vE '^(root|daemon|bin|sys|sync|games|man|lp|mail|news|uucp|proxy|www-data|backup|list|irc|gnats|nobody|systemd.*|_.*|messagebus|sshd|chrony|polkitd|dbus|rtkit|avahi|colord|geoclue)$' | head -15 | tr '\n' ' ')"
  [ -n "$never" ] && add_finding "Konta" "Konta uzytkownikow bez logowania" "INFO" "$never" "Konta nigdy nieuzywane warto zablokowac (passwd -l) lub usunac."
fi

# =====================================================================
# 24. SSH - klucze i uprawnienia
# =====================================================================
head_sec "SSH - klucze"
# Uprawnienia kluczy hosta
badhostkey=""
for k in /etc/ssh/ssh_host_*_key; do
  [ -f "$k" ] || continue
  perm="$(stat -c '%a' "$k" 2>/dev/null)"
  case "$perm" in 600|640|400) : ;; *) badhostkey="$badhostkey$k ($perm)"$'\n' ;; esac
done
[ -n "$badhostkey" ] && add_finding "SSH" "Uprawnienia kluczy hosta" "WARN" "$badhostkey" "Klucze prywatne hosta powinny miec 600. Popraw: chmod 600."
# authorized_keys wszystkich uzytkownikow
if [ "$IS_ROOT" = "1" ]; then
  akinfo=""
  while IFS=: read -r user _ uid _ _ home _; do
    [ "$uid" -ge 1000 ] 2>/dev/null || [ "$uid" = "0" ] || continue
    ak="$home/.ssh/authorized_keys"
    if [ -f "$ak" ]; then
      n="$(grep -cE '^(ssh-|ecdsa-|sk-)' "$ak" 2>/dev/null)"
      perm="$(stat -c '%a' "$ak" 2>/dev/null)"
      akinfo="$akinfo$user: $n kluczy (prawa $perm)"$'\n'
      # klucze z command= lub nietypowymi opcjami forwardingu
      grep -qE 'no-pty|command=|permitopen' "$ak" 2>/dev/null || true
    fi
  done < /etc/passwd
  [ -n "$akinfo" ] && add_finding "SSH" "Klucze authorized_keys uzytkownikow" "INFO" "$akinfo" "Zweryfikuj, czy wszystkie klucze sa Twoje - obcy klucz = trwaly dostep atakujacego." "" "T1098.004"
fi

# =====================================================================
# 25. ROZSZERZONA SIEC (interfejsy, trasy, resolved)
# =====================================================================
head_sec "Siec - dodatkowe testy"
# Interfejsy w trybie promiscuous (mozliwy sniffing)
if have ip; then
  promisc="$(ip -o link show 2>/dev/null | grep -i promisc | awk -F': ' '{print $2}' | awk '{print $1}' | tr '\n' ' ')"
  [ -n "$promisc" ] && add_finding "Siec" "Interfejsy w trybie promiscuous" "WARN" "$promisc" "Tryb promiscuous moze oznaczac sniffing ruchu. Zweryfikuj (czasem ustawiany przez wirtualizacje/kontenery)." "" "T1040"
  # Przekazywanie IP (host jako router - nietypowe na desktopie)
  ipf="$(sysctl -n net.ipv4.ip_forward 2>/dev/null)"
  [ "$ipf" = "1" ] && add_finding "Siec" "Przekazywanie IP (ip_forward)" "INFO" "net.ipv4.ip_forward=1" "Host przekazuje pakiety jak router. Jesli to nie VM/kontener/VPN, wylacz (sysctl net.ipv4.ip_forward=0)."
fi

# =====================================================================
# 26. SYNCHRONIZACJA CZASU
# =====================================================================
head_sec "Czas (NTP)"
if systemctl is-active chronyd >/dev/null 2>&1 || systemctl is-active chrony >/dev/null 2>&1; then add_finding "Czas" "Synchronizacja czasu" "OK" "chrony aktywny." ""
elif systemctl is-active systemd-timesyncd >/dev/null 2>&1; then add_finding "Czas" "Synchronizacja czasu" "OK" "systemd-timesyncd aktywny." ""
elif systemctl is-active ntpd >/dev/null 2>&1; then add_finding "Czas" "Synchronizacja czasu" "OK" "ntpd aktywny." ""
else add_finding "Czas" "Synchronizacja czasu" "WARN" "Brak aktywnej uslugi NTP." "Wlacz chrony/timesyncd - zly czas psuje walidacje certyfikatow i korelacje logow." ; fi

# =====================================================================
# 27. INTEGRALNOSC PLIKOW (AIDE)
# =====================================================================
head_sec "Integralnosc plikow"
if have aide; then
  if [ -f /var/lib/aide/aide.db.gz ] || [ -f /var/lib/aide/aide.db ]; then add_finding "Integralnosc" "AIDE" "OK" "Zainstalowany, baza istnieje." "Regularnie: aide --check."
  else add_finding "Integralnosc" "AIDE" "WARN" "Zainstalowany, ale brak bazy." "Zainicjuj baze: aide --init."; fi
else
  add_finding "Integralnosc" "AIDE" "INFO" "Brak AIDE." "Rozwaz AIDE/Tripwire do wykrywania zmian w plikach systemowych."
fi

# =====================================================================
# 28. ANALIZA LOGOW (journalctl / ausearch)
# =====================================================================
if [ "$DO_FULL" = "1" ] && [ "$IS_ROOT" = "1" ]; then
head_sec "Analiza logow (7 dni)"
if have journalctl; then
  # Nieudane sudo
  sudofail="$(journalctl --since '-7 days' 2>/dev/null | grep -ci 'authentication failure.*sudo\|sudo.*incorrect password' || true)"
  [ "${sudofail:-0}" -gt 0 ] 2>/dev/null && add_finding "Logi" "Nieudane proby sudo (7 dni)" "INFO" "Liczba: $sudofail" "Sprawdz, kto probowal eskalowac uprawnienia." "" "T1548.003"
  # Nowe konta
  useradd="$(journalctl --since '-7 days' 2>/dev/null | grep -ci 'new user\|useradd' || true)"
  [ "${useradd:-0}" -gt 0 ] 2>/dev/null && add_finding "Logi" "Zdarzenia tworzenia kont (7 dni)" "WARN" "Liczba: $useradd" "Zweryfikuj, czy kazde nowe konto jest zamierzone." "" "T1136.001"
  # Ladowanie modulow / segfaulty
  segf="$(journalctl --since '-7 days' 2>/dev/null | grep -ci 'segfault' || true)"
  [ "${segf:-0}" -gt 5 ] 2>/dev/null && add_finding "Logi" "Liczne segfaulty (7 dni)" "INFO" "Liczba: $segf" "Duzo awarii procesow moze wskazywac na proby exploitacji."
fi
if have ausearch; then
  aud="$(ausearch -m avc -ts recent 2>/dev/null | grep -c 'denied' || true)"
  [ "${aud:-0}" -gt 0 ] 2>/dev/null && add_finding "Logi" "Odmowy SELinux (AVC) ostatnio" "INFO" "Liczba: $aud" "Przejrzyj: ausearch -m avc. Czasem wskazuja na blednie dzialajace aplikacje lub proby naruszen."
fi
fi

# =====================================================================
# 29. ROZSZERZONA PERSYSTENCJA (at, udev)
# =====================================================================
head_sec "Persystencja - dodatkowe"
# Zadania at
if have atq; then
  atjobs="$(atq 2>/dev/null | head -10)"
  [ -n "$atjobs" ] && add_finding "Persystencja" "Zaplanowane zadania 'at'" "INFO" "$atjobs" "Zweryfikuj zaplanowane zadania at (atq/at -c)."
fi
# Reguly udev uruchamiajace polecenia
udevbad="$(grep -rEl 'RUN\+?=.*(curl|wget|/tmp/|/dev/shm|bash|sh -c|nc )' /etc/udev/rules.d/ /run/udev/rules.d/ 2>/dev/null | head -10)"
[ -n "$udevbad" ] && add_finding "Persystencja" "Reguly udev uruchamiajace polecenia" "WARN" "$udevbad" "Reguly udev RUN+= moga byc wyzwalane przy podlaczeniu urzadzenia (persystencja). Zweryfikuj." "" "T1547"
# systemd - uslugi uruchamiane jako root z katalogow zapisywalnych przez usera (user units)
userunits="$(find /home/*/.config/systemd/user /root/.config/systemd/user -name '*.service' 2>/dev/null | head -10)"
[ -n "$userunits" ] && add_finding "Persystencja" "Uslugi systemd uzytkownika" "INFO" "$userunits" "Przejrzyj jednostki uzytkownika - rzadziej kontrolowane, moga kryc persystencje."

# =====================================================================
# 30. PODMAN / KONTENERY (Fedora)
# =====================================================================
if have podman; then
  head_sec "Podman"
  prun="$(podman ps --format '{{.Names}} {{.Image}}' 2>/dev/null | head -15)"
  [ -n "$prun" ] && add_finding "Kontenery" "Dzialajace kontenery Podman" "INFO" "$prun" "Przejrzyj uruchomione kontenery."
  if [ "$IS_ROOT" = "1" ]; then
    ppriv="$(podman ps -q 2>/dev/null | while read -r id; do podman inspect --format '{{.Name}} priv={{.HostConfig.Privileged}}' "$id" 2>/dev/null; done | grep 'priv=true')"
    [ -n "$ppriv" ] && add_finding "Kontenery" "Uprzywilejowane kontenery Podman" "WARN" "$ppriv" "Kontenery --privileged maja szeroki dostep do hosta. Zweryfikuj."
  fi
fi

# =====================================================================
# 31. CORE DUMPS / LIMITY
# =====================================================================
head_sec "Zrzuty pamieci (core dumps)"
corepat="$(sysctl -n kernel.core_pattern 2>/dev/null)"
case "$corepat" in
  \|*|*systemd-coredump*) add_finding "System" "Core dumps" "INFO" "Przekazywane do: $corepat" "Zrzuty pamieci moga zawierac hasla/klucze. W razie potrzeby ogranicz (fs.suid_dumpable=0, limity)." ;;
  *) [ -n "$corepat" ] && add_finding "System" "Core dumps" "INFO" "Wzorzec: $corepat" "" ;;
esac
# Limit core w limits.conf
if grep -rqE '^\s*\*\s+hard\s+core\s+0' /etc/security/limits.conf /etc/security/limits.d/ 2>/dev/null; then
  add_finding "System" "Limit core dump (limits.conf)" "OK" "Twardy limit core=0 ustawiony." ""
else
  add_finding "System" "Limit core dump" "INFO" "Brak twardego limitu core=0." "Rozwaz '* hard core 0' w limits.conf, by nie zapisywac zrzutow pamieci."
fi
# PODSUMOWANIE + WSKAZNIK ZAGROZENIA
# =====================================================================
head_sec "PODSUMOWANIE"
while IFS="$US" read -r cat check status detail rec ref _; do
  [ -z "$status" ] && continue
  color="$C_GRY"; mark="  "
  case "$status" in OK) color="$C_GRN";; WARN) color="$C_YEL";; CRIT) color="$C_RED"; mark=">>";; esac
  printf "  ${color}%s [%-4s] %s / %s${C_RST}\n" "$mark" "$status" "$cat" "$check"
done < "$TMPF"

# Punktacja z limitem WARN per kategoria
PENALTY=0
CATS="$(cut -d"$US" -f1 "$TMPF" | sort -u)"
while IFS= read -r c; do
  [ -z "$c" ] && continue
  cc=$(awk -F"$US" -v k="$c" '$1==k && $3=="CRIT"' "$TMPF" | wc -l)
  cw=$(awk -F"$US" -v k="$c" '$1==k && $3=="WARN"' "$TMPF" | wc -l)
  [ "$cw" -gt 6 ] && cw=6
  PENALTY=$((PENALTY + cc*15 + cw*5))
done <<< "$CATS"
SCORE=$((100 - PENALTY)); [ "$SCORE" -lt 0 ] && SCORE=0

if   [ "$CNT_CRIT" -ge 3 ]; then LVL="KRYTYCZNE"; GCOL="$C_RED"; GHEX="#f85149"
elif [ "$CNT_CRIT" -ge 1 ]; then LVL="WYSOKIE";   GCOL="$C_RED"; GHEX="#f85149"
elif [ "$CNT_WARN" -ge 4 ]; then LVL="SREDNIE";   GCOL="$C_YEL"; GHEX="#d29922"
elif [ "$CNT_WARN" -ge 1 ]; then LVL="NISKIE";    GCOL="$C_YEL"; GHEX="#d29922"
else LVL="MINIMALNE"; GCOL="$C_GRN"; GHEX="#3fb950"; fi
PCT=$((CNT_CRIT*22 + CNT_WARN*4)); [ "$PCT" -gt 100 ] && PCT=100
FILLED=$((PCT/5)); BAR=""
i=0; while [ "$i" -lt 20 ]; do [ "$i" -lt "$FILLED" ] && BAR="$BAR#" || BAR="$BAR-"; i=$((i+1)); done

printf "\n  ${C_WHT}Krytyczne: %s   Ostrzezenia: %s   OK: %s   Wynik: %s/100${C_RST}\n" "$CNT_CRIT" "$CNT_WARN" "$CNT_OK" "$SCORE"
printf "\n  ${C_WHT}WSKAZNIK ZAGROZENIA${C_RST}\n"
printf "  ${GCOL}[%s] %s%%  ->  POZIOM: %s${C_RST}\n" "$BAR" "$PCT" "$LVL"
if [ "$CNT_CRIT" -ge 1 ]; then
  printf "\n  ${C_RED}+%s+${C_RST}\n" "========================================================"
  printf "  ${C_RED}|  !! WYKRYTO KRYTYCZNE ZAGROZENIE - WYMAGANE DZIALANIE !! |${C_RST}\n"
  printf "  ${C_RED}+%s+${C_RST}\n" "========================================================"
fi

# =====================================================================
# POROWNANIE Z POPRZEDNIM RAPORTEM (prosty diff po kategoria|test|status)
# =====================================================================
DIFF_TXT=""
if [ -n "$POROWNAJ" ] && [ -r "$POROWNAJ" ]; then
  head_sec "Porownanie z poprzednim raportem"
  # Wyciagnij z JSON pary "KATEGORIA|TEST=STATUS" (prosty parser grep/sed)
  prevtmp="$(mktemp)"
  grep -oE '"cat":"[^"]*","check":"[^"]*","status":"[^"]*"' "$POROWNAJ" 2>/dev/null | \
    sed -E 's/"cat":"([^"]*)","check":"([^"]*)","status":"([^"]*)"/\1|\2=\3/' > "$prevtmp"
  curtmp="$(mktemp)"
  while IFS="$US" read -r cat check status detail rec ref _; do
    [ -z "$status" ] && continue
    printf '%s|%s=%s\n' "$cat" "$check" "$status" >> "$curtmp"
  done < "$TMPF"
  while IFS= read -r line; do
    key="${line%=*}"; val="${line#*=}"
    prevval="$(grep -F "$key=" "$prevtmp" 2>/dev/null | head -1 | cut -d= -f2)"
    if [ -z "$prevval" ]; then DIFF_TXT="$DIFF_TXT[NOWE] $key = $val"$'\n'
    elif [ "$prevval" != "$val" ]; then DIFF_TXT="$DIFF_TXT[ZMIANA] $key : $prevval -> $val"$'\n'; fi
  done < "$curtmp"
  if [ -n "$DIFF_TXT" ]; then
    printf '%s' "$DIFF_TXT" | while IFS= read -r d; do printf "  ${C_CYAN}%s${C_RST}\n" "$d"; done
    add_finding "Porownanie" "Zmiany od poprzedniego audytu" "INFO" "$DIFF_TXT" "Nowe porty/konta/zadania/procesy warto zbadac."
  else printf "  ${C_GRN}Brak zmian w statusach.${C_RST}\n"; fi
  rm -f "$prevtmp" "$curtmp" 2>/dev/null
fi

# =====================================================================
# EKSPORT JSON
# =====================================================================
json_esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | awk 'BEGIN{ORS="\\n"}{print}' | sed 's/\\n$//'; }
{
  printf '{\n'
  printf '  "generated":"%s",\n' "$(date '+%Y-%m-%d %H:%M:%S')"
  printf '  "host":"%s",\n' "$(hostname 2>/dev/null)"
  printf '  "distro":"%s",\n' "$(json_esc "$DISTRO_NAME")"
  printf '  "root":%s,\n' "$IS_ROOT"
  printf '  "mode":"%s",\n' "$TRYB"
  printf '  "score":%s,\n' "$SCORE"
  printf '  "level":"%s",\n' "$LVL"
  printf '  "crit":%s, "warn":%s, "ok":%s,\n' "$CNT_CRIT" "$CNT_WARN" "$CNT_OK"
  printf '  "findings":[\n'
  first=1
  while IFS="$US" read -r cat check status detail rec ref _; do
    [ -z "$status" ] && continue
    [ "$first" = "0" ] && printf ',\n'
    printf '    {"cat":"%s","check":"%s","status":"%s","detail":"%s","rec":"%s","ref":"%s"}' \
      "$(json_esc "$cat")" "$(json_esc "$check")" "$status" "$(json_esc "$detail")" "$(json_esc "$rec")" "$(json_esc "$ref")"
    first=0
  done < "$TMPF"
  printf '\n  ]\n}\n'
} > "$JSON" 2>/dev/null
printf "\n  ${C_CYAN}Raport JSON: %s${C_RST}\n" "$JSON"

# =====================================================================
# PLIK NAPRAWCZY (do recznego przejrzenia - NIE uruchamia sie sam)
# =====================================================================
if [ -s "$TMPFIX" ]; then
  {
    printf '#!/usr/bin/env bash\n'
    printf '# ============================================================\n'
    printf '#  Naprawa_%s.sh  -  WYGENEROWANO AUTOMATYCZNIE\n' "$STAMP"
    printf '#  Host: %s   Data: %s\n' "$(hostname 2>/dev/null)" "$(date '+%Y-%m-%d %H:%M')"
    printf '# ------------------------------------------------------------\n'
    printf '#  UWAGA: to NIE jest skrypt do bezmyslnego uruchomienia.\n'
    printf '#  Audytor tylko CZYTA. Ponizsze polecenia ZMIENIAJA system.\n'
    printf '#  1. Przeczytaj kazda linie i zrozum, co robi.\n'
    printf '#  2. Zrob kopie zapasowa / snapshot.\n'
    printf '#  3. Uruchom wybrane polecenia pojedynczo, jako root.\n'
    printf '# ============================================================\n'
    printf 'echo "Przejrzyj ten plik PRZED uruchomieniem. Dzialasz na wlasna odpowiedzialnosc."; exit 0\n\n'
    cat "$TMPFIX"
  } > "$FIXSH" 2>/dev/null
  chmod +x "$FIXSH" 2>/dev/null
  printf "  ${C_CYAN}Plik napraw:  %s${C_RST}\n" "$FIXSH"
fi

# =====================================================================
# RAPORT HTML
# =====================================================================
if [ "$NO_HTML" = "0" ]; then
html_esc() { printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g; s/\\n/<br>/g'; }
ROWS=""
while IFS="$US" read -r cat check status detail rec ref _; do
  [ -z "$status" ] && continue
  cls="info"; case "$status" in OK) cls="ok";; WARN) cls="warn";; CRIT) cls="crit";; esac
  refcell=""; [ -n "$ref" ] && refcell=" <span class='ref'>$(html_esc "$ref")</span>"
  ROWS="$ROWS<tr class='row $cls' data-status='$status'><td>$(html_esc "$cat")</td><td>$(html_esc "$check")$refcell</td><td class='st'>$status</td><td>$(html_esc "$detail")</td><td>$(html_esc "$rec")</td></tr>"$'\n'
done < "$TMPF"
scoreClass="crit"; [ "$SCORE" -ge 80 ] && scoreClass="ok"; { [ "$SCORE" -ge 60 ] && [ "$SCORE" -lt 80 ]; } && scoreClass="warn"
DIFF_HTML=""; [ -n "$DIFF_TXT" ] && DIFF_HTML="<div class='gauge'><b>Zmiany od poprzedniego audytu</b><div style='margin-top:8px;font-size:13px;white-space:pre-wrap'>$(html_esc "$DIFF_TXT")</div></div>"

cat > "$HTML" 2>/dev/null <<HTMLEOF
<!DOCTYPE html><html lang='pl'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'>
<title>Raport bezpieczenstwa Linux</title>
<style>
 body{font-family:'Segoe UI',Ubuntu,Arial,sans-serif;background:#0f1720;color:#e6edf3;margin:0;padding:24px}
 h1{font-size:20px;margin:0 0 4px}.sub{color:#8b98a5;font-size:13px;margin-bottom:16px}
 .cards{display:flex;gap:12px;flex-wrap:wrap;margin-bottom:14px}
 .card{background:#161f2b;border:1px solid #263140;border-radius:10px;padding:14px 18px;min-width:110px;cursor:pointer;user-select:none}
 .card:hover{border-color:#3a4a5c}
 .card .n{font-size:26px;font-weight:700}.card .l{font-size:12px;color:#8b98a5}
 .score.ok{color:#3fb950}.score.warn{color:#d29922}.score.crit{color:#f85149}
 .gauge{background:#161f2b;border:1px solid #263140;border-radius:10px;padding:14px 18px;margin-bottom:20px}
 .gwrap{background:#0f1720;border-radius:6px;height:22px;overflow:hidden;margin-top:8px}
 .gbar{height:100%;width:${PCT}%;background:${GHEX}}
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
<h1>Raport bezpieczenstwa Linux (v2.1)</h1>
<div class='sub' style='color:#4a90d9;font-weight:600'>Amator Code &copy; 2026</div>
<div class='sub'>Wygenerowano: $(date '+%Y-%m-%d %H:%M') &middot; Host: $(hostname 2>/dev/null) &middot; ${DISTRO_NAME} &middot; Tryb: ${TRYB} &middot; root: ${IS_ROOT}</div>
<div class='cards'>
 <div class='card' data-filter='all'><div class='n score ${scoreClass}'>${SCORE}/100</div><div class='l'>Wynik</div></div>
 <div class='card' data-filter='CRIT'><div class='n' style='color:#f85149'>${CNT_CRIT}</div><div class='l'>Krytyczne</div></div>
 <div class='card' data-filter='WARN'><div class='n' style='color:#d29922'>${CNT_WARN}</div><div class='l'>Ostrzezenia</div></div>
 <div class='card' data-filter='OK'><div class='n' style='color:#3fb950'>${CNT_OK}</div><div class='l'>OK</div></div>
</div>
<div class='gauge'><b>Wskaznik zagrozenia: ${LVL} (${PCT}%)</b><div class='gwrap'><div class='gbar'></div></div></div>
${DIFF_HTML}
<div class='filters'>Filtr:
 <button data-f='all' class='on'>Wszystko</button>
 <button data-f='CRIT'>Krytyczne</button>
 <button data-f='WARN'>Ostrzezenia</button>
 <button data-f='INFO'>Info</button>
 <button data-f='OK'>OK</button>
</div>
<table><thead><tr><th>Kategoria</th><th>Test</th><th>Status</th><th>Szczegoly</th><th>Zalecenie / jak naprawic</th></tr></thead>
<tbody>
${ROWS}
</tbody></table>
<p class='sub' style='margin-top:16px'>Narzedzie tylko do odczytu. Wykrywanie procesow i luk to heurystyka - zweryfikuj przed zmiana ustawien. Odwolania to CIS / MITRE ATT&amp;CK.</p>
<script>
 function applyFilter(f){
   document.querySelectorAll('tr.row').forEach(function(r){ r.classList.toggle('hidden', !(f==='all'||r.dataset.status===f)); });
   document.querySelectorAll('.filters button').forEach(function(b){ b.classList.toggle('on', b.dataset.f===f); });
 }
 document.querySelectorAll('.filters button').forEach(function(b){ b.onclick=function(){ applyFilter(b.dataset.f); }; });
 document.querySelectorAll('.card').forEach(function(c){ c.onclick=function(){ applyFilter(c.dataset.filter); }; });
</script>
</body></html>
HTMLEOF
printf "  ${C_CYAN}Raport HTML:  %s${C_RST}\n" "$HTML"
# Sprobuj otworzyc w przegladarce (jesli srodowisko graficzne)
if have xdg-open && [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then (xdg-open "$HTML" >/dev/null 2>&1 &) ; fi
fi

# Sprzatanie plikow tymczasowych
rm -f "$TMPF" "$TMPFIX" 2>/dev/null

printf "\n  ${C_GRN}Gotowe. Liczba testow: %s${C_RST}\n" "$((CNT_OK+CNT_WARN+CNT_CRIT+CNT_INFO))"
