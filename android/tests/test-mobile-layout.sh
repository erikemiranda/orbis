#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/test-mobile-layout
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -d build/test-mobile-layout src/com/orbisdesk/workspace/{Pairing,OriginPolicy,MobileLayout}.java tests/MobileLayoutTest.java
java -cp build/test-mobile-layout com.orbisdesk.workspace.MobileLayoutTest
