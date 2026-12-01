#!/bin/sh
set -u

APP_NAME="Fluidus"
APP_PKG="fluidus"
APP_CMD="fluidus"
MIN_PY_MAJOR=3
MIN_PY_MINOR=9
BASE_FLAGS="--disable-pip-version-check --no-input --progress-bar off"
BREW_URL="https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh"

TTY_OK=0
ANSI_OK=0
UTF8=0
KEEP_LOG=0
BUILD_TRIED=0
PATH_OK=1
ROSETTA=0
CHOICE=1
CUR_PID=""
LOG=""
BREW_SCRIPT=""
BREW=""
PY=""
MODE=""
PIP_PY=""
PIP_FLAGS="$BASE_FLAGS"
BIN_DIR=""
VENV_DIR=""
LINK_DIR=""
CMD_PATH=""
MACOS_VER=""
CHIP=""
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
    if [ -n "$BREW_SCRIPT" ]; then
        rm -f "$BREW_SCRIPT"
    fi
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
  |        FLUIDUS  -  macOS Installer         |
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

consent() {
    if [ "$TTY_OK" != "1" ]; then
        err "$1"
        say "This run is non-interactive. Start it in a Terminal window."
        return 1
    fi
    ask_yn "$2" y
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
    if [ "$ANSI_OK" = "1" ]; then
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

require_macos() {
    case "$(uname -s 2>/dev/null)" in
        Darwin) ;;
        *) die "This installer is for macOS only. On Linux, use the Linux installer instead." ;;
    esac
    if [ "$(id -u)" = "0" ]; then
        die "Please run this installer as your normal user, without sudo. It asks for your password only when a step really needs it."
    fi
    if [ -z "${HOME:-}" ] || [ ! -d "${HOME:-}" ]; then
        die "Your HOME folder is not set or does not exist."
    fi
}

init_paths() {
    VENV_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/fluidus/venv"
    LINK_DIR="$HOME/.local/bin"
    case $VENV_DIR in
        *" "*) die "The path $VENV_DIR contains a space, which breaks Python's launcher scripts. Set XDG_DATA_HOME to a folder without spaces and try again." ;;
    esac
}

detect_system() {
    MACOS_VER=$(sw_vers -productVersion 2>/dev/null)
    if [ -z "$MACOS_VER" ]; then
        MACOS_VER="unknown"
    fi
    ARCH=$(uname -m 2>/dev/null)
    case $ARCH in
        arm64) CHIP="Apple Silicon" ;;
        x86_64) CHIP="Intel" ;;
        *) CHIP=$ARCH ;;
    esac
    ROSETTA=0
    if [ "$(sysctl -n sysctl.proc_translated 2>/dev/null)" = "1" ]; then
        ROSETTA=1
        CHIP="Apple Silicon, running under Rosetta"
    fi
}

clt_ok() {
    xcode-select -p >/dev/null 2>&1
}

find_brew() {
    BREW=""
    for fb_p in "$(command -v brew 2>/dev/null)" /opt/homebrew/bin/brew /usr/local/bin/brew; do
        if [ -n "$fb_p" ] && [ -x "$fb_p" ]; then
            BREW=$fb_p
            break
        fi
    done
    if [ -n "$BREW" ]; then
        eval "$("$BREW" shellenv 2>/dev/null)"
        return 0
    fi
    return 1
}

brew_install() {
    env HOMEBREW_NO_ENV_HINTS=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_EMOJI=1 "$BREW" install "$@"
}

run_brew_installer() {
    if [ "$TTY_OK" != "1" ]; then
        NONINTERACTIVE=1
        export NONINTERACTIVE
    fi
    if [ "$TTY_OK" = "1" ]; then
        /bin/bash "$BREW_SCRIPT" < /dev/tty
    else
        /bin/bash "$BREW_SCRIPT" < /dev/null
    fi
}

ensure_brew() {
    if find_brew; then
        return 0
    fi
    note_begin "Homebrew is not installed"
    note_line "Homebrew (${BOLD}brew.sh${RST}) is the standard package manager for macOS."
    note_line "Its official installer asks for your Mac password, installs into"
    note_line "/opt/homebrew (Apple Silicon) or /usr/local (Intel), and may first install"
    note_line "Apple's Command Line Tools, which can take several minutes."
    note_line "I download the installer from the official Homebrew repository and run it"
    note_line "in front of you, so you can read everything it does."
    note_end
    consent "Homebrew is needed for this step." "Install Homebrew now?" || return 1
    BREW_SCRIPT=$(mktemp "${TMPDIR:-/tmp}/brew-install.XXXXXX" 2>/dev/null) || BREW_SCRIPT="${TMPDIR:-/tmp}/brew-install.$$"
    if ! run_step "Downloading the official Homebrew installer" curl -fsSL -o "$BREW_SCRIPT" "$BREW_URL"; then
        show_log
        return 1
    fi
    printf '\n  %s---- Homebrew installer output starts ----%s\n\n' "$GRAY" "$RST"
    run_brew_installer
    ebi_rc=$?
    printf '\n  %s---- Homebrew installer output ends ----%s\n\n' "$GRAY" "$RST"
    if [ "$ebi_rc" -ne 0 ]; then
        err "The Homebrew installer did not finish (exit code $ebi_rc)."
        return 1
    fi
    if find_brew; then
        ok "Homebrew installed at $BREW"
        return 0
    fi
    err "Homebrew finished, but I can't find the brew command."
    return 1
}

wait_for_clt() {
    wc_n=0
    while [ "$wc_n" -lt 360 ]; do
        if clt_ok; then
            return 0
        fi
        sleep 5
        wc_n=$((wc_n + 1))
    done
    return 1
}

ensure_clt() {
    if clt_ok; then
        return 0
    fi
    note_begin "Apple's Command Line Tools are needed"
    note_line "They contain the C compiler that pip uses to build libraries from source."
    note_line "macOS will open a small window: click ${BOLD}Install${RST} and wait until it finishes."
    note_end
    consent "The Command Line Tools are required for compiling." "Open the Apple installer now?" || return 1
    xcode-select --install >/dev/null 2>&1
    if run_step "Waiting for the Command Line Tools to finish installing" wait_for_clt; then
        return 0
    fi
    err "The Command Line Tools were not installed in time."
    say "Finish the Apple installer window, then run this installer again."
    return 1
}

set_build_env() {
    sb_ssl=$("$BREW" --prefix openssl@3 2>/dev/null)
    sb_ffi=$("$BREW" --prefix libffi 2>/dev/null)
    if [ -n "$sb_ssl" ]; then
        OPENSSL_DIR=$sb_ssl
        LDFLAGS="-L$sb_ssl/lib ${LDFLAGS:-}"
        CPPFLAGS="-I$sb_ssl/include ${CPPFLAGS:-}"
        PKG_CONFIG_PATH="$sb_ssl/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
        export OPENSSL_DIR LDFLAGS CPPFLAGS PKG_CONFIG_PATH
    fi
    if [ -n "$sb_ffi" ]; then
        PKG_CONFIG_PATH="$sb_ffi/lib/pkgconfig:${PKG_CONFIG_PATH:-}"
        export PKG_CONFIG_PATH
    fi
}

py_num() {
    "$1" -c 'import sys; print(sys.version_info[0] * 100 + sys.version_info[1])' 2>/dev/null
}

py_ok() {
    po_n=$(py_num "$PY")
    case $po_n in
        ""|*[!0-9]*) return 1 ;;
    esac
    [ "$po_n" -ge $((MIN_PY_MAJOR * 100 + MIN_PY_MINOR)) ]
}

py_ver() {
    "$1" -c 'import sys; print("%d.%d.%d" % sys.version_info[:3])' 2>/dev/null
}

pip_ok() {
    "$PY" -m pip --version >/dev/null 2>&1
}

find_python() {
    PY=""
    if [ -n "${VIRTUAL_ENV:-}" ] && [ -x "${VIRTUAL_ENV:-}/bin/python" ]; then
        PY="$VIRTUAL_ENV/bin/python"
        return 0
    fi
    fp_best=0
    fp_prefix=""
    if [ -n "$BREW" ]; then
        fp_prefix=$("$BREW" --prefix 2>/dev/null)
    fi
    for fp_c in "$(command -v python3 2>/dev/null)" "$fp_prefix/bin/python3" /opt/homebrew/bin/python3 /usr/local/bin/python3 /Library/Frameworks/Python.framework/Versions/Current/bin/python3 /usr/bin/python3; do
        if [ -z "$fp_c" ] || [ ! -x "$fp_c" ]; then
            continue
        fi
        if [ "$fp_c" = "/usr/bin/python3" ] && ! clt_ok; then
            continue
        fi
        fp_n=$(py_num "$fp_c")
        case $fp_n in
            ""|*[!0-9]*) continue ;;
        esac
        if [ "$fp_n" -gt "$fp_best" ]; then
            fp_best=$fp_n
            PY=$fp_c
        fi
    done
    [ -n "$PY" ]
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
    tail -n 60 "$LOG" 2>/dev/null | grep -qiE 'NewConnectionError|Name or service not known|nodename nor servname|Temporary failure in name resolution|Connection timed out|Max retries exceeded|ProxyError|SSLError|CERTIFICATE_VERIFY_FAILED|Network is unreachable'
}

explain_pip_failure() {
    show_log
    if looks_like_network_error; then
        printf '\n'
        warn "This looks like a network or certificate problem."
        say "Check your internet connection, VPN or proxy settings, and that your Mac's clock is correct."
        say "If you use Python from python.org, open its folder in Applications and run"
        say "${BOLD}Install Certificates.command${RST}, then try again."
    elif grep -qiE 'No matching distribution|Could not find a version|requires a different Python' "$LOG" 2>/dev/null; then
        printf '\n'
        warn "pip could not find a version of that package that works with your Python."
        if [ -n "$PIP_PY" ]; then
            say "Your Python is $(py_ver "$PIP_PY"). A newer Python may be required."
        fi
        say "Tip: run ${BOLD}brew install python${RST} and then this installer again."
        say "It always picks the newest Python it can find."
    fi
}

show_plan() {
    section "Welcome"
    note_begin "What this installer will do"
    note_line "1. Check your Mac and look for Python $MIN_PY_MAJOR.$MIN_PY_MINOR+ and pip"
    note_line "2. Install a modern Python with Homebrew ${GRAY}(only if needed, and it asks first)${RST}"
    note_line "3. Install ${BOLD}cryptography${RST}, ${BOLD}argon2-cffi${RST}, ${BOLD}textual${RST} and ${BOLD}$APP_PKG${RST} with pip"
    note_line "4. Make sure the ${BOLD}$APP_CMD${RST} command works in Terminal"
    note_line ""
    note_line "Every step is shown while it happens. Press Ctrl+C at any time to stop."
    note_end
    if ! ask_yn "Ready to start?" y; then
        say "No changes were made."
        return 1
    fi
    return 0
}

install_python_flow() {
    note_begin "Getting a modern Python on macOS"
    note_line "macOS does not ship a Python that is suitable for apps like this."
    note_line "Apple's built-in ${BOLD}python3${RST} is only a placeholder that asks you to install developer"
    note_line "tools, and the version behind it is old."
    note_line "The clean, standard way is Homebrew:"
    note_line "  1. install Homebrew if you don't have it yet"
    note_line "  2. run ${BOLD}brew install python${RST}"
    note_line "Nothing outside Homebrew's own folder is modified."
    note_end
    consent "A modern Python and pip are required." "Install Python with Homebrew now?" || return 1
    ensure_brew || return 1
    if ! run_step "Installing Python (brew install python)" brew_install python; then
        show_log
        return 1
    fi
    find_python
    if [ -n "$PY" ] && py_ok && pip_ok; then
        ok "Python $(py_ver "$PY") and pip are ready"
        return 0
    fi
    err "Python is still not usable after the install."
    return 1
}

ensure_base() {
    section "Checking your Mac"
    ok "macOS $MACOS_VER on $CHIP"
    ok "Architecture: $ARCH"
    case ${MACOS_VER%%.*} in
        ""|*[!0-9]*) ;;
        *)
            if [ "${MACOS_VER%%.*}" -lt 11 ]; then
                warn "macOS $MACOS_VER is quite old. Homebrew and recent Python builds may not work."
            fi
            ;;
    esac
    if [ "$ROSETTA" = "1" ]; then
        warn "This Terminal runs under Rosetta, so Python packages would be built for Intel."
        say "For best speed, open a native Terminal (Get Info on Terminal, untick 'Open using Rosetta')."
    fi
    if clt_ok; then
        ok "Apple Command Line Tools: installed"
    else
        info "Apple Command Line Tools: not installed (Apple's placeholder python3 will not be used)"
    fi
    if find_brew; then
        ok "Homebrew: $BREW"
    else
        info "Homebrew: not installed (only needed if Python has to be installed)"
    fi
    find_python
    eb_need=0
    if [ -z "$PY" ]; then
        warn "No working Python 3 was found"
        eb_need=1
    elif ! py_ok; then
        warn "Python $(py_ver "$PY") is too old ($MIN_PY_MAJOR.$MIN_PY_MINOR or newer is required)"
        eb_need=1
    else
        ok "Python: $(py_ver "$PY") at $PY"
        if pip_ok; then
            ok "pip: $("$PY" -m pip --version 2>/dev/null | cut -d' ' -f1-2)"
        else
            warn "pip is not available for this Python"
            eb_need=1
        fi
    fi
    if [ "$eb_need" = "0" ]; then
        return 0
    fi
    install_python_flow
}

check_network() {
    section "Checking your connection"
    if run_step "Reaching pypi.org" curl -fsS --max-time 15 -o /dev/null https://pypi.org/; then
        return 0
    fi
    warn "I could not reach pypi.org. I'll still try, because pip may use its own proxy settings."
    return 0
}

teach_pep668() {
    note_begin "Your Python is protected (PEP 668)"
    note_line "This Python is managed by a package manager (Homebrew, for example)."
    note_line "If pip also wrote into those same folders, pip and ${BOLD}brew upgrade${RST} could overwrite"
    note_line "each other and break things. That is why pip says ${BOLD}externally-managed-environment${RST}."
    note_line ""
    note_line "The clean solution is a ${BOLD}virtual environment${RST} (venv): a private folder with its"
    note_line "own Python packages, used only by $APP_NAME. Nothing else on your Mac is touched,"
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
            PIP_FLAGS="$PIP_FLAGS --user --break-system-packages"
            BIN_DIR=$(user_bin)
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
        printf '  %s2)%s %sUser-wide%s using --break-system-packages\n' "$YELLOW" "$RST" "$BOLD" "$RST"
        printf '       %sWorks, but can conflict with packages managed by Homebrew%s\n' "$GRAY" "$RST"
        printf '  %s3)%s Cancel\n\n' "$RED" "$RST"
        ask_choice "Your choice" 1 3
        case $CHOICE in
            2)
                warn "This bypasses a safety feature of your Python."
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
    else
        MODE="user"
        info "Installing for your user only (pip --user). No administrator rights needed."
    fi
    apply_mode
    return 0
}

make_venv() {
    if [ -f "$VENV_DIR/pyvenv.cfg" ]; then
        mv_old=""
        if [ -x "$VENV_DIR/bin/python" ] && "$VENV_DIR/bin/python" -m pip --version >/dev/null 2>&1; then
            mv_old=$(py_num "$VENV_DIR/bin/python")
        fi
        mv_new=$(py_num "$PY")
        case $mv_old in
            ""|*[!0-9]*) warn "The existing virtual environment is broken - creating it again" ;;
            *)
                if [ "$mv_old" -ge "${mv_new:-0}" ]; then
                    ok "Reusing the existing virtual environment"
                    return 0
                fi
                warn "The existing virtual environment uses an older Python - creating it again"
                ;;
        esac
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
    note_line "None matched your Mac and Python version, so pip has to build the library itself."
    note_line "That needs Apple's Command Line Tools (the compiler), Rust, OpenSSL and libffi."
    note_line "I can get all of them through Homebrew. The build may take a few minutes."
    note_end
}

install_build_deps() {
    ensure_clt || return 1
    ensure_brew || return 1
    if ! run_step "Installing Rust, OpenSSL and libffi (brew install)" brew_install rust openssl@3 libffi pkgconf; then
        show_log
        return 1
    fi
    set_build_env
    return 0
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
    if ! consent "Build tools are required to continue." "Install the build tools and try again?"; then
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
    run_step "Updating pip, setuptools and wheel" pip_install --upgrade pip setuptools wheel || warn "Could not update pip (continuing anyway)"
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
    for lc_p in "$BIN_DIR/$APP_CMD" "$(command -v "$APP_CMD" 2>/dev/null)"; do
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
        elif command -v gtimeout >/dev/null 2>&1; then
            vi_timeout="gtimeout 20"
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
    ap_shell=${SHELL:-/bin/zsh}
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
            ap_rc="$HOME/.bash_profile"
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
    note_line "Terminal looks for commands in the folders listed in ${BOLD}\$PATH${RST}."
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
        warn "Open a new Terminal window (or run: exec \$SHELL) so the updated PATH is used."
    fi
}

do_install() {
    PATH_OK=1
    BUILD_TRIED=0
    show_plan || return 0
    ensure_base || die "Setup stopped: a modern Python and pip are required."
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
    if [ -n "$MACOS_VER" ] && [ "$MACOS_VER" != "unknown" ]; then
        ok "macOS $MACOS_VER on $CHIP"
        ok "Architecture: $ARCH"
    else
        info "System information unavailable"
    fi
    if [ "$ROSETTA" = "1" ]; then
        warn "This Terminal runs under Rosetta (Intel translation)."
    fi
    if clt_ok; then
        ok "Apple Command Line Tools: installed"
    else
        info "Apple Command Line Tools: not installed"
    fi
    if find_brew; then
        ok "Homebrew: $BREW"
    else
        info "Homebrew: not installed"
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
    find_python
    if [ -n "$PY" ]; then
        ok "System Python: $(py_ver "$PY") at $PY"
        if [ -z "$st_py" ]; then
            st_py="$PY"
        fi
    else
        warn "No system Python found"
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
    for st_p in "$HOME/.local/bin/$APP_CMD" "/usr/local/bin/$APP_CMD" "/opt/homebrew/bin/$APP_CMD"; do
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
    find_brew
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
    require_macos
    init_log
    banner
    init_paths
    detect_system
    if [ "$TTY_OK" != "1" ]; then
        do_install
        exit $?
    fi
    main_menu
}

main
