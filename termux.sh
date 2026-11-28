#!/data/data/com.termux/files/usr/bin/bash
set -e

if [ -z "$PREFIX" ] || [ ! -d "$PREFIX" ]; then
    echo "This script must be run inside Termux."
    exit 1
fi

pkg update -y
pkg upgrade -y

pkg install -y python python-pip build-essential clang make pkg-config openssl libffi rust git

pkg install -y python-cryptography

if pkg list-all | grep -qE '^py3?-argon2-cffi[[:space:]]'; then
    pkg install -y py3-argon2-cffi || pkg install -y py3-argon2-cffi || true
else
    pip install --upgrade argon2-cffi
fi

pip install --upgrade pip setuptools wheel
pip install --upgrade textual
pip install --upgrade --no-deps lanmess

if command -v lanmess >/dev/null 2>&1; then
    lanmess --version
else
    echo "Installation finished, but 'lanmess' command was not found in PATH."
    echo "You may need to restart Termux or run: hash -r"
fi
