#!/usr/bin/env python3
"""Build per-user NSIS installers from self-contained Windows staging trees."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import struct
import subprocess
import tempfile

RUBY_ROOT = Path(__file__).resolve().parent.parent
HERE = Path(__file__).resolve().parent
PROJECT = RUBY_ROOT.parent
WORKSPACE = PROJECT.parent
FLAVORS = ("Orbis", "Mirandesk")
FONT_LOCK = WORKSPACE / "ruby-desktop" / "assets" / "fonts" / "FONT-MANIFEST.json"
def font_files():
    raw=json.loads(FONT_LOCK.read_text());return {"assets/fonts/"+name:meta for name,meta in raw.items()} | {"assets/fonts/FONT-MANIFEST.json":{"bytes":FONT_LOCK.stat().st_size,"sha256":sha256(FONT_LOCK)}}
# Runtime data is accepted only by exact upstream-generated path + length +
# SHA-256 lock. This is intentionally stronger than filename extension tests:
# Ruby's legitimate cert.pem and gem .document files are allowed only when
# they are the verified distribution files, never arbitrary certificates,
# private keys, or user's workspace files.
RUNTIME_LOCK = HERE / "runtime-lock.json"
VENDOR_LOCK = WORKSPACE / "ruby-desktop" / "vendor" / "VENDOR-MANIFEST.json"
ROOT_SOURCE = {
 "app.rb", "api.rb", "dock_frame.rb", "layout.rb", "workspace.rb",
 "orbis_features.rb", "image_cache.rb", "pairing_qr.rb", "canvas_workspace.rb",
 "voice.rb", "secret_store.rb", "visual_workspace.rb", "ai_workspace.rb", "organization_workspace.rb", "updater_workspace.rb", "multiwindow.rb", "orbis_palette.rb", "session_preference.rb", "window_geometry.rb", "note_journal.rb", "layout_presets.rb", "quick_browser.rb", "pdf_reader_native.rb", "ui_motion.rb", "avatar_photo.rb", "native_i18n.rb", "native_i18n_catalog.rb", "auto_theme.rb", "update_download_state.rb", "update_installer.rb", "native_appearance.rb", "scaled_bitmap_cache.rb", "canvas_renderer.rb", "module_icons.rb", "windows_taskbar.rb", "inline_audio.rb", "media_viewer_native.rb", "viewer_zoom.rb",
}
BRIDGE_PINS={"Orbis":"44679e9c408978551cee7f578b5bf1aff64d13c4f6162379b8de92c78c65eb5f","Mirandesk":"9b10e4561577a903c85bfb77306f0ba5322ebaa57204f7b6ef2d30099709608a"}
BROWSER_LOCK = RUBY_ROOT / "quick-browser" / "LOCK.json"
def browser_files():
    return {"quick-browser/"+name:meta for name,meta in json.loads(BROWSER_LOCK.read_text()).items()}
ROOT_META = {"README.txt", "QRCode-LICENSE.txt", "package-manifest.json", "runtime-audit.json"}
SAFE_COMPONENT = re.compile(r"^[A-Za-z0-9_.+()@ -]+$")
WINDOWS_RESERVED = re.compile(r"^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\..*)?$",re.I)

def allowlisted_root(flavor):
 brand=flavor.lower()
 names=set(ROOT_SOURCE)|set(ROOT_META)|set(browser_files())|{flavor+".exe",flavor+"-AI-Bridge.exe", "assets/JetBrainsMono-Regular.ttf", "assets/JetBrainsMono-LICENSE.txt", f"assets/{brand}-logo.png"}
 if flavor=="Orbis":names.update({"OrbisHost.exe","assets/Orbis.ico"});names.update(font_files())
 else:names.update({"private_flavor.rb","assets/Mirandesk.ico"})
 return names

def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def pe_machine(path: Path) -> int:
    with path.open("rb") as f:
        if f.read(2) != b"MZ":
            raise ValueError(f"not a Windows PE: {path}")
        f.seek(0x3C)
        off = struct.unpack("<I", f.read(4))[0]
        f.seek(off)
        if f.read(4) != b"PE\0\0":
            raise ValueError(f"not a Windows PE: {path}")
        return struct.unpack("<H", f.read(2))[0]


def validate_tree(path: Path, flavor: str) -> list[tuple[str,int,str]]:
    if not path.is_dir() or path.is_symlink():
        raise ValueError(f"missing staging directory: {path}")
    lock=json.loads(RUNTIME_LOCK.read_text())
    expected_runtime={"runtime/"+k:v for k,v in lock["files"].items()}
    expected_vendor={}
    if (path/"vendor").exists():
        if not VENDOR_LOCK.is_file():raise ValueError("independent vendor provenance lock missing")
        vlock=json.loads(VENDOR_LOCK.read_text())
        expected_vendor={"vendor/"+k:v for k,v in vlock.items()}
        expected_vendor["vendor/VENDOR-MANIFEST.json"]={"bytes":VENDOR_LOCK.stat().st_size,"sha256":sha256(VENDOR_LOCK)}
    root_allowed=allowlisted_root(flavor)
    required={flavor+".exe",flavor+"-AI-Bridge.exe","app.rb","api.rb","dock_frame.rb","layout.rb","workspace.rb","QRCode-LICENSE.txt","README.txt","package-manifest.json","runtime-audit.json","assets/JetBrainsMono-Regular.ttf","assets/JetBrainsMono-LICENSE.txt",f"assets/{flavor.lower()}-logo.png"}
    if flavor=="Orbis":required.update({"OrbisHost.exe","assets/Orbis.ico","native_appearance.rb","scaled_bitmap_cache.rb","update_installer.rb","update_download_state.rb","canvas_renderer.rb","module_icons.rb"});required.update(font_files())
    else:required.update({"private_flavor.rb","assets/Mirandesk.ico"})
    required.add("windows_taskbar.rb")
    required.update(browser_files())
    for name in [flavor+".exe",flavor+"-AI-Bridge.exe"]+(["OrbisHost.exe"] if flavor=="Orbis" else []):
        p=path/name
        if not p.is_file() or p.is_symlink() or pe_machine(p)!=0x8664:raise ValueError(f"missing/non-x64 app executable: {name}")
    files={};seen=set()
    # Allowed directories are derived solely from explicit allowed files.
    allowed_dirs={"runtime/"+x for x in lock["directories"]}
    for n in expected_runtime.keys()|expected_vendor.keys()|root_allowed:
        p=Path(n).parent
        while p!=Path("."):
            allowed_dirs.add(p.as_posix());p=p.parent
    for dirpath,dirs,leaves in os.walk(path,followlinks=False):
        base=Path(dirpath)
        for leaf in sorted(dirs+leaves):
            p=base/leaf; rel=p.relative_to(path);n=rel.as_posix()
            if p.is_symlink():raise ValueError(f"staging symlinks prohibited: {n}")
            if any(not SAFE_COMPONENT.fullmatch(part) or part in (".","..") or part.startswith(" ") or part.endswith(("."," ")) or WINDOWS_RESERVED.fullmatch(part) for part in rel.parts):raise ValueError(f"unsafe Windows staging path: {n}")
            folded=n.casefold()
            if folded in seen:raise ValueError(f"case-insensitive collision: {n}")
            seen.add(folded)
            if p.is_dir():
                # Empty upstream Ruby directories are also lock-listed.
                if n not in allowed_dirs:
                    raise ValueError(f"unexpected staging directory: {n}")
                continue
            if not p.is_file():raise ValueError(f"nonregular staging file: {n}")
            sz=p.stat().st_size;h=sha256(p)
            if n.startswith("runtime/"):
                locked=expected_runtime.get(n)
                if not locked or locked["bytes"]!=sz or locked["sha256"]!=h:raise ValueError(f"runtime not exact verified upstream data: {n}")
            elif n.startswith("vendor/"):
                locked=expected_vendor.get(n)
                if not locked or locked["bytes"]!=sz or locked["sha256"]!=h:raise ValueError(f"vendor not exact verified gem data: {n}")
            elif n.startswith("assets/fonts/"):
                locked=font_files().get(n) if flavor=="Orbis" else None
                if not locked or locked["bytes"]!=sz or locked["sha256"]!=h:raise ValueError(f"font not exact verified licensed data: {n}")
            elif n.startswith("quick-browser/"):
                locked=browser_files().get(n)
                if not locked or locked["bytes"]!=sz or locked["sha256"]!=h:raise ValueError(f"quick browser not exact verified payload: {n}")
            elif n not in root_allowed:
                raise ValueError(f"unapproved application payload file: {n}")
            files[n]=(sz,h)
    if not required.issubset(files):raise ValueError(f"missing application files: {required-files.keys()}")
    if not expected_runtime.keys()<=files.keys():raise ValueError("verified runtime incomplete")
    if not expected_vendor.keys()<=files.keys():raise ValueError("verified vendor incomplete")
    if files[flavor+"-AI-Bridge.exe"][1]!=BRIDGE_PINS[flavor]:raise ValueError("AI bridge hash mismatch")
    if flavor=="Orbis" and files["OrbisHost.exe"][1]!="79a7ed68a90f01a30619aa071da68ae7e47485ed4543699d60574fa7cbcb1e29":raise ValueError("OrbisHost does not match verified headless 1.1.15 artifact")
    audit=json.loads((path/"runtime-audit.json").read_text())
    if audit!={"peFiles":143,"missing":{},"browserModules":False,"verifiedBundledImportSymbols":25103,"missingBundledImportSymbols":[]}:raise ValueError("runtime audit does not match validated distribution")
    pkg=path/"package-manifest.json"
    manifest=json.loads(pkg.read_text())
    expect={n:h for n,(_,h) in files.items() if n not in (flavor+".exe","package-manifest.json")}
    if manifest!=expect:raise ValueError("launcher package manifest mismatch")
    if sha256(pkg).encode() not in (path/(flavor+".exe")).read_bytes():raise ValueError("launcher is not bound to package manifest")
    # Do not permit the private Mirandesk endpoint source in Orbis even if
    # disguised as another allowed source name.
    if flavor=="Orbis":
        for n in ROOT_SOURCE & files.keys():
            if b"erikemiranda.com/mirandesk" in (path/n).read_bytes():raise ValueError("private flavor leaked into Orbis")
    return sorted((n,s,h) for n,(s,h) in files.items())

def nsis_safe_path(path: Path) -> str:
    value = str(path)
    if any(x in value for x in ('"', "$", "\n", "\r")):
        raise ValueError(f"path not suitable for NSIS: {value}")
    return value


def compile_one(staging: Path, output: Path, flavor: str, makensis: str,
                version: str, numeric_version: str, nsis_dir: str | None) -> dict:
    src = staging / flavor
    inputs = validate_tree(src, flavor)
    estimate = (sum(size for _, size, _ in inputs) + 1023) // 1024
    if estimate > 0xFFFFFFFF:
        raise ValueError("package exceeds Windows estimated-size DWORD")
    output.mkdir(parents=True, exist_ok=True)
    target = output / f"{flavor}-Setup.exe"
    icon = (PROJECT if flavor=="Orbis" else WORKSPACE/"mirandesk") / "desktop" / "resources" / f"{flavor}.ico"
    with tempfile.TemporaryDirectory(prefix="orbis-nsis-", dir=output) as temp:
        work = Path(temp)
        verify = work / "verify-files.nsh"
        # Explicitly check every extracted package file before activating it.
        verify.write_text(
            "\n".join(f'  IfFileExists "$Stage\\{rel.replace("/", chr(92))}" 0 install_payload_failed'
                      for rel, _, _ in inputs) + "\n",
            encoding="utf-8",
        )
        built = work / target.name
        params = [
            makensis, "-V3", "-WX", f"-DPRODUCT={flavor}",
            f"-DPAYLOAD={nsis_safe_path(src.resolve())}",
            f"-DOUTPUT={nsis_safe_path(built.resolve())}",
            f"-DVERIFY_FILE={nsis_safe_path(verify.resolve())}",
            f"-DBUILD_VERSION={version}", f"-DFILE_VERSION={numeric_version}",
            f"-DEST_KB={estimate}",
        ]
        if flavor == "Orbis":
            params.append("-DNEEDS_HOST")
        if icon.is_file():
            params.append(f"-DAPP_ICON={nsis_safe_path(icon.resolve())}")
        params.append(str(HERE / "install.nsi"))
        env = dict(os.environ)
        if nsis_dir:
            env["NSISDIR"] = nsis_dir
        result = subprocess.run(params, env=env, cwd=HERE, check=False, capture_output=True, text=True)
        print(result.stdout, end="")
        if result.stderr:
            print(result.stderr, end="")
        result.check_returncode()
        if not built.is_file() or pe_machine(built) not in (0x14C,0x8664):
            raise RuntimeError("makensis did not produce a Windows installer")
        # Prevent a build from silently packaging an output tree changed while
        # compiling. No prior installer is replaced until this check succeeds.
        if validate_tree(src, flavor) != inputs:
            raise RuntimeError("staging changed during compilation; build again")
        built.replace(target)
    receipt = {
        "product": flavor, "version": version, "fileVersion": numeric_version,
        "file": target.name, "sha256": sha256(target), "bytes": target.stat().st_size,
        "payload": [{"path": p, "bytes": n, "sha256": h} for p,n,h in inputs],
        "runtimeWindowsTested": False,
    }
    receipt_path = output / f"{flavor}-Setup.manifest.json"
    receipt_path.write_text(json.dumps(receipt, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"{target}: {receipt['sha256']} ({receipt['bytes']} bytes)")
    return receipt


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--staging", default=str(RUBY_ROOT / "staging"))
    p.add_argument("--out", default=str(RUBY_ROOT / "out"))
    p.add_argument("--flavor", action="append", choices=FLAVORS)
    p.add_argument("--version", default="2.0.0-ruby-preview.1")
    p.add_argument("--numeric-version", default="2.0.0.1")
    p.add_argument("--makensis", default=os.environ.get("MAKENSIS") or shutil.which("makensis") or "")
    p.add_argument("--nsis-dir", default=os.environ.get("NSISDIR"))
    args = p.parse_args()
    if not args.makensis:
        p.error("specify --makensis or install NSIS")
    if not re.fullmatch(r"[0-9]+(?:\.[0-9]+){2}(?:-[A-Za-z0-9.-]+)?",args.version):
        p.error("invalid app version")
    if not re.fullmatch(r"[0-9]+(?:\.[0-9]+){3}",args.numeric_version) or any(int(x)>65535 for x in args.numeric_version.split(".")):
        p.error("numeric version must be four uint16 numbers")
    for flavor in args.flavor or FLAVORS:
        compile_one(Path(args.staging).resolve(),Path(args.out).resolve(),flavor,args.makensis,args.version,args.numeric_version,args.nsis_dir)


if __name__ == "__main__":
    main()
