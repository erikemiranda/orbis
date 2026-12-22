#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/test-classes
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -d build/test-classes src/com/orbisdesk/workspace/{Pairing,OriginPolicy,Integrity,Transfer}.java tests/NativeSafetyTest.java
java -cp build/test-classes com.orbisdesk.workspace.NativeSafetyTest
