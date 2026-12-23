#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Build the isolated offline UI from exactly the repository's current connected source.
# A conflicting UI change must be reconciled with overlay.patch, never silently fall back.
stage="$(mktemp -d "$PWD/assets/local-ui-stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
for f in app.js i18n.js index.html style.css monogram.svg monogram.png JetBrainsMono-Regular.woff2 JetBrainsMono-LICENSE.txt IBMPlexSans-Variable.ttf IBMPlexSans-LICENSE.txt PDFJS-LICENSE.txt QRCode-LICENSE.txt pdf.min.mjs pdf.worker.min.mjs qrcode.js sha256.js; do
  cp "../web/public/$f" "$stage/$f"
done
cp assets/android-layout.css "$stage/android-layout.css"
cp local-ui/local-engine.js "$stage/local-engine.js"
(cd "$stage" && patch --batch --forward --fuzz=0 -p1 < "$OLDPWD/local-ui/overlay.patch")
rm -rf assets/local-ui
mv "$stage" assets/local-ui
