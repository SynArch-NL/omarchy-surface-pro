# omarchy-surface-pro

Make [Omarchy](https://omarchy.org) usable as a tablet on a Microsoft Surface Pro:
an on-screen keyboard that follows the Type Cover, automatic screen rotation with
touch and pen following along, touch swipes for the Quake console, a bar you can't
break by touching it, and a touch keyboard on the lock screen.

Tested on a **Surface Pro (2017, SKU `Surface_Pro_1796`)** with Omarchy 4.6.1,
Hyprland 0.57 and the `linux-surface` 7.3 kernel with `iptsd` 3.1. Other x86
Surface Pros with an IPTS touchscreen will probably work; device names are
detected at install time.

## What you get

| Step | What it does |
|------|--------------|
| `packages` | Installs `jq`, `socat`, `wtype`, `iio-sensor-proxy`, build tools, and `lisgd` from the AUR. |
| `scripts` | Copies the helper scripts below to `~/.local/bin`. |
| `wvkbd` | Builds [wvkbd](https://git.sr.ht/~proycon/wvkbd) 0.21 (checksum-verified) with a top row of **Esc, Tab, Ctrl, Super, Alt**, arrows, `' ; /`, used in both portrait and landscape, and swipe typing turned on. |
| `swipe-words` | Downloads the Dutch and English word lists (50,000 words each) that swipe typing guesses from. |
| `udev` | A udev rule that lets the logged-in user read **only the touchscreen**, so `lisgd` works without joining the `input` group (which could read the keyboard too). |
| `hibernate` | Sets `HibernateMode=shutdown`: after writing the hibernation image the Surface's firmware power-off hangs (screen stays on), so the kernel powers off itself. Resuming works the same. |
| `hypr` | Disables the kernel's single-touch IPTS fallback (it doubles taps from `iptsd`), binds the iptsd touchscreen and pen to `eDP-1`, and autostarts the daemons. |
| `bar-buttons` | Bar buttons: dictate (only if [Superwhisper](https://superwhisper.com) is installed), Enter, on-screen keyboard, rotation lock. |
| `bar-lock` | Clones the bar and turns off dragging: a touch swipe starting on the bar (like the console swipe) used to drag widgets off it, which removes them. The bar can't be moved to another edge either. |
| `bar-size` | Bigger bar for touch: icons and the clock/workspace text at 2x. |
| `lock-keyboard` | A touch keyboard drawn inside the lock screen (an external on-screen keyboard can't show there). The display holds its orientation while locked and the lock screen turns itself to match the tablet, so it works in portrait too. |

### The scripts

- **`osk`**: runs `wvkbd`, shows it when the Type Cover is detached and hides it when it's attached. It also brings the keyboard back on top when a shell overlay you type in opens (Super + Space menu, password dialog, search panels, emoji, clipboard), since those would otherwise cover it.
- **`swipetype`**: swipe typing on the on-screen keyboard, in Dutch and English. Slide one finger over the letters and lift: the best matching word is typed with a space (capitalised if Shift was on). Taps work as before. It guesses from word frequency lists plus the path's sharp turns; words that differ only in a double letter (*wet*/*weet*) are the hard cases, and there is no suggestion bar yet. Add your own words, one per line, to `~/.local/share/swipetype/words.txt`; turn it off with `touch ~/.config/swipetype.off` and restarting `osk`. `swipetype --test hallo keyboard` simulates swipes to try the guessing.
- **`autorotate`**: follows the accelerometer (`monitor-sensor`) while the Type Cover is detached and turns the touchscreen and pen with the display. The bar button locks or unlocks rotation.
- **`touchswipe`** + **`qconsole-swipe`**: swipe **down from the top edge** to open Omarchy's Quake console, swipe **up** to close it. Works in every orientation, and picks the touchscreen up again after suspend or hibernate (iptsd recreates it).
- **`enter-key`**: an Enter button for the bar. It gives focus back to the window before pressing Enter.
- **`dictate`**: a Superwhisper record button for the bar.

## Before you start

The touchscreen needs the `linux-surface` kernel and `iptsd`. Set them up from the
[linux-surface wiki](https://github.com/linux-surface/linux-surface/wiki/Installation-and-Setup),
then make that kernel the default:

```bash
omarchy kernel set linux-surface
```

## Install

```bash
git clone https://github.com/SynArch-NL/omarchy-surface-pro.git && cd omarchy-surface-pro
./install.sh --list              # see the steps
./install.sh                     # everything
./install.sh --skip bar-size     # everything except the bigger bar
./install.sh --only wvkbd,osk    # only some steps
```

Run it as your own user from a terminal. It asks for your password where a step
needs root (packages, the udev rule, the hibernate setting). You can run it again safely: it backs up
the files it edits (`*.bak.<timestamp>`) and skips what's already there.

## Optional: TPM disk unlock

`extras/tpm-unlock.sh` is **not** run by the installer. It switches Omarchy's
initramfs from the busybox `encrypt` hook (which can't use the TPM) to
`systemd` + `sd-encrypt` and adds `tpm2-device=auto`, so the disk unlocks without
the passphrase. It changes how the machine boots: read it first and have a snapshot.

```bash
sudo extras/tpm-unlock.sh /dev/nvme0n1p2              # your LUKS partition
sudo extras/tpm-unlock.sh /dev/nvme0n1p2 --reenroll   # after "TPM policy does not match"
```

## Good to know

- **Cloned plugins don't get Omarchy updates.** `bar-lock`, `bar-size` and
  `lock-keyboard` use `omarchy plugin clone` and patch the clone. After an Omarchy
  update that changes those plugins, move the clone out of
  `~/.config/omarchy/plugins/` and run the step again. The installer warns when
  a patch no longer applies.
- **Changing the bar layout** while it's locked: edit `~/.config/omarchy/shell.json`
  or use `omarchy bar put|move`, since dragging is off.
- **Bar sizes** live in `~/.config/omarchy/shell.toml` under `[bar]`.
- **Restarting a daemon**: don't `pkill -f "osk daemon"` from a shell whose own
  command line contains that text, because it kills itself. For `osk`, run
  `fuser -k "$XDG_RUNTIME_DIR/osk.lock"` and then `setsid -f ~/.local/bin/osk daemon`.
- The Type Cover is detected by name (`Microsoft Surface Type Cover Keyboard`). If
  yours is named differently, change `COVER_NAME` in `osk` and `autorotate`.

## Undo

Remove the `>>> omarchy-surface-pro` blocks from `~/.config/hypr/input.lua`,
`~/.config/hypr/autostart.lua` and `~/.config/omarchy/shell.toml`, the bar buttons
from `shell.json`, and the udev rule
`/etc/udev/rules.d/70-iptsd-touchscreen-uaccess.rules` and
`/etc/systemd/sleep.conf.d/hibernate-shutdown.conf`. Then
`omarchy bar reset` and `omarchy plugin enable omarchy.lock` (and `omarchy.clock`,
`omarchy.workspaces`) to go back to the built-in plugins.

## Credits

- [Omarchy](https://github.com/omacom/omarchy): the patches in `patches/` change its shell plugins.
- [wvkbd](https://git.sr.ht/~proycon/wvkbd) (GPL-3.0): the on-screen keyboard; `patches/wvkbd-fullwide-toprow.patch` changes its layout and `patches/wvkbd-swipe-marker.patch` marks key presses in its `-O` output so swipes can be told from taps.
- [FrequencyWords](https://github.com/hermitdave/FrequencyWords) (word lists CC-BY-SA-4.0): the Dutch and English word frequencies `swipetype` uses, downloaded at install time and not included here.
- [lisgd](https://git.sr.ht/~mil/lisgd) (MIT): touchscreen gestures.
- [linux-surface](https://github.com/linux-surface/linux-surface): kernel and `iptsd`.

## License

MIT, see [LICENSE](LICENSE). This covers the scripts, installer and patches in
this repo. The patch for wvkbd changes GPL-3.0 code, so a wvkbd binary built
with it stays under wvkbd's GPL-3.0.
