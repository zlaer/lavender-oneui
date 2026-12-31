#!/usr/bin/env bash
set -euo pipefail

SRC_IMG="/mnt/c/oneui-lavender/work-qssi/Oneui-qssi_64-15-S928BXXU4ZXKZ-AB-20241205-MysticGSI.img"
DST_IMG="/mnt/c/oneui-lavender/work-qssi/system-qssi-clean.img"
SRC_MNT="/mnt/qssi_rw"
DST_MNT="/mnt/qssi_dst"

mkdir -p "$SRC_MNT" "$DST_MNT"
umount "$SRC_MNT" 2>/dev/null || true
umount "$DST_MNT" 2>/dev/null || true

e2fsck -fp "$SRC_IMG" || true
mount -o rw,loop "$SRC_IMG" "$SRC_MNT"

echo "=== BEFORE ==="
df -h "$SRC_MNT"

REMOVED=0
rm_path() {
  local p="$SRC_MNT/$1"
  if [ -e "$p" ] || [ -L "$p" ]; then
    local sz
    sz=$(du -sm "$p" 2>/dev/null | cut -f1 || echo 0)
    rm -rf "$p"
    echo "DEL [${sz}M] $1"
    REMOVED=$((REMOVED + sz))
  fi
}

echo "=== 1. AI / VOICE / ASSISTANT / TTS / OCR ==="
for d in "$SRC_MNT"/system/app/SamsungTTSVoice_*; do
  [ -e "$d" ] && rm_path "${d#$SRC_MNT/}"
done
for item in \
  system/app/OCRDataProvider \
  system/app/IwhTrService \
  system/app/IlaTrService \
  system/app/LiveTranscribe \
  system/app/SamsungAiCore \
  system/app/VoiceAccess \
  system/app/WifiAiService \
  system/app/MhsAiService \
  system/priv-app/SemanticSearchCore \
  system/priv-app/SamsungSmartSuggestions \
  system/priv-app/SamsungIntelliVoiceServices \
  system/priv-app/CallAssistant \
  system/priv-app/SecSettingsIntelligence \
  system/priv-app/OfflineLanguageModel_stub \
  system/priv-app/VisionModel-Stub \
  system/priv-app/MediaSearch \
  system/priv-app/VideoScan \
  system/product/priv-app/AndroidSystemIntelligence \
  system/product/priv-app/AiWallpaper \
  system/product/priv-app/PrivateComputeServices \
  system/product/priv-app/SearchSelector \
  system/product/priv-app/AICore \
  system/product/priv-app/HotwordEnrollmentXGoogleEx4HEXAGON \
  system/product/priv-app/HotwordEnrollmentOKGoogleEx4HEXAGON \
  system/product/app/BardShell; do
  rm_path "$item"
done

echo "=== 2. KNOX / MDM / TELEMETRY / FACTORY ==="
for item in \
  system/app/SmartManager_v6_DeviceSecurity \
  system/app/Rampart \
  system/app/DAAgent \
  system/app/MAPSAgent \
  system/app/DsmsAPK \
  system/app/ContainerService \
  system/app/BBCAgent \
  system/app/AASAservice \
  system/app/ccinfo \
  system/app/WlanTest \
  system/app/TetheringAutomation \
  system/app/WifiGuider \
  system/app/PrivateAccessTokens \
  system/app/SimMobilityKit \
  system/priv-app/KmxService \
  system/priv-app/RubinVersion36 \
  system/priv-app/SecureFolder \
  system/priv-app/Fmm \
  system/priv-app/DeviceDiagnostics \
  system/priv-app/SCPMAgent \
  system/priv-app/DeviceBasedServiceConsent \
  system/priv-app/FacAtFunction \
  system/priv-app/SecAppSeparation \
  system/priv-app/MobileWips \
  system/priv-app/SPPPushClient \
  system/priv-app/CMHProvider \
  system/priv-app/SHClient \
  system/priv-app/OdaService \
  system/priv-app/SOAgent75 \
  system/priv-app/SVCAgent \
  system/priv-app/SKMSAgent \
  system/priv-app/BCService \
  system/priv-app/EnhancedAttestationAgent \
  system/priv-app/DiagMonAgent94 \
  system/priv-app/DeviceQualityAgent35 \
  system/priv-app/GalaxyBetaService \
  system/priv-app/IAFDManagerService \
  system/priv-app/SecFactoryPhoneTest \
  system/priv-app/FactoryTestProvider \
  system/priv-app/SohService \
  system/priv-app/SamsungSeAgent \
  system/system_ext/priv-app/GoogleFeedback \
  system/product/app/com.google.mainline.telemetry \
  system/product/app/com.google.mainline.adservices \
  system/product/app/GoogleLocationHistory \
  system/product/priv-app/Turbo \
  system/product/priv-app/AndroidAutoStub \
  system/product/priv-app/GoogleRestore; do
  rm_path "$item"
done

echo "=== 3. FLAGSHIP BLOAT / WALLPAPER-RES / FACEBOOK / NFC / ESIM / DEX / DUPES ==="
for item in \
  system/priv-app/wallpaper-res \
  system/priv-app/LiveEffectService \
  system/priv-app/SingleTakeService \
  system/priv-app/DigitalKey \
  system/priv-app/Crane \
  system/priv-app/SamsungAccount \
  system/priv-app/ThemeStore \
  system/priv-app/ThemeCenter \
  system/priv-app/CallBGProvider \
  system/priv-app/DigitalWellbeing \
  system/priv-app/DynamicLockscreen \
  system/priv-app/EasySetup \
  system/priv-app/vexfwk_service \
  system/priv-app/MCFDeviceSync \
  system/priv-app/EsimClient \
  system/priv-app/EsimKeyString \
  system/priv-app/EuiccService \
  system/priv-app/DeXonPC \
  system/priv-app/DesktopSystemUI \
  system/priv-app/DesktopModeUiService \
  system/priv-app/SendHelpMessage \
  system/priv-app/MultiControl \
  system/priv-app/SpriteWallpaper \
  system/priv-app/SamsungPositioning \
  system/priv-app/HWResourceShare \
  system/priv-app/QMDService \
  system/priv-app/NfcNci \
  system/priv-app/SmartCallProvider \
  system/priv-app/SamsungMagnifier3 \
  system/priv-app/NrsaEntitlement \
  system/priv-app/AudioMirroring \
  system/priv-app/TaskEdgePanel_v3.2 \
  system/priv-app/SamsungMultiConnectivity \
  system/priv-app/BeaconManager \
  system/priv-app/PetService \
  system/priv-app/BuiltInPrintService \
  system/priv-app/MFContents \
  system/system_ext/priv-app/DckTimeSyncService \
  system/app/SamsungWeather \
  system/app/VideoEditorLite_Dream_N \
  system/app/MdecService \
  system/app/BGMProvider \
  system/app/FBAppManager_NS \
  system/app/VideoTrimmer \
  system/app/VTCameraSetting \
  system/app/SmartMirroring \
  system/app/Traceur \
  system/app/EmergencyLauncher \
  system/app/VisualCloudCore \
  system/app/SmartSwitchAgent \
  system/app/SmartSwitchStub \
  system/app/EasymodeContactsWidget81 \
  system/app/MotionPhoto \
  system/app/EasterEgg \
  system/app/WallpaperMagician \
  system/app/UwbTest \
  system/app/UwbRROverlayMccMncRegulation \
  system/app/PhotoTable \
  system/app/MdxKitService \
  system/app/ChromeCustomizations \
  system/app/PartnerBookmarksProvider \
  system/app/BookmarkProvider \
  system/app/PlayAutoInstallConfig \
  system/app/FactoryAirCommandManager \
  system/app/EasyOneHand3 \
  system/app/Personalization \
  system/app/BasicDreams \
  system/app/PrintSpooler \
  system/app/GooglePrintRecommendationService \
  system/app/BluetoothMidiService \
  system/product/priv-app/Messages \
  system/product/app/Chrome64; do
  rm_path "$item"
done

echo "=== 4. FIX product/etc/build.prop USB CONFIG & PRESERVE SELINUX ==="
PROP_PROD="$SRC_MNT/system/product/etc/build.prop"
sed -i 's/^persist\.sys\.usb\.config=.*/persist.sys.usb.config=adb,mtp/' "$PROP_PROD"
chown 0:0 "$PROP_PROD"
chmod 0644 "$PROP_PROD"
setfattr -n security.selinux -v "u:object_r:system_file:s0" "$PROP_PROD"

# Also check init rc files and ensure telemetry services are disabled
for rc in diagsylincom.rc ngk_security_audit_common.rc vendor.samsung.frameworks.security.dsms-service-lazy.rc; do
  p="$SRC_MNT/system/etc/init/$rc"
  if [ -f "$p" ]; then
    grep -q 'disabled' "$p" || echo "    disabled" >> "$p"
    setfattr -n security.selinux -v "u:object_r:system_file:s0" "$p"
  fi
done

echo "=== 5. AFTER DEBLOAT ==="
df -h "$SRC_MNT"
echo "Approximate removed MB: $REMOVED"
USED_MB=$(df -m "$SRC_MNT" | awk 'NR==2{print $3}')
# Add ~350 MB headroom, round up to 64 MB boundary
TARGET_MB=$(( ((USED_MB + 350 + 63) / 64) * 64 ))
echo "USED_MB=$USED_MB -> TARGET_MB=$TARGET_MB"

echo "=== 6. REPACK INTO FRESH KERNEL-4.19 COMPATIBLE ext4 (${TARGET_MB} MiB) ==="
rm -f "$DST_IMG"
truncate -s "${TARGET_MB}M" "$DST_IMG"
# Explicitly disable orphan_file, metadata_csum_seed, metadata_csum, 64bit for 100% Linux 4.19 + e2fsck 1.45 compatibility!
mke2fs -t ext4 -b 4096 -I 256 -N 32768 -m 0 \
  -U afe13d33-4c29-46af-8019-1f77d400619b \
  -O has_journal,ext_attr,resize_inode,dir_index,filetype,extent,flex_bg,sparse_super,large_file,huge_file,uninit_bg,dir_nlink,extra_isize,^orphan_file,^metadata_csum_seed,^metadata_csum,^64bit \
  "$DST_IMG"

mount -o rw,loop "$DST_IMG" "$DST_MNT"
rsync -aHAX --numeric-ids --exclude='/lost+found' "$SRC_MNT"/ "$DST_MNT"/

echo "=== 7. VERIFY COUNTS, CAPS & SELINUX ==="
for p in "" "system" "system/build.prop" "system/product/etc/build.prop" "system/bin/init" "system/bin/linker64" "system/bin/sh" "system/system_ext/priv-app/SystemUI" "system/priv-app/SecSettings"; do
  s_val=$(getfattr -h -n security.selinux --only-values "$SRC_MNT/$p" 2>/dev/null | tr -d '\0' || echo "NONE")
  d_val=$(getfattr -h -n security.selinux --only-values "$DST_MNT/$p" 2>/dev/null | tr -d '\0' || echo "NONE")
  if [ "$s_val" != "$d_val" ]; then
    echo "MISMATCH [$p]: src=$s_val dst=$d_val"
    exit 1
  fi
  echo "OK [$p]: $d_val"
done
SRC_CNT=$(find "$SRC_MNT" -path "$SRC_MNT/lost+found" -prune -o -print | wc -l)
DST_CNT=$(find "$DST_MNT" -path "$DST_MNT/lost+found" -prune -o -print | wc -l)
echo "SRC_CNT=$SRC_CNT DST_CNT=$DST_CNT"
[ "$SRC_CNT" = "$DST_CNT" ]
SRC_CAP=$(getfattr -R -h -n security.capability "$SRC_MNT" 2>/dev/null | grep -c 'security.capability' || true)
DST_CAP=$(getfattr -R -h -n security.capability "$DST_MNT" 2>/dev/null | grep -c 'security.capability' || true)
echo "SRC_CAP=$SRC_CAP DST_CAP=$DST_CAP"
[ "$SRC_CAP" = "$DST_CAP" ]
df -h "$DST_MNT"

sync
umount "$SRC_MNT"
umount "$DST_MNT"
e2fsck -fy "$DST_IMG"
tune2fs -l "$DST_IMG" | grep -E 'Filesystem features|Filesystem flags'
ls -lh "$DST_IMG"
stat -c 'FINAL_QSSI_BYTES=%s' "$DST_IMG"
