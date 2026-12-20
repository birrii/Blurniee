#!/system/bin/sh
# uninstall.sh — Blurnie module cleanup
# Runs when the module is removed from Magisk/KernelSU.

MODDIR=${0%/*}
WORK="$MODDIR/work"

is_mounted() {
  TARGET="$1"
  if command -v mountpoint >/dev/null 2>&1; then
    mountpoint -q "$TARGET" 2>/dev/null && return 0
  fi
  if [ -r /proc/mounts ]; then
    grep -q " $TARGET " /proc/mounts 2>/dev/null && return 0
  fi
  mount 2>/dev/null | grep -q " on $TARGET " && return 0
  return 1
}

umount_if_mounted() {
  TARGET="$1"
  if is_mounted "$TARGET"; then
    umount "$TARGET" 2>/dev/null || umount -l "$TARGET" 2>/dev/null
  fi
}

# Unmount bind-mounts created by post-fs-data.sh (merge-then-mount).
umount_if_mounted "/my_product/etc/extension"
umount_if_mounted "/my_stock/etc/extension"

# Remove merged working copy.
rm -rf "$WORK" 2>/dev/null

# Also remove runtime log if present.
rm -f "$MODDIR/merge.log" 2>/dev/null

# Don't modify anything after this
if [ -f $INFO ]; then
  while read LINE; do
    if [ "$(echo -n $LINE | tail -c 1)" == "~" ]; then
      continue
    elif [ -f "$LINE~" ]; then
      mv -f $LINE~ $LINE
    else
      rm -f $LINE
      while true; do
        LINE=$(dirname $LINE)
        [ "$(ls -A $LINE 2>/dev/null)" ] && break 1 || rm -rf $LINE
      done
    fi
  done < $INFO
  rm -f $INFO
fi