#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${JSON_JAR:?Set JSON_JAR to JVM org.json library for desktop regression test}"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -cp "$JSON_JAR" -d "$out" src/com/orbisdesk/workspace/{Pairing,OriginPolicy,SessionAccess,Api,Transfer,Integrity,PersonalModel}.java tests/SessionJsonTest.java
java -cp "$out:$JSON_JAR" com.orbisdesk.workspace.SessionJsonTest
