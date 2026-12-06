#!/bin/bash
# Section 6.1 / section 11 (M0): every native library shipped in the APK must
# be 16 KB page aligned, or it will not load on an Android 15+ device
# configured for 16 KB pages.
#
# Two independent checks, because they catch different mistakes:
#
#   1. zipalign -P 16: the .so must start on a 16 KB boundary *inside the zip*,
#      so the platform can map it directly from the APK.
#   2. The ELF LOAD segments' own p_align must be at least 0x4000. A library
#      built with the old default aligns to 0x1000 and will be rejected even
#      if the zip offset happens to be right.
#
# Usage: tool/check_16kb_alignment.sh [path/to/app.apk]
set -uo pipefail

APK="${1:-build/app/outputs/flutter-apk/app-release.apk}"
if [[ ! -f "$APK" ]]; then
  echo "APK not found: $APK" >&2
  echo "Build one first: flutter build apk --release" >&2
  exit 2
fi

SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}"
ZIPALIGN="$(find "$SDK/build-tools" -name zipalign -type f 2>/dev/null \
  | sort -V | tail -1)"
# llvm-readelf ships with the NDK; readelf from binutils works just as well.
READELF="$(find "$SDK/ndk" -name 'llvm-readelf' -type f 2>/dev/null \
  | sort -V | tail -1)"
[[ -z "$READELF" ]] && READELF="$(command -v readelf || true)"

status=0
warnings=0

echo "APK: $APK"
echo

echo "== 1. zip alignment (zipalign -P 16) =="
if [[ -z "$ZIPALIGN" ]]; then
  echo "  SKIPPED: no zipalign in $SDK/build-tools" >&2
  status=1
else
  if "$ZIPALIGN" -v -c -P 16 4 "$APK" > /tmp/zipalign.$$ 2>&1; then
    echo "  PASS: every entry is aligned for 16 KB pages"
  else
    echo "  FAIL:"
    grep -i "bad\|fail" /tmp/zipalign.$$ | head -20
    status=1
  fi
  # Show the .so entries either way, so the report can quote them.
  grep -i "\.so" /tmp/zipalign.$$ | sed 's/^/    /'
  rm -f /tmp/zipalign.$$
fi
echo

echo "== 2. ELF LOAD segment p_align (must be >= 0x4000) =="
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
unzip -q -o "$APK" 'lib/*/*.so' -d "$work" 2>/dev/null

mapfile -t libs < <(find "$work/lib" -name '*.so' 2>/dev/null | sort)
if [[ ${#libs[@]} -eq 0 ]]; then
  echo "  No .so files in the APK."
  echo "  Nothing to align -- but check this is expected: dart_smb2 is"
  echo "  supposed to contribute a libsmb2."
else
  if [[ -z "$READELF" ]]; then
    echo "  SKIPPED: no readelf available" >&2
    status=1
  else
    printf "  %-52s %-10s %s\n" "LIBRARY" "ALIGN" "VERDICT"
    for lib in "${libs[@]}"; do
      rel="${lib#"$work"/}"
      # The smallest p_align across the LOAD segments is what decides it.
      worst="$("$READELF" -lW "$lib" 2>/dev/null \
        | awk '$1=="LOAD" { print $NF }' \
        | sed 's/^0x//' \
        | sort \
        | head -1)"
      if [[ -z "$worst" ]]; then
        printf "  %-52s %-10s %s\n" "$rel" "?" "UNREADABLE"
        status=1
        continue
      fi
      dec=$((16#$worst))
      if (( dec >= 16384 )); then
        printf "  %-52s 0x%-8s %s\n" "$rel" "$worst" "PASS"
      elif [[ "$rel" == lib/armeabi-v7a/* || "$rel" == lib/x86/* ]]; then
        # A device with 16 KB pages is 64-bit only, so it never loads a
        # 32-bit library. Reported, because it is still a defect worth
        # fixing upstream, but it does not fail the check: gating CI on
        # something that cannot affect any 16 KB device would make the
        # check easy to ignore, which is how real failures get missed.
        printf "  %-52s 0x%-8s %s\n" "$rel" "$worst" \
          "WARN (32-bit ABI, not loaded on a 16 KB device)"
        warnings=1
      else
        printf "  %-52s 0x%-8s %s\n" "$rel" "$worst" "FAIL (needs 0x4000)"
        status=1
      fi
    done
  fi
fi
echo

echo "== 3. uncompressed .so, so the platform can map it =="
if command -v unzip >/dev/null; then
  # `unzip -lv` columns: Length Method Size Cmpr Date Time CRC-32 Name.
  # Method is $2; reading $3 would compare a byte count against "Stored" and
  # report every entry as compressed.
  compressed=$(unzip -lv "$APK" 2>/dev/null | awk '/\.so$/ && $2!="Stored" {print}' | wc -l)
  total=$(unzip -lv "$APK" 2>/dev/null | awk '/\.so$/ {print}' | wc -l)
  if (( total == 0 )); then
    echo "  no .so entries"
  elif (( compressed == 0 )); then
    echo "  PASS: all $total .so entries are Stored (uncompressed)"
  else
    echo "  FAIL: $compressed of $total .so entries are compressed"
    status=1
  fi
fi
echo

if (( status == 0 && warnings == 0 )); then
  echo "RESULT: PASS -- the APK is ready for 16 KB page devices"
elif (( status == 0 )); then
  echo "RESULT: PASS with warnings -- every 64-bit library is aligned, so the"
  echo "        APK is ready for 16 KB page devices. See the WARN lines for"
  echo "        32-bit libraries that are misaligned but never loaded there."
else
  echo "RESULT: FAIL or INCOMPLETE -- see above"
fi
exit $status
