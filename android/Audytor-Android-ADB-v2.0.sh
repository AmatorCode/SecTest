#!/usr/bin/env bash
# =====================================================================
#  Audytor Bezpieczenstwa Android przez ADB  (wersja 2.0)
#  Amator Code (c) 2026. Darmowe do uzytku prywatnego i firmowego, bez prawa sprzedazy - patrz plik LICENSE.
# ---------------------------------------------------------------------
#  Uruchamiasz na KOMPUTERZE (Fedora/Linux). Telefon podlaczasz KABLEM.
#  Skrypt przez ADB odczytuje konfiguracje telefonu (tylko odczyt) i
#  buduje raport NA KOMPUTERZE (pelny bash/sed - bez ograniczen toyboksa).
#
#  WYMAGANE RAZ NA TELEFONIE (recznie - nie da sie zdalnie):
#    1. Ustawienia > Informacje o telefonie > stuknij "Numer kompilacji"
#       7 razy (wlaczy "Opcje programisty").
#    2. Ustawienia > System > Opcje programisty > wlacz "Debugowanie USB".
#    3. Podlacz kabel; na telefonie potwierdz "Zezwol na debugowanie USB"
#       (zaznacz "Zawsze zezwalaj z tego komputera").
#  Po audycie mozesz wylaczyc Debugowanie USB.
#
#  WYMAGANE NA FEDORZE:
#    sudo dnf install android-tools      (daje polecenie 'adb')
#
#  URUCHOMIENIE:
#    chmod +x Audytor-Android-ADB-v2.0.sh
#    ./Audytor-Android-ADB-v2.0.sh --tryb pelny
#
#  Parametry:
#    --tryb szybki|standard|pelny   (domyslnie standard)
#    --out <katalog>                (gdzie zapisac raporty)
#    --no-html                      (pomin raport HTML)
#    --serial <ID>                  (konkretne urzadzenie, gdy podlaczono kilka)
#    --porownaj <plik.json>         (porownaj z poprzednim raportem)
#
#  UWAGA: narzedzie TYLKO DO ODCZYTU. Niczego nie zmienia w telefonie.
#  Wykrywanie opiera sie na heurystyce - zweryfikuj przed zmiana.
# =====================================================================

export LC_ALL=C
TRYB="standard"; OUTDIR=""; NO_HTML=0; POROWNAJ=""; SERIAL=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tryb)     TRYB="$(printf '%s' "$2" | tr 'A-Z' 'a-z')"; shift 2 ;;
    --out)      OUTDIR="$2"; shift 2 ;;
    --no-html)  NO_HTML=1; shift ;;
    --serial)   SERIAL="$2"; shift 2 ;;
    --porownaj) POROWNAJ="$2"; shift 2 ;;
    -h|--help)  grep -E '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Nieznany parametr: $1"; exit 1 ;;
  esac
done
case "$TRYB" in szybki|standard|pelny) ;; *) TRYB="standard" ;; esac
DO_STANDARD=0; DO_FULL=0
[ "$TRYB" = "standard" ] && DO_STANDARD=1
[ "$TRYB" = "pelny" ] && { DO_STANDARD=1; DO_FULL=1; }

# Kolory
if [ -t 1 ]; then
  C_RST='\033[0m'; C_CYAN='\033[36m'; C_GRN='\033[32m'; C_YEL='\033[33m'; C_RED='\033[31m'; C_GRY='\033[90m'; C_WHT='\033[97m'
else C_RST=''; C_CYAN=''; C_GRN=''; C_YEL=''; C_RED=''; C_GRY=''; C_WHT=''; fi

clear 2>/dev/null
printf "${C_WHT}  AUDYTOR BEZPIECZENSTWA ANDROID przez ADB v2.0 (tylko odczyt)${C_RST}\n"
printf "${C_CYAN}  Amator Code \xc2\xa9 2026${C_RST}\n"
printf "${C_GRY}  ----------------------------------------------------${C_RST}\n"

# --------------------------- Sprawdzenie adb -------------------------
if ! command -v adb >/dev/null 2>&1; then
  printf "${C_RED}  Brak polecenia 'adb'.${C_RST}\n"
  printf "  Zainstaluj:  sudo dnf install android-tools   (Fedora)\n"
  printf "               sudo apt install android-tools-adb (Debian/Kali)\n"
  exit 1
fi

adb start-server >/dev/null 2>&1

# --------------------------- Wykrycie urzadzenia ---------------------
wait_device() {
  tries=0
  while [ $tries -lt 30 ]; do
    line="$(adb devices 2>/dev/null | awk 'NR>1 && NF>=2 {print $1" "$2}')"
    if [ -z "$line" ]; then
      printf "${C_YEL}  Nie wykryto urzadzenia. Podlacz telefon kablem i wlacz Debugowanie USB...${C_RST}\n"
    else
      st="$(printf '%s\n' "$line" | awk '{print $2}' | head -1)"
      sr="$(printf '%s\n' "$line" | awk '{print $1}' | head -1)"
      case "$st" in
        device) SERIAL="${SERIAL:-$sr}"; return 0 ;;
        unauthorized) printf "${C_YEL}  Urzadzenie PODLACZONE, ale niezautoryzowane.\n  Na telefonie potwierdz 'Zezwol na debugowanie USB' (zaznacz 'Zawsze zezwalaj').${C_RST}\n" ;;
        offline) printf "${C_YEL}  Urzadzenie offline - odepnij i podepnij kabel, odblokuj ekran.${C_RST}\n" ;;
        *) printf "${C_YEL}  Stan urzadzenia: %s${C_RST}\n" "$st" ;;
      esac
    fi
    tries=$((tries+1)); sleep 2
  done
  return 1
}

# Jesli podano --serial, sprawdz ze jest 'device'
if [ -n "$SERIAL" ]; then
  st="$(adb devices 2>/dev/null | awk -v s="$SERIAL" '$1==s{print $2}')"
  [ "$st" = "device" ] || { printf "${C_YEL}  Czekam na autoryzacje urzadzenia %s...${C_RST}\n" "$SERIAL"; wait_device || { printf "${C_RED}  Nie udalo sie polaczyc.${C_RST}\n"; exit 1; }; }
else
  # ile urzadzen 'device'
  ndev="$(adb devices 2>/dev/null | awk 'NR>1 && $2=="device"' | wc -l)"
  if [ "$ndev" -gt 1 ]; then
    printf "${C_YEL}  Podlaczono kilka urzadzen. Wybieram pierwsze; uzyj --serial aby wskazac:${C_RST}\n"
    adb devices | awk 'NR>1 && NF>=2'
  fi
  wait_device || { printf "${C_RED}  Nie udalo sie wykryc autoryzowanego urzadzenia.${C_RST}\n"; exit 1; }
fi
printf "${C_GRN}  Polaczono z urzadzeniem: %s${C_RST}\n" "$SERIAL"
printf "${C_GRY}  Tryb: %s${C_RST}\n" "$TRYB"

# --------------------------- Lokalizacje wyjsciowe -------------------
SCRIPT_DIR="$(cd "$(dirname "$0")" 2>/dev/null && pwd || echo "$PWD")"
[ -z "$OUTDIR" ] && OUTDIR="$SCRIPT_DIR"
mkdir -p "$OUTDIR" 2>/dev/null || OUTDIR="$PWD"
STAMP="$(date +%Y%m%d_%H%M%S)"
HTML="$OUTDIR/Raport_Android_ADB_$STAMP.html"
JSON="$OUTDIR/Raport_Android_ADB_$STAMP.json"
FIXSH="$OUTDIR/Naprawa_$STAMP.sh"

# --------------------------- Przechowywanie --------------------------
TMPF="$(mktemp)"; TMPFIX="$(mktemp)"; : > "$TMPF"; : > "$TMPFIX"
US=$(printf '\037')
CNT_OK=0; CNT_WARN=0; CNT_CRIT=0; CNT_INFO=0
add_finding() {
  local cat="$1" check="$2" status="$3" detail="$4" rec="$5" fix="${6:-}" ref="${7:-}"
  detail="$(printf '%s' "$detail" | sed ':a;N;$!ba;s/\n/\\n/g')"
  rec="$(printf '%s' "$rec" | sed ':a;N;$!ba;s/\n/\\n/g')"
  printf '%s%s%s%s%s%s%s%s%s%s%s\n' "$cat" "$US" "$check" "$US" "$status" "$US" "$detail" "$US" "$rec" "$US" "$ref" >> "$TMPF"
  case "$status" in OK) CNT_OK=$((CNT_OK+1));; WARN) CNT_WARN=$((CNT_WARN+1));; CRIT) CNT_CRIT=$((CNT_CRIT+1));; *) CNT_INFO=$((CNT_INFO+1));; esac
  if [ -n "$fix" ] && { [ "$status" = "WARN" ] || [ "$status" = "CRIT" ]; }; then
    printf '# [%s] %s / %s\n%s\n\n' "$status" "$cat" "$check" "$fix" >> "$TMPFIX"
  fi
}
head_sec() { printf "\n${C_CYAN}=== %s ===${C_RST}\n" "$1"; }

# --------------------------- Wrappery ADB ----------------------------
# Uruchamiaja polecenia na telefonie, czyszcza \r (adb dopisuje CRLF).
ashell() { adb -s "$SERIAL" shell "$@" 2>/dev/null | tr -d '\r'; }
getp()   { adb -s "$SERIAL" shell getprop "$1" 2>/dev/null | tr -d '\r'; }
sget()   { adb -s "$SERIAL" shell settings get "$1" "$2" 2>/dev/null | tr -d '\r'; }

# =====================================================================
# 1. SYSTEM / POPRAWKA
# =====================================================================
head_sec "System"
AVER="$(getp ro.build.version.release)"; SDK="$(getp ro.build.version.sdk)"
MODEL="$(getp ro.product.model)"; BRAND="$(getp ro.product.brand)"; DEV="$(getp ro.product.device)"
FP="$(getp ro.build.fingerprint)"; KREL="$(ashell uname -r)"
add_finding "System" "Urzadzenie i system" "INFO" "Android: $AVER (SDK $SDK)\nModel: $BRAND $MODEL ($DEV)\nJadro: $KREL\nFingerprint: $FP" ""

PATCH="$(getp ro.build.version.security_patch)"
if [ -n "$PATCH" ]; then
  py="${PATCH%%-*}"; pm="$(printf '%s' "$PATCH" | cut -d- -f2)"
  pm="${pm#0}"; : "${pm:=0}"
  ny="$(date +%Y)"; nm="$(date +%m)"; nm="${nm#0}"; : "${nm:=0}"
  months=-1
  [ -n "$py" ] && months=$(( (ny - py) * 12 + (nm - pm) ))
  if [ "$months" -ge 0 ]; then
    if [ "$months" -le 2 ]; then add_finding "System" "Poprawka bezpieczenstwa" "OK" "Poziom: $PATCH (ok. $months mies. temu)."
    elif [ "$months" -le 6 ]; then add_finding "System" "Poprawka bezpieczenstwa" "WARN" "Poziom: $PATCH (ok. $months mies. temu)." "Zainstaluj aktualizacje systemu."
    else add_finding "System" "Poprawka bezpieczenstwa" "CRIT" "Poziom: $PATCH (ok. $months mies. temu - przestarzaly)." "Pilnie zaktualizuj - stare poprawki = znane luki." "" "CIS"; fi
  else add_finding "System" "Poprawka bezpieczenstwa" "INFO" "Poziom: $PATCH"; fi
fi
TAGS="$(getp ro.build.tags)"
case "$TAGS" in
  *release-keys*) add_finding "System" "Podpis kompilacji" "OK" "release-keys (oficjalna)." ;;
  *test-keys*)    add_finding "System" "Podpis kompilacji" "WARN" "test-keys - nieoficjalna kompilacja." "Zweryfikuj zrodlo systemu, jesli to nie Twoj swiadomy custom ROM." "" "T1601" ;;
esac

# =====================================================================
# 2. ROZRUCH / ROOT / SELINUX
# =====================================================================
head_sec "Integralnosc rozruchu i root"
VBS="$(getp ro.boot.verifiedbootstate)"
case "$VBS" in
  green) add_finding "Rozruch" "Verified Boot" "OK" "green (zweryfikowany, bootloader zablokowany)." ;;
  yellow) add_finding "Rozruch" "Verified Boot" "WARN" "yellow (wlasny klucz - custom ROM)." "Zweryfikuj, jesli to nie Twoj wybor." ;;
  orange) add_finding "Rozruch" "Verified Boot" "CRIT" "orange (bootloader ODBLOKOWANY)." "Zablokuj bootloader, jesli nie potrzebujesz." "" "T1601" ;;
  red) add_finding "Rozruch" "Verified Boot" "CRIT" "red (weryfikacja NIEUDANA)." "System moze byc zmodyfikowany - zbadaj." "" "T1601" ;;
  *) [ -n "$VBS" ] && add_finding "Rozruch" "Verified Boot" "INFO" "$VBS" ;;
esac
LOCKED="$(getp ro.boot.flash.locked)"
case "$LOCKED" in
  1) add_finding "Rozruch" "Bootloader" "OK" "Zablokowany." ;;
  0) add_finding "Rozruch" "Bootloader" "WARN" "ODBLOKOWANY." "Zablokuj, jesli nie modyfikujesz systemu." ;;
esac
SEM="$(ashell getenforce)"
case "$SEM" in
  Enforcing) add_finding "Rozruch" "SELinux" "OK" "Enforcing." ;;
  Permissive) add_finding "Rozruch" "SELinux" "CRIT" "Permissive - polityka nie jest wymuszana." "Powazne oslabienie - przywroc Enforcing." "" "T1601" ;;
  *) [ -n "$SEM" ] && add_finding "Rozruch" "SELinux" "INFO" "$SEM" ;;
esac
[ "$(getp ro.debuggable)" = "1" ] && add_finding "Rozruch" "Kompilacja debuggable" "WARN" "ro.debuggable=1." "Produkcyjny telefon powinien miec 0."
ROOTSIGN="$(ashell 'for p in /sbin/su /system/bin/su /system/xbin/su /su/bin/su /data/adb/magisk; do [ -e "$p" ] && echo "$p"; done')"
ROOTAPK="$(ashell pm list packages 2>/dev/null | grep -Ei 'topjohnwu.magisk|eu.chainfire.supersu|koushikdutta.superuser')"
if [ -n "$ROOTSIGN$ROOTAPK" ]; then
  add_finding "Rozruch" "Oznaki roota" "WARN" "$ROOTSIGN\n$ROOTAPK" "Jesli NIE rootowales swiadomie - powazny sygnal. Root omija zabezpieczenia Androida." "" "T1601"
else add_finding "Rozruch" "Root" "OK" "Brak typowych oznak roota."; fi

# =====================================================================
# 3. SZYFROWANIE / EKRAN
# =====================================================================
head_sec "Szyfrowanie i ekran"
CRYPTO="$(getp ro.crypto.state)"; CTYPE="$(getp ro.crypto.type)"
case "$CRYPTO" in
  encrypted) add_finding "Szyfrowanie" "Szyfrowanie danych" "OK" "Wlaczone (typ: ${CTYPE:-?})." ;;
  unencrypted) add_finding "Szyfrowanie" "Szyfrowanie danych" "CRIT" "WYLACZONE." "Wlacz szyfrowanie." ;;
  *) [ -n "$CRYPTO" ] && add_finding "Szyfrowanie" "Szyfrowanie danych" "INFO" "$CRYPTO" ;;
esac
LOCKTO="$(sget system screen_off_timeout)"
[ -n "$LOCKTO" ] && [ "$LOCKTO" -gt 120000 ] 2>/dev/null && add_finding "Ekran" "Czas do wygaszenia" "INFO" "$((LOCKTO/1000)) s" "Dlugi czas wydluza okno dostepu do odblokowanego telefonu."

# =====================================================================
# 4. DEBUG / ADB / OEM
# =====================================================================
head_sec "Debugowanie i ADB"
ADBWIFI="$(sget global adb_wifi_enabled)"
[ "$(sget global development_settings_enabled)" = "1" ] && add_finding "Debug" "Opcje programisty" "WARN" "Wlaczone." "Wylacz, gdy nie programujesz (teraz sa wlaczone, bo audytujesz przez ADB - to normalne)."
[ "$(sget global adb_enabled)" = "1" ] && add_finding "Debug" "Debugowanie USB" "INFO" "Wlaczone (konieczne do tego audytu)." "Po audycie mozesz wylaczyc."
[ "$ADBWIFI" = "1" ] && add_finding "Debug" "Debugowanie po Wi-Fi" "CRIT" "Wlaczone." "Wylacz natychmiast - ADB po sieci to ryzyko zdalnego przejecia." "" "T1430"
[ "$(sget global oem_unlock_allowed)" = "1" ] && add_finding "Debug" "Odblokowanie OEM" "WARN" "Dozwolone." "Wylacz, jesli nie modyfikujesz systemu."

# =====================================================================
# 5. PLAY PROTECT / INSTALACJE
# =====================================================================
head_sec "Instalacja aplikacji i Play Protect"
PV="$(sget global package_verifier_user_consent)"; PVE="$(sget global package_verifier_enable)"
if [ "$PV" = "-1" ] || [ "$PVE" = "0" ]; then add_finding "Aplikacje" "Play Protect (weryfikacja aplikacji)" "WARN" "Wylaczona." "Wlacz Google Play Protect." "" "T1406"
else add_finding "Aplikacje" "Play Protect (weryfikacja aplikacji)" "OK" "Wlaczona."; fi
[ "$(sget global verifier_verify_adb_installs)" = "0" ] && add_finding "Aplikacje" "Weryfikacja instalacji z ADB" "WARN" "Wylaczona." "Wlacz verifier_verify_adb_installs=1."
TP="$(ashell pm list packages -3 | wc -l)"
[ "$TP" -gt 0 ] 2>/dev/null && add_finding "Aplikacje" "Aplikacje zewnetrzne" "INFO" "Liczba: $TP" "Przejrzyj: pm list packages -3."
if [ "$DO_STANDARD" = "1" ]; then
  SIDE="$(ashell pm list packages -3 -i | grep -Ev 'installer=com.android.vending|installer=com.google|installer=com.aurora|installer=org.fdroid|installer=com.android.packageinstaller' | sed 's/package://; s/  */ /g' | head -25)"
  [ -n "$SIDE" ] && add_finding "Aplikacje" "Aplikacje spoza sklepu (sideload)" "WARN" "$SIDE" "Spoza Sklepu/F-Droid lub installer=null (wgrane recznie) - czesta droga malware. Zweryfikuj." "" "T1476"
fi

# =====================================================================
# 6. UPRAWNIENIA SPECJALNE (accessibility / powiadomienia / admin)
# =====================================================================
head_sec "Uprawnienia specjalne aplikacji"
ACC="$(sget secure enabled_accessibility_services)"
if [ -n "$ACC" ] && [ "$ACC" != "null" ]; then
  add_finding "Aplikacje" "Uslugi ulatwien dostepu (accessibility)" "WARN" "$(printf '%s' "$ACC" | tr ':' '\n' | head -15)" "Accessibility moze czytac ekran i klikac za Ciebie - czesty wektor malware. Zostaw tylko zaufane." "" "T1417"
else add_finding "Aplikacje" "Uslugi ulatwien dostepu" "OK" "Brak wlaczonych."; fi
NL="$(sget secure enabled_notification_listeners)"
[ -n "$NL" ] && [ "$NL" != "null" ] && add_finding "Aplikacje" "Dostep do powiadomien" "INFO" "$(printf '%s' "$NL" | tr ':' '\n' | head -15)" "Moga przechwytywac kody 2FA z powiadomien. Zweryfikuj."
if [ "$DO_STANDARD" = "1" ]; then
  DA="$(adb -s "$SERIAL" shell dumpsys device_policy 2>/dev/null | tr -d '\r' | grep -iE 'admin=|Active admin|ComponentInfo' | head -10)"
  [ -n "$DA" ] && add_finding "Aplikacje" "Administratorzy urzadzenia" "INFO" "$DA" "Silne uprawnienia (blokada/kasowanie). Zweryfikuj - malware tego naduzywa." "" "T1626"
fi

# =====================================================================
# 7. SIEC
# =====================================================================
head_sec "Siec"
PDNS="$(sget global private_dns_mode)"; PDNSH="$(sget global private_dns_specifier)"
case "$PDNS" in
  hostname) add_finding "Siec" "Prywatny DNS (DoT)" "OK" "Wlaczony: $PDNSH" ;;
  off) add_finding "Siec" "Prywatny DNS" "WARN" "Wylaczony." "Wlacz prywatny DNS." ;;
  *) add_finding "Siec" "Prywatny DNS" "INFO" "Tryb: ${PDNS:-automatyczny}." "Rozwaz wymuszenie prywatnego DNS." ;;
esac
PROXY="$(sget global http_proxy)"
if [ -n "$PROXY" ] && [ "$PROXY" != "null" ] && [ "$PROXY" != ":0" ]; then
  add_finding "Siec" "Proxy HTTP" "WARN" "Ustawione: $PROXY" "Nieoczekiwane proxy moze przechwytywac ruch. Usun, jesli nie Twoje." "" "T1557"
else add_finding "Siec" "Proxy HTTP" "OK" "Brak globalnego proxy."; fi
AOV="$(sget global always_on_vpn_app)"
[ -n "$AOV" ] && [ "$AOV" != "null" ] && add_finding "Siec" "Always-on VPN" "INFO" "$AOV" "Zweryfikuj, czy to Twoja zaufana aplikacja VPN."
if [ "$DO_FULL" = "1" ]; then
  LST="$(ashell 'ss -tulnH 2>/dev/null || netstat -tuln 2>/dev/null' | awk '{print $1, $4, $5}' | sort -u | head -30)"
  [ -n "$LST" ] && add_finding "Siec" "Porty nasluchujace" "INFO" "$LST" "Sprawdz pozycje na 0.0.0.0/::."
fi

# =====================================================================
# 8. PRYWATNOSC / CERTYFIKATY
# =====================================================================
head_sec "Prywatnosc i certyfikaty"
[ "$(sget secure location_mode)" = "0" ] && add_finding "Prywatnosc" "Lokalizacja" "OK" "Wylaczona globalnie."
[ "$(sget secure mock_location)" = "1" ] && add_finding "Prywatnosc" "Pozorna lokalizacja (mock)" "WARN" "Wlaczona." "Wylacz, jesli nie testujesz aplikacji."
# Dodane certyfikaty CA uzytkownika (w adb shell user 'shell' czesto odczyta)
CAN="$(ashell 'ls /data/misc/user/0/cacerts-added 2>/dev/null | wc -l')"
[ -n "$CAN" ] && [ "$CAN" -gt 0 ] 2>/dev/null && add_finding "Certyfikaty" "Dodane certyfikaty CA uzytkownika" "WARN" "Liczba: $CAN" "Dodany CA pozwala przechwytywac HTTPS. Jesli nie dodawales - usun (Ustawienia > Zabezpieczenia > Certyfikaty)." "" "T1557"
[ "$(sget global auto_time)" = "0" ] && add_finding "System" "Automatyczny czas" "INFO" "Wylaczony." "Reczny czas moze psuc walidacje certyfikatow."

# =====================================================================
# PODSUMOWANIE
# =====================================================================
head_sec "PODSUMOWANIE"
while IFS="$US" read -r cat check status detail rec ref; do
  [ -z "$status" ] && continue
  color="$C_GRY"; mark="  "
  case "$status" in OK) color="$C_GRN";; WARN) color="$C_YEL";; CRIT) color="$C_RED"; mark=">>";; esac
  printf "  ${color}%s [%-4s] %s / %s${C_RST}\n" "$mark" "$status" "$cat" "$check"
done < "$TMPF"

PENALTY=0
CATS="$(cut -d"$US" -f1 "$TMPF" | sort -u)"
for c in $CATS; do
  cc=$(awk -F"$US" -v k="$c" '$1==k && $3=="CRIT"' "$TMPF" | wc -l)
  cw=$(awk -F"$US" -v k="$c" '$1==k && $3=="WARN"' "$TMPF" | wc -l)
  [ "$cw" -gt 6 ] && cw=6
  PENALTY=$((PENALTY + cc*15 + cw*5))
done
SCORE=$((100 - PENALTY)); [ "$SCORE" -lt 0 ] && SCORE=0
if   [ "$CNT_CRIT" -ge 3 ]; then LVL="KRYTYCZNE"; GHEX="#f85149"
elif [ "$CNT_CRIT" -ge 1 ]; then LVL="WYSOKIE";   GHEX="#f85149"
elif [ "$CNT_WARN" -ge 4 ]; then LVL="SREDNIE";   GHEX="#d29922"
elif [ "$CNT_WARN" -ge 1 ]; then LVL="NISKIE";    GHEX="#d29922"
else LVL="MINIMALNE"; GHEX="#3fb950"; fi
PCT=$((CNT_CRIT*22 + CNT_WARN*4)); [ "$PCT" -gt 100 ] && PCT=100
printf "\n  ${C_WHT}Krytyczne: %s  Ostrzezenia: %s  OK: %s  Wynik: %s/100${C_RST}\n" "$CNT_CRIT" "$CNT_WARN" "$CNT_OK" "$SCORE"
printf "  ${C_WHT}Poziom zagrozenia: %s (%s%%)${C_RST}\n" "$LVL" "$PCT"
[ "$CNT_CRIT" -ge 1 ] && printf "\n  ${C_RED}!! WYKRYTO KRYTYCZNE ZAGROZENIE - WYMAGANE DZIALANIE !!${C_RST}\n"

# POROWNANIE
DIFF_TXT=""
if [ -n "$POROWNAJ" ] && [ -r "$POROWNAJ" ]; then
  head_sec "Porownanie z poprzednim raportem"
  prevtmp="$(mktemp)"
  grep -oE '"cat":"[^"]*","check":"[^"]*","status":"[^"]*"' "$POROWNAJ" 2>/dev/null | \
    sed -E 's/"cat":"([^"]*)","check":"([^"]*)","status":"([^"]*)"/\1|\2=\3/' > "$prevtmp"
  while IFS="$US" read -r cat check status detail rec ref; do
    [ -z "$status" ] && continue
    key="$cat|$check"; pv="$(grep -F "$key=" "$prevtmp" 2>/dev/null | head -1 | sed 's/.*=//')"
    if [ -z "$pv" ]; then DIFF_TXT="$DIFF_TXT[NOWE] $key = $status"$'\n'
    elif [ "$pv" != "$status" ]; then DIFF_TXT="$DIFF_TXT[ZMIANA] $key : $pv -> $status"$'\n'; fi
  done < "$TMPF"
  if [ -n "$DIFF_TXT" ]; then printf '%s' "$DIFF_TXT" | while IFS= read -r d; do printf "  ${C_CYAN}%s${C_RST}\n" "$d"; done
    add_finding "Porownanie" "Zmiany od poprzedniego audytu" "INFO" "$DIFF_TXT" "Nowe pozycje warto zbadac."
  else printf "  ${C_GRN}Brak zmian.${C_RST}\n"; fi
  rm -f "$prevtmp"
fi

# EKSPORT JSON
json_esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
{
  printf '{\n  "generated":"%s",\n' "$(date '+%Y-%m-%d %H:%M:%S')"
  printf '  "serial":"%s",\n' "$(json_esc "$SERIAL")"
  printf '  "device":"%s %s",\n' "$(json_esc "$BRAND")" "$(json_esc "$MODEL")"
  printf '  "android":"%s", "sdk":"%s",\n' "$(json_esc "$AVER")" "$(json_esc "$SDK")"
  printf '  "mode":"%s", "score":%s, "level":"%s",\n' "$TRYB" "$SCORE" "$LVL"
  printf '  "crit":%s, "warn":%s, "ok":%s,\n' "$CNT_CRIT" "$CNT_WARN" "$CNT_OK"
  printf '  "findings":[\n'
  first=1
  while IFS="$US" read -r cat check status detail rec ref; do
    [ -z "$status" ] && continue
    [ "$first" = "0" ] && printf ',\n'
    printf '    {"cat":"%s","check":"%s","status":"%s","detail":"%s","rec":"%s","ref":"%s"}' \
      "$(json_esc "$cat")" "$(json_esc "$check")" "$status" "$(json_esc "$detail")" "$(json_esc "$rec")" "$(json_esc "$ref")"
    first=0
  done < "$TMPF"
  printf '\n  ]\n}\n'
} > "$JSON" 2>/dev/null
printf "\n  ${C_CYAN}Raport JSON: %s${C_RST}\n" "$JSON"

# PLIK NAPRAWCZY
if [ -s "$TMPFIX" ]; then
  {
    printf '#!/usr/bin/env bash\n# Naprawa_%s.sh  -  Amator Code (c) 2026\n' "$STAMP"
    printf '# UWAGA: zmian w telefonie dokonujesz w USTAWIENIACH (nie z komputera).\n'
    printf '# Ponizej wskazowki. Czesc da sie przez: adb -s %s shell settings put ...\n' "$SERIAL"
    printf '# ale rob to swiadomie. To tylko audyt - domyslnie nic nie wykonuje.\n'
    printf 'echo "Przejrzyj plik. Wiekszosc zmian zrob w Ustawieniach telefonu."; exit 0\n\n'
    cat "$TMPFIX"
  } > "$FIXSH" 2>/dev/null
  chmod +x "$FIXSH" 2>/dev/null
  printf "  ${C_CYAN}Plik napraw: %s${C_RST}\n" "$FIXSH"
fi

# RAPORT HTML
if [ "$NO_HTML" = "0" ]; then
html_esc() { printf '%s' "$1" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g; s/\\n/<br>/g'; }
ROWS=""
while IFS="$US" read -r cat check status detail rec ref; do
  [ -z "$status" ] && continue
  cls="info"; case "$status" in OK) cls="ok";; WARN) cls="warn";; CRIT) cls="crit";; esac
  refcell=""; [ -n "$ref" ] && refcell=" <span class='ref'>$(html_esc "$ref")</span>"
  ROWS="$ROWS<tr class='row $cls' data-status='$status'><td>$(html_esc "$cat")</td><td>$(html_esc "$check")$refcell</td><td class='st'>$status</td><td>$(html_esc "$detail")</td><td>$(html_esc "$rec")</td></tr>"$'\n'
done < "$TMPF"
scoreClass="crit"; [ "$SCORE" -ge 80 ] && scoreClass="ok"; { [ "$SCORE" -ge 60 ] && [ "$SCORE" -lt 80 ]; } && scoreClass="warn"
cat > "$HTML" 2>/dev/null <<HTMLEOF
<!DOCTYPE html><html lang='pl'><head><meta charset='utf-8'><meta name='viewport' content='width=device-width,initial-scale=1'>
<title>Raport bezpieczenstwa Android (ADB)</title>
<style>
 body{font-family:'Segoe UI',Roboto,Arial,sans-serif;background:#0f1720;color:#e6edf3;margin:0;padding:18px}
 h1{font-size:19px;margin:0 0 2px}.sig{color:#4a90d9;font-weight:600;font-size:13px;margin-bottom:10px}
 .sub{color:#8b98a5;font-size:12px;margin-bottom:14px}
 .cards{display:flex;gap:10px;flex-wrap:wrap;margin-bottom:12px}
 .card{background:#161f2b;border:1px solid #263140;border-radius:10px;padding:12px 16px;min-width:90px;cursor:pointer}
 .card .n{font-size:24px;font-weight:700}.card .l{font-size:11px;color:#8b98a5}
 .score.ok{color:#3fb950}.score.warn{color:#d29922}.score.crit{color:#f85149}
 .gauge{background:#161f2b;border:1px solid #263140;border-radius:10px;padding:12px 16px;margin-bottom:16px}
 .gwrap{background:#0f1720;border-radius:6px;height:20px;overflow:hidden;margin-top:8px}
 .gbar{height:100%;width:${PCT}%;background:${GHEX}}
 .filters{margin-bottom:10px}.filters button{background:#1c2733;color:#adbac7;border:1px solid #263140;border-radius:6px;padding:6px 10px;margin:0 4px 4px 0;cursor:pointer}
 .filters button.on{background:#2d3f52;color:#fff}
 table{width:100%;border-collapse:collapse;background:#161f2b;border-radius:10px;overflow:hidden}
 th,td{padding:8px 10px;text-align:left;font-size:12px;border-bottom:1px solid #263140;vertical-align:top}
 th{background:#1c2733;color:#adbac7}td.st{font-weight:700;white-space:nowrap}
 tr.ok td.st{color:#3fb950}tr.warn td.st{color:#d29922}tr.crit td.st{color:#f85149}tr.info td.st{color:#8b98a5}
 tr.crit{background:rgba(248,81,73,.06)}tr.warn{background:rgba(210,153,34,.05)}
 .ref{display:inline-block;font-size:10px;color:#8b98a5;border:1px solid #333e4d;border-radius:4px;padding:0 4px;margin-left:4px}
 .hidden{display:none}
</style></head><body>
<h1>Raport bezpieczenstwa Android - przez ADB (v2.0)</h1>
<div class='sig'>Amator Code &copy; 2026</div>
<div class='sub'>Wygenerowano: $(date '+%Y-%m-%d %H:%M') &middot; ${BRAND} ${MODEL} &middot; Android ${AVER} &middot; Serial: ${SERIAL} &middot; Tryb: ${TRYB}</div>
<div class='cards'>
 <div class='card' data-filter='all'><div class='n score ${scoreClass}'>${SCORE}/100</div><div class='l'>Wynik</div></div>
 <div class='card' data-filter='CRIT'><div class='n' style='color:#f85149'>${CNT_CRIT}</div><div class='l'>Krytyczne</div></div>
 <div class='card' data-filter='WARN'><div class='n' style='color:#d29922'>${CNT_WARN}</div><div class='l'>Ostrzezenia</div></div>
 <div class='card' data-filter='OK'><div class='n' style='color:#3fb950'>${CNT_OK}</div><div class='l'>OK</div></div>
</div>
<div class='gauge'><b>Poziom zagrozenia: ${LVL} (${PCT}%)</b><div class='gwrap'><div class='gbar'></div></div></div>
<div class='filters'>Filtr:
 <button data-f='all' class='on'>Wszystko</button>
 <button data-f='CRIT'>Krytyczne</button>
 <button data-f='WARN'>Ostrzezenia</button>
 <button data-f='INFO'>Info</button>
 <button data-f='OK'>OK</button>
</div>
<table><thead><tr><th>Kategoria</th><th>Test</th><th>Status</th><th>Szczegoly</th><th>Zalecenie</th></tr></thead>
<tbody>
${ROWS}
</tbody></table>
<p class='sub' style='margin-top:14px'>Odczyt przez ADB (tylko odczyt). Heurystyka - zweryfikuj przed zmiana. Odwolania: MITRE ATT&amp;CK Mobile / CIS.</p>
<script>
 function af(f){document.querySelectorAll('tr.row').forEach(function(r){r.classList.toggle('hidden',!(f==='all'||r.dataset.status===f));});
 document.querySelectorAll('.filters button').forEach(function(b){b.classList.toggle('on',b.dataset.f===f);});}
 document.querySelectorAll('.filters button').forEach(function(b){b.onclick=function(){af(b.dataset.f);};});
 document.querySelectorAll('.card').forEach(function(c){c.onclick=function(){af(c.dataset.filter);};});
</script>
</body></html>
HTMLEOF
printf "  ${C_CYAN}Raport HTML: %s${C_RST}\n" "$HTML"
if command -v xdg-open >/dev/null 2>&1 && [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then (xdg-open "$HTML" >/dev/null 2>&1 &); fi
fi

rm -f "$TMPF" "$TMPFIX" 2>/dev/null
printf "\n  ${C_GRN}Gotowe. Liczba testow: %s${C_RST}\n" "$((CNT_OK+CNT_WARN+CNT_CRIT+CNT_INFO))"
