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

NATIVE_ROOT = Path(__file__).resolve().parent.parent
HERE = Path(__file__).resolve().parent
FLAVORS = ("Orbis", "Mirandesk")
# No active workspace, local identity, keys, logs, workspace backups, etc.
FORBIDDEN_NAMES = {
    "index.json", "config.php", "identity.json", "storage-location.json",
    ".orbis-owner.json", ".orbis-host.lock", "owner.json", "credentials.json",
    "secrets.json", "tokens.json", "user.json", "database.json",
    ".native-install-owner", ".native-payload-owner", "uninstall.exe",
}
FORBIDDEN_PARTS = {
    ".git", ".svn", ".ssh", ".aws", ".env", "data", "blobs", "uploads",
    "temp", "tmp", "backups", "credentials", "secrets", "profiles",
}
FORBIDDEN_EXTENSIONS = {
    ".pfx", ".p12", ".key", ".pem", ".ppk", ".kdbx", ".sqlite", ".sqlite3",
    ".db", ".db3", ".log", ".bak", ".user", ".env",
}
SAFE_COMPONENT = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_ .+()@-]*$")
WINDOWS_RESERVED = re.compile(r"^(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(?:\..*)?$",re.I)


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


def validate_tree(path: Path, flavor: str) -> list[tuple[str, int, str]]:
    if not path.is_dir() or path.is_symlink():
        raise ValueError(f"missing staging directory: {path}")
    required = [flavor + ".exe"]
    if flavor == "Orbis":
        required.append("OrbisHost.exe")
    for name in required:
        candidate = path / name
        if not candidate.is_file() or candidate.is_symlink() or pe_machine(candidate) != 0x8664:
            raise ValueError(f"missing/non-x64 app executable: {candidate}")
    # This is a runtime payload, not a copy of a profile. Reject common
    # private-data filenames/directories and paths NSIS/Windows cannot handle.
    manifest = []
    seen = set()
    for dirpath, dirs, files in os.walk(path, followlinks=False):
        base = Path(dirpath)
        for leaf in sorted(dirs + files):
            p = base / leaf
            rel = p.relative_to(path)
            if p.is_symlink():
                raise ValueError(f"staging symlinks are prohibited: {rel}")
            if any(
                not SAFE_COMPONENT.fullmatch(part)
                or part.endswith((".", " "))
                or WINDOWS_RESERVED.fullmatch(part)
                or part.lower() in FORBIDDEN_PARTS
                for part in rel.parts
            ):
                raise ValueError(f"unsafe or private staging path: {rel}")
            lower = rel.as_posix().casefold()
            if lower in seen:
                raise ValueError(f"case-insensitive collision: {rel}")
            seen.add(lower)
            if p.is_dir():
                continue
            if not p.is_file() or leaf.lower() in FORBIDDEN_NAMES or p.suffix.lower() in FORBIDDEN_EXTENSIONS:
                raise ValueError(f"private or unsupported runtime file: {rel}")
            if leaf.lower().endswith((".zip",".7z",".rar")) and "backup" in leaf.lower():
                raise ValueError(f"private backup file: {rel}")
            manifest.append((rel.as_posix(), p.stat().st_size, sha256(p)))
    if not manifest:
        raise ValueError("no payload files")
    return sorted(manifest)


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
    icon = NATIVE_ROOT / "Assets" / f"{flavor}.ico"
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
    p.add_argument("--staging", default=str(NATIVE_ROOT / "staging"))
    p.add_argument("--out", default=str(NATIVE_ROOT / "out"))
    p.add_argument("--flavor", action="append", choices=FLAVORS)
    p.add_argument("--version", default="2.0.0-preview.1")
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
