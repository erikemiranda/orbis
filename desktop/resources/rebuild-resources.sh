#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
# Optional build-time resource generator. Generated Windows .syso files are committed,
# so ordinary compilation requires only official Go. No runtime dependencies.
GEN="${GOVERSIONINFO_BIN:-goversioninfo}"
"$GEN" -64 -icon resources/Orbis.ico -manifest resources/as-invoker.manifest -o cmd/launcher/resource_windows_amd64.syso resources/launcher.json
"$GEN" -64 -icon resources/Orbis.ico -manifest resources/as-invoker.manifest -o cmd/bridge/resource_windows_amd64.syso resources/bridge.json
