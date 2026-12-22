#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
jar=libs/zxing-core-3.5.3.jar
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -cp "$jar" -d "$out" src/com/orbisdesk/workspace/{Pairing,QrPayload}.java tests/QrPairingTest.java
java -cp "$out:$jar" com.orbisdesk.workspace.QrPairingTest
