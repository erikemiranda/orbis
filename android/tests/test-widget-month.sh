#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/test-month
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -d build/test-month src/com/orbisdesk/workspace/{Pairing,OriginPolicy,WidgetTask,WidgetMonth}.java tests/WidgetMonthTest.java
java -cp build/test-month com.orbisdesk.workspace.WidgetMonthTest
