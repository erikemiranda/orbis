#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
PLATFORM="${ANDROID_PLATFORM_JAR:-$SDK/platforms/android-36/android.jar}"
BT="${ANDROID_BUILD_TOOLS:-$SDK/build-tools/36.0.0}"
ECJ="${ECJ_JAR:-ecj.jar}"
[[ -f "$PLATFORM" && -x "$BT/aapt2" && -f "$ECJ" ]] || { echo "Set ANDROID_PLATFORM_JAR, ANDROID_BUILD_TOOLS and ECJ_JAR for the Android SDK/compiler." >&2; exit 2; }
OUT=build
bash local-ui/prepare.sh
ZXING=libs/zxing-core-3.5.3.jar
SIGNING_DIR="${ORBIS_SIGNING_DIR:-signing-private}"
mkdir -p "$OUT"/{classes,generated,dex}
(umask 077; mkdir -p "$SIGNING_DIR")
rm -rf "$OUT"/classes "$OUT"/generated "$OUT"/dex
mkdir -p "$OUT"/{classes,generated,dex}
"$BT/aapt2" compile --dir res -o "$OUT/resources.zip"
"$BT/aapt2" link -I "$PLATFORM" --manifest AndroidManifest.xml "$OUT/resources.zip" -A assets --java "$OUT/generated" -o "$OUT/base.apk"
find src "$OUT/generated" -name '*.java' -print0 > "$OUT/sources.nul"
mapfile -d '' sources < "$OUT/sources.nul"
java -jar "$ECJ" -nowarn -source 1.8 -target 1.8 -bootclasspath "$PLATFORM:$BT/core-lambda-stubs.jar" -classpath "$ZXING" -d "$OUT/classes" "${sources[@]}"
find "$OUT/classes" -name '*.class' -print0 > "$OUT/classes.nul"
mapfile -d '' classes < "$OUT/classes.nul"
"$BT/d8" --min-api 26 --lib "$PLATFORM" --output "$OUT/dex" "${classes[@]}" "$ZXING"
cp "$OUT/base.apk" "$OUT/unsigned.apk"
(cd "$OUT/dex" && zip -q -0 ../unsigned.apk classes*.dex)
"$BT/zipalign" -f -p 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"
if [[ ! -f "$SIGNING_DIR/orbis-key.p12" ]]; then
 umask 077
 openssl rand -hex 32 > "$SIGNING_DIR/password"
 keytool -genkeypair -storetype PKCS12 -keystore "$SIGNING_DIR/orbis-key.p12" -storepass:file "$SIGNING_DIR/password" -keypass:file "$SIGNING_DIR/password" -alias orbis -keyalg RSA -keysize 3072 -validity 10000 -dname 'CN=Orbis, O=Orbis' >/dev/null
fi
"$BT/apksigner" sign --ks "$SIGNING_DIR/orbis-key.p12" --ks-key-alias orbis --ks-pass "file:$SIGNING_DIR/password" --out "$OUT/Orbis-1.1.14.apk" "$OUT/aligned.apk"
"$BT/apksigner" verify --verbose --print-certs "$OUT/Orbis-1.1.14.apk"
"$BT/aapt" dump badging "$OUT/Orbis-1.1.14.apk"
sha256sum "$OUT/Orbis-1.1.14.apk"
