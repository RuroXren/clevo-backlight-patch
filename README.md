# Clevo keyboard backlight

Драйвер и набор утилит для подсветки клавиатуры ноутбуков Clevo, у которых
прошивка сообщает тип подсветки `0x26`, а штатный `tuxedo-keyboard` его не
знает. Патч включает 3-зонный RGB-интерфейс, после чего подсветкой можно
управлять из userspace: цвет, яркость, режимы `static` / `keys` / `music` /
`system`, TUI и музыкальная реакция на звук.

Проверено на **ARDOR GAMING V25x_V26xRNx** (Clevo `CLV0001`, Insyde,
i7-13620H, RTX 4060). Физически это одна RGB-зона, поэтому эффекты
подсвечивают всю клавиатуру целиком.

## Возможности

- Патч драйвера: `0x26` → `3_ZONE_RGB`, LED-устройство
  `/sys/class/leds/rgb:kbd_backlight`.
- Сохранение цвета и яркости между перезагрузками и после сна.
- `Fn + /` — включить/выключить, `Fn + +` / `Fn + -` — яркость.
- Четыре режима, переключаются на лету:
  - `static` — сохранённый цвет и яркость;
  - `keys` — вспышка на нажатия, плавное затухание в простое;
  - `music` — цвет из обложки трека, яркость от атак в музыке;
  - `system` — CPU, температура, батарея, RAM или «худшее из».
- TUI для всего этого: `kbdlight ui`.
- Один конфиг `~/.config/kbdlight/config` с комментариями ко всем ручкам.
- Прямой низколатентный захват звука через PipeWire (`pw-cat`), ~0.1–0.3 с
  реакции.

## Структура

```
.
├── files/                  # userspace: команды, демоны, юниты, правила udev
│   ├── kbdlight            # CLI: цвет, яркость, режимы
│   ├── kbdlight-react      # демон режимов + музыкальный DSP
│   ├── kbdlight-tui        # терминальное меню
│   ├── kbdlightd           # обработчик Fn-яркости
│   ├── kbdlight-anim       # старые отдельные эффекты (по желанию)
│   └── *.service, *.rules  # systemd и udev
├── source/                 # пропатченный clevo-keyboard 3.2.10 (DKMS)
├── patch-0x26.patch        # патч отдельно, для истории
├── config.example          # полный конфиг со всеми вариантами и диапазонами
├── setup.sh                # установка драйвера + userspace
└── files/install.sh        # только userspace (драйвер уже стоит)
```

## Установка

Arch Linux (или производный), Secure Boot выключен — иначе модуль не
загрузится.

```bash
git clone <repo-url> ~/Documents/clevo-backlight
cd ~/Documents/clevo-backlight
sudo bash setup.sh
```

`setup.sh` поставит зависимости, соберёт модуль через DKMS, установит
утилиты, юниты, udev-правила и применит подсветку.

Затем включите пользовательский сервис режимов:

```bash
# полный конфиг с комментариями (необязательно, сервис создаст минимальный)
mkdir -p ~/.config/kbdlight
cp config.example ~/.config/kbdlight/config

systemctl --user enable --now kbdlight-react
kbdlight mode keys        # или music / system / static
```

Проверка:

```bash
kbdlight status
systemctl --user status kbdlight-react
sudo dmesg | grep -i 'backlight type'
```

Если драйвер уже установлен и нужен только userspace:

```bash
sudo sh files/install.sh
```

## Использование

```bash
kbdlight                  # белый, полная яркость
kbdlight on | off
kbdlight level 0-255
kbdlight color 255 0 0
kbdlight color FF0000
kbdlight status
```

Режимы:

```bash
kbdlight mode             # показать текущий
kbdlight mode static
kbdlight mode keys
kbdlight mode music
kbdlight mode system
kbdlight ui               # TUI: стрелки, Enter, e — править конфиг
```

Последнее состояние хранится в `/var/lib/kbd-backlight/state`, текущий
режим — в `~/.config/kbdlight/mode`.

### Режим system

В TUI у `system` есть подменю источника (или `SYSTEM_SOURCE` в конфиге):

| Источник | Поведение |
|---|---|
| `cpu` | зелёный в простое → красный под нагрузкой |
| `temp` | зелёный когда холодно → красный когда горячо |
| `battery` | зелёный при 100% → красный при 0%; яркость 75% → 10% |
| `ram` | занятая RAM без swap: зелёный свободно → красный полно |
| `all` | худший из battery / CPU / RAM |

### Режим music

- Захват идёт с monitor-устройства текущего default sink напрямую через
  PipeWire, без буферизации PulseAudio.
- Цвет по умолчанию берётся из обложки текущего трека
  (`playerctl` → `mpris:artUrl`), чёрные пиксели отбрасываются.
- Яркость реагирует на **атаки** (spectral flux), а не на абсолютную
  громкость: ровный пэд или бас не «съедает» вспышку, а кик, снейр или
  новая нота дают импульс.
- A-weighting приводит полосы к воспринимаемой громкости; адаптивный порог
  и минимальный интервал между вспышками убирают лишнее мигание.
- Устойчивый фон не поднимает «пол» яркости — он фиксированно тёмный,
  поэтому плотный микс не гасит ритм.

Если обложки нет или нужен старый вариант — `MUSIC_COLOR=spectrum`.

## Настройки

Всё лежит в `~/.config/kbdlight/config`. После правки:

```bash
systemctl --user restart kbdlight-react
```

Полный список с вариантами и диапазонами — в [`config.example`](config.example).
Кратко:

```ini
COLOR="auto"              # auto | "R G B"
IDLE=0.05                 # яркость в простое (keys)
FADE=1                    # затухание, сек
GAIN=0.6                  # прибавка за нажатие
HUE_STEP=0.018            # сдвиг оттенка (auto)

MUSIC_IDLE=0.08           # яркость в тишине
MUSIC_BANDS=on            # on (flux) | energy | off
MUSIC_BASS_GAIN=1.10
MUSIC_MID_GAIN=0.25
MUSIC_HIGH_GAIN=0.10
MUSIC_FLUX_RANGE=10       # дБ скачка на полную вспышку
MUSIC_FLUX_THRESHOLD=0.12 # отсечка слабых атак
MUSIC_FLUX_ADAPT=1.5      # адаптивный порог (0 = выкл)
MUSIC_WEIGHTING=a         # a | none
MUSIC_MIN_GAP=0.12        # мин. интервал между вспышками, сек
MUSIC_BRIGHTNESS=color    # color | register
MUSIC_COLOR=art           # art | spectrum

ART_MIN_VALUE=32
ART_MIN_SATURATION=0.0
ART_SATURATION_BOOST=1.0

SYSTEM_SOURCE=cpu         # cpu | temp | battery | ram | all
DEVICE=""                 # клавиатура для keys; пусто = встроенная
```

Частые подстройки:

- слишком часто мигает — увеличьте `MUSIC_MIN_GAP` или `MUSIC_FLUX_THRESHOLD`;
- пропускает удары — уменьшите `MUSIC_FLUX_RANGE` или `MUSIC_FLUX_THRESHOLD`;
- мало контраста — `MUSIC_IDLE` ниже, `MUSIC_BASS_GAIN` выше;
- бас перевешивает — оставьте `MUSIC_WEIGHTING=a`; наоборот —
  `MUSIC_WEIGHTING=none`;
- в спокойных треках темно — поднимите `MUSIC_MID_GAIN` / `MUSIC_HIGH_GAIN`
  или верните `MUSIC_BANDS=energy`.

## Зависимости

- `dkms`, `base-devel`, заголовки ядра (`linux-headers` /
  `linux-zen-headers`);
- `python`, `python-numpy`, `python-pillow`;
- `playerctl` — обложка и название трека;
- PipeWire + `pw-cat`, `pactl` (libpulse) — захват звука;
- `less`/`nano`/`$EDITOR` — необязательно, для правки конфига из TUI.

`cava` больше не нужен.

## Как это работает

Прошивка возвращает `KBTP = 0x26`, а в EC есть три набора цветовых регистров
(`KLCR/KLCG/KLCB`, `KMCR/KMCG/KMCB`, `KRCR/KRCG/KRCB`) — то есть 3-зонный
RGB. Драйвер не создаёт LED только потому, что не знает этот тип. В
`source/src/clevo_leds.h` перед разбором типа добавлено:

```c
if (clevo_kb_backlight_type == 0x26) {
    pr_info("Remapping keyboard type 0x26 to 3-zone RGB\n");
    clevo_kb_backlight_type = CLEVO_KB_BACKLIGHT_TYPE_3_ZONE_RGB;
}
```

Дальше всё идёт через штатный ACPI `_DSM` (тот же путь, что у Windows
Control Center), без сырых записей в EC. Прошивка не трогается. DKMS
пересобирает модуль при обновлении ядра.

## Если прошивка вернёт другой тип

```bash
sudo dmesg | grep -E 'Keyboard backlight type|GET_SPECS'
```

Если тип отличается — добавьте его в тот же `if` в
`source/src/clevo_leds.h`, затем:

```bash
cd source
sudo dkms remove -m tuxedo-keyboard -v 3.2.10 --all
sudo make dkmsinstall
sudo modprobe -r clevo_acpi tuxedo_keyboard
sudo modprobe clevo_acpi
```

## Диагностика

| Симптом | Что проверить |
|---|---|
| нет `/sys/class/leds/rgb:kbd_backlight` | `dmesg`, загружен ли `clevo_acpi`; тип подсветки |
| сервис не стартует | `systemctl --user status kbdlight-react`, `journalctl --user -u kbdlight-react` |
| нет доступа к LED | udev-правило и группа `users`; `ls -l /sys/class/leds/rgb:kbd_backlight/` |
| `keys` не реагирует | право читать `/dev/input/event*` (правило `99-kbdlight-input.rules`) |
| `music` молчит | `pactl get-default-sink`, `playerctl status`, наличие `pw-cat` и `python-numpy` |
| нет цвета обложки | у плеера нет `mpris:artUrl`; включите `MUSIC_COLOR=spectrum` |
| после обновления ядра LED пропал | `dkms status`, пересобрать модуль |

## Полный откат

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
sudo udevadm control --reload-rules
sudo systemctl daemon-reload
```

После отката подсветка управляется только прошивкой (Fn-клавиши), как до
установки.

## Лицензия

GPL-3.0 — см. [`LICENSE`](LICENSE). Драйвер в `source/` — форк
[`wessel-novacustom/clevo-keyboard`](https://github.com/wessel-novacustom/clevo-keyboard)
3.2.10 (GPL-3.0), userspace-скрипты распространяются на тех же условиях.

## Благодарности

- [wessel-novacustom/clevo-keyboard](https://github.com/wessel-novacustom/clevo-keyboard)
  и `tuxedo-keyboard` — база драйвера.
- Сообществу Clevo/TUXEDO за описания EC-регистров.

---

Проект делался под конкретный ноутбук. На других моделях с типом `0x26`
скорее всего заработает, но проверяйте `dmesg` и не блокируйте себе загрузку:
все изменения обратимы, прошивка не модифицируется.
