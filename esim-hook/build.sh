#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-$HOME/toolchains/android-sdk}}"
BT="${BUILD_TOOLS:-$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -n 1)}"
ANDROID_JAR="${ANDROID_JAR:-$(ls -d "$SDK"/platforms/android-*/android.jar 2>/dev/null | sort -V | tail -n 1)}"
KEYSTORE="${KEYSTORE:-$DIR/release.keystore}"
KEYPASS="${KEYPASS:-}"

if [ -z "$BT" ] || [ -z "$ANDROID_JAR" ]; then
    echo "请设置 ANDROID_SDK_ROOT（需要 build-tools 与 android.jar）" >&2
    exit 1
fi
if [ ! -f "$KEYSTORE" ] || [ -z "$KEYPASS" ]; then
    echo "请提供签名密钥：KEYSTORE=/path/to/release.keystore KEYPASS=... $0" >&2
    exit 1
fi

BUILD="$DIR/build"
rm -rf "$BUILD"
mkdir -p "$BUILD/stubs" "$BUILD/classes" "$BUILD/dex" "$BUILD/res_flat"

javac --release 11 -cp "$ANDROID_JAR" -d "$BUILD/stubs" \
  $(find "$DIR/stubs" -name '*.java')

javac --release 11 -cp "$ANDROID_JAR:$BUILD/stubs" -d "$BUILD/classes" \
  $(find "$DIR/src" -name '*.java')

"$BT/d8" --min-api 34 --lib "$ANDROID_JAR" --output "$BUILD/dex" \
  $(find "$BUILD/classes" -name '*.class')

"$BT/aapt2" compile --dir "$DIR/res" -o "$BUILD/res_flat/res.zip"
"$BT/aapt2" link \
  -I "$ANDROID_JAR" \
  --manifest "$DIR/AndroidManifest.xml" \
  -A "$DIR/assets" \
  -o "$BUILD/unsigned.apk" \
  "$BUILD/res_flat/res.zip"

(cd "$BUILD/dex" && zip -q "$BUILD/unsigned.apk" classes.dex)

"$BT/zipalign" -f 4 "$BUILD/unsigned.apk" "$BUILD/aligned.apk"
"$BT/apksigner" sign \
  --ks "$KEYSTORE" \
  --ks-pass "pass:$KEYPASS" \
  --out "$DIR/NativeEsimHook.apk" \
  "$BUILD/aligned.apk"

"$BT/apksigner" verify "$DIR/NativeEsimHook.apk"
echo "Built: $DIR/NativeEsimHook.apk"
