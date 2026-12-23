#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
GO_BIN="${GO_BIN:-go}"
PHP_WIN_ZIP="${PHP_WIN_ZIP:-toolchain/php-8.4.29-nts-Win32-vs17-x64.zip}"
PIN='ed349675f2a8d34dd19867285465ee594e24157c4969c1fe7538366892f0eaa6'
URL='https://downloads.php.net/~windows/releases/php-8.4.29-nts-Win32-vs17-x64.zip'
if [[ ! -f "$PHP_WIN_ZIP" ]]; then
 mkdir -p "$(dirname "$PHP_WIN_ZIP")"
 curl --fail --location --proto '=https' --retry 2 --max-time 180 "$URL" -o "$PHP_WIN_ZIP.tmp"
 mv "$PHP_WIN_ZIP.tmp" "$PHP_WIN_ZIP"
fi
printf '%s  %s\n' "$PIN" "$PHP_WIN_ZIP" | sha256sum -c -
export ORBIS_APK_VERSION="${ORBIS_APK_VERSION:-1.1.12}" ORBIS_APK_CODE="${ORBIS_APK_CODE:-10112}"
python3 - "$PHP_WIN_ZIP" <<'PY'
import sys, zipfile, pathlib, hashlib, json, os
src=pathlib.Path(sys.argv[1])
out=pathlib.Path('cmd/launcher/payload.zip')
with zipfile.ZipFile(src) as upstream, zipfile.ZipFile(out,'w',zipfile.ZIP_DEFLATED, compresslevel=9) as bundle:
    if upstream.testzip() is not None: raise SystemExit('PHP archive corrupt')
    # The CLI/core build supplies basic JSON, streams, hashes, dates, sockets
    # and filesystem features. External provider calls are disabled by default.
    wanted=['php.exe','php8.dll','license.txt','readme-redist-bins.txt','README.md','extras/sbom/php.cdx.json','extras/sbom/php.spdx.json','extras/sbom/php.openvex.json']
    for name in wanted:
        bundle.writestr('php/'+name, upstream.read(name))
    for p in sorted(pathlib.Path('../web/public').iterdir()):
        if p.is_file() and not p.name.startswith('.'):
            bundle.write(p,'public/'+p.name)
    bundle.write('../server/public/api.php','public/api.php')
    version=os.environ['ORBIS_APK_VERSION'];code=int(os.environ['ORBIS_APK_CODE']);apk=pathlib.Path('../android/build/Orbis-'+version+'.apk')
    if apk.is_file():
        contents=apk.read_bytes()
        meta={'versionName':version,'versionCode':code,'bytes':len(contents),'sha256':hashlib.sha256(contents).hexdigest()}
        bundle.writestr('releases/update.apk', contents)
        bundle.writestr('releases/update.json', json.dumps(meta,separators=(',',':')))
    else:
        raise SystemExit('Build signed Android '+version+' first')
    bundle.write('resources/GO-LICENSE.txt','licenses/Go-LICENSE.txt')
print('Payload',out, out.stat().st_size)
PY
GOTOOLCHAIN=local "$GO_BIN" test -buildvcs=false -v ./internal/bridge ./internal/host ./internal/backup ./internal/storage
mkdir -p out
CGO_ENABLED=0 GOOS=windows GOARCH=amd64 GOTOOLCHAIN=local "$GO_BIN" build -buildvcs=false -trimpath -ldflags="-s -w -H windowsgui" -o out/Orbis.exe ./cmd/launcher
CGO_ENABLED=0 GOOS=windows GOARCH=amd64 GOTOOLCHAIN=local "$GO_BIN" build -buildvcs=false -trimpath -ldflags="-s -w" -o out/Orbis-AI-Bridge.exe ./cmd/bridge
(cd out && sha256sum *.exe > SHA256SUMS.txt)
