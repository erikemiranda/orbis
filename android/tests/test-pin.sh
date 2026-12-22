#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
openssl req -new -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 1 -subj /CN=OrbisTest -keyout "$out/a.pem" -outform DER -out "$out/a.der" 2>/dev/null
openssl req -new -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 1 -subj /CN=OrbisOther -keyout "$out/b.pem" -outform DER -out "$out/b.der" 2>/dev/null
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -d "$out" src/com/orbisdesk/workspace/Pairing.java tests/PinningTest.java
java -cp "$out" com.orbisdesk.workspace.PinningTest "$out/a.der" "$out/b.der"
