# Clevo keyboard backlight (`0x26`)

Патч драйвера и userspace-утилиты для подсветки клавиатуры Clevo, где
прошивка сообщает тип `0x26`, а `tuxedo-keyboard` его не знает.

Проверено на **ARDOR GAMING V25x_V26xRNx** (Clevo `CLV0001`). Физически
это одна RGB-зона — подсвечивается вся клавиатура.

> **Проект полностью сделан ИИ** по описанию задачи и проверен на одном
> ноутбуке. Код «как есть»: без гарантий, тестов и поддержки.

## Возможности

- Патч `0x26` → `3_ZONE_RGB`, появляется `/sys/class/leds/rgb:kbd_backlight`.
- Цвет и яркость сохраняются между перезагрузками и после сна.
- `Fn + /` — вкл/выкл, `Fn + +` / `Fn + -` — яркость.
- Режимы: `static`, `keys` (вспышки при печати), `music` (реакция на звук,
  цвет из обложки), `system` (CPU / температура / батарея / RAM).
- TUI: `kbdlight ui`, один конфиг `~/.config/kbdlight/config`.
- Музыка: низколатентный захват PipeWire, детектор атак, A-weighting.

## Установка

Linux, Secure Boot выключен.

```bash
git clone <repo-url> ~/Documents/clevo-backlight
cd ~/Documents/clevo-backlight
sudo bash setup.sh

mkdir -p ~/.config/kbdlight
cp config.example ~/.config/kbdlight/config
systemctl --user enable --now kbdlight-react
kbdlight mode keys
```

Только userspace, если драйвер уже стоит: `sudo sh files/install.sh`.

Зависимости: `dkms`, `base-devel`, заголовки ядра, `python-numpy`,
`python-pillow`, `python-evdev`, `playerctl`, PipeWire (`pw-cat`), `pactl`.

`setup.sh` сам ставит пакеты только в Arch Linux (`pacman`); в других
дистрибутивах установите зависимости вручную — остальная часть скрипта
работает без привязки к дистрибутиву. Права на LED и клавиатуру выдаются
на основную группу пользователя, запустившего установку (`sudo`).

## Использование

```bash
kbdlight                 # белый, максимум
kbdlight on | off
kbdlight level 0-255
kbdlight color 255 0 0
kbdlight status

kbdlight mode            # текущий режим
kbdlight mode static|keys|music|system
kbdlight ui              # TUI
```

Состояние: `/var/lib/kbd-backlight/state`, режим: `~/.config/kbdlight/mode`.

## Настройки

Всё в `~/.config/kbdlight/config`, после правки:
`systemctl --user restart kbdlight-react`.

Полный список с комментариями и диапазонами — [`config.example`](config.example).
Основное:

```ini
COLOR="auto"              # auto | "R G B"
IDLE=0.05                 # яркость в простое (keys)
FADE=1                    # затухание, сек
GAIN=0.6                  # прибавка за нажатие

MUSIC_IDLE=0.08           # яркость в тишине
MUSIC_BANDS=on            # on (атаки) | energy (уровень) | off
MUSIC_BASS_GAIN=1.10
MUSIC_MID_GAIN=0.25
MUSIC_HIGH_GAIN=0.10
MUSIC_FLUX_RANGE=10       # дБ скачка на полную вспышку
MUSIC_FLUX_THRESHOLD=0.12 # отсечка слабых атак
MUSIC_FLUX_ADAPT=1.5      # адаптивный порог (0 = выкл)
MUSIC_WEIGHTING=a         # a | none
MUSIC_MIN_GAP=0.12        # мин. интервал между вспышками, сек
MUSIC_COLOR=art           # art | spectrum

SYSTEM_SOURCE=cpu         # cpu | temp | battery | ram | all
DEVICE=""                 # клавиатура для keys; пусто = встроенная
```

Частые подстройки: мигает часто — увеличь `MUSIC_MIN_GAP`; пропускает
удары — уменьши `MUSIC_FLUX_RANGE`; мало контраста — подними
`MUSIC_BASS_GAIN`; бас перевешивает — `MUSIC_WEIGHTING=a`.

## Что внутри

```
files/            kbdlight, kbdlight-react, kbdlight-tui, kbdlightd,
                  kbdlight-anim, systemd-юниты, udev-правила
source/           пропатченный clevo-keyboard 3.2.10 (DKMS)
patch-0x26.patch  патч отдельно
config.example    полный конфиг
setup.sh          установка драйвера + userspace
```

Патч в `source/src/clevo_leds.h`:

```c
if (clevo_kb_backlight_type == 0x26) {
    pr_info("Remapping keyboard type 0x26 to 3-zone RGB\n");
    clevo_kb_backlight_type = CLEVO_KB_BACKLIGHT_TYPE_3_ZONE_RGB;
}
```

Дальше — штатный ACPI `_DSM`, прошивка не модифицируется. DKMS
пересобирает модуль при обновлении ядра.

## Диагностика

| Симптом | Куда смотреть |
|---|---|
| нет LED-устройства | `sudo dmesg`, загружен ли `clevo_acpi` |
| сервис не стартует | `systemctl --user status kbdlight-react`, `journalctl --user -u kbdlight-react` |
| нет доступа к LED | udev-правило, группа `users` |
| `keys` не реагирует | правило `99-kbdlight-input.rules` |
| `music` молчит | `pactl get-default-sink`, `playerctl status`, `pw-cat`, `python-numpy` |
| пропал после обновления ядра | `dkms status`, пересобрать модуль |

Другой тип подсветки в `dmesg` — добавь его в тот же `if`, затем
`sudo dkms remove -m tuxedo-keyboard -v 3.2.10 --all && sudo make dkmsinstall`.

## Откат

```bash
systemctl --user disable --now kbdlight-react
sudo systemctl disable --now kbd-backlight kbdlightd
sudo dkms remove -m tuxedo-keyboard -v 3.2.10 --all
sudo rm -rf /usr/src/tuxedo-keyboard-3.2.10
sudo rm -f /usr/local/bin/kbdlight /usr/local/bin/kbdlightd \
  /usr/local/bin/kbdlight-anim /usr/local/bin/kbdlight-react \
  /usr/local/bin/kbdlight-tui
sudo rm -f /etc/systemd/system/kbd-backlight.service \
  /etc/systemd/system/kbdlightd.service \
  /etc/systemd/user/kbdlight-react.service
sudo rm -f /etc/systemd/system-sleep/kbd-backlight
sudo rm -f /etc/udev/rules.d/99-clevo-kbd-backlight.rules \
  /etc/udev/rules.d/99-kbdlight-input.rules
sudo rm -f /etc/modules-load.d/clevo-backlight.conf
sudo rm -rf /var/lib/kbd-backlight /etc/kbd-backlight.conf
rm -rf ~/.config/kbdlight
sudo udevadm control --reload-rules && sudo systemctl daemon-reload
```

## Лицензия

GPL-3.0, см. [`LICENSE`](LICENSE). Драйвер — форк
[`wessel-novacustom/clevo-keyboard`](https://github.com/wessel-novacustom/clevo-keyboard)
3.2.10.
