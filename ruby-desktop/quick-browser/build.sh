#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
WEB=webview2.1.0.3405.78.nupkg
NET=net48.1.0.3.nupkg
printf '%s  %s\n' d035807b2aaba871e8c014759626f566e96934e6ce6f0587056ee81d5228c373 "$WEB" 8a7e348538e7eb91351696911689f49e3d4f63f8bab517432bbe159b8b1104a2 "$NET" | sha256sum -c -
mkdir -p payload build/refs build/sdk
unzip -q -o "$NET" 'build/.NETFramework/v4.8/*' -d build/refs
unzip -q -o "$WEB" 'lib/net462/*' 'build/native/x64/WebView2Loader.dll' 'LICENSE.txt' 'NOTICE.txt' -d build/sdk
REFS=build/refs/build/.NETFramework/v4.8
SDK=build/sdk/lib/net462
DOTNET=${DOTNET:-/tmp/orbis-dotnet10/dotnet}
CSC=${CSC:-/tmp/orbis-dotnet10/sdk/10.0.405/Roslyn/bincore/csc.dll}
"$DOTNET" "$CSC" /nologo /target:winexe /platform:x64 /optimize+ /deterministic+ /langversion:latest /out:payload/QuickBrowser.exe /nostdlib+ /r:"$REFS/mscorlib.dll" /r:"$REFS/System.dll" /r:"$REFS/System.Core.dll" /r:"$REFS/System.Drawing.dll" /r:"$REFS/System.Windows.Forms.dll" /r:"$SDK/Microsoft.Web.WebView2.Core.dll" /r:"$SDK/Microsoft.Web.WebView2.WinForms.dll" src/NetworkPolicy.cs src/QuickBrowser.cs
"$DOTNET" "$CSC" /nologo /target:winexe /platform:x64 /optimize+ /deterministic+ /langversion:latest /out:payload/AudioEngine.exe /nostdlib+ /r:"$REFS/mscorlib.dll" /r:"$REFS/System.dll" /r:"$REFS/System.Core.dll" /r:"$REFS/System.Drawing.dll" /r:"$REFS/System.Windows.Forms.dll" /r:"$SDK/Microsoft.Web.WebView2.Core.dll" /r:"$SDK/Microsoft.Web.WebView2.WinForms.dll" src/AudioEngine.cs
cp "$SDK/Microsoft.Web.WebView2.Core.dll" "$SDK/Microsoft.Web.WebView2.WinForms.dll" build/sdk/build/native/x64/WebView2Loader.dll payload/
cp build/sdk/{LICENSE.txt,NOTICE.txt} payload/
sha256sum payload/* > SHA256SUMS.txt
