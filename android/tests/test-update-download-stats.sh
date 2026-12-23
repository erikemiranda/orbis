#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/test-update-download-stats
java -jar "${ECJ_JAR:-ecj.jar}" -17 -nowarn -d build/test-update-download-stats src/com/orbisdesk/workspace/UpdateDownloadStats.java tests/UpdateDownloadStatsTest.java
java -cp build/test-update-download-stats com.orbisdesk.workspace.UpdateDownloadStatsTest
