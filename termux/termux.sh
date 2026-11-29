#!/data/data/com.termux/files/usr/bin/sh
set -u

APP_NAME="Fluidus"
APP_PKG="fluidus"
APP_CMD="fluidus"
MIN_PY_NUM=309
PKG_CORE="python python-pip python-cryptography"
PKG_BUILD="clang make pkg-config binutils libffi openssl"
PKG_RUST="rust"
APT_OPTS="-o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold"
BASE_FLAGS="--disable-pip-version-check --no-input --progress-bar off"

ASSUME_YES=0
NO_COLOR_FLAG=0
FORCE_VENV=0
DO_UNINSTALL=0
SKIP_UPGRADE=0
TTY_OK=0
ANSI_OK=0
UTF8=0
KEEP_LOG=0
WAKE=0
OLD_TERMUX=0
BUILD_TOOLS_DONE=0
FREE_MB=0
COLS=60
NOTE_W=54
CHOICE=1
CUR_PID=""
LOG=""
PY=""
MODE=""
PIP_PY=""
PIP_FLAGS="$BASE_FLAGS"
VENV_DIR=""
LINK_DIR=""
CMD_PATH=""
TERMUX_VER=""
SRC_NAME=""
ARCH=""
ANDROID_VER=""
API_LEVEL=""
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

usage() {
    cat <<EOF
Usage: sh install-fluidus-termux.sh [options]

Options:
  -y, --yes        Answer every question with its safe default
  --venv           Always use a private virtual environment
  --no-upgrade     Skip the full "pkg upgrade" step
  --uninstall      Remove $APP_NAME from Termux
  --no-color       Turn off colours
  -h, --help       Show this help
EOF
}

parse_args() {
    for pa_arg in "$@"; do
        case $pa_arg in
            -y|--yes) ASSUME_YES=1 ;;
            --venv) FORCE_VENV=1 ;;
            --no-upgrade) SKIP_UPGRADE=1 ;;
            --uninstall) DO_UNINSTALL=1 ;;
            --no-color|--no-colour) NO_COLOR_FLAG=1 ;;
            -h|--help) usage; exit 0 ;;
            *) printf 'Unknown option: %s\n\n' "$pa_arg" >&2; usage >&2; exit 2 ;;
        esac
    done
}

detect_cols() {
    COLS=""
    if [ -t 1 ]; then
        COLS=$(tput cols 2>/dev/null)
    fi
    case $COLS in
        ""|*[!0-9]*) COLS="${COLUMNS:-}" ;;
    esac
    case $COLS in
        ""|*[!0-9]*) COLS=60 ;;
    esac
    if [ "$COLS" -lt 30 ]; then
        COLS=30
    fi
    NOTE_W=$((COLS - 6))
}

setup_ui() {
    ESC=$(printf '\033')
    if [ -t 1 ] && [ "${TERM:-dumb}" != "dumb" ]; then
        ANSI_OK=1
    fi
    case "${LC_ALL:-${LC_CTYPE:-${LANG:-}}}" in
        ""|*[Uu][Tt][Ff]-8*|*[Uu][Tt][Ff]8*) UTF8=1 ;;
    esac
    if [ "$ANSI_OK" = "1" ]; then
        CLR="${ESC}[2K"
        HIDE_CUR="${ESC}[?25l"
        SHOW_CUR="${ESC}[?25h"
        if [ -z "${NO_COLOR:-}" ] && [ "$NO_COLOR_FLAG" = "0" ]; then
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
        BOX_BOT="└───────"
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
        BOX_BOT="+-------"
    fi
}

init_tty() {
    if ( : < /dev/tty ) 2>/dev/null; then
        TTY_OK=1
    fi
}

init_log() {
    LOG=$(mktemp "${TMPDIR:-$PREFIX/tmp}/fluidus-install.XXXXXX" 2>/dev/null) || LOG="${TMPDIR:-$PREFIX/tmp}/fluidus-install.$$"
    : > "$LOG" 2>/dev/null
}

release_wakelock() {
    if [ "$WAKE" = "1" ]; then
        termux-wake-unlock >/dev/null 2>&1
        WAKE=0
    fi
}

cleanup() {
    if [ -n "$CUR_PID" ]; then
        pkill -P "$CUR_PID" 2>/dev/null
        kill "$CUR_PID" 2>/dev/null
        CUR_PID=""
    fi
    printf '%s' "$SHOW_CUR"
    release_wakelock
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
    err "Cancelled. Run me again any time."
    exit 130
}

short() {
    case $1 in
        "$PREFIX"/*) printf '$PREFIX/%s' "${1#"$PREFIX"/}" ;;
        "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;;
        *) printf '%s' "$1" ;;
    esac
}

fmt_mb() {
    if [ "$1" -ge 1024 ]; then
        printf '%s.%s GB' $(( $1 / 1024 )) $(( ($1 % 1024) * 10 / 1024 ))
    else
        printf '%s MB' "$1"
    fi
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
    if [ -z "$1" ]; then
        printf '  %s%s%s\n' "$CYAN" "$BOX_SIDE" "$RST"
        return 0
    fi
    if command -v fold >/dev/null 2>&1; then
        printf '%s\n' "$1" | fold -s -w "$NOTE_W" | while IFS= read -r nl_l; do
            printf '  %s%s%s %s\n' "$CYAN" "$BOX_SIDE" "$RST" "$nl_l"
        done
    else
        printf '  %s%s%s %s\n' "$CYAN" "$BOX_SIDE" "$RST" "$1"
    fi
}

note_cmd() {
    printf '  %s%s%s   %s%s%s\n' "$CYAN" "$BOX_SIDE" "$RST" "$BOLD" "$1" "$RST"
}

note_end() {
    printf '  %s%s%s\n\n' "$CYAN" "$BOX_BOT" "$RST"
}

die() {
    printf '\n'
    err "$*"
    if [ -s "$LOG" ]; then
        KEEP_LOG=1
        printf '  %sLog: %s%s\n' "$GRAY" "$(short "$LOG")" "$RST" >&2
    fi
    exit 1
}

show_log() {
    KEEP_LOG=1
    sl_w=$((COLS - 6))
    printf '\n  %sLast lines of the log:%s\n' "$DIM" "$RST"
    tail -n 12 "$LOG" 2>/dev/null | cut -c1-"$sl_w" | sed 's/^/    /'
    printf '\n  %sFull log: %s%s\n' "$GRAY" "$(short "$LOG")" "$RST"
}

banner() {
    printf '\n'
    if [ "$COLS" -ge 40 ]; then
        printf '%s' "$CYAN"
        cat <<'EOF'
  +----------------------------------+
  |                                  |
  |   FLUIDUS  -  Termux Installer   |
  |                                  |
  +----------------------------------+
EOF
        printf '%s' "$RST"
    else
        printf '  %sFLUIDUS - Termux Installer%s\n' "$BOLD$CYAN" "$RST"
    fi
    printf '  %sSets up %s on your phone.%s\n' "$GRAY" "$APP_NAME" "$RST"
}

ask_yn() {
    ay_prompt=$1
    ay_default=${2:-y}
    if [ "$ASSUME_YES" = "1" ] || [ "$TTY_OK" != "1" ]; then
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

consent() {
    if [ "$ASSUME_YES" != "1" ] && [ "$TTY_OK" != "1" ]; then
        err "$1"
        say "This run is not interactive."
        say "Start it in Termux, or add --yes."
        return 1
    fi
    ask_yn "$2" y
}

ask_choice() {
    ac_prompt=$1
    ac_default=$2
    ac_max=$3
    CHOICE=$ac_default
    if [ "$ASSUME_YES" = "1" ] || [ "$TTY_OK" != "1" ]; then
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
        printf '    %sType a number from 1 to %s.%s\n' "$YELLOW" "$ac_max" "$RST"
    done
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
    if [ "$ANSI_OK" = "1" ]; then
        rs_max=$((COLS - 12))
        if [ "$rs_max" -lt 10 ]; then
            rs_max=10
        fi
        rs_short=$(printf '%s' "$rs_msg" | cut -c1-"$rs_max")
        rs_rcf="$LOG.rc"
        rm -f "$rs_rcf"
        printf '%s' "$HIDE_CUR"
        ( "$@" >>"$LOG" 2>&1 < /dev/null; printf '%s' "$?" > "$rs_rcf" ) &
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
            printf '\r%s  %s%s%s %s%s%s%s' "$CLR" "$CYAN" "$SF" "$RST" "$rs_short" "$GRAY" "$rs_t" "$RST"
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
        "$@" >>"$LOG" 2>&1 < /dev/null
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

require_termux() {
    if [ -z "${PREFIX:-}" ] || [ ! -d "${PREFIX:-}" ]; then
        case "$(uname -s 2>/dev/null)" in
            Darwin) die "This is a Mac. Please use the macOS installer." ;;
        esac
        if [ -r /etc/os-release ]; then
            die "This looks like regular Linux. Please use the Linux installer."
        fi
        die "This script must be run inside Termux."
    fi
    case $PREFIX in
        */files/usr) ;;
        *) die "PREFIX does not look like Termux: $PREFIX" ;;
    esac
    if [ "$(id -u)" = "0" ]; then
        die "Please run as the normal Termux user, not root."
    fi
    if ! command -v pkg >/dev/null 2>&1; then
        die "The pkg command is missing. Is this really Termux?"
    fi
    if [ -z "${HOME:-}" ] || [ ! -d "${HOME:-}" ]; then
        die "Your HOME folder is not set or does not exist."
    fi
}

init_paths() {
    VENV_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/fluidus/venv"
    LINK_DIR="$PREFIX/bin"
}

free_mb() {
    fm_kb=$(df -Pk "$PREFIX" 2>/dev/null | tail -n 1 | tr -s ' ' | cut -d' ' -f4)
    case $fm_kb in
        ""|*[!0-9]*) printf '0' ;;
        *) printf '%s' $((fm_kb / 1024)) ;;
    esac
}

detect_system() {
    TERMUX_VER=${TERMUX_VERSION:-unknown}
    case ${TERMUX_APK_RELEASE:-} in
        F_DROID) SRC_NAME="F-Droid" ;;
        GITHUB) SRC_NAME="GitHub" ;;
        GOOGLE_PLAY) SRC_NAME="Google Play" ;;
        *) SRC_NAME="" ;;
    esac
    ARCH=$(uname -m 2>/dev/null)
    if [ -z "$ARCH" ]; then
        ARCH="unknown"
    fi
    ANDROID_VER=$(getprop ro.build.version.release 2>/dev/null)
    API_LEVEL=$(getprop ro.build.version.sdk 2>/dev/null)
    FREE_MB=$(free_mb)
    case $TERMUX_VER in
        0.[0-9].*|0.[0-9][0-9].*|0.10[0-9]*|0.11[0-7]*) OLD_TERMUX=1 ;;
    esac
}

show_system() {
    section "Checking your phone"
    if [ -n "$SRC_NAME" ]; then
        ok "Termux $TERMUX_VER ($SRC_NAME)"
    else
        ok "Termux $TERMUX_VER"
    fi
    if [ -n "$ANDROID_VER" ]; then
        ok "Android $ANDROID_VER, $ARCH"
    else
        ok "Architecture: $ARCH"
    fi
    if [ "$FREE_MB" -gt 0 ]; then
        ok "Free storage: $(fmt_mb "$FREE_MB")"
    fi
    if [ "$OLD_TERMUX" = "1" ]; then
        note_begin "Your Termux is outdated"
        note_line "Old Termux versions (like the former Google Play app) can no longer download packages."
        note_line "Install the current Termux from F-Droid or from the official GitHub releases, then run this again."
        note_end
        if [ "$ASSUME_YES" != "1" ] && ! ask_yn "Continue anyway?" n; then
            say "No changes were made."
            exit 0
        fi
    fi
    if [ "$FREE_MB" -gt 0 ] && [ "$FREE_MB" -lt 400 ]; then
        warn "Only $(fmt_mb "$FREE_MB") free. Installing needs about 400 MB."
        if [ "$ASSUME_YES" != "1" ] && ! ask_yn "Continue anyway?" n; then
            say "Free some space and run me again."
            exit 0
        fi
    fi
}

show_plan() {
    note_begin "What this installer will do"
    note_line "1. Update Termux packages (pkg)"
    note_line "2. Install python, pip and cryptography with pkg - ready-made, no slow compiling"
    note_line "3. Install textual and $APP_PKG with pip, in a private environment if Termux requires it"
    note_line "4. Check that the $APP_CMD command works"
    note_line ""
    note_line "Every step is shown while it happens. Press Ctrl+C at any time to stop."
    note_end
    if ! ask_yn "Ready to start?" y; then
        say "No changes were made."
        exit 0
    fi
}

acquire_wakelock() {
    if command -v termux-wake-lock >/dev/null 2>&1; then
        if termux-wake-lock >/dev/null 2>&1; then
            WAKE=1
            ok "Wake lock on: CPU stays awake"
            return 0
        fi
    fi
    info "Tip: keep Termux open on screen during long steps"
}

pkg_update() {
    env DEBIAN_FRONTEND=noninteractive pkg update -y
}

pkg_upgrade() {
    env DEBIAN_FRONTEND=noninteractive pkg upgrade -y $APT_OPTS
}

pkg_install() {
    env DEBIAN_FRONTEND=noninteractive pkg install -y $APT_OPTS "$@"
}

pkg_install_each() {
    pe_fail=0
    for pe_p in "$@"; do
        pkg_install "$pe_p" || pe_fail=$((pe_fail + 1))
    done
    [ "$pe_fail" -eq 0 ]
}

pkg_has() {
    apt-cache show "$1" >/dev/null 2>&1
}

looks_like_lock_error() {
    tail -n 40 "$LOG" 2>/dev/null | grep -qiE 'Could not get lock|Unable to acquire the dpkg|is another process using it'
}

looks_like_repo_error() {
    tail -n 40 "$LOG" 2>/dev/null | grep -qiE 'Failed to fetch|Could not resolve|Temporary failure|Unable to connect|Connection (timed out|failed|refused)|404|403|Release file|NO_PUBKEY|not signed|Hash Sum mismatch|index files failed'
}

looks_like_network_error() {
    tail -n 60 "$LOG" 2>/dev/null | grep -qiE 'NewConnectionError|Name or service not known|Could not resolve|Temporary failure in name resolution|Connection timed out|Max retries exceeded|ProxyError|SSLError|CERTIFICATE_VERIFY_FAILED|Network is unreachable'
}

explain_lock() {
    show_log
    note_begin "Another package job is running"
    note_line "Termux allows only one pkg or apt job at a time."
    note_line "Close other Termux sessions, wait a minute, then run this installer again."
    note_end
}

recover_mirror() {
    show_log
    note_begin "Package mirror problem"
    note_line "Termux downloads packages from mirror servers. Yours seems slow, offline or out of date."
    note_line "Termux has a small tool for picking a different mirror:"
    note_cmd "termux-change-repo"
    note_end
    if [ "$ASSUME_YES" = "1" ] || [ "$TTY_OK" != "1" ]; then
        say "Run termux-change-repo yourself, then start me again."
        return 1
    fi
    if ! command -v termux-change-repo >/dev/null 2>&1; then
        say "Update Termux from F-Droid or GitHub, then try again."
        return 1
    fi
    if ! ask_yn "Open the mirror chooser now?" y; then
        return 1
    fi
    termux-change-repo < /dev/tty
    return 0
}

update_lists() {
    if run_step "Refreshing package lists" pkg_update; then
        return 0
    fi
    if looks_like_lock_error; then
        explain_lock
        return 1
    fi
    if looks_like_network_error || looks_like_repo_error; then
        if recover_mirror; then
            if run_step "Refreshing package lists (again)" pkg_update; then
                return 0
            fi
            show_log
        fi
        return 1
    fi
    show_log
    return 1
}

upgrade_all() {
    if [ "$SKIP_UPGRADE" = "1" ]; then
        info "Skipping the full upgrade (--no-upgrade)"
        return 0
    fi
    note_begin "Why update everything first?"
    note_line "Termux is a rolling distribution. Python modules such as cryptography are built for one exact Python version."
    note_line "If Python is old but cryptography is new, imports break. A full upgrade keeps them matched."
    note_line "It can download 100-300 MB, so Wi-Fi is a good idea."
    note_end
    if ! ask_yn "Update all packages now?" y; then
        warn "Skipped. If Python breaks later, run: pkg upgrade"
        return 0
    fi
    if run_step "Upgrading Termux packages" pkg_upgrade; then
        return 0
    fi
    if looks_like_lock_error; then
        explain_lock
        return 1
    fi
    show_log
    warn "The upgrade did not finish. Continuing anyway."
    return 0
}

find_python() {
    PY=""
    if [ -x "$PREFIX/bin/python3" ]; then
        PY="$PREFIX/bin/python3"
    elif command -v python3 >/dev/null 2>&1; then
        PY=$(command -v python3)
    fi
    [ -n "$PY" ]
}

py_num() {
    "$1" -c 'import sys; print(sys.version_info[0] * 100 + sys.version_info[1])' 2>/dev/null
}

py_ver() {
    "$1" -c 'import sys; print("%d.%d.%d" % sys.version_info[:3])' 2>/dev/null
}

py_ok() {
    po_n=$(py_num "$PY")
    case $po_n in
        ""|*[!0-9]*) return 1 ;;
    esac
    [ "$po_n" -ge "$MIN_PY_NUM" ]
}

pip_ok() {
    "$PY" -m pip --version >/dev/null 2>&1
}

have_module() {
    "$1" -c "import $2" >/dev/null 2>&1
}

install_core() {
    if run_step "Installing python, pip, cryptography" pkg_install $PKG_CORE; then
        return 0
    fi
    if looks_like_lock_error; then
        explain_lock
        return 1
    fi
    warn "Installing all at once failed. Trying one by one."
    if run_step "Installing packages one by one" pkg_install_each $PKG_CORE; then
        return 0
    fi
    show_log
    return 1
}

install_argon_pkg() {
    if have_module "$PY" argon2; then
        ok "argon2-cffi is already available"
        return 0
    fi
    if pkg_has python-argon2-cffi; then
        if run_step "Installing python-argon2-cffi" pkg_install python-argon2-cffi; then
            return 0
        fi
        warn "That package failed. pip will build argon2-cffi later."
        return 0
    fi
    info "No argon2 pkg. pip builds it later."
    return 0
}

stage_packages() {
    section "Termux packages"
    update_lists || return 1
    upgrade_all || return 1
    install_core || return 1
    if ! find_python; then
        err "Python is missing after the install."
        return 1
    fi
    if ! py_ok; then
        err "Python $(py_ver "$PY") is too old."
        say "Run: pkg upgrade"
        return 1
    fi
    if ! pip_ok; then
        err "pip is missing after the install."
        return 1
    fi
    ok "Python $(py_ver "$PY") and pip are ready"
    if have_module "$PY" cryptography; then
        ok "cryptography is ready (from pkg)"
    else
        warn "cryptography is not importable yet"
    fi
    install_argon_pkg
    return 0
}

is_externally_managed() {
    "$PY" -c 'import os, sys, sysconfig
if sys.prefix != sys.base_prefix:
    sys.exit(1)
sys.exit(0 if os.path.exists(os.path.join(sysconfig.get_path("stdlib"), "EXTERNALLY-MANAGED")) else 1)' >/dev/null 2>&1
}

pip_install() {
    "$PIP_PY" -m pip install $PIP_FLAGS "$@"
}

teach_pep668() {
    note_begin "Protected Python (PEP 668)"
    note_line "Termux marks its Python as managed by pkg. If pip also wrote into the same folders, pip and pkg could overwrite each other and break Python after an update. That is why pip says externally-managed-environment."
    note_line ""
    note_line "The clean fix is a virtual environment: a private folder just for $APP_NAME."
    note_line "On Termux it is created with --system-site-packages, so it can still use the ready-made cryptography you installed with pkg. No slow compiling."
    note_end
}

apply_mode() {
    PIP_FLAGS=$BASE_FLAGS
    case $MODE in
        venv)
            PIP_PY="$VENV_DIR/bin/python"
            ;;
        forced)
            PIP_PY=$PY
            PIP_FLAGS="$PIP_FLAGS --break-system-packages"
            ;;
        system)
            PIP_PY=$PY
            ;;
    esac
}

choose_mode() {
    section "Choosing where to install"
    if [ -n "${VIRTUAL_ENV:-}" ]; then
        info "Active venv ignored. Using Termux Python."
    fi
    if [ "$FORCE_VENV" = "1" ]; then
        MODE="venv"
        apply_mode
        info "Using a private venv (--venv)."
        return 0
    fi
    if is_externally_managed; then
        teach_pep668
        printf '  %s1)%s %sVirtual environment%s %s(recommended)%s\n' "$GREEN" "$RST" "$BOLD" "$RST" "$GREEN" "$RST"
        printf '       %s%s%s\n' "$GRAY" "$(short "$VENV_DIR")" "$RST"
        printf '  %s2)%s %sInstall into Termux Python%s\n' "$YELLOW" "$RST" "$BOLD" "$RST"
        printf '       %s--break-system-packages%s\n' "$GRAY" "$RST"
        printf '       %spkg upgrades may clash with it%s\n' "$GRAY" "$RST"
        printf '  %s3)%s Cancel\n\n' "$RED" "$RST"
        ask_choice "Your choice" 1 3
        if [ "$ASSUME_YES" = "1" ] || [ "$TTY_OK" != "1" ]; then
            info "Option 1 chosen automatically."
        fi
        case $CHOICE in
            2)
                warn "This bypasses a safety feature."
                if ask_yn "Are you sure?" n; then
                    MODE="forced"
                else
                    info "Good call. Using a virtual environment."
                    MODE="venv"
                fi
                ;;
            3)
                say "No changes were made."
                exit 0
                ;;
            *)
                MODE="venv"
                ;;
        esac
    else
        MODE="system"
        info "Using Termux's Python directly."
    fi
    apply_mode
    return 0
}

venv_has_system_site() {
    grep -qiE 'include-system-site-packages *= *true' "$VENV_DIR/pyvenv.cfg" 2>/dev/null
}

create_venv_cmd() {
    "$PY" -m venv --system-site-packages "$VENV_DIR"
}

create_venv_nopip_cmd() {
    "$PY" -m venv --system-site-packages --without-pip "$VENV_DIR"
}

make_venv() {
    if [ -f "$VENV_DIR/pyvenv.cfg" ]; then
        mv_old=""
        if [ -x "$VENV_DIR/bin/python" ] && "$VENV_DIR/bin/python" -m pip --version >/dev/null 2>&1; then
            mv_old=$(py_num "$VENV_DIR/bin/python")
        fi
        mv_new=$(py_num "$PY")
        if [ -n "$mv_old" ] && [ "$mv_old" = "$mv_new" ] && venv_has_system_site; then
            ok "Reusing the existing environment"
            return 0
        fi
        warn "Old environment. Rebuilding it."
        rm -rf "$VENV_DIR"
    elif [ -e "$VENV_DIR" ]; then
        err "$(short "$VENV_DIR") exists and is not a venv."
        return 1
    fi
    if ! mkdir -p "$(dirname "$VENV_DIR")"; then
        err "Could not create $(short "$(dirname "$VENV_DIR")")"
        return 1
    fi
    if run_step "Creating the virtual environment" create_venv_cmd; then
        return 0
    fi
    rm -rf "$VENV_DIR"
    if run_step "Retrying without bundled pip" create_venv_nopip_cmd; then
        if "$VENV_DIR/bin/python" -m pip --version >/dev/null 2>&1; then
            return 0
        fi
        err "The environment cannot find pip."
    fi
    rm -rf "$VENV_DIR"
    show_log
    return 1
}

prepare_target() {
    if [ "$MODE" != "venv" ]; then
        return 0
    fi
    section "Preparing the environment"
    note_begin "What is happening here"
    note_line "I create a private Python environment in:"
    note_cmd "$(short "$VENV_DIR")"
    note_line "By hand, that is:"
    note_cmd "python -m venv"
    note_cmd "  --system-site-packages DIR"
    note_line "Then I link its $APP_CMD command into \$PREFIX/bin, which is already in your PATH."
    note_line "If Python upgrades someday and things break, run this installer again. It rebuilds the environment."
    note_end
    make_venv
}

set_build_env() {
    if [ -n "$API_LEVEL" ]; then
        ANDROID_API_LEVEL=$API_LEVEL
        export ANDROID_API_LEVEL
    fi
}

install_build_tools() {
    if [ "$BUILD_TOOLS_DONE" = "1" ]; then
        return 0
    fi
    if [ "$FREE_MB" -gt 0 ] && [ "$FREE_MB" -lt 800 ]; then
        warn "Low storage: $(fmt_mb "$FREE_MB") free. Build tools need ~500 MB."
    fi
    ib_list=$PKG_BUILD
    if pkg_has python-cffi; then
        ib_list="$ib_list python-cffi"
    fi
    if ! run_step "Installing compiler tools" pkg_install $ib_list; then
        show_log
        return 1
    fi
    set_build_env
    BUILD_TOOLS_DONE=1
    return 0
}

teach_build_argon() {
    note_begin "Building argon2-cffi"
    note_line "Termux has no ready-made package for argon2-cffi, so pip must compile it on your phone."
    note_line "That needs a C compiler and a few libraries (clang, make, libffi, openssl): about 300-500 MB."
    note_line "It takes 1-5 minutes. If Android closes Termux meanwhile, just run this installer again."
    note_end
}

teach_build_crypto() {
    note_begin "cryptography must be compiled"
    note_line "The ready-made Termux package could not be used, so pip has to build cryptography with Rust."
    note_line "This is slow (10-30 minutes) and needs about 1 GB of free space."
    note_end
}

explain_pip_failure() {
    show_log
    if looks_like_network_error; then
        printf '\n'
        warn "This looks like a network problem."
        say "Check your connection and try again."
    elif grep -qiE 'fatal error: .*file not found|Failed building wheel|command .*clang.* failed|ffi\.h' "$LOG" 2>/dev/null; then
        printf '\n'
        warn "A native library failed to build."
        say "Try: pkg upgrade"
        say "Then: pkg install clang make libffi openssl"
        say "and run this installer again."
    elif grep -qiE 'No matching distribution|Could not find a version|requires a different Python' "$LOG" 2>/dev/null; then
        printf '\n'
        warn "pip found no version that fits your Python."
        if [ -n "$PIP_PY" ]; then
            say "Your Python is $(py_ver "$PIP_PY")."
        fi
        say "Try: pkg upgrade"
    fi
}

ensure_crypto() {
    if have_module "$PIP_PY" cryptography; then
        ok "cryptography: ready (from pkg)"
        return 0
    fi
    warn "cryptography is not available from pkg."
    teach_build_crypto
    consent "Compiling cryptography is required." "Build cryptography with pip?" || return 1
    install_build_tools || return 1
    if ! run_step "Installing rust" pkg_install $PKG_RUST; then
        show_log
        return 1
    fi
    if run_step "Building cryptography (slow)" pip_install --upgrade cryptography; then
        return 0
    fi
    explain_pip_failure
    return 1
}

ensure_argon() {
    if have_module "$PIP_PY" argon2; then
        ok "argon2-cffi: ready"
        return 0
    fi
    teach_build_argon
    consent "Compiling argon2-cffi is required." "Install tools and compile?" || return 1
    install_build_tools || return 1
    if run_step "Building argon2-cffi (few minutes)" pip_install --upgrade argon2-cffi; then
        return 0
    fi
    explain_pip_failure
    return 1
}

link_command() {
    if [ ! -x "$VENV_DIR/bin/$APP_CMD" ]; then
        err "$APP_CMD was not created in the environment."
        return 1
    fi
    if ln -sf "$VENV_DIR/bin/$APP_CMD" "$LINK_DIR/$APP_CMD"; then
        ok "Linked \$PREFIX/bin/$APP_CMD"
        return 0
    fi
    err "Could not create the link in \$PREFIX/bin"
    return 1
}

install_python_packages() {
    section "Python packages"
    ensure_crypto || return 1
    ensure_argon || return 1
    if ! run_step "Installing textual" pip_install --upgrade textual; then
        explain_pip_failure
        return 1
    fi
    if ! run_step "Installing $APP_PKG" pip_install --upgrade --no-deps "$APP_PKG"; then
        explain_pip_failure
        return 1
    fi
    if [ "$MODE" = "venv" ]; then
        link_command || return 1
    fi
    hash -r 2>/dev/null
    return 0
}

locate_cmd() {
    CMD_PATH=""
    for lc_p in "$LINK_DIR/$APP_CMD" "$(command -v "$APP_CMD" 2>/dev/null)"; do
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
        ok "cryptography, argon2, textual load"
    else
        warn "A library could not be loaded"
        "$PIP_PY" -c 'import cryptography, argon2, textual' 2>&1 | tail -n 3 | cut -c1-$((COLS - 6)) | sed 's/^/    /'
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
        ok "Command: $(short "$CMD_PATH")"
        vi_timeout=""
        if command -v timeout >/dev/null 2>&1; then
            vi_timeout="timeout 20"
        fi
        vi_out=$($vi_timeout "$CMD_PATH" --version 2>&1 < /dev/null)
        vi_rc=$?
        vi_first=$(printf '%s\n' "$vi_out" | head -n 1)
        if [ "$vi_rc" -eq 0 ]; then
            ok "$APP_CMD --version: $vi_first"
        else
            warn "'$APP_CMD --version' failed: $vi_first"
        fi
    else
        warn "The $APP_CMD command was not found."
        say "Try: hash -r   or restart Termux"
    fi
}

finish() {
    printf '\n  %s%s%s %s%s is installed!%s\n' "$GREEN" "$SYM_DONE" "$RST" "$BOLD" "$APP_NAME" "$RST"
    note_begin "How to use it"
    note_line "Start it:"
    note_cmd "$APP_CMD"
    note_line "Check the version:"
    note_cmd "$APP_CMD --version"
    note_line "Update later: run this installer again."
    note_line "Remove it: run this installer with --uninstall."
    if [ "$MODE" = "venv" ]; then
        note_line "Installed in: $(short "$VENV_DIR")"
    fi
    note_line ""
    note_line "If you see 'command not found', run hash -r or restart Termux."
    note_end
}

do_uninstall() {
    section "Uninstalling $APP_NAME"
    du_found=0
    if [ -f "$VENV_DIR/pyvenv.cfg" ]; then
        du_found=1
        info "Found $(short "$VENV_DIR")"
        if ask_yn "Remove it?" y; then
            rm -rf "$VENV_DIR"
            ok "Removed the environment"
            if [ -L "$LINK_DIR/$APP_CMD" ]; then
                rm -f "$LINK_DIR/$APP_CMD"
                ok "Removed \$PREFIX/bin/$APP_CMD"
            fi
            rmdir "$(dirname "$VENV_DIR")" 2>/dev/null
        fi
    fi
    if find_python && "$PY" -m pip show "$APP_PKG" >/dev/null 2>&1; then
        du_found=1
        info "Found $APP_PKG in Termux's Python"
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
        warn "No $APP_NAME installation found."
        return 0
    fi
    printf '\n'
    info "Left in place: python, python-cryptography and textual."
    say "To remove the pkg ones too:"
    say "  pkg uninstall python-cryptography"
    ok "Done."
    return 0
}

main() {
    parse_args "$@"
    setup_ui
    detect_cols
    trap cleanup EXIT
    trap on_signal INT TERM HUP
    init_tty
    require_termux
    init_log
    banner
    init_paths
    if [ "$DO_UNINSTALL" = "1" ]; then
        do_uninstall
        exit 0
    fi
    detect_system
    show_system
    show_plan
    acquire_wakelock
    stage_packages || die "Setup stopped. See the messages above."
    choose_mode
    prepare_target || die "Could not prepare the environment."
    install_python_packages || die "Installation did not finish."
    verify_install
    finish
}

main "$@"
