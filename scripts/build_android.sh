#!/usr/bin/env bash
# Build, align, sign and verify the Android APK.
# Nothing secret lives in this repo: the keystore and its password file are read from
# outside it, and the script fails loudly rather than shipping an unsigned or over-privileged APK.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-$HOME/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"
SDK="${ANDROID_SDK_ROOT:-$HOME/tools/android-sdk}"
BT="${ANDROID_BUILD_TOOLS:-$SDK/build-tools/36.0.0}"
KEYSTORE="${MASHWAR_KEYSTORE:-$HOME/keys/mashwar-release.keystore}"
KSPASS_FILE="${MASHWAR_KEYSTORE_PASS_FILE:-$HOME/keys/mashwar-release.pass}"
ALIAS="${MASHWAR_KEY_ALIAS:-mashwar}"

OUT="$ROOT/build"
UNSIGNED="$OUT/mashwar-unsigned.apk"
ALIGNED="$OUT/mashwar-aligned.apk"
FINAL="$OUT/mashwar.apk"

for f in "$GODOT" "$BT/apksigner" "$BT/zipalign" "$BT/aapt2" "$KEYSTORE" "$KSPASS_FILE"; do
	[ -e "$f" ] || { echo "missing: $f" >&2; exit 1; }
done

mkdir -p "$OUT"
rm -f "$UNSIGNED" "$ALIGNED" "$FINAL" "$FINAL.idsig"

echo "== import"
"$GODOT" --headless --path "$ROOT" --import >/dev/null 2>&1 || true

echo "== export (release, unsigned)"
"$GODOT" --headless --path "$ROOT" --export-release "Android" "$UNSIGNED"

echo "== zipalign"
"$BT/zipalign" -p -f 4 "$UNSIGNED" "$ALIGNED"

echo "== sign"
"$BT/apksigner" sign \
	--ks "$KEYSTORE" \
	--ks-key-alias "$ALIAS" \
	--ks-pass "file:$KSPASS_FILE" \
	--out "$FINAL" "$ALIGNED"

echo "== verify signature"
"$BT/apksigner" verify --print-certs "$FINAL" | sed -n '1,4p'

echo "== manifest"
BADGING="$("$BT/aapt2" dump badging "$FINAL")"
echo "$BADGING" | grep -E "^package:|^minSdkVersion:|^targetSdkVersion:|^application-label:|^native-code:" || true
PERMS="$(echo "$BADGING" | grep -c "^uses-permission" || true)"
echo "permissions declared: $PERMS"
if [ "$PERMS" != "0" ]; then
	echo "FAIL: the APK declares permissions. This game must declare none." >&2
	echo "$BADGING" | grep "^uses-permission" >&2
	exit 1
fi

echo "== done"
ls -lh "$FINAL" | awk '{print $5, $9}'
