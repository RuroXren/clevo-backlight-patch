#!/bin/sh
# Install only the userspace part (assumes the DKMS driver is already installed).
# Run as root: sudo sh install.sh
set -e
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

# Group that gets access to the LED and keyboard: invoking user's primary group.
TARGET_USER="${SUDO_USER:-}"
if [ -z "$TARGET_USER" ] || [ "$TARGET_USER" = "root" ]; then
    TARGET_USER=$(stat -c '%U' "$DIR" 2>/dev/null || true)
fi
if [ -z "$TARGET_USER" ] || ! id "$TARGET_USER" >/dev/null 2>&1; then
    TARGET_USER=root
fi
KBD_GROUP=$(id -gn "$TARGET_USER")

install -D -m755 "$DIR/kbdlight"  /usr/local/bin/kbdlight
install -D -m755 "$DIR/kbdlightd" /usr/local/bin/kbdlightd
install -D -m755 "$DIR/kbdlight-anim" /usr/local/bin/kbdlight-anim
install -D -m755 "$DIR/kbdlight-react" /usr/local/bin/kbdlight-react
install -D -m755 "$DIR/kbdlight-tui" /usr/local/bin/kbdlight-tui
install -D -m644 "$DIR/kbd-backlight.service" /etc/systemd/system/kbd-backlight.service
install -D -m644 "$DIR/kbdlightd.service"     /etc/systemd/system/kbdlightd.service
install -D -m755 "$DIR/kbd-backlight-sleep"   /etc/systemd/system-sleep/kbd-backlight
sed "s/chgrp users/chgrp $KBD_GROUP/" "$DIR/99-clevo-kbd-backlight.rules" \
    > /etc/udev/rules.d/99-clevo-kbd-backlight.rules
chmod 644 /etc/udev/rules.d/99-clevo-kbd-backlight.rules
sed "s/GROUP=\"users\"/GROUP=\"$KBD_GROUP\"/" "$DIR/99-kbdlight-input.rules" \
    > /etc/udev/rules.d/99-kbdlight-input.rules
chmod 644 /etc/udev/rules.d/99-kbdlight-input.rules
install -D -m644 "$DIR/kbdlight-react.service" /etc/systemd/user/kbdlight-react.service

if [ ! -e /etc/kbd-backlight.conf ]; then
    printf 'COLOR="255 255 255"\nBRIGHTNESS="255"\n' > /etc/kbd-backlight.conf
fi
chmod 644 /etc/kbd-backlight.conf
install -d -m775 -o root -g "$KBD_GROUP" /var/lib/kbd-backlight
if [ ! -e /var/lib/kbd-backlight/state ]; then
    cp /etc/kbd-backlight.conf /var/lib/kbd-backlight/state
fi
chgrp "$KBD_GROUP" /var/lib/kbd-backlight/state
chmod 0664 /var/lib/kbd-backlight/state
printf 'clevo_acpi\nclevo_wmi\n' > /etc/modules-load.d/clevo-backlight.conf

udevadm control --reload-rules
udevadm trigger --subsystem-match=leds
udevadm trigger --subsystem-match=input
systemctl daemon-reload
systemctl enable --now kbd-backlight.service
systemctl enable --now kbdlightd.service
/usr/local/bin/kbdlight apply || true
echo "userspace installed (group: $KBD_GROUP)"
