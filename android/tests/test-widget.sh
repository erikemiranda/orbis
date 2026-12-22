#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/test-classes
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -d build/test-classes src/com/orbisdesk/workspace/{Pairing,OriginPolicy,WidgetTask,WidgetAgenda}.java tests/WidgetTaskTest.java
java -cp build/test-classes com.orbisdesk.workspace.WidgetTaskTest
