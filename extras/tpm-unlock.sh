#!/usr/bin/env bash
# Optional, not run by install.sh: unlock the LUKS disk with the TPM at boot.
#
#   sudo extras/tpm-unlock.sh /dev/nvme0n1p2            enroll (if needed) and switch hooks
#   sudo extras/tpm-unlock.sh /dev/nvme0n1p2 --reenroll replace a stale TPM key
#
# Omarchy builds the initramfs with the busybox "encrypt" hook, which cannot use
# the TPM. This adds a mkinitcpio drop-in that switches to systemd + sd-encrypt,
# adds tpm2-device=auto to rd.luks.options in /etc/default/limine, and rebuilds.
# Your passphrase keeps working as a fallback. Read it before you run it: it
# changes how the machine boots. Have a recent snapshot.
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "run with sudo" >&2; exit 1; }
DEV=${1:?usage: tpm-unlock.sh <luks-partition> [--reenroll]}
cryptsetup isLuks "$DEV" || { echo "$DEV is not a LUKS partition" >&2; exit 1; }

echo "== Current LUKS key slots =="
systemd-cryptenroll "$DEV"

if [[ ${2:-} == --reenroll ]]; then
  echo "== Replacing the TPM key, bound to PCR 7 (asks for your passphrase) =="
  systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=7 "$DEV"
  exit 0
fi

if ! systemd-cryptenroll "$DEV" | grep -q tpm2; then
  echo "== Enrolling a TPM key, bound to PCR 7 (asks for your passphrase) =="
  systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 "$DEV"
fi

echo "== Switching the initramfs to systemd + sd-encrypt =="
cat >/etc/mkinitcpio.conf.d/zz-tpm-systemd.conf <<'CONF'
# Sorts after Omarchy's drop-ins and replaces their busybox hooks: the busybox
# "encrypt" hook cannot unlock with the TPM, sd-encrypt can.
HOOKS=(base systemd autodetect microcode modconf kms keyboard sd-vconsole block plymouth sd-encrypt filesystems fsck sd-btrfs-overlayfs)
CONF

echo "== Adding tpm2-device=auto to the kernel command line =="
cp /etc/default/limine "/etc/default/limine.bak.$(date +%s)"
if ! grep -q 'tpm2-device=auto' /etc/default/limine; then
  sed -i -E 's/(rd\.luks\.options=[0-9a-fA-F-]+=)/\1tpm2-device=auto,/' /etc/default/limine
fi
grep -o 'rd.luks.options=[^ "]*' /etc/default/limine || echo "warning: no rd.luks.options found in /etc/default/limine" >&2

echo "== Rebuilding the initramfs and Limine entries =="
limine-mkinitcpio
limine-update
echo "Done. Reboot to test; the passphrase still works if the TPM refuses."
