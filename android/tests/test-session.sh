#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -d "$out" src/com/orbisdesk/workspace/{Pairing,OriginPolicy,SessionAccess}.java tests/SessionAccessTest.java
java -cp "$out" com.orbisdesk.workspace.SessionAccessTest
