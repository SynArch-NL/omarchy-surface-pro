#!/usr/bin/env bash
# Tablet setup for Omarchy on a Microsoft Surface Pro (x86, IPTS touchscreen).
#
#   ./install.sh                 install every step
#   ./install.sh --only osk,hypr only these steps
#   ./install.sh --skip bar-size skip these steps
#   ./install.sh --list          list the steps
#
# Run it from a terminal as your own user (not with sudo): it asks for your
# password where a step needs root (packages, the udev rule).
# Every step can be run again; it skips what is already in place.
set -euo pipefail

REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
BIN="$HOME/.local/bin"
SRC="$HOME/.local/src"
PLUGINS="$HOME/.config/omarchy/plugins"
SHELL_JSON="$HOME/.config/omarchy/shell.json"
SHELL_TOML="$HOME/.config/omarchy/shell.toml"
HYPR="$HOME/.config/hypr"
MARK="omarchy-surface-pro"

WVKBD_VERSION=0.21
WVKBD_URL="https://git.sr.ht/~proycon/wvkbd/archive/v$WVKBD_VERSION.tar.gz"
FREQ_URL="https://raw.githubusercontent.com/hermitdave/FrequencyWords/master/content/2018"
WVKBD_SHA512=891eeb14ba7c93a08e6dac8d534656d0ca67f150b3d9bd51da51186f8a4637c68d412a1091aba0449bac7da43afabcef00355dba0d6ddaaacc241b604be14bb1

STEPS=(packages scripts wvkbd swipe-words udev hibernate hypr bar-buttons bar-lock bar-size lock-keyboard)
declare -A DESC=(
  [packages]="install the packages the scripts need (python, jq, socat, wtype, iio-sensor-proxy, lisgd, build tools)"
  [scripts]="copy osk, swipetype, autorotate, touchswipe, qconsole-swipe, enter-key, dictate to ~/.local/bin"
  [wvkbd]="build the wvkbd on-screen keyboard with Esc Tab Ctrl Super Alt on the top row and swipe typing"
  [swipe-words]="download Dutch and English word lists for swipe typing (FrequencyWords)"
  [udev]="let your user read the touchscreen (only that device) for swipe gestures"
  [hibernate]="power off fully after hibernating (the firmware's own power-off hangs on the Surface)"
  [hypr]="Hyprland: use only the iptsd touchscreen, bind touch/pen to the display, autostart the daemons"
  [bar-buttons]="bar buttons: dictate (if Superwhisper), Enter, on-screen keyboard, rotation lock"
  [bar-lock]="lock the bar: no dragging widgets off it (touch swipes did that) or moving the bar"
  [bar-size]="bigger bar for touch: icons and clock/workspace text 2x"
  [lock-keyboard]="touch keyboard on the lock screen, which turns with the tablet (portrait works)"
)

say()  { printf '\033[1m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[33m  ! %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[31merror: %s\033[0m\n' "$*" >&2; exit 1; }

# Writes a file the running shell watches without replacing its inode.
write_in_place() { local tmp; tmp=$(mktemp); cat >"$tmp"; cat "$tmp" >"$1"; rm -f "$tmp"; }
backup() { [ -e "$1" ] && cp -a "$1" "$1.bak.$(date +%s)" || true; }

# --- steps -----------------------------------------------------------------

step_packages() {
  omarchy pkg add python jq socat wtype iio-sensor-proxy wayland pango cairo fontconfig libxkbcommon base-devel
  omarchy pkg aur add lisgd
  if ! pacman -Q iptsd >/dev/null 2>&1; then
    warn "iptsd is not installed: the touchscreen needs the linux-surface kernel and iptsd (see README)."
  fi
}

step_scripts() {
  mkdir -p "$BIN"
  install -m 0755 "$REPO"/bin/* "$BIN/"
}

step_wvkbd() {
  local dir="$SRC/wvkbd" tmp
  mkdir -p "$SRC"
  if [ ! -d "$dir" ]; then
    tmp=$(mktemp -d)
    curl -fsSL "$WVKBD_URL" -o "$tmp/wvkbd.tar.gz"
    echo "$WVKBD_SHA512  $tmp/wvkbd.tar.gz" | sha512sum -c --quiet || die "wvkbd download checksum mismatch"
    tar xzf "$tmp/wvkbd.tar.gz" -C "$tmp"
    mv "$tmp/wvkbd-v$WVKBD_VERSION" "$dir"
    rm -rf "$tmp"
  fi
  if ! grep -q '"Sup", "Sup", 1.0, Mod, Super' <(sed -n '/keys_full_wide\[\] = {/,/EndRow/p' "$dir/layout.mobintl.h"); then
    patch -d "$dir" -p1 <"$REPO/patches/wvkbd-fullwide-toprow.patch"
  fi
  if ! grep -q 'omarchy-surface-pro: mark every press' "$dir/keyboard.c"; then
    patch -d "$dir" -p1 <"$REPO/patches/wvkbd-swipe-marker.patch"
  fi
  # The man page needs scdoc; the keyboard itself does not.
  make -C "$dir" -s wvkbd-mobintl
  install -m 0755 "$dir/wvkbd-mobintl" "$BIN/wvkbd-mobintl.new"
  mv "$BIN/wvkbd-mobintl.new" "$BIN/wvkbd-mobintl"
  pkill -x wvkbd-mobintl 2>/dev/null || true
}

step_swipe_words() {
  local dir="$HOME/.local/share/swipetype" l
  mkdir -p "$dir"
  for l in nl en; do
    [ -s "$dir/${l}_50k.txt" ] && continue
    curl -fsSL "$FREQ_URL/$l/${l}_50k.txt" -o "$dir/${l}_50k.txt.new" &&
      mv "$dir/${l}_50k.txt.new" "$dir/${l}_50k.txt" ||
      warn "could not download the $l word list; swipe typing skips it"
  done
}

step_udev() {
  local dest=/etc/udev/rules.d/70-iptsd-touchscreen-uaccess.rules
  if ! cmp -s "$REPO/udev/70-iptsd-touchscreen-uaccess.rules" "$dest"; then
    sudo install -m 0644 "$REPO/udev/70-iptsd-touchscreen-uaccess.rules" "$dest"
    sudo udevadm control --reload
    sudo udevadm trigger --action=change --subsystem-match=input
  fi
}

step_hibernate() {
  local dest=/etc/systemd/sleep.conf.d/hibernate-shutdown.conf
  cmp -s "$REPO/systemd/hibernate-shutdown.conf" "$dest" ||
    sudo install -D -m 0644 "$REPO/systemd/hibernate-shutdown.conf" "$dest"
}

step_hypr() {
  local raw virt d block
  raw=$(hyprctl devices -j | jq -r '[.touch[]?, .tablets[]?, .mice[]?] | .[].name | select(test("^ipts-.*-touchscreen$"))' | sort -u)
  virt=$(hyprctl devices -j | jq -r '[.touch[]?, .tablets[]?] | .[].name | select(startswith("iptsd-virtual-"))' | sort -u)
  [ -n "$virt" ] || warn "no iptsd virtual touchscreen found; is iptsd running?"

  if ! grep -q "$MARK" "$HYPR/input.lua"; then
    backup "$HYPR/input.lua"
    block=$'\n'"-- >>> $MARK"$'\n'
    block+="-- The kernel's single-touch IPTS fallback duplicates the taps iptsd already"$'\n'
    block+="-- delivers (double or missed letters on the on-screen keyboard)."$'\n'
    for d in $raw; do block+="hl.device({ name = \"$d\", enabled = false })"$'\n'; done
    block+="-- Bind the iptsd touchscreen and pen to the built-in display."$'\n'
    for d in $virt; do block+="hl.device({ name = \"$d\", output = \"eDP-1\" })"$'\n'; done
    block+="-- <<< $MARK"
    printf '%s\n' "$block" >>"$HYPR/input.lua"
  fi

  if ! grep -q "$MARK" "$HYPR/autostart.lua"; then
    backup "$HYPR/autostart.lua"
    cat >>"$HYPR/autostart.lua" <<EOF

-- >>> $MARK
-- On-screen keyboard follows the Type Cover, the screen follows the
-- accelerometer, and touch swipes open/close the Quake console.
o.exec_on_start(os.getenv("HOME") .. "/.local/bin/osk daemon")
o.exec_on_start(os.getenv("HOME") .. "/.local/bin/autorotate daemon")
o.exec_on_start(os.getenv("HOME") .. "/.local/bin/touchswipe daemon")
-- <<< $MARK
EOF
  fi
  hyprctl reload >/dev/null
  hyprctl configerrors | grep -v '^$' && warn "Hyprland reports config errors (above)" || true

  # Start them now; autostart covers the next login.
  local s
  for s in osk autorotate touchswipe; do
    setsid -f "$BIN/$s" daemon >/dev/null 2>&1 </dev/null
  done
}

step_bar_buttons() {
  local modules
  modules=$(jq -n --arg b "$BIN" --argjson dictate "$(command -v superwhisper >/dev/null && echo true || echo false)" '
    [ (if $dictate then {id: "dictate", type: "command", exec: ($b + "/dictate bar"), interval: 1,
         onClick: ($b + "/dictate toggle"), tooltip: "Dictate"} else empty end),
      {id: "enter-key", type: "command", exec: "printf '"'"'{\"text\":\"󰌑\",\"tooltip\":\"Enter\"}\\n'"'"'",
       interval: 3600, onClick: ($b + "/enter-key"), tooltip: "Enter"},
      {id: "osk", type: "command", exec: ($b + "/osk status"), interval: 2,
       onClick: ($b + "/osk toggle"), tooltip: "On-screen keyboard"},
      {id: "autorotate", type: "command", exec: ($b + "/autorotate bar"), interval: 2,
       onClick: ($b + "/autorotate toggle"), tooltip: "Auto-rotate"} ]')
  backup "$SHELL_JSON"
  # Prepend the modules that are not on the bar yet, keeping their order.
  jq --argjson m "$modules" '
    (.bar.layout.right // []) as $right
    | ([$right[].id]) as $have
    | .bar.layout.right = ([$m[] | select(.id as $id | $have | index($id) | not)] + $right)
  ' "$SHELL_JSON" | write_in_place "$SHELL_JSON"
}

# Clones a built-in plugin (once) and applies a patch to the clone.
clone_and_patch() {
  local source=$1 patchfile=$2 dir="$PLUGINS/$USER.${1#omarchy.}"
  [ -d "$dir" ] || omarchy plugin clone "$source" >/dev/null
  if patch -d "$dir" -p1 -N --dry-run --silent <"$patchfile" >/dev/null 2>&1; then
    patch -d "$dir" -p1 -N --silent <"$patchfile"
  elif patch -d "$dir" -p1 -R --dry-run --silent <"$patchfile" >/dev/null 2>&1; then
    : # already applied
  else
    warn "$(basename "$patchfile") does not apply to $dir (Omarchy changed that plugin?); skipped"
    return 1
  fi
}

step_bar_lock() {
  clone_and_patch omarchy.bar "$REPO/patches/bar-lock.patch"
  RESTART_SHELL=1
}

step_bar_size() {
  if ! grep -q '^\[bar\]' "$SHELL_TOML" 2>/dev/null; then
    backup "$SHELL_TOML"
    cat "$REPO/config/shell-bar.toml" >>"$SHELL_TOML"
  else
    warn "$SHELL_TOML already has a [bar] section; left it alone (see config/shell-bar.toml)"
  fi
  clone_and_patch omarchy.clock "$REPO/patches/clock-2x-text.patch"
  clone_and_patch omarchy.workspaces "$REPO/patches/workspaces-2x-text.patch"
  RESTART_SHELL=1
}

step_lock_keyboard() {
  local dir="$PLUGINS/$USER.lock"
  [ -d "$dir" ] || omarchy plugin clone omarchy.lock >/dev/null
  install -m 0644 "$REPO/plugins/lock/LockKeyboard.qml" "$dir/LockKeyboard.qml"
  clone_and_patch omarchy.lock "$REPO/patches/lock-keyboard.patch"
  RESTART_SHELL=1
}

# --- main --------------------------------------------------------------------

[ "$EUID" -ne 0 ] || die "run as your own user, not with sudo"
command -v omarchy >/dev/null || die "this is for Omarchy (omarchy command not found)"

selected=("${STEPS[@]}")
while [ $# -gt 0 ]; do
  case "$1" in
    --list) for s in "${STEPS[@]}"; do printf '  %-14s %s\n' "$s" "${DESC[$s]}"; done; exit 0 ;;
    --only) IFS=, read -r -a selected <<<"${2:?}"; shift 2 ;;
    --skip) IFS=, read -r -a skip <<<"${2:?}"; shift 2
            kept=()
            for s in "${selected[@]}"; do
              [[ " ${skip[*]} " == *" $s "* ]] || kept+=("$s")
            done
            selected=("${kept[@]}") ;;
    -h|--help) sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) die "unknown option: $1 (try --help)" ;;
  esac
done

RESTART_SHELL=0
for s in "${selected[@]}"; do
  [ -n "$s" ] || continue
  [ -n "${DESC[$s]:-}" ] || die "unknown step: $s (try --list)"
  say "$s: ${DESC[$s]}"
  "step_${s//-/_}" || warn "step $s did not finish"
done

if [ "$RESTART_SHELL" = 1 ]; then
  say "restarting the Omarchy shell"
  omarchy restart shell >/dev/null 2>&1 || true
fi
say "done"
