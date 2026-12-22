#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
gate="$(find src -name ForegroundUpdateGate.java)"
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -d "$tmp" "$gate" tests/ForegroundUpdateGateTest.java
java -cp "$tmp" com.orbisdesk.workspace.ForegroundUpdateGateTest
