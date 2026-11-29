#!/usr/bin/env bash
# =====================================================================
#  Audytor Bezpieczenstwa Android  (wersja 2.0)
#  Amator Code (c) 2026. Darmowe do uzytku prywatnego i firmowego, bez prawa sprzedazy - patrz plik LICENSE.
# ---------------------------------------------------------------------
#  Narzedzie TYLKO DO ODCZYTU dla telefonu/tabletu z Androidem.
#  Audytuje konfiguracje bezpieczenstwa i NIE zmienia zadnych ustawien.
#  Proponowane naprawy zapisuje do osobnego pliku Naprawa_<data>.sh
#  (na gorze ma "exit 0" - sam z siebie nic nie wykona).
#
#  GDZIE URUCHAMIAC (bez roota):
#    1) Termux (zalecane) - aplikacja z F-Droid. W Termuksie:
#           pkg install bash
#           bash Audytor-Bezpieczenstwa-Android-v2.0.sh --tryb pelny
#    2) ADB z komputera (daje wiecej dostepu):
#           adb push Audytor-Bezpieczenstwa-Android-v2.0.sh /data/local/tmp/
#           adb shell sh /data/local/tmp/Audytor-Bezpieczenstwa-Android-v2.0.sh
#       (w adb shell czesc 'settings/pm/dumpsys' dziala szerzej niz w Termux)
#
#  WAZNE O OGRANICZENIACH ANDROIDA:
#    Android izoluje aplikacje. Bez roota lub ADB czesc odczytow
#    (settings, pm, dumpsys) moze byc zablokowana - skrypt pokaze wtedy
#    "niedostepne" zamiast bledu. Pelniejszy wynik: przez ADB lub z rootem.
#
#  Parametry:
#    --tryb szybki|standard|pelny   (domyslnie standard)
#    --out <katalog>                (gdzie zapisac raporty)
#    --no-html                      (pomin raport HTML)
#    --porownaj <plik.json>         (porownaj z poprzednim raportem)
#
#  UWAGA: wykrywanie opiera sie na heurystyce - zweryfikuj przed zmiana.
# =====================================================================

export LC_ALL=C

# --------------------------- Parametry -------------------------------
TRYB="standard"; OUTDIR=""; NO_HTML=0; POROWNAJ=""
while [ $# -gt 0 ]; do
  case "$1" in
    --tryb)     TRYB="$(printf '%s' "$2" | tr 'A-Z' 'a-z')"; shift 2 ;;
    --out)      OUTDIR="$2"; shift 2 ;;
    --no-html)  NO_HTML=1; shift ;;
    --porownaj) POROWNAJ="$2"; shift 2 ;;
    -h|--help)  grep -E '^#' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "Nieznany parametr: $1"; exit 1 ;;
  esac
done
case "$TRYB" in szybki|standard|pelny) ;; *) TRYB="standard" ;; esac
DO_STANDARD=0; DO_FULL=0
[ "$TRYB" = "standard" ] && DO_STANDARD=1
[ "$TRYB" = "pelny" ] && { DO_STANDARD=1; DO_FULL=1; }

# --------------------------- Lokalizacje -----------------------------
# Na Androidzie folder skryptu bywa tylko do odczytu - wybierz zapisywalny.
if [ -z "$OUTDIR" ]; then
  for cand in "$HOME" "$PREFIX/tmp" /sdcard/Download /data/local/tmp "$PWD" /tmp; do
    [ -n "$cand" ] && [ -d "$cand" ] && [ -w "$cand" ] && { OUTDIR="$cand"; break; }
  done
fi
[ -z "$OUTDIR" ] && OUTDIR="$PWD"
mkdir -p "$OUTDIR" 2>/dev/null || OUTDIR="$PWD"
STAMP="$(date +%Y%m%d_%H%M%S 2>/dev/null || echo audyt)"
HTML="$OUTDIR/Raport_Android_$STAMP.html"
JSON="$OUTDIR/Raport_Android_$STAMP.json"
FIXSH="$OUTDIR/Naprawa_$STAMP.sh"

# --------------------------- Kolory ----------------------------------
if [ -t 1 ]; then
  C_RST='\033[0m'; C_CYAN='\033[36m'; C_GRN='\033[32m'; C_YEL='\033[33m'; C_RED='\033[31m'; C_GRY='\033[90m'; C_WHT='\033[97m'
else C_RST=''; C_CYAN=''; C_GRN=''; C_YEL=''; C_RED=''; C_GRY=''; C_WHT=''; fi

# --------------------------- Przechowywanie --------------------------
TMPF="$(mktemp 2>/dev/null || echo "$OUTDIR/.find_$$")"
TMPFIX="$(mktemp 2>/dev/null || echo "$OUTDIR/.fix_$$")"
: > "$TMPF"; : > "$TMPFIX"
US=$(printf '\037')
CNT_OK=0; CNT_WARN=0; CNT_CRIT=0; CNT_INFO=0

add_finding() {
  cat="$1"; check="$2"; status="$3"; detail="$4"; rec="$5"; fix="${6:-}"; ref="${7:-}"
  detail="$(printf '%s' "$detail" | sed ':a;N;$!ba;s/\n/\\n/g')"
  rec="$(printf '%s' "$rec" | sed ':a;N;$!ba;s/\n/\\n/g')"
  printf '%s%s%s%s%s%s%s%s%s%s%s\n' "$cat" "$US" "$check" "$US" "$status" "$US" "$detail" "$US" "$rec" "$US" "$ref" >> "$TMPF"
  case "$status" in
    OK) CNT_OK=$((CNT_OK+1)) ;; WARN) CNT_WARN=$((CNT_WARN+1)) ;;
    CRIT) CNT_CRIT=$((CNT_CRIT+1)) ;; *) CNT_INFO=$((CNT_INFO+1)) ;;
  esac
  if [ -n "$fix" ] && { [ "$status" = "WARN" ] || [ "$status" = "CRIT" ]; }; then
    printf '# [%s] %s / %s\n%s\n\n' "$status" "$cat" "$check" "$fix" >> "$TMPFIX"
  fi
}
head_sec() { printf "\n${C_CYAN}=== %s ===${C_RST}\n" "$1"; }
have() { command -v "$1" >/dev/null 2>&1; }

# getprop z fallbackiem
getp() { getprop "$1" 2>/dev/null; }
# settings get <namespace> <key>  (zwraca puste gdy brak dostepu)
sget() { settings get "$1" "$2" 2>/dev/null; }

# --------------------------- Srodowisko ------------------------------
IS_ROOT=0; [ "$(id -u 2>/dev/null)" = "0" ] && IS_ROOT=1
ENV_KIND="nieznane"
if [ -n "$TERMUX_VERSION" ] || echo "$PREFIX" | grep -q com.termux; then ENV_KIND="Termux"; fi
echo "$0" | grep -q /data/local/tmp && ENV_KIND="ADB/shell"
[ "$(id -un 2>/dev/null)" = "shell" ] && ENV_KIND="ADB/shell"

clear 2>/dev/null
printf "${C_WHT}  AUDYTOR BEZPIECZENSTWA ANDROID v2.0 (tylko odczyt)${C_RST}\n"
printf "${C_CYAN}  Amator Code \xc2\xa9 2026${C_RST}\n"
printf "${C_GRY}  Srodowisko: %s | Tryb: %s | root: %s${C_RST}\n" "$ENV_KIND" "$TRYB" "$IS_ROOT"
printf "${C_GRY}  ----------------------------------------------------${C_RST}\n"

# Czy w ogole mamy dostep do 'settings' (klucz dla wielu testow)
SETTINGS_OK=0
if have settings && [ -n "$(settings get global adb_enabled 2>/dev/null)" ]; then SETTINGS_OK=1; fi
if [ "$SETTINGS_OK" = "0" ]; then
  add_finding "System" "Dostep do ustawien" "WARN" "Polecenie 'settings' niedostepne lub zablokowane w tym srodowisku ($ENV_KIND).\nCzesc testow zostanie pominieta." "Uruchom przez ADB (adb shell) lub z rootem, aby uzyskac pelny wynik."
fi

# =====================================================================
# 1. SYSTEM / POPRAWKA BEZPIECZENSTWA
# =====================================================================
head_sec "System"
AVER="$(getp ro.build.version.release)"; SDK="$(getp ro.build.version.sdk)"
MODEL="$(getp ro.product.model)"; BRAND="$(getp ro.product.brand)"; DEV="$(getp ro.product.device)"
KREL="$(uname -r 2>/dev/null)"; FP="$(getp ro.build.fingerprint)"
add_finding "System" "Urzadzenie i system" "INFO" "Android: $AVER (SDK $SDK)\nModel: $BRAND $MODEL ($DEV)\nJadro: $KREL\nFingerprint: $FP" ""

# Poziom poprawki bezpieczenstwa + wiek
PATCH="$(getp ro.build.version.security_patch)"
if [ -n "$PATCH" ]; then
  # policz wiek w miesiacach (porownanie RRRR-MM)
  py="${PATCH%%-*}"; pm="$(echo "$PATCH" | cut -d- -f2)"
  ny="$(date +%Y 2>/dev/null)"; nm="$(date +%m 2>/dev/null)"
  months=-1
  if [ -n "$py" ] && [ -n "$ny" ]; then
    months=$(( (ny - py) * 12 + (10#${nm:-1} - 10#${pm:-1}) )) 2>/dev/null || months=-1
  fi
  if [ "$months" -ge 0 ] 2>/dev/null; then
    if [ "$months" -le 2 ]; then add_finding "System" "Poprawka bezpieczenstwa" "OK" "Poziom: $PATCH (ok. $months mies. temu)."
    elif [ "$months" -le 6 ]; then add_finding "System" "Poprawka bezpieczenstwa" "WARN" "Poziom: $PATCH (ok. $months mies. temu)." "Zainstaluj aktualizacje systemu (Ustawienia > Zabezpieczenia > Aktualizacja)."
    else add_finding "System" "Poprawka bezpieczenstwa" "CRIT" "Poziom: $PATCH (ok. $months mies. temu - przestarzaly)." "Pilnie zaktualizuj system. Stare poprawki = znane, niezalatane luki." "" "CIS"; fi
  else
    add_finding "System" "Poprawka bezpieczenstwa" "INFO" "Poziom: $PATCH" "Sprawdz, czy to aktualny poziom."
  fi
fi

# Build tags - test-keys oznacza nieoficjalny/custom build
TAGS="$(getp ro.build.tags)"
case "$TAGS" in
  *release-keys*) add_finding "System" "Podpis kompilacji (build tags)" "OK" "release-keys (oficjalna kompilacja)." ;;
  *test-keys*)    add_finding "System" "Podpis kompilacji (build tags)" "WARN" "test-keys - nieoficjalna/niestandardowa kompilacja." "Jesli to nie Twoj swiadomy custom ROM - zweryfikuj zrodlo systemu." "" "T1601" ;;
  *) [ -n "$TAGS" ] && add_finding "System" "Podpis kompilacji" "INFO" "tags=$TAGS" ;;
esac

# =====================================================================
# 2. ROZRUCH / ROOT / SELINUX
# =====================================================================
head_sec "Integralnosc rozruchu i root"
# Verified boot
VBS="$(getp ro.boot.verifiedbootstate)"
case "$VBS" in
  green) add_finding "Rozruch" "Verified Boot" "OK" "Stan: green (system zweryfikowany, bootloader zablokowany)." ;;
  yellow) add_finding "Rozruch" "Verified Boot" "WARN" "Stan: yellow (wlasny klucz - custom ROM)." "Jesli to nie Twoj swiadomy wybor, zweryfikuj." ;;
  orange) add_finding "Rozruch" "Verified Boot" "CRIT" "Stan: orange (bootloader ODBLOKOWANY)." "Odblokowany bootloader = ryzyko podmiany systemu. Zablokuj, jesli nie potrzebujesz." "" "T1601" ;;
  red) add_finding "Rozruch" "Verified Boot" "CRIT" "Stan: red (weryfikacja NIEUDANA - system moze byc zmodyfikowany)." "Zbadaj - system nie przeszedl weryfikacji." "" "T1601" ;;
  *) [ -n "$VBS" ] && add_finding "Rozruch" "Verified Boot" "INFO" "Stan: $VBS" ;;
esac
# Bootloader zablokowany?
LOCKED="$(getp ro.boot.flash.locked)"
case "$LOCKED" in
  1) add_finding "Rozruch" "Bootloader" "OK" "Zablokowany (flash.locked=1)." ;;
  0) add_finding "Rozruch" "Bootloader" "WARN" "ODBLOKOWANY (flash.locked=0)." "Odblokowany bootloader pozwala wgrac dowolny obraz. Zablokuj jesli nieuzywany." ;;
esac
# SELinux
if have getenforce; then
  m="$(getenforce 2>/dev/null)"
  case "$m" in
    Enforcing) add_finding "Rozruch" "SELinux" "OK" "Enforcing." ;;
    Permissive) add_finding "Rozruch" "SELinux" "CRIT" "Permissive - polityka nie jest wymuszana." "Permissive na telefonie to powazne oslabienie (typowe po modyfikacji). Przywroc Enforcing." "" "T1601" ;;
    *) [ -n "$m" ] && add_finding "Rozruch" "SELinux" "INFO" "$m" ;;
  esac
fi
# ro.debuggable / ro.secure
DBG="$(getp ro.debuggable)"; SEC="$(getp ro.secure)"
[ "$DBG" = "1" ] && add_finding "Rozruch" "Kompilacja debuggable" "WARN" "ro.debuggable=1 - kompilacja debugowalna (userdebug/eng)." "Produkcyjny telefon powinien miec ro.debuggable=0."
# Root - heurystyka
ROOTSIGN=""
for p in /sbin/su /system/bin/su /system/xbin/su /su/bin/su /magisk /sbin/.magisk /data/adb/magisk; do
  [ -e "$p" ] && ROOTSIGN="$ROOTSIGN$p "
done
have su && ROOTSIGN="$ROOTSIGN su(w PATH) "
if have pm; then
  pm list packages 2>/dev/null | grep -Eiq 'com.topjohnwu.magisk|eu.chainfire.supersu|com.koushikdutta.superuser' && ROOTSIGN="$ROOTSIGN (apka root) "
fi
if [ -n "$ROOTSIGN" ]; then
  add_finding "Rozruch" "Oznaki roota" "WARN" "Wykryto: $ROOTSIGN" "Jesli NIE rootowales telefonu swiadomie - to powazny sygnal. Root omija wiekszosc zabezpieczen Androida." "" "T1601"
else
  add_finding "Rozruch" "Root" "OK" "Brak typowych oznak roota." ""
fi

# =====================================================================
# 3. SZYFROWANIE / EKRAN
# =====================================================================
head_sec "Szyfrowanie i ekran blokady"
CRYPTO="$(getp ro.crypto.state)"; CTYPE="$(getp ro.crypto.type)"
case "$CRYPTO" in
  encrypted) add_finding "Szyfrowanie" "Szyfrowanie danych" "OK" "Wlaczone (typ: ${CTYPE:-?})." ;;
  unencrypted) add_finding "Szyfrowanie" "Szyfrowanie danych" "CRIT" "WYLACZONE - dane bez szyfrowania." "Wlacz szyfrowanie (nowe Androidy maja domyslnie; brak = ryzyko przy kradziezy)." ;;
  *) [ -n "$CRYPTO" ] && add_finding "Szyfrowanie" "Szyfrowanie danych" "INFO" "Stan: $CRYPTO" ;;
esac
if [ "$SETTINGS_OK" = "1" ]; then
  LOCKTO="$(sget system screen_off_timeout)"
  [ -n "$LOCKTO" ] && [ "$LOCKTO" -gt 120000 ] 2>/dev/null && add_finding "Ekran" "Czas do wygaszenia" "INFO" "screen_off_timeout=$((LOCKTO/1000)) s" "Dlugi czas do wygaszenia wydluza okno dostepu do odblokowanego telefonu."
fi

# =====================================================================
# 4. DEBUGOWANIE / ADB
# =====================================================================
head_sec "Debugowanie i ADB"
if [ "$SETTINGS_OK" = "1" ]; then
  DEVOPT="$(sget global development_settings_enabled)"
  ADBE="$(sget global adb_enabled)"
  ADBWIFI="$(sget global adb_wifi_enabled)"
  [ "$DEVOPT" = "1" ] && add_finding "Debug" "Opcje programisty" "WARN" "Wlaczone." "Jesli nie uzywasz, wylacz (Ustawienia > Opcje programisty)."
  if [ "$ADBE" = "1" ]; then add_finding "Debug" "Debugowanie USB (ADB)" "WARN" "Wlaczone." "Wylacz, gdy nie programujesz - ADB daje szeroki dostep do telefonu." "" "T1430"; fi
  if [ "$ADBWIFI" = "1" ]; then add_finding "Debug" "Debugowanie bezprzewodowe (ADB po Wi-Fi)" "CRIT" "Wlaczone." "Wylacz natychmiast, gdy nie uzywasz - ADB po sieci to powazne ryzyko zdalnego przejecia." "" "T1430"; fi
  OEM="$(sget global oem_unlock_allowed 2>/dev/null)"
  [ "$OEM" = "1" ] && add_finding "Debug" "Odblokowanie OEM" "WARN" "Dozwolone (oem_unlock_allowed=1)." "Pozwala odblokowac bootloader. Wylacz, jesli nie modyfikujesz systemu."
else
  add_finding "Debug" "ADB/Opcje programisty" "INFO" "Niedostepne bez dostepu do 'settings'." "Sprawdz recznie w Ustawieniach lub uruchom przez ADB."
fi

# =====================================================================
# 5. PLAY PROTECT / INSTALACJA APLIKACJI
# =====================================================================
head_sec "Instalacja aplikacji i Play Protect"
if [ "$SETTINGS_OK" = "1" ]; then
  PV="$(sget global package_verifier_user_consent)"
  PVE="$(sget global package_verifier_enable)"
  if [ "$PV" = "-1" ] || [ "$PVE" = "0" ]; then
    add_finding "Aplikacje" "Weryfikacja aplikacji (Play Protect)" "WARN" "Wylaczona (package_verifier)." "Wlacz Google Play Protect (skanowanie aplikacji)." "" "T1406"
  else
    add_finding "Aplikacje" "Weryfikacja aplikacji (Play Protect)" "OK" "Wlaczona." ""
  fi
  VADB="$(sget global verifier_verify_adb_installs)"
  [ "$VADB" = "0" ] && add_finding "Aplikacje" "Weryfikacja instalacji z ADB" "WARN" "Wylaczona." "Wlacz verifier_verify_adb_installs=1 - skanuje tez aplikacje instalowane przez ADB."
fi
# Aplikacje third-party i sideloadowane
if have pm; then
  TP="$(pm list packages -3 2>/dev/null | wc -l)"
  [ "$TP" -gt 0 ] 2>/dev/null && add_finding "Aplikacje" "Aplikacje zewnetrzne (nie systemowe)" "INFO" "Liczba: $TP" "Przejrzyj liste: pm list packages -3. Usun nieznane."
  # sideloadowane: instalator != sklep
  if [ "$DO_STANDARD" = "1" ]; then
    # Zglaszamy aplikacje, ktorych instalator NIE jest znanym sklepem.
    # installer=null tez zglaszamy - to typowy slad wgrania z boku (adb/APK).
    SIDE="$(pm list packages -3 -i 2>/dev/null | grep -Ev 'installer=com.android.vending|installer=com.google|installer=com.aurora|installer=org.fdroid|installer=com.android.packageinstaller' | sed 's/package://; s/  */ /g' | head -25)"
    [ -n "$SIDE" ] && add_finding "Aplikacje" "Aplikacje spoza sklepu (sideload)" "WARN" "$SIDE" "Aplikacje spoza Sklepu Play/F-Droid (lub installer=null = wgrane recznie). Zweryfikuj zrodlo kazdej - to czesta droga malware." "" "T1476"
  fi
fi

# =====================================================================
# 6. NIEBEZPIECZNE USTAWIENIA APLIKACJI (czeste wektory malware)
# =====================================================================
head_sec "Uprawnienia specjalne aplikacji"
if [ "$SETTINGS_OK" = "1" ]; then
  ACC="$(sget secure enabled_accessibility_services)"
  if [ -n "$ACC" ] && [ "$ACC" != "null" ]; then
    add_finding "Aplikacje" "Uslugi ulatwien dostepu (accessibility)" "WARN" "Wlaczone dla:\n$(echo "$ACC" | tr ':' '\n' | head -15)" "Ulatwienia dostepu moga czytac ekran i klikac za Ciebie - czesty wektor malware/bankerow. Zostaw tylko zaufane." "" "T1417"
  else
    add_finding "Aplikacje" "Uslugi ulatwien dostepu" "OK" "Brak wlaczonych." ""
  fi
  NL="$(sget secure enabled_notification_listeners)"
  if [ -n "$NL" ] && [ "$NL" != "null" ]; then
    add_finding "Aplikacje" "Dostep do powiadomien" "INFO" "$(echo "$NL" | tr ':' '\n' | head -15)" "Aplikacje czytajace powiadomienia moga przechwytywac kody SMS/2FA. Zweryfikuj liste."
  fi
  # Domyslny instalator / nieznane zrodla (starsze Androidy)
  INM="$(sget secure install_non_market_apps 2>/dev/null)"
  [ "$INM" = "1" ] && add_finding "Aplikacje" "Instalacja z nieznanych zrodel (globalnie)" "WARN" "Wlaczona (starszy mechanizm)." "Wylacz globalne 'nieznane zrodla'."
fi
# Device admin / menedzer urzadzenia
if have dumpsys; then
  DA="$(dumpsys device_policy 2>/dev/null | grep -iE 'admin=|Active admin' | head -10)"
  [ -n "$DA" ] && add_finding "Aplikacje" "Aktywni administratorzy urzadzenia" "INFO" "$DA" "Administrator urzadzenia ma silne uprawnienia (blokada, kasowanie). Zweryfikuj - malware tego naduzywa." "" "T1626"
fi

# =====================================================================
# 7. SIEC
# =====================================================================
head_sec "Siec"
if [ "$SETTINGS_OK" = "1" ]; then
  # Prywatny DNS
  PDNS="$(sget global private_dns_mode)"; PDNSH="$(sget global private_dns_specifier)"
  case "$PDNS" in
    hostname) add_finding "Siec" "Prywatny DNS (DoT)" "OK" "Wlaczony: $PDNSH" ;;
    opportunistic|"") add_finding "Siec" "Prywatny DNS" "INFO" "Tryb automatyczny/oportunistyczny." "Rozwaz wymuszenie prywatnego DNS (np. dns.google / cloudflare) dla ochrony zapytan." ;;
    off) add_finding "Siec" "Prywatny DNS" "WARN" "Wylaczony." "Wlacz prywatny DNS (Ustawienia > Siec > Prywatny DNS)." ;;
  esac
  # Proxy
  PROXY="$(sget global http_proxy)"; PROXYH="$(sget global global_http_proxy_host)"
  if [ -n "$PROXY" ] && [ "$PROXY" != "null" ] && [ "$PROXY" != ":0" ]; then
    add_finding "Siec" "Proxy HTTP" "WARN" "Ustawione: $PROXY $PROXYH" "Nieoczekiwane proxy moze przechwytywac ruch. Usun, jesli nie Twoje." "" "T1557"
  else
    add_finding "Siec" "Proxy HTTP" "OK" "Brak globalnego proxy." ""
  fi
  # Always-on VPN
  AOV="$(sget global always_on_vpn_app 2>/dev/null)"
  [ -n "$AOV" ] && [ "$AOV" != "null" ] && add_finding "Siec" "Always-on VPN" "INFO" "Aplikacja: $AOV" "Zweryfikuj, czy to Twoja zaufana aplikacja VPN (nie obcy tunel)."
fi
# Porty nasluchujace (Termux widzi ograniczony zakres)
if have ss; then
  LST="$(ss -tulnH 2>/dev/null | awk '{print $1, $5}' | sort -u | head -30)"
  [ -n "$LST" ] && add_finding "Siec" "Porty nasluchujace (widoczne)" "INFO" "$LST" "Na Androidzie widok moze byc ograniczony. Porty na 0.0.0.0/:: sprawdz szczegolnie."
fi
# Hotspot / tethering (getprop czasem pokazuje)
TETH="$(getp net.tethering.noprovisioning 2>/dev/null)"
[ -n "$TETH" ] && add_finding "Siec" "Tethering/hotspot" "INFO" "net.tethering.noprovisioning=$TETH" ""

# =====================================================================
# 8. PRYWATNOSC / LOKALIZACJA
# =====================================================================
head_sec "Prywatnosc"
if [ "$SETTINGS_OK" = "1" ]; then
  LOC="$(sget secure location_mode)"
  [ "$LOC" = "0" ] && add_finding "Prywatnosc" "Lokalizacja" "OK" "Wylaczona globalnie." ""
  # Pozorna lokalizacja (mock) - aplikacja ustawiona jako dostawca
  MOCK="$(sget secure mock_location 2>/dev/null)"
  [ "$MOCK" = "1" ] && add_finding "Prywatnosc" "Pozorna lokalizacja (mock)" "WARN" "Wlaczona." "Jesli nie testujesz aplikacji - wylacz; moze falszowac Twoja pozycje."
  # Stay awake podczas ladowania (opcja programisty)
  STAY="$(sget global stay_on_while_plugged_in 2>/dev/null)"
  [ -n "$STAY" ] && [ "$STAY" != "0" ] && add_finding "Prywatnosc" "Ekran aktywny podczas ladowania" "INFO" "stay_on_while_plugged_in=$STAY" "Opcja programisty - ekran nie gasnie przy ladowaniu."
fi

# =====================================================================
# 9. CERTYFIKATY / AKTUALIZACJE / POZOSTALE
# =====================================================================
head_sec "Certyfikaty i pozostale"
# Uzytkownika dodane certyfikaty CA (czasem czytelne)
for cad in /data/misc/user/0/cacerts-added /data/misc/keychain/cacerts-added; do
  if [ -d "$cad" ]; then
    n="$(ls -1 "$cad" 2>/dev/null | wc -l)"
    [ "$n" -gt 0 ] 2>/dev/null && add_finding "Certyfikaty" "Dodane certyfikaty CA uzytkownika" "WARN" "Liczba: $n (w $cad)" "Dodany CA pozwala przechwytywac HTTPS. Jesli nie dodawales swiadomie - usun (Ustawienia > Zabezpieczenia > Certyfikaty)." "" "T1557"
  fi
done
# Czas automatyczny (wazny dla certyfikatow)
if [ "$SETTINGS_OK" = "1" ]; then
  ATIME="$(sget global auto_time)"
  [ "$ATIME" = "0" ] && add_finding "System" "Automatyczny czas" "INFO" "Wylaczony." "Reczny czas moze psuc walidacje certyfikatow."
fi

# =====================================================================
# PODSUMOWANIE + WSKAZNIK ZAGROZENIA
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
printf '%s\n' "$CATS" | while IFS= read -r c; do :; done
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

# =====================================================================
# POROWNANIE Z POPRZEDNIM RAPORTEM
# =====================================================================
DIFF_TXT=""
if [ -n "$POROWNAJ" ] && [ -r "$POROWNAJ" ]; then
  head_sec "Porownanie z poprzednim raportem"
  prevtmp="$(mktemp 2>/dev/null || echo "$OUTDIR/.prev_$$")"
  grep -oE '"cat":"[^"]*","check":"[^"]*","status":"[^"]*"' "$POROWNAJ" 2>/dev/null | \
    sed -E 's/"cat":"([^"]*)","check":"([^"]*)","status":"([^"]*)"/\1|\2=\3/' > "$prevtmp"
  while IFS="$US" read -r cat check status detail rec ref; do
    [ -z "$status" ] && continue
    key="$cat|$check"; pv="$(grep -F "$key=" "$prevtmp" 2>/dev/null | head -1 | sed 's/.*=//')"
    if [ -z "$pv" ]; then DIFF_TXT="$DIFF_TXT[NOWE] $key = $status"$'\n'
    elif [ "$pv" != "$status" ]; then DIFF_TXT="$DIFF_TXT[ZMIANA] $key : $pv -> $status"$'\n'; fi
  done < "$TMPF"
  if [ -n "$DIFF_TXT" ]; then
    printf '%s' "$DIFF_TXT" | while IFS= read -r d; do printf "  ${C_CYAN}%s${C_RST}\n" "$d"; done
    add_finding "Porownanie" "Zmiany od poprzedniego audytu" "INFO" "$DIFF_TXT" "Nowe pozycje warto zbadac."
  else printf "  ${C_GRN}Brak zmian.${C_RST}\n"; fi
  rm -f "$prevtmp" 2>/dev/null
fi

# =====================================================================
# EKSPORT JSON
# =====================================================================
json_esc() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g'; }
{
  printf '{\n'
  printf '  "generated":"%s",\n' "$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
  printf '  "device":"%s %s",\n' "$(json_esc "$BRAND")" "$(json_esc "$MODEL")"
  printf '  "android":"%s", "sdk":"%s",\n' "$(json_esc "$AVER")" "$(json_esc "$SDK")"
  printf '  "env":"%s", "root":%s,\n' "$ENV_KIND" "$IS_ROOT"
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

# =====================================================================
# PLIK NAPRAWCZY
# =====================================================================
if [ -s "$TMPFIX" ]; then
  {
    printf '#!/usr/bin/env bash\n'
    printf '# ============================================================\n'
    printf '#  Naprawa_%s.sh  -  WYGENEROWANO AUTOMATYCZNIE\n' "$STAMP"
    printf '#  Amator Code (c) 2026\n'
    printf '# ------------------------------------------------------------\n'
    printf '#  UWAGA: na Androidzie wiekszosc zmian robi sie w USTAWIENIACH\n'
    printf '#  (nie z powloki). Ponizsze komendy "adb shell settings put"\n'
    printf '#  dzialaja tylko przez ADB lub z rootem. NIE uruchamiaj w ciemno.\n'
    printf '#  1. Przeczytaj kazda linie.  2. Zrob kopie.  3. Wykonaj recznie.\n'
    printf '# ============================================================\n'
    printf 'echo "Przejrzyj ten plik PRZED uruchomieniem. Wiekszosc zmian zrob w Ustawieniach."; exit 0\n\n'
    cat "$TMPFIX"
  } > "$FIXSH" 2>/dev/null
  chmod +x "$FIXSH" 2>/dev/null
  printf "  ${C_CYAN}Plik napraw: %s${C_RST}\n" "$FIXSH"
fi

# =====================================================================
# RAPORT HTML
# =====================================================================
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
<title>Raport bezpieczenstwa Android</title>
<style>
 body{font-family:'Segoe UI',Roboto,Arial,sans-serif;background:#0f1720;color:#e6edf3;margin:0;padding:16px}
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
<h1>Raport bezpieczenstwa Android (v2.0)</h1>
<div class='sig'>Amator Code &copy; 2026</div>
<div class='sub'>Wygenerowano: $(date '+%Y-%m-%d %H:%M' 2>/dev/null) &middot; ${BRAND} ${MODEL} &middot; Android ${AVER} &middot; Srodowisko: ${ENV_KIND} &middot; Tryb: ${TRYB}</div>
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
<p class='sub' style='margin-top:14px'>Narzedzie tylko do odczytu. Heurystyka - zweryfikuj przed zmiana. Odwolania: MITRE ATT&amp;CK (Mobile) / CIS.</p>
<script>
 function af(f){document.querySelectorAll('tr.row').forEach(function(r){r.classList.toggle('hidden',!(f==='all'||r.dataset.status===f));});
 document.querySelectorAll('.filters button').forEach(function(b){b.classList.toggle('on',b.dataset.f===f);});}
 document.querySelectorAll('.filters button').forEach(function(b){b.onclick=function(){af(b.dataset.f);};});
 document.querySelectorAll('.card').forEach(function(c){c.onclick=function(){af(c.dataset.filter);};});
</script>
</body></html>
HTMLEOF
printf "  ${C_CYAN}Raport HTML: %s${C_RST}\n" "$HTML"
fi

rm -f "$TMPF" "$TMPFIX" 2>/dev/null
printf "\n  ${C_GRN}Gotowe. Liczba testow: %s${C_RST}\n" "$((CNT_OK+CNT_WARN+CNT_CRIT+CNT_INFO))"
