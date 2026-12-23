#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/test-native-locale
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -d build/test-native-locale src/com/orbisdesk/workspace/{NativeStrings,WidgetTask,WidgetMonth,OriginPolicy,Pairing}.java tests/NativeLocaleTest.java
java -cp build/test-native-locale com.orbisdesk.workspace.NativeLocaleTest
