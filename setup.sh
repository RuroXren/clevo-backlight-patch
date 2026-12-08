#!/usr/bin/env bash
#
# Restore Clevo keyboard backlight support after a fresh Arch install.
# Run as root:  sudo bash setup.sh
#
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
SRC="$DIR/source"
F="$DIR/files"
VER="3.2.10"

if [ "$EUID" -ne 0 ]; then
    echo "Run as root: sudo bash $0" >&2
    exit 1
fi

echo "[1/6] dependencies"
pacman -S --needed --noconfirm git dkms base-devel python patch linux-headers linux-zen-headers || \
    echo "WARNING: some packages were not installed (no network?). Install missing ones manually."

echo "[2/6] driver source"
cd "$SRC"
if ! grep -q 'keyboard type 0x26' src/clevo_leds.h; then
    echo "applying 0x26 patch"
    patch -p1 < "$DIR/patch-0x26.patch"
else
    echo "patch already present"
fi

echo "[3/6] build + install DKMS module"
dkms remove -m tuxedo-keyboard -v "$VER" --all 2>/dev/null || true
rm -rf "/usr/src/tuxedo-keyboard-$VER"
make clean
make dkmsinstall

echo "[4/6] install userspace tools and units"
install -D -m755 "$F/kbdlight"            /usr/local/bin/kbdlight
install -D -m755 "$F/kbdlightd"           /usr/local/bin/kbdlightd
install -D -m755 "$F/kbdlight-anim"       /usr/local/bin/kbdlight-anim
install -D -m755 "$F/kbdlight-react"      /usr/local/bin/kbdlight-react
install -D -m755 "$F/kbdlight-tui"        /usr/local/bin/kbdlight-tui
install -D -m644 "$F/kbd-backlight.service" /etc/systemd/system/kbd-backlight.service
install -D -m644 "$F/kbdlightd.service"   /etc/systemd/system/kbdlightd.service
install -D -m755 "$F/kbd-backlight-sleep" /etc/systemd/system-sleep/kbd-backlight
install -D -m644 "$F/99-clevo-kbd-backlight.rules" /etc/udev/rules.d/99-clevo-kbd-backlight.rules
install -D -m644 "$F/99-kbdlight-input.rules" /etc/udev/rules.d/99-kbdlight-input.rules
install -D -m644 "$F/kbdlight-react.service" /etc/systemd/user/kbdlight-react.service

echo "[5/6] config + saved state"
if [ ! -e /etc/kbd-backlight.conf ]; then
    printf 'COLOR="255 255 255"\nBRIGHTNESS="255"\n' > /etc/kbd-backlight.conf
fi
chmod 644 /etc/kbd-backlight.conf
install -d -m775 -o root -g users /var/lib/kbd-backlight
if [ ! -e /var/lib/kbd-backlight/state ]; then
    cp /etc/kbd-backlight.conf /var/lib/kbd-backlight/state
fi
chgrp users /var/lib/kbd-backlight/state
chmod 0664 /var/lib/kbd-backlight/state
printf 'clevo_acpi\nclevo_wmi\n' > /etc/modules-load.d/clevo-backlight.conf

echo "[6/6] enable and apply"
udevadm control --reload-rules
udevadm trigger --subsystem-match=leds
modprobe clevo_acpi 2>/dev/null || true
systemctl daemon-reload
systemctl enable --now kbd-backlight.service
systemctl enable --now kbdlightd.service
/usr/local/bin/kbdlight apply || true

echo
echo "Done."
echo "Test:  kbdlight color 255 0 0 ; kbdlight status"
echo "Fn + / toggles, Fn + +/- changes brightness."
