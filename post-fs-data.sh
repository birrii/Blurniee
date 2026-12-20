#!/system/bin/sh
# post-fs-data.sh — Blurnie module
#
# QUAN TRỌNG: Không bind-mount nguyên thư mục /my_product/etc/extension
# hay /my_stock/etc/extension, vì module chỉ ship một phần nhỏ các file
# feature-flag OEM. Bind nguyên thư mục sẽ che mất mọi file gốc khác
# không liên quan tới blur/animation (feature_aod, battery, systemui,
# athena, ota, game manager, country configs, raiseAdj_blacklist,
# memory_nirvana, preload_config...).
#
# Cơ chế MERGE-THEN-MOUNT:
#   1. Copy toàn bộ thư mục gốc thật ra $MODDIR/work/ (xóa sạch trước
#      mỗi lần để tránh cộng dồn qua nhiều lần boot).
#   2. Với XML đã tồn tại, chỉ CHÈN <feature>/<oplus-feature> mà
#      Blurnie cần, chỉ chèn nếu flag CHƯA có (tránh duplicate).
#   3. File hoàn toàn mới: copy thẳng.
#   4. chcon -R --reference="$SRC" "$DST" tránh SELinux AVC denial.
#   5. bind-mount bản đã merge đè lên thư mục gốc.
# Idempotent vì DST luôn copy mới từ SRC mỗi lần chạy.

MODDIR=${0%/*}
WORK="$MODDIR/work"
LOG="$MODDIR/merge.log"

log() {
  # Append-only per boot run (log is reset in each merge_* entry).
  echo "$1" >> "$LOG" 2>/dev/null
}

count_files() {
  # Count regular files in a directory (non-recursive enough? we want full tree).
  if [ -d "$1" ]; then
    find "$1" -type f 2>/dev/null | wc -l | tr -d ' '
  else
    echo 0
  fi
}


insert_if_missing() {
  FILE="$1"
  MATCH="$2"
  LINE="$3"
  CLOSETAG="$4"

  [ -f "$FILE" ] || {
    log "[SKIP] file missing: $FILE (wanted: $MATCH)"
    return 0
  }

  if grep -qF "$MATCH" "$FILE"; then
    log "[SKIP] already present in $(basename "$FILE"): $MATCH"
    return 0
  fi

  # Only insert if the expected close tag exists.
  if ! grep -qF "$CLOSETAG" "$FILE"; then
    log "[ERR]  close tag '$CLOSETAG' not found in $FILE; cannot insert $MATCH"
    return 1
  fi

  awk -v ins="$LINE" -v tag="$CLOSETAG" '
    index($0, tag) && !done { print ins; done=1 }
    { print }
    END { if (!done) exit 2 }
  ' "$FILE" > "$FILE.tmp"

  rc=$?
  if [ "$rc" -ne 0 ]; then
    rm -f "$FILE.tmp"
    log "[ERR]  awk insert failed (rc=$rc) for $MATCH in $FILE"
    return 1
  fi

  mv "$FILE.tmp" "$FILE"
  log "[ADD]  inserted into $(basename "$FILE"): $MATCH"
}

ensure_dir() {
  # mkdir -p is idempotent
  mkdir -p "$1" 2>/dev/null
}

is_mounted() {
  TARGET="$1"
  # Prefer mountpoint if available; fall back to grep on /proc/mounts/mount.
  if command -v mountpoint >/dev/null 2>&1; then
    mountpoint -q "$TARGET" 2>/dev/null && return 0
  fi
  if [ -r /proc/mounts ]; then
    grep -q " $TARGET " /proc/mounts 2>/dev/null && return 0
  fi
  mount 2>/dev/null | grep -q " on $TARGET " && return 0
  return 1
}

merge_my_product() {
  SRC=/my_product/etc/extension
  OV="$MODDIR/my_product/etc/extension"
  DST="$WORK/my_product"

  if [ ! -d "$SRC" ]; then
    log "[WARN] SRC missing, skip: $SRC"
    return 0
  fi

  rm -rf "$DST" 2>/dev/null
  ensure_dir "$DST"
  cp -a "$SRC"/. "$DST"/ 2>/dev/null
  cp_rc=$?
  if [ "$cp_rc" -ne 0 ]; then
    log "[ERR]  cp -a $SRC -> $DST failed (rc=$cp_rc)"
    return 1
  fi

  before=$(count_files "$DST")
  log "[INFO] my_product: copied $before files from $SRC"

  F1="$DST/com.oplus.app-features.xml"
  if [ -f "$F1" ]; then
    insert_if_missing "$F1" 'com.android.launcher.DEVICE_LEVEL_HIGH' \
      '	<app_feature name="com.android.launcher.DEVICE_LEVEL_HIGH"/>' \
      '</extend_features>'
    insert_if_missing "$F1" 'com.android.launcher.NEW_RECENTS_VIBRATION' \
      '	<app_feature name="com.android.launcher.NEW_RECENTS_VIBRATION"/>' \
      '</extend_features>'
    insert_if_missing "$F1" 'com.android.launcher.gc_when_user_present' \
      '	<app_feature name="com.android.launcher.gc_when_user_present" args="boolean:true"/>' \
      '</extend_features>'
    insert_if_missing "$F1" 'com.android.launcher.support_spring_animation_app_start' \
      '	<app_feature name="com.android.launcher.support_spring_animation_app_start" args="boolean:true"/>' \
      '</extend_features>'
    insert_if_missing "$F1" 'com.android.launcher.DISABLE_USE_NEW_LAYOUT' \
      '	<app_feature name="com.android.launcher.DISABLE_USE_NEW_LAYOUT"/>' \
      '</extend_features>'
  else
    log "[WARN] $F1 not found on ROM copy; cannot merge app-features flags"
  fi

  F2="$DST/com.oplus.oplus-feature.xml"
  if [ -f "$F2" ]; then
    insert_if_missing "$F2" 'oplus.software.support_blockable_animation' \
      '	<oplus-feature name="oplus.software.support_blockable_animation"/>' \
      '</oplus-config>'
    insert_if_missing "$F2" 'oplus.software.support_fluid_entry' \
      '	<oplus-feature name="oplus.software.support_fluid_entry"/>' \
      '</oplus-config>'
    insert_if_missing "$F2" 'oplus.software.fluid_replace_ntf' \
      '	<oplus-feature name="oplus.software.fluid_replace_ntf"/>' \
      '</oplus-config>'
    insert_if_missing "$F2" 'oplus.software.wallpaper_animation' \
      '	<oplus-feature name="oplus.software.wallpaper_animation"/>' \
      '</oplus-config>'
    insert_if_missing "$F2" 'oplus.software.zoom_wallpaper' \
      '	<oplus-feature name="oplus.software.zoom_wallpaper"/>' \
      '</oplus-config>'
  else
    log "[WARN] $F2 not found on ROM copy; cannot merge oplus-feature flags"
  fi

  for NF in feature_com.android.launcher.widget.auto_add_search.xml \
            feature_com.android.launcher_new_recents_vibration.xml \
            feature_com.android.launcher_premium.xml; do
    if [ -f "$OV/$NF" ] && [ ! -f "$DST/$NF" ]; then
      cp -a "$OV/$NF" "$DST/$NF" 2>/dev/null
      if [ $? -eq 0 ]; then
        log "[ADD]  copied new file: $NF"
      else
        log "[ERR]  failed to copy new file: $NF"
      fi
    elif [ -f "$DST/$NF" ]; then
      log "[SKIP] new file already exists on ROM: $NF"
    elif [ ! -f "$OV/$NF" ]; then
      log "[WARN] module source missing: $OV/$NF"
    fi
  done

  after=$(count_files "$DST")
  log "[INFO] my_product: $after files in merged dir (before=$before)"

  chcon -R --reference="$SRC" "$DST" 2>/dev/null || log "[WARN] chcon failed for $DST"

  if is_mounted "$SRC"; then
    log "[INFO] $SRC already mounted; unmounting before re-bind"
    umount "$SRC" 2>/dev/null || umount -l "$SRC" 2>/dev/null || log "[WARN] failed to unmount $SRC"
  fi

  mount --bind "$DST" "$SRC" 2>/dev/null
  mrc=$?
  if [ "$mrc" -eq 0 ]; then
    log "[OK]   bind-mounted $DST -> $SRC"
  else
    log "[ERR]  bind-mount failed (rc=$mrc): $DST -> $SRC"
  fi
}

merge_my_stock() {
  SRC=/my_stock/etc/extension
  DST="$WORK/my_stock"

  if [ ! -d "$SRC" ]; then
    log "[WARN] SRC missing, skip: $SRC"
    return 0
  fi

  rm -rf "$DST" 2>/dev/null
  ensure_dir "$DST"
  cp -a "$SRC"/. "$DST"/ 2>/dev/null
  cp_rc=$?
  if [ "$cp_rc" -ne 0 ]; then
    log "[ERR]  cp -a $SRC -> $DST failed (rc=$cp_rc)"
    return 1
  fi

  before=$(count_files "$DST")
  log "[INFO] my_stock: copied $before files from $SRC"

  F="$DST/com.oplus.oplus-feature.xml"
  if [ -f "$F" ]; then
    insert_if_missing "$F" 'oplus.software.support_fluid_entry' \
      '	<oplus-feature name="oplus.software.support_fluid_entry"/>' \
      '</oplus-config>'
    insert_if_missing "$F" 'oplus.software.fluid_replace_ntf' \
      '	<oplus-feature name="oplus.software.fluid_replace_ntf"/>' \
      '</oplus-config>'
  else
    log "[WARN] $F not found on ROM copy; cannot merge oplus-feature flags"
  fi

  after=$(count_files "$DST")
  log "[INFO] my_stock: $after files in merged dir (before=$before)"

  chcon -R --reference="$SRC" "$DST" 2>/dev/null || log "[WARN] chcon failed for $DST"

  if is_mounted "$SRC"; then
    log "[INFO] $SRC already mounted; unmounting before re-bind"
    umount "$SRC" 2>/dev/null || umount -l "$SRC" 2>/dev/null || log "[WARN] failed to unmount $SRC"
  fi

  mount --bind "$DST" "$SRC" 2>/dev/null
  mrc=$?
  if [ "$mrc" -eq 0 ]; then
    log "[OK]   bind-mounted $DST -> $SRC"
  else
    log "[ERR]  bind-mount failed (rc=$mrc): $DST -> $SRC"
  fi
}

# --- Main ---
# Reset log each boot so it reflects the latest run only.
: > "$LOG" 2>/dev/null
log "=== Blurnie merge $(date 2>/dev/null || echo 'unknown-date') ==="
log "[INFO] MODDIR=$MODDIR"
log "[INFO] WORK=$WORK"

merge_my_product
merge_my_stock

log "=== Blurnie merge done ==="