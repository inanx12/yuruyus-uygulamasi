#!/usr/bin/env bash
# Release APK'da R8'in açılışta gerekli bir şeyi silmediğini doğrular.
# Kullanım: tool/check_release_apk.sh build/app/outputs/flutter-apk/app-release.apk
set -euo pipefail
APK="$1"
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-}}"
ANALYZER="$SDK/cmdline-tools/latest/bin/apkanalyzer"
AAPT="$(ls -d "$SDK"/build-tools/*/ | sort -V | tail -1)aapt"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

"$ANALYZER" dex packages --defined-only "$APK" 2>/dev/null > "$TMP/dex.txt"
fail=0

has_class() { awk -v c="$1" '$1=="C" && $NF==c {f=1} END {exit !f}' "$TMP/dex.txt"; }

# 1) Manifest'te adı geçen her bileşen sınıfı APK'da olmalı.
"$AAPT" dump xmltree "$APK" AndroidManifest.xml > "$TMP/manifest.txt"
grep -E '^\s+E: (activity|service|receiver|provider) ' -A3 "$TMP/manifest.txt" \
  | grep -oE 'android:name\(0x01010003\)="[^"]+"' | sed 's/.*="//;s/"$//' | sort -u \
  | while read -r c; do
      if has_class "$c"; then echo "ok    bileşen $c"; else echo "HATA  bileşen yok: $c"; echo x >> "$TMP/fail"; fi
    done

# 2) Yansıma ile oluşturulan sınıfların kurucuları silinmemiş olmalı.
check_ctor() {
  local cls="$1" sig="$2"
  if "$ANALYZER" dex code --class "$cls" "$APK" 2>/dev/null | grep -qF ".method public constructor <init>($sig)V"; then
    echo "ok    kurucu $cls($sig)"
  else
    echo "HATA  kurucu silinmiş: $cls($sig)"; echo x >> "$TMP/fail"
  fi
}
check_ctor androidx.work.impl.WorkDatabase_Impl ""
check_ctor androidx.work.OverwritingInputMerger ""
check_ctor io.github.inanx12.patika.WalkCheckWorker "Landroid/content/Context;Landroidx/work/WorkerParameters;"
check_ctor io.github.inanx12.patika.PatikaApplication ""
check_ctor io.github.inanx12.patika.StreakReminderWorker "Landroid/content/Context;Landroidx/work/WorkerParameters;"

# 3) Health Connect: istemci ve köprü sınıfları duruyor, manifest girdileri tam.
for c in androidx.health.connect.client.HealthConnectClient \
         androidx.health.connect.client.impl.HealthConnectClientImpl \
         io.github.inanx12.patika.HealthConnectBridge; do
  if has_class "$c"; then echo "ok    sınıf $c"; else echo "HATA  sınıf yok: $c"; echo x >> "$TMP/fail"; fi
done
for m in androidx.health.ACTION_SHOW_PERMISSIONS_RATIONALE \
         android.intent.action.VIEW_PERMISSION_USAGE \
         android.permission.health.WRITE_EXERCISE; do
  if grep -q "\"$m\"" "$TMP/manifest.txt"; then echo "ok    manifest $m"; else echo "HATA  manifestte yok: $m"; echo x >> "$TMP/fail"; fi
done

if [ -f "$TMP/fail" ]; then
  echo "❌ Release APK açılışta çökebilir (R8 kuralı eksik). android/app/proguard-rules.pro dosyasına bak."
  exit 1
fi
echo "✅ Release APK kontrolü geçti"
