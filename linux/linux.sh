#!/bin/sh
set -u

APP_NAME="Fluidus"
APP_PKG="fluidus"
APP_CMD="fluidus"
MIN_PY_MAJOR=3
MIN_PY_MINOR=8
BASE_FLAGS="--disable-pip-version-check --no-input --progress-bar off"

TTY_OK=0
ANSI_OK=0
UTF8=0
KEEP_LOG=0
REFRESHED=0
BUILD_TRIED=0
PATH_OK=1
IS_ROOT=0
PRIV_READY=0
PRIV_FG=0
RS_FG=0
CHOICE=1
CUR_PID=""
LOG=""
PY=""
PM=""
SUDO=""
MODE=""
PIP_PY=""
PIP_FLAGS="$BASE_FLAGS"
BIN_DIR=""
VENV_DIR=""
LINK_DIR=""
CMD_PATH=""
PKG_BASE=""
PKG_VENV=""
PKG_BUILD=""
DISTRO=""
ARCH=""
SF=""
ESC=""
RST=""
BOLD=""
DIM=""
RED=""
GREEN=""
YELLOW=""
BLUE=""
MAGENTA=""
CYAN=""
GRAY=""
CLR=""
HIDE_CUR=""
SHOW_CUR=""
SYM_OK=""
SYM_ERR=""
SYM_WARN=""
SYM_INFO=""
SYM_RUN=""
SYM_SEC=""
SYM_DONE=""
BOX_TOP=""
BOX_SIDE=""
BOX_BOT=""

PIP_ROOT_USER_ACTION=ignore
export PIP_ROOT_USER_ACTION

setup_ui() {
    ESC=$(printf '\033')
    if [ -t 1 ] && [ "${TERM:-dumb}" != "dumb" ]; then
        ANSI_OK=1
    fi
    case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
        *[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) UTF8=1 ;;
    esac
    if [ "$ANSI_OK" = "1" ]; then
        CLR="${ESC}[2K"
        HIDE_CUR="${ESC}[?25l"
        SHOW_CUR="${ESC}[?25h"
        if [ -z "${NO_COLOR:-}" ]; then
            RST="${ESC}[0m"
            BOLD="${ESC}[1m"
            DIM="${ESC}[2m"
            RED="${ESC}[1;31m"
            GREEN="${ESC}[1;32m"
            YELLOW="${ESC}[1;33m"
            BLUE="${ESC}[1;34m"
            MAGENTA="${ESC}[1;35m"
            CYAN="${ESC}[1;36m"
            GRAY="${ESC}[0;90m"
        fi
    fi
    if [ "$UTF8" = "1" ]; then
        SYM_OK="✔"
        SYM_ERR="✘"
        SYM_WARN="!"
        SYM_INFO="•"
        SYM_RUN="➜"
        SYM_SEC="▶"
        SYM_DONE="★"
        BOX_TOP="┌─"
        BOX_SIDE="│"
        BOX_BOT="└──────────────"
    else
        SYM_OK="[ok]"
        SYM_ERR="[x]"
        SYM_WARN="[!]"
        SYM_INFO="*"
        SYM_RUN="->"
        SYM_SEC=">>"
        SYM_DONE="**"
        BOX_TOP="+--"
        BOX_SIDE="|"
        BOX_BOT="+--------------"
    fi
}

init_tty() {
    if ( : < /dev/tty ) 2>/dev/null; then
        TTY_OK=1
    fi
}

init_log() {
    LOG=$(mktemp "${TMPDIR:-/tmp}/fluidus-install.XXXXXX" 2>/dev/null) || LOG="${TMPDIR:-/tmp}/fluidus-install.$$"
    : > "$LOG" 2>/dev/null
}

cleanup() {
    if [ -n "$CUR_PID" ]; then
        pkill -P "$CUR_PID" 2>/dev/null
        kill "$CUR_PID" 2>/dev/null
        CUR_PID=""
    fi
    printf '%s' "$SHOW_CUR"
    if [ -n "$LOG" ]; then
        rm -f "$LOG.rc"
        if [ "$KEEP_LOG" != "1" ]; then
            rm -f "$LOG"
        fi
    fi
}

on_signal() {
    cleanup
    printf '\n'
    err "Cancelled. Nothing else was changed."
    exit 130
}

say() {
    printf '  %s\n' "$*"
}

info() {
    printf '  %s%s%s %s\n' "$BLUE" "$SYM_INFO" "$RST" "$*"
}

ok() {
    printf '  %s%s%s %s\n' "$GREEN" "$SYM_OK" "$RST" "$*"
}

warn() {
    printf '  %s%s%s %s%s%s\n' "$YELLOW" "$SYM_WARN" "$RST" "$YELLOW" "$*" "$RST"
}

err() {
    printf '  %s%s%s %s%s%s\n' "$RED" "$SYM_ERR" "$RST" "$RED" "$*" "$RST" >&2
}

section() {
    printf '\n%s%s%s %s%s%s\n' "$MAGENTA" "$SYM_SEC" "$RST" "$BOLD" "$*" "$RST"
}

note_begin() {
    printf '\n  %s%s%s %s%s%s\n' "$CYAN" "$BOX_TOP" "$RST" "$BOLD" "$1" "$RST"
}

note_line() {
    printf '  %s%s%s %s\n' "$CYAN" "$BOX_SIDE" "$RST" "$1"
}

note_end() {
    printf '  %s%s%s\n\n' "$CYAN" "$BOX_BOT" "$RST"
}

die() {
    printf '\n'
    err "$*"
    if [ -s "$LOG" ]; then
        KEEP_LOG=1
        printf '  %sLog file: %s%s\n' "$GRAY" "$LOG" "$RST" >&2
    fi
    exit 1
}

show_log() {
    KEEP_LOG=1
    printf '\n  %sLast lines of the log:%s\n' "$DIM" "$RST"
    tail -n 15 "$LOG" 2>/dev/null | cut -c1-140 | sed 's/^/    /'
    printf '\n  %sFull log: %s%s\n' "$GRAY" "$LOG" "$RST"
}

banner() {
    printf '\n%s' "$CYAN"
    cat <<'EOF'
  +--------------------------------------------+
  |                                            |
  |        FLUIDUS  -  Linux Installer         |
  |                                            |
  +--------------------------------------------+
EOF
    printf '%s\n' "$RST"
    printf '  %sSets up %s and everything it needs, step by step.%s\n' "$GRAY" "$APP_NAME" "$RST"
}

ask_yn() {
    ay_prompt=$1
    ay_default=${2:-y}
    if [ "$TTY_OK" != "1" ]; then
        [ "$ay_default" = "y" ]
        return $?
    fi
    if [ "$ay_default" = "y" ]; then
        ay_hint="Y/n"
    else
        ay_hint="y/N"
    fi
    while :; do
        printf '  %s?%s %s %s[%s]%s ' "$MAGENTA" "$RST" "$ay_prompt" "$GRAY" "$ay_hint" "$RST"
        IFS= read -r ay_ans < /dev/tty || ay_ans=""
        case $ay_ans in
            "") [ "$ay_default" = "y" ]; return $? ;;
            [Yy]|[Yy][Ee][Ss]) return 0 ;;
            [Nn]|[Nn][Oo]) return 1 ;;
            *) printf '    %sPlease answer y or n.%s\n' "$YELLOW" "$RST" ;;
        esac
    done
}

ask_choice() {
    ac_prompt=$1
    ac_default=$2
    ac_max=$3
    CHOICE=$ac_default
    if [ "$TTY_OK" != "1" ]; then
        return 0
    fi
    while :; do
        printf '  %s?%s %s %s[%s]%s ' "$MAGENTA" "$RST" "$ac_prompt" "$GRAY" "$ac_default" "$RST"
        IFS= read -r ac_ans < /dev/tty || ac_ans=""
        if [ -z "$ac_ans" ]; then
            ac_ans=$ac_default
        fi
        case $ac_ans in
            *[!0-9]*) ;;
            *)
                if [ "$ac_ans" -ge 1 ] && [ "$ac_ans" -le "$ac_max" ]; then
                    CHOICE=$ac_ans
                    return 0
                fi
                ;;
        esac
        printf '    %sPlease type a number from 1 to %s.%s\n' "$YELLOW" "$ac_max" "$RST"
    done
}

press_enter() {
    if [ "$TTY_OK" != "1" ]; then
        return 0
    fi
    printf '  %sPress Enter to continue...%s' "$GRAY" "$RST"
    IFS= read -r _ < /dev/tty || :
}

spin_frame() {
    if [ "$UTF8" = "1" ]; then
        case $(( $1 % 10 )) in
            0) SF="⠋" ;;
            1) SF="⠙" ;;
            2) SF="⠹" ;;
            3) SF="⠸" ;;
            4) SF="⠼" ;;
            5) SF="⠴" ;;
            6) SF="⠦" ;;
            7) SF="⠧" ;;
            8) SF="⠇" ;;
            *) SF="⠏" ;;
        esac
    else
        case $(( $1 % 4 )) in
            0) SF="|" ;;
            1) SF="/" ;;
            2) SF="-" ;;
            *) SF="\\" ;;
        esac
    fi
}

run_step() {
    rs_msg=$1
    shift
    : > "$LOG" 2>/dev/null
    if [ "$ANSI_OK" = "1" ] && [ "$RS_FG" != "1" ]; then
        rs_rcf="$LOG.rc"
        rm -f "$rs_rcf"
        printf '%s' "$HIDE_CUR"
        ( "$@" >>"$LOG" 2>&1; printf '%s' "$?" > "$rs_rcf" ) &
        CUR_PID=$!
        rs_i=0
        while [ ! -s "$rs_rcf" ]; do
            spin_frame "$rs_i"
            rs_el=$((rs_i / 10))
            if [ "$rs_el" -ge 5 ]; then
                rs_t=" ${rs_el}s"
            else
                rs_t=""
            fi
            printf '\r%s  %s%s%s %s%s%s%s' "$CLR" "$CYAN" "$SF" "$RST" "$rs_msg" "$GRAY" "$rs_t" "$RST"
            rs_i=$((rs_i + 1))
            sleep 0.1 2>/dev/null || sleep 1
        done
        wait "$CUR_PID" 2>/dev/null
        CUR_PID=""
        rs_rc=$(cat "$rs_rcf" 2>/dev/null)
        rm -f "$rs_rcf"
        printf '\r%s%s' "$CLR" "$SHOW_CUR"
    else
        printf '  %s%s%s %s ...\n' "$CYAN" "$SYM_RUN" "$RST" "$rs_msg"
        "$@" >>"$LOG" 2>&1
        rs_rc=$?
    fi
    if [ -z "$rs_rc" ]; then
        rs_rc=1
    fi
    if [ "$rs_rc" -eq 0 ]; then
        ok "$rs_msg"
    else
        err "$rs_msg"
    fi
    return "$rs_rc"
}

run_priv() {
    rp_msg=$1
    shift
    RS_FG=$PRIV_FG
    run_step "$rp_msg" "$@"
    rp_rc=$?
    RS_FG=0
    return "$rp_rc"
}

require_linux() {
    case "$(uname -s 2>/dev/null)" in
        Linux) ;;
        *) die "This installer is for Linux only." ;;
    esac
    case "${PREFIX:-}" in
        *com.termux*) die "Termux detected. Please use the Termux installer instead of this one." ;;
    esac
    if [ -z "${HOME:-}" ] || [ ! -d "${HOME:-}" ]; then
        die "Your HOME folder is not set or does not exist."
    fi
}

detect_priv() {
    if [ "$(id -u)" = "0" ]; then
        IS_ROOT=1
        SUDO=""
        PRIV_READY=1
        return 0
    fi
    IS_ROOT=0
    if command -v sudo >/dev/null 2>&1; then
        SUDO="sudo"
    elif command -v doas >/dev/null 2>&1; then
        SUDO="doas"
    else
        SUDO=""
    fi
}

have_priv() {
    [ "$IS_ROOT" = "1" ] || [ -n "$SUDO" ]
}

ensure_priv() {
    if [ "$PRIV_READY" = "1" ]; then
        return 0
    fi
    case $SUDO in
        sudo)
            info "Asking sudo for permission - type your password if prompted"
            if sudo -v; then
                PRIV_READY=1
                if sudo -n true 2>/dev/null; then
                    PRIV_FG=0
                else
                    PRIV_FG=1
                fi
                return 0
            fi
            return 1
            ;;
        doas)
            PRIV_READY=1
            PRIV_FG=1
            return 0
            ;;
        *)
            return 1
            ;;
    esac
}

init_paths() {
    if [ "$IS_ROOT" = "1" ]; then
        VENV_DIR="/opt/fluidus/venv"
        LINK_DIR="/usr/local/bin"
    else
        VENV_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/fluidus/venv"
        LINK_DIR="$HOME/.local/bin"
    fi
}

set_packages() {
    case $PM in
        apt)
            PKG_BASE="python3 python3-pip ca-certificates"
            PKG_VENV="python3-venv"
            PKG_BUILD="build-essential python3-dev libssl-dev libffi-dev pkg-config cargo"
            ;;
        dnf|yum)
            PKG_BASE="python3 python3-pip ca-certificates"
            PKG_VENV=""
            PKG_BUILD="gcc make python3-devel openssl-devel libffi-devel pkgconf-pkg-config cargo"
            ;;
        pacman)
            PKG_BASE="python python-pip ca-certificates"
            PKG_VENV=""
            PKG_BUILD="base-devel openssl libffi pkgconf rust"
            ;;
        zypper)
            PKG_BASE="python3 python3-pip ca-certificates"
            PKG_VENV=""
            PKG_BUILD="gcc make python3-devel libopenssl-devel libffi-devel pkg-config cargo"
            ;;
        apk)
            PKG_BASE="python3 py3-pip ca-certificates"
            PKG_VENV=""
            PKG_BUILD="build-base python3-dev openssl-dev libffi-dev pkgconf cargo"
            ;;
        xbps)
            PKG_BASE="python3 python3-pip ca-certificates"
            PKG_VENV=""
            PKG_BUILD="base-devel python3-devel openssl-devel libffi-devel pkg-config cargo"
            ;;
        *)
            PKG_BASE=""
            PKG_VENV=""
            PKG_BUILD=""
            ;;
    esac
}

detect_system() {
    DISTRO=$( ( set +u; . /etc/os-release >/dev/null 2>&1 && printf '%s' "${PRETTY_NAME:-${NAME:-}}" ) 2>/dev/null )
    if [ -z "$DISTRO" ]; then
        DISTRO="Linux"
    fi
    ARCH=$(uname -m 2>/dev/null)
    if [ -z "$ARCH" ]; then
        ARCH="unknown"
    fi
    PM=""
    for ds_c in apt-get dnf yum pacman zypper apk xbps-install; do
        if command -v "$ds_c" >/dev/null 2>&1; then
            PM=$ds_c
            break
        fi
    done
    case $PM in
        apt-get) PM="apt" ;;
        xbps-install) PM="xbps" ;;
    esac
    set_packages
}

pm_update() {
    case $PM in
        apt) $SUDO env DEBIAN_FRONTEND=noninteractive apt-get update ;;
        zypper) $SUDO zypper --non-interactive refresh ;;
        apk) $SUDO apk update ;;
        xbps) $SUDO xbps-install -Sy ;;
        *) return 0 ;;
    esac
}

pm_install() {
    case $PM in
        apt) $SUDO env DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "$@" ;;
        dnf) $SUDO dnf install -y "$@" ;;
        yum) $SUDO yum install -y "$@" ;;
        pacman) $SUDO pacman -S --needed --noconfirm "$@" ;;
        zypper) $SUDO zypper --non-interactive install --no-recommends "$@" ;;
        apk) $SUDO apk add --no-cache "$@" ;;
        xbps) $SUDO xbps-install -y "$@" ;;
        *) return 1 ;;
    esac
}

pm_install_each() {
    pe_fail=0
    for pe_p in "$@"; do
        pm_install "$pe_p" || pe_fail=$((pe_fail + 1))
    done
    [ "$pe_fail" -lt "$#" ]
}

refresh_lists() {
    if [ "$REFRESHED" = "1" ]; then
        return 0
    fi
    REFRESHED=1
    case $PM in
        apt|zypper|apk|xbps) ;;
        *) return 0 ;;
    esac
    run_priv "Refreshing package lists" pm_update || warn "Could not refresh package lists (continuing anyway)"
    return 0
}

install_pkgs() {
    ip_msg=$1
    shift
    ensure_priv || return 1
    refresh_lists
    if run_priv "$ip_msg" pm_install "$@"; then
        return 0
    fi
    warn "Installing everything at once failed - trying one package at a time"
    run_priv "$ip_msg (one by one)" pm_install_each "$@"
}

find_python() {
    PY=""
    for fp_c in python3 python; do
        if command -v "$fp_c" >/dev/null 2>&1; then
            if "$fp_c" -c 'import sys; sys.exit(0 if sys.version_info[0] == 3 else 1)' >/dev/null 2>&1; then
                PY=$(command -v "$fp_c")
                return 0
            fi
        fi
    done
    return 1
}

py_ok() {
    "$PY" -c "import sys; sys.exit(0 if sys.version_info >= ($MIN_PY_MAJOR, $MIN_PY_MINOR) else 1)" >/dev/null 2>&1
}

py_ver() {
    "$1" -c 'import sys; print("%d.%d.%d" % sys.version_info[:3])' 2>/dev/null
}

pip_ok() {
    "$PY" -m pip --version >/dev/null 2>&1
}

is_externally_managed() {
    "$PY" -c 'import os, sys, sysconfig
if sys.prefix != sys.base_prefix:
    sys.exit(1)
sys.exit(0 if os.path.exists(os.path.join(sysconfig.get_path("stdlib"), "EXTERNALLY-MANAGED")) else 1)' >/dev/null 2>&1
}

user_bin() {
    ub_dir=$("$PY" -c 'import os, site; print(os.path.join(site.getuserbase(), "bin"))' 2>/dev/null)
    if [ -z "$ub_dir" ]; then
        ub_dir="$HOME/.local/bin"
    fi
    printf '%s' "$ub_dir"
}

pip_install() {
    "$PIP_PY" -m pip install $PIP_FLAGS "$@"
}

looks_like_network_error() {
    tail -n 60 "$LOG" 2>/dev/null | grep -qiE 'NewConnectionError|Name or service not known|Temporary failure in name resolution|Connection timed out|Max retries exceeded|ProxyError|SSLError|CERTIFICATE_VERIFY_FAILED|Network is unreachable'
}

explain_pip_failure() {
    show_log
    if looks_like_network_error; then
        printf '\n'
        warn "This looks like a network problem."
        say "Check your internet connection, VPN or proxy settings, and that the system clock is correct."
        say "On very minimal systems, the ${BOLD}ca-certificates${RST} package may also be missing."
    elif grep -qiE 'No matching distribution|Could not find a version|requires a different Python' "$LOG" 2>/dev/null; then
        printf '\n'
        warn "pip could not find a version of that package that works with your Python."
        if [ -n "$PIP_PY" ]; then
            say "Your Python is $(py_ver "$PIP_PY"). A newer Python may be required."
        fi
    fi
}

show_plan() {
    section "Welcome"
    note_begin "What this installer will do"
    note_line "1. Check your system, Python $MIN_PY_MAJOR.$MIN_PY_MINOR+ and pip"
    note_line "2. Install missing system packages ${GRAY}(only if needed, and it asks first)${RST}"
    note_line "3. Install ${BOLD}cryptography${RST}, ${BOLD}argon2-cffi${RST}, ${BOLD}textual${RST} and ${BOLD}$APP_PKG${RST} with pip"
    note_line "4. Make sure the ${BOLD}$APP_CMD${RST} command works"
    note_line ""
    note_line "Every step is shown while it happens. Press Ctrl+C at any time to stop."
    note_end
    if ! ask_yn "Ready to start?" y; then
        say "No changes were made."
        return 1
    fi
    return 0
}

install_base() {
    if [ -z "$PM" ]; then
        err "I can't install Python automatically on this system."
        say "Please install Python $MIN_PY_MAJOR.$MIN_PY_MINOR or newer and pip with your package manager,"
        say "then run this installer again."
        return 1
    fi
    if ! have_priv; then
        err "Python or pip is missing, and I have no administrator rights to install them."
        say "Run this installer as root, or ask your administrator to install Python 3 and pip."
        return 1
    fi
    if [ "$IS_ROOT" != "1" ]; then
        note_begin "Why do I need your permission?"
        note_line "Python and pip are system programs. Installing them changes system folders,"
        note_line "so this one step needs administrator rights (${BOLD}$SUDO${RST})."
        note_line "Your password is typed into $SUDO itself - this installer never sees it."
        note_end
    fi
    if ! ask_yn "Install the missing system packages now?" y; then
        return 1
    fi
    install_pkgs "Installing Python and pip" $PKG_BASE || { show_log; return 1; }
    find_python
    if [ -n "$PY" ] && py_ok && pip_ok; then
        ok "Python and pip are ready"
        return 0
    fi
    err "Python and pip are still not usable after the install."
    show_log
    return 1
}

ensure_base() {
    section "Checking your system"
    ok "Distribution: $DISTRO ($ARCH)"
    if [ -n "$PM" ]; then
        ok "Package manager: $PM"
    else
        warn "No supported package manager found (apt, dnf, yum, pacman, zypper, apk, xbps)"
    fi
    find_python
    eb_need=0
    if [ -z "$PY" ]; then
        warn "Python 3 is not installed"
        eb_need=1
    elif ! py_ok; then
        err "Python $(py_ver "$PY") was found, but $MIN_PY_MAJOR.$MIN_PY_MINOR or newer is required."
        say "Install a newer Python from your distribution (for example python3.11 or python3.12),"
        say "or use a tool such as pyenv, then run this installer again."
        return 1
    else
        ok "Python: $(py_ver "$PY") at $PY"
        if pip_ok; then
            ok "pip: $("$PY" -m pip --version 2>/dev/null | cut -d' ' -f1-2)"
        else
            warn "pip is not installed"
            eb_need=1
        fi
    fi
    if [ "$eb_need" = "0" ]; then
        return 0
    fi
    install_base
}

check_network() {
    section "Checking your connection"
    if run_step "Reaching pypi.org" "$PY" -c "import urllib.request; urllib.request.urlopen('https://pypi.org/', timeout=15).read(1)"; then
        return 0
    fi
    warn "I could not reach pypi.org. I'll still try, because pip may use its own proxy settings."
    return 0
}

teach_pep668() {
    note_begin "Your system protects its own Python (PEP 668)"
    note_line "Your Linux distribution manages system Python packages itself (apt, dnf, pacman...)."
    note_line "If pip also wrote into those same folders, the two could overwrite each other"
    note_line "and break system tools. That is why pip says ${BOLD}externally-managed-environment${RST}."
    note_line ""
    note_line "The clean solution is a ${BOLD}virtual environment${RST} (venv): a private folder with its"
    note_line "own Python packages, used only by $APP_NAME. Nothing else on your system is touched,"
    note_line "and removing it later is as simple as deleting that one folder."
    note_end
}

apply_mode() {
    PIP_FLAGS=$BASE_FLAGS
    case $MODE in
        venv)
            PIP_PY="$VENV_DIR/bin/python"
            BIN_DIR=$LINK_DIR
            ;;
        user)
            PIP_PY=$PY
            PIP_FLAGS="$PIP_FLAGS --user"
            BIN_DIR=$(user_bin)
            ;;
        forced)
            PIP_PY=$PY
            if [ "$IS_ROOT" = "1" ]; then
                PIP_FLAGS="$PIP_FLAGS --break-system-packages"
                BIN_DIR=""
            else
                PIP_FLAGS="$PIP_FLAGS --user --break-system-packages"
                BIN_DIR=$(user_bin)
            fi
            ;;
        system)
            PIP_PY=$PY
            BIN_DIR=""
            ;;
        active)
            PIP_PY="$VIRTUAL_ENV/bin/python"
            BIN_DIR="$VIRTUAL_ENV/bin"
            ;;
    esac
}

choose_mode() {
    section "Choosing where to install"
    if [ -n "${VIRTUAL_ENV:-}" ] && [ -x "${VIRTUAL_ENV:-}/bin/python" ]; then
        MODE="active"
        apply_mode
        info "A virtual environment is active ($VIRTUAL_ENV) - installing into it."
        return 0
    fi
    if is_externally_managed; then
        teach_pep668
        printf '  %s1)%s %sVirtual environment%s %s(recommended)%s\n' "$GREEN" "$RST" "$BOLD" "$RST" "$GREEN" "$RST"
        printf '       %sFolder:  %s%s\n' "$GRAY" "$VENV_DIR" "$RST"
        printf '       %sCommand: %s/%s%s\n' "$GRAY" "$LINK_DIR" "$APP_CMD" "$RST"
        printf '  %s2)%s %sSystem-wide%s using --break-system-packages\n' "$YELLOW" "$RST" "$BOLD" "$RST"
        printf '       %sWorks, but can conflict with packages from your distribution%s\n' "$GRAY" "$RST"
        printf '  %s3)%s Cancel\n\n' "$RED" "$RST"
        ask_choice "Your choice" 1 3
        case $CHOICE in
            2)
                warn "This bypasses a safety feature of your distribution."
                if ask_yn "Are you sure?" n; then
                    MODE="forced"
                else
                    info "Good call - using a virtual environment instead."
                    MODE="venv"
                fi
                ;;
            3)
                say "No changes were made."
                return 1
                ;;
            *)
                MODE="venv"
                ;;
        esac
    elif [ "$IS_ROOT" = "1" ]; then
        MODE="system"
        info "Running as root - installing system-wide with pip."
    else
        MODE="user"
        info "Installing for your user only (pip --user). No administrator rights needed."
    fi
    apply_mode
    return 0
}

make_venv() {
    if [ -f "$VENV_DIR/pyvenv.cfg" ]; then
        if [ -x "$VENV_DIR/bin/python" ] && "$VENV_DIR/bin/python" -m pip --version >/dev/null 2>&1; then
            ok "Reusing the existing virtual environment"
            return 0
        fi
        warn "The existing virtual environment is broken - creating it again"
        rm -rf "$VENV_DIR"
    elif [ -e "$VENV_DIR" ]; then
        err "$VENV_DIR already exists and is not a virtual environment."
        return 1
    fi
    if ! mkdir -p "$(dirname "$VENV_DIR")"; then
        err "Could not create $(dirname "$VENV_DIR")"
        return 1
    fi
    if run_step "Creating the virtual environment" "$PY" -m venv "$VENV_DIR"; then
        return 0
    fi
    rm -rf "$VENV_DIR"
    if [ -n "$PKG_VENV" ] && have_priv; then
        note_begin "Python's venv module is missing"
        note_line "Some distributions ship venv support as a separate package (${BOLD}$PKG_VENV${RST})."
        note_end
        if ask_yn "Install it now?" y; then
            if install_pkgs "Installing venv support" $PKG_VENV; then
                if run_step "Creating the virtual environment" "$PY" -m venv "$VENV_DIR"; then
                    return 0
                fi
                rm -rf "$VENV_DIR"
            fi
        fi
    fi
    show_log
    return 1
}

prepare_target() {
    if [ "$MODE" != "venv" ]; then
        return 0
    fi
    section "Preparing the virtual environment"
    note_begin "What is happening here"
    note_line "I create a private Python environment for $APP_NAME in:"
    note_line "  ${BOLD}$VENV_DIR${RST}"
    note_line "By hand, that is the same as:"
    note_line "  ${BOLD}python3 -m venv $VENV_DIR${RST}"
    note_line "  ${BOLD}$VENV_DIR/bin/pip install $APP_PKG${RST}"
    note_line "Then I link its command into ${BOLD}$LINK_DIR${RST} so you can simply type ${BOLD}$APP_CMD${RST}."
    note_end
    make_venv
}

teach_build() {
    note_begin "pip needs to compile something"
    note_line "Libraries such as ${BOLD}cryptography${RST} normally come as ready-made files (wheels)."
    note_line "None was available for your system, so pip has to build the library itself."
    note_line "That needs a C compiler, OpenSSL and libffi headers, and the Rust compiler."
    note_line "I can install them now. The build itself may take a few minutes."
    note_end
}

install_build_deps() {
    if [ -z "$PM" ] || [ -z "$PKG_BUILD" ]; then
        err "I can't install build tools automatically on this system."
        say "Please install a C compiler, Rust, and the OpenSSL and libffi development headers,"
        say "then run this installer again."
        return 1
    fi
    if ! have_priv; then
        err "Build tools are missing and I have no administrator rights to install them."
        return 1
    fi
    install_pkgs "Installing compiler tools" $PKG_BUILD
}

install_native() {
    in_name=$1
    if run_step "Installing $in_name" pip_install --upgrade "$in_name"; then
        return 0
    fi
    if looks_like_network_error || [ "$BUILD_TRIED" = "1" ]; then
        explain_pip_failure
        return 1
    fi
    BUILD_TRIED=1
    teach_build
    if ! ask_yn "Install the build tools and try again?" y; then
        explain_pip_failure
        return 1
    fi
    if ! install_build_deps; then
        explain_pip_failure
        return 1
    fi
    if run_step "Installing $in_name (compiling, please wait)" pip_install --upgrade "$in_name"; then
        return 0
    fi
    explain_pip_failure
    return 1
}

link_command() {
    if ! mkdir -p "$LINK_DIR" 2>/dev/null; then
        err "Could not create $LINK_DIR"
        return 1
    fi
    if [ ! -x "$VENV_DIR/bin/$APP_CMD" ]; then
        err "The $APP_CMD command was not created inside the virtual environment."
        return 1
    fi
    if ln -sf "$VENV_DIR/bin/$APP_CMD" "$LINK_DIR/$APP_CMD"; then
        ok "Linked $LINK_DIR/$APP_CMD"
        return 0
    fi
    err "Could not create the link in $LINK_DIR"
    return 1
}

install_packages() {
    section "Installing $APP_NAME"
    case $MODE in
        venv|user|active)
            run_step "Updating pip, setuptools and wheel" pip_install --upgrade pip setuptools wheel || warn "Could not update pip (continuing anyway)"
            ;;
    esac
    install_native cryptography || return 1
    install_native argon2-cffi || return 1
    if ! run_step "Installing textual" pip_install --upgrade textual; then
        explain_pip_failure
        return 1
    fi
    if ! run_step "Installing $APP_PKG" pip_install --upgrade "$APP_PKG"; then
        explain_pip_failure
        return 1
    fi
    if [ "$MODE" = "venv" ]; then
        link_command || return 1
    fi
    return 0
}

locate_cmd() {
    CMD_PATH=""
    for lc_p in "$BIN_DIR/$APP_CMD" "$(command -v "$APP_CMD" 2>/dev/null)" "/usr/local/bin/$APP_CMD" "/usr/bin/$APP_CMD"; do
        if [ -n "$lc_p" ] && [ -x "$lc_p" ]; then
            CMD_PATH=$lc_p
            return 0
        fi
    done
    return 1
}

verify_install() {
    section "Verifying the installation"
    if "$PIP_PY" -c 'import cryptography, argon2, textual' >/dev/null 2>&1; then
        ok "cryptography, argon2-cffi and textual load correctly"
    else
        warn "One of the libraries could not be loaded"
    fi
    "$PIP_PY" -c 'import importlib.metadata as m
for n in ("cryptography", "argon2-cffi", "textual", "fluidus"):
    try:
        print(n, m.version(n))
    except Exception:
        print(n, "not found")' 2>/dev/null | while read -r vn vv; do
        printf '    %s%-13s%s %s\n' "$GRAY" "$vn" "$RST" "$vv"
    done
    if locate_cmd; then
        ok "Command found: $CMD_PATH"
        vi_timeout=""
        if command -v timeout >/dev/null 2>&1; then
            vi_timeout="timeout 20"
        fi
        vi_out=$($vi_timeout "$CMD_PATH" --version 2>&1 < /dev/null)
        vi_rc=$?
        vi_first=$(printf '%s\n' "$vi_out" | head -n 1)
        if [ "$vi_rc" -eq 0 ]; then
            ok "$APP_CMD --version  ->  $vi_first"
        else
            warn "$APP_CMD is installed, but '--version' did not finish cleanly: $vi_first"
        fi
    else
        warn "The $APP_CMD command was not found in the usual places."
    fi
}

add_to_path() {
    ap_shell=${SHELL:-}
    ap_shell=${ap_shell##*/}
    case $BIN_DIR in
        "$HOME"/*) ap_dir="\$HOME/${BIN_DIR#"$HOME"/}" ;;
        *) ap_dir=$BIN_DIR ;;
    esac
    case $ap_shell in
        zsh)
            ap_rc="$HOME/.zshrc"
            ap_line="export PATH=\"$ap_dir:\$PATH\""
            ;;
        bash)
            ap_rc="$HOME/.bashrc"
            ap_line="export PATH=\"$ap_dir:\$PATH\""
            ;;
        fish)
            ap_rc="$HOME/.config/fish/config.fish"
            ap_line="fish_add_path \"$ap_dir\""
            ;;
        *)
            ap_rc="$HOME/.profile"
            ap_line="export PATH=\"$ap_dir:\$PATH\""
            ;;
    esac
    if grep -qsF "$ap_dir" "$ap_rc" 2>/dev/null; then
        info "$ap_rc already mentions $ap_dir"
        return 0
    fi
    mkdir -p "$(dirname "$ap_rc")" 2>/dev/null
    if { printf '\n# Added by the %s installer\n' "$APP_NAME"; printf '%s\n' "$ap_line"; } >> "$ap_rc" 2>/dev/null; then
        ok "Added $ap_dir to your PATH in $ap_rc"
        return 0
    fi
    err "Could not write to $ap_rc"
    say "Add this line to your shell startup file yourself:"
    say "  ${BOLD}$ap_line${RST}"
    return 1
}

path_setup() {
    if [ -z "$BIN_DIR" ]; then
        return 0
    fi
    case ":$PATH:" in
        *":$BIN_DIR:"*) return 0 ;;
    esac
    PATH_OK=0
    section "One last thing: your PATH"
    note_begin "Why the command might not be found"
    note_line "Your shell looks for commands in the folders listed in ${BOLD}\$PATH${RST}."
    note_line "${BOLD}$BIN_DIR${RST} is not in that list yet, so typing '$APP_CMD' would say"
    note_line "'command not found'. Adding one line to your shell startup file fixes that."
    note_end
    if ask_yn "Add $BIN_DIR to your PATH automatically?" y; then
        add_to_path
    else
        say "No problem. You can run it with the full path:"
        say "  ${BOLD}$BIN_DIR/$APP_CMD${RST}"
    fi
}

finish() {
    printf '\n  %s%s%s %s%s is installed and ready!%s\n' "$GREEN" "$SYM_DONE" "$RST" "$BOLD" "$APP_NAME" "$RST"
    note_begin "How to use it"
    note_line "Start it:        ${BOLD}$APP_CMD${RST}"
    note_line "Check version:   ${BOLD}$APP_CMD --version${RST}"
    note_line "Update or repair: pick Install in the menu again."
    note_line "Remove it:       pick Uninstall in the menu."
    if [ "$MODE" = "venv" ]; then
        note_line "Installed in:    $VENV_DIR"
    fi
    note_end
    if [ "$PATH_OK" != "1" ]; then
        warn "Open a new terminal window (or run: exec \$SHELL) so the updated PATH is used."
    fi
}

do_install() {
    PATH_OK=1
    REFRESHED=0
    BUILD_TRIED=0
    show_plan || return 0
    ensure_base || die "Setup stopped: Python and pip are required."
    check_network
    choose_mode || return 0
    prepare_target || die "Could not prepare the virtual environment."
    install_packages || die "The installation did not finish. See the messages above."
    verify_install
    path_setup
    finish
}

do_status() {
    section "Installation status"
    if [ -n "$DISTRO" ]; then
        ok "Distribution: $DISTRO ($ARCH)"
    else
        info "Distribution: unknown"
    fi
    if [ -n "$PM" ]; then
        ok "Package manager: $PM"
    else
        warn "No supported package manager found"
    fi
    printf '\n'
    st_py=""
    if [ -f "$VENV_DIR/pyvenv.cfg" ]; then
        ok "Private environment: $VENV_DIR"
        if [ -x "$VENV_DIR/bin/python" ]; then
            st_py="$VENV_DIR/bin/python"
        fi
    else
        info "No private environment"
    fi
    if find_python; then
        ok "System Python: $(py_ver "$PY") at $PY"
        if [ -z "$st_py" ]; then
            st_py="$PY"
        fi
    else
        warn "System Python not found"
    fi
    printf '\n'
    if [ -n "$st_py" ] && [ -x "$st_py" ]; then
        printf '  %sPackages in %s:%s\n' "$BOLD" "$st_py" "$RST"
        "$st_py" -c 'import importlib.metadata as m
for n in ("cryptography", "argon2-cffi", "textual", "fluidus"):
    try:
        print(n, m.version(n))
    except Exception:
        print(n)' 2>/dev/null | while read -r vn vv; do
            if [ -z "$vv" ]; then
                printf '    %s%-14s%s %snot installed%s\n' "$GRAY" "$vn" "$RST" "$RED" "$RST"
            else
                printf '    %s%-14s%s %s\n' "$GRAY" "$vn" "$RST" "$vv"
            fi
        done
    fi
    printf '\n'
    st_cmd=""
    for st_p in "$HOME/.local/bin/$APP_CMD" "/usr/local/bin/$APP_CMD" "/usr/bin/$APP_CMD"; do
        if [ -n "$st_p" ] && [ -x "$st_p" ]; then
            st_cmd=$st_p
            break
        fi
    done
    if [ -z "$st_cmd" ]; then
        st_cmd=$(command -v "$APP_CMD" 2>/dev/null)
    fi
    if [ -n "$st_cmd" ] && [ -x "$st_cmd" ]; then
        ok "Command: $st_cmd"
    else
        warn "$APP_CMD command not found"
    fi
}

do_uninstall() {
    section "Uninstalling $APP_NAME"
    du_found=0
    if [ -f "$VENV_DIR/pyvenv.cfg" ]; then
        du_found=1
        info "Found the virtual environment at $VENV_DIR"
        if ask_yn "Remove it?" y; then
            rm -rf "$VENV_DIR"
            ok "Removed $VENV_DIR"
            if [ -L "$LINK_DIR/$APP_CMD" ]; then
                rm -f "$LINK_DIR/$APP_CMD"
                ok "Removed $LINK_DIR/$APP_CMD"
            fi
            rmdir "$(dirname "$VENV_DIR")" 2>/dev/null
        fi
    fi
    find_python
    if [ -n "$PY" ] && "$PY" -m pip show "$APP_PKG" >/dev/null 2>&1; then
        du_found=1
        info "Found $APP_PKG installed with pip"
        du_flags="--disable-pip-version-check --no-input"
        if is_externally_managed; then
            du_flags="$du_flags --break-system-packages"
        fi
        if ask_yn "Uninstall it with pip?" y; then
            if run_step "Removing $APP_PKG" "$PY" -m pip uninstall -y $du_flags "$APP_PKG"; then
                :
            else
                show_log
            fi
        fi
    fi
    if [ "$du_found" = "0" ]; then
        warn "Could not find an installation of $APP_NAME to remove."
        return 0
    fi
    printf '\n'
    info "cryptography, argon2-cffi and textual were left in place because other programs may use them."
    ok "Done."
    return 0
}

main_menu() {
    while :; do
        section "Main Menu"
        printf '  %s1)%s Install %s %s(recommended)%s\n' "$GREEN" "$RST" "$APP_NAME" "$GRAY" "$RST"
        printf '  %s2)%s Uninstall %s\n' "$YELLOW" "$RST" "$APP_NAME"
        printf '  %s3)%s Show installation status\n' "$BLUE" "$RST"
        printf '  %s4)%s Exit\n' "$RED" "$RST"
        printf '\n'
        ask_choice "Your choice" 1 4
        case $CHOICE in
            1)
                do_install
                press_enter
                ;;
            2)
                do_uninstall
                press_enter
                ;;
            3)
                do_status
                press_enter
                ;;
            4)
                info "Bye."
                exit 0
                ;;
        esac
    done
}

main() {
    setup_ui
    trap cleanup EXIT
    trap on_signal INT TERM HUP
    init_tty
    require_linux
    init_log
    banner
    detect_priv
    init_paths
    detect_system
    if [ "$TTY_OK" != "1" ]; then
        do_install
        exit $?
    fi
    main_menu
}

main
