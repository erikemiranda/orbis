#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
: "${JSON_JAR:?Set JSON_JAR to JVM org.json library}"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -cp "$JSON_JAR" -d "$out" src/com/orbisdesk/workspace/PersonalModel.java tests/PersonalModelTest.java
java -cp "$out:$JSON_JAR" com.orbisdesk.workspace.PersonalModelTest
